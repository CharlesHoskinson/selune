// DBOS SQLite transport for Selune's native MoonBit workflow planner.
package main

import (
	"context"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/dbos-inc/dbos-transact-golang/dbos"
	_ "github.com/dbos-inc/dbos-transact-golang/dbos/driver/sqlite"
)

const planner = "libs/dbos/_build/native/release/build/cmd/cmd.exe"
const app = "selune"

type Input struct{ Kind, Target, Revision, Key string }
type Plan struct {
	ID    string   `json:"id"`
	Steps []string `json:"steps"`
}
type Step struct {
	Name     string          `json:"step"`
	Code     int             `json:"code"`
	Outcome  string          `json:"outcome"`
	Snapshot json.RawMessage `json:"snapshot,omitempty"`
}
type Result struct {
	ID      string `json:"id"`
	Steps   []Step `json:"steps"`
	Outcome string `json:"outcome"`
}

func moon(args ...string) (string, error) {
	b, err := exec.Command(planner, args...).Output()
	if err != nil {
		return "", fmt.Errorf("MoonBit rejected %s request: %w", args[0], err)
	}
	return strings.TrimSpace(string(b)), nil
}

func plan(in Input) (Plan, error) {
	var p Plan
	raw, err := moon("plan", in.Kind, in.Target, in.Revision, in.Key)
	if err != nil {
		return p, err
	}
	err = json.Unmarshal([]byte(raw), &p)
	return p, err
}

// Hash HEAD and local library/CLI changes, including untracked sources.
func revision() (string, error) {
	h := sha256.New()
	for _, args := range [][]string{{"rev-parse", "HEAD"}, {"diff", "--binary", "--no-ext-diff", "HEAD", "--", "libs", "bin", "toolchain.lock"}} {
		c := exec.Command("git", args...)
		c.Stdout = h
		if err := c.Run(); err != nil {
			return "", err
		}
	}
	paths, err := exec.Command("git", "ls-files", "-oz", "--exclude-standard", "--", "libs", "bin").Output()
	if err != nil {
		return "", err
	}
	for _, path := range strings.Split(string(paths), "\x00") {
		if path == "" {
			continue
		}
		b, err := os.ReadFile(path)
		if err != nil {
			return "", err
		}
		fmt.Fprintf(h, "%s\x00%x", path, sha256.Sum256(b))
	}
	return fmt.Sprintf("%x", h.Sum(nil)), nil
}

func lookup(id string) (Plan, error) {
	fields := strings.Split(id, ":")
	if len(fields) != 6 || len(fields[2]) != 64 {
		return Plan{}, errors.New("invalid workflow identifier")
	}
	p, err := plan(Input{fields[3], fields[4], fields[2], fields[5]})
	if err != nil || p.ID != id {
		return Plan{}, errors.New("invalid workflow identifier")
	}
	return p, nil
}

// Treat the stored output as data. Rebuild the plan and replay the checks on
// both fresh results and reads from a previous process.
func validateResult(p Plan, r Result) error {
	bad := errors.New("DBOS result does not match the planned checks")
	if r.ID != p.ID || len(r.Steps) == 0 || len(r.Steps) > len(p.Steps) {
		return bad
	}
	previousOK := true
	for i, s := range r.Steps {
		want, err := moon("outcome", fmt.Sprint(s.Code))
		if err != nil {
			return err
		}
		if s.Name != p.Steps[i] || s.Outcome != want {
			return bad
		}
		if s.Name == "dreamscape" && s.Code == 0 {
			var snap struct {
				OK      bool
				Command string
			}
			if json.Unmarshal(s.Snapshot, &snap) != nil || !snap.OK || snap.Command != "status" {
				return bad
			}
		}
		if i < len(r.Steps)-1 && s.Code != 0 {
			previousOK = false
		}
	}
	last := r.Steps[len(r.Steps)-1]
	ok, err := moon("prefix", fmt.Sprint(len(p.Steps)), fmt.Sprint(len(r.Steps)), fmt.Sprint(previousOK), fmt.Sprint(last.Code == 0))
	if err != nil {
		return err
	}
	if ok != "true" || r.Outcome != last.Outcome {
		return bad
	}
	return nil
}

func checkPath(path string, dir bool) error {
	info, err := os.Lstat(path)
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		return err
	}
	if (dir && !info.IsDir()) || (!dir && !info.Mode().IsRegular()) {
		return fmt.Errorf("unsafe DBOS path %q", path)
	}
	return nil
}

func execute(ctx context.Context, in Input, name string) (Step, error) {
	s := Step{Name: name}
	rev, err := revision()
	if err != nil || rev != in.Revision {
		return s, errors.New("checkout changed before step")
	}
	args := []string{name, in.Target}
	// Dreamscape includes a latency gate. Use optimized code and retain its local budget.
	if name == "test" && in.Kind == "verify" && in.Target == "ramdisk" {
		args = append(args, "--", "--release")
	}
	if name == "dreamscape" {
		args = append(args, "--json")
	}
	cmd := exec.CommandContext(ctx, "./bin/selune", args...)
	cmd.Stderr = os.Stderr
	if name == "dreamscape" {
		var b []byte
		b, err = cmd.Output()
		if json.Valid(b) {
			s.Snapshot = b
		} else if err == nil {
			return s, errors.New("invalid Dreamscape snapshot")
		}
	} else {
		cmd.Stdout = os.Stderr
		err = cmd.Run()
	}
	if err != nil {
		s.Code = -1
		if cmd.ProcessState != nil {
			s.Code = cmd.ProcessState.ExitCode()
		}
	}
	if now, e := revision(); e != nil || now != in.Revision {
		return s, errors.New("checkout changed during step")
	}
	s.Outcome, err = moon("outcome", fmt.Sprint(s.Code))
	return s, err
}

func checks(ctx dbos.Context, in Input) (Result, error) {
	var result Result
	p, err := plan(in)
	if err != nil {
		return result, err
	}
	id, err := dbos.GetWorkflowID(ctx)
	if err != nil || id != p.ID {
		return result, errors.New("workflow identity mismatch")
	}
	result.ID = id
	for _, name := range p.Steps {
		if name == "prove" {
			if len(result.Steps) != 1 {
				return result, errors.New("missing test")
			}
			ok, e := moon("advance", in.Kind, result.Steps[0].Outcome, fmt.Sprint(len(result.Steps)))
			if e != nil || ok != "true" {
				return result, errors.New("proof order rejected")
			}
		}
		step, err := dbos.RunAsStep(ctx, func(c context.Context) (Step, error) { return execute(c, in, name) }, dbos.WithStepName(name))
		if err != nil {
			return result, err
		}
		result.Steps = append(result.Steps, step)
		result.Outcome = step.Outcome
		if step.Outcome != "passed" {
			break
		}
	}
	return result, nil
}

func run() error {
	args := os.Args[1:]
	if len(args) == 0 {
		return errors.New("see selune dbos --help")
	}
	var in Input
	var p Plan
	var err error
	if args[0] == "status" && len(args) == 2 {
		p, err = lookup(args[1])
		if err != nil {
			return err
		}
	} else if len(args) == 4 && (args[0] == "plan" || args[0] == "run") {
		rev, err := revision()
		if err != nil {
			return err
		}
		in = Input{args[1], args[2], rev, args[3]}
		p, err = plan(in)
		if err != nil {
			return err
		}
		if in.Kind != "dreamscape" {
			if _, err := os.Stat(filepath.Join("libs", in.Target, "moon.mod")); err != nil {
				return err
			}
		}
		if args[0] == "plan" {
			return json.NewEncoder(os.Stdout).Encode(p)
		}
	} else {
		return errors.New("see selune dbos --help")
	}
	root := os.Getenv("DREAMSCAPE_STATE_DIR")
	if root == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return err
		}
		root = filepath.Join(home, ".local/share/dreamscape")
	}
	if !filepath.IsAbs(root) || strings.ContainsAny(root, "?#") {
		return errors.New("use an absolute Dreamscape state directory without URL delimiters")
	}
	dir := filepath.Join(root, "dbos")
	file := filepath.Join(dir, "workflows.sqlite")
	if err := checkPath(dir, true); err != nil {
		return err
	}
	for _, suffix := range []string{"", ".lock", "-wal", "-shm", "-journal"} {
		if err := checkPath(file+suffix, false); err != nil {
			return err
		}
	}
	url := "sqlite:" + file
	logger := slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: slog.LevelError}))
	var handle dbos.WorkflowHandle[Result]
	ctx := context.Background()
	if args[0] == "status" {
		if _, err := os.Stat(file); err != nil {
			return err
		}
		client, err := dbos.NewClient(ctx, dbos.ClientConfig{DatabaseURL: url, AppName: app, Logger: logger})
		if err != nil {
			return err
		}
		defer dbos.Shutdown(client, 5*time.Second)
		handle, err = dbos.RetrieveWorkflow[Result](client, p.ID)
		if err != nil {
			return err
		}
	} else {
		if err := os.MkdirAll(dir, 0700); err != nil {
			return err
		}
		// One local executor per SQLite file. A second launch could recover live work.
		lock, err := os.OpenFile(file+".lock", os.O_CREATE|os.O_RDWR, 0600)
		if err != nil {
			return err
		}
		defer lock.Close()
		if err := syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
			return fmt.Errorf("DBOS executor lock: %w", err)
		}
		worker, err := dbos.NewContext(ctx, dbos.Config{AppName: app, DatabaseURL: url, ApplicationVersion: in.Revision, Logger: logger})
		if err != nil {
			return err
		}
		defer dbos.Shutdown(worker, 10*time.Second)
		dbos.RegisterWorkflow(worker, checks)
		if err := dbos.Launch(worker); err != nil {
			return err
		}
		fmt.Fprintln(os.Stderr, p.ID)
		handle, err = dbos.RunWorkflow(worker, checks, in, dbos.WithWorkflowID(p.ID))
		if err != nil {
			return err
		}
	}
	var result Result
	if args[0] == "run" {
		result, err = handle.GetResult()
		if err != nil {
			return err
		}
	}
	status, err := handle.GetStatus()
	if err != nil {
		return err
	}
	if args[0] == "status" && status.Status == dbos.WorkflowStatusSuccess {
		result, err = handle.GetResult()
		if err != nil {
			return err
		}
	}
	if status.Status == dbos.WorkflowStatusSuccess {
		if err := validateResult(p, result); err != nil {
			return err
		}
	}
	verdict, err := moon("evidence", string(status.Status), result.Outcome)
	if err != nil {
		return err
	}
	if err = json.NewEncoder(os.Stdout).Encode(map[string]any{"id": p.ID, "status": status.Status, "evidence": verdict, "result": result}); err != nil {
		return err
	}
	if verdict != "passed" {
		return fmt.Errorf("Selune outcome %s", verdict)
	}
	return nil
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
