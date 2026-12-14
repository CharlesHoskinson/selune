package main

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"

	"github.com/dbos-inc/dbos-transact-golang/dbos"
)

var service *Service

func closed(log, id string) bool {
	for _, line := range strings.Split(log, "\n") {
		words := strings.Fields(line)
		for i, w := range words {
			if w == "DONE" && i+1 < len(words) && words[i+1] == id {
				return true
			}
		}
	}
	return false
}

func (s *Service) item(id string, t time.Time) (bool, error) {
	a, e := s.config()
	if e != nil {
		return false, e
	}
	log, e := os.ReadFile(a.Log)
	if e != nil {
		return false, e
	}
	for _, it := range a.Items {
		if it.ID != id {
			continue
		}
		done := closed(string(log), id)
		var last int64
		if _, e = s.state.Exec("INSERT OR IGNORE INTO clocks VALUES(?,?)", id, t.Unix()); e != nil {
			return false, e
		}
		if e = s.state.QueryRow("SELECT last FROM clocks WHERE id=?", id).Scan(&last); e != nil {
			return false, e
		}
		var n int
		if e = s.state.QueryRow("SELECT count(*) FROM sent WHERE key=? AND status='sent'", "act:"+id).Scan(&n); e != nil {
			return false, e
		}
		actionable := false
		if !done && it.Actionable != "" {
			_, e = command("bash", "-c", it.Actionable)
			actionable = e == nil
		}
		period := int64(it.Minutes) * 60
		action, e := s.decision("item", done, actionable, n > 0, t.Unix()-last >= period)
		if e != nil {
			return false, e
		}
		var key, text string
		switch action {
		case "3":
			return true, s.deliver(a, "done:"+id, "agenda item closed: "+id)
		case "2":
			key = "act:" + id
			text = "ACTIONABLE " + id + ": " + it.Title + ". When finished, append 'DONE " + id + "' to LEAD-LOG.md."
		case "1":
			key = fmt.Sprintf("rem:%s:%d", id, t.Unix()/period)
			text = "open item " + id + ": " + it.Title
		case "0":
			return false, nil
		default:
			return false, errors.New("invalid item decision")
		}
		if e = s.deliver(a, key, text); e != nil {
			return false, e
		}
		_, e = s.state.Exec("UPDATE clocks SET last=? WHERE id=?", t.Unix(), id)
		return false, e
	}
	return true, nil
}

func agendaItem(ctx dbos.Context, id string) (string, error) {
	for {
		done, e := dbos.RunAsStep(ctx, func(context.Context) (bool, error) {
			finished, err := service.item(id, time.Now().UTC())
			if err != nil {
				fmt.Fprintln(os.Stderr, "agenda item", id, err)
				return false, nil
			}
			return finished, nil
		}, dbos.WithStepName("check-item"))
		if e != nil {
			return "", e
		}
		if done {
			return "closed", nil
		}
		if _, e = dbos.Sleep(ctx, 5*time.Minute); e != nil {
			return "", e
		}
	}
}

func watch(ctx dbos.Context, minute int64) (bool, error) {
	return dbos.RunAsStep(ctx, func(context.Context) (bool, error) {
		a, e := service.config()
		if e != nil {
			return false, e
		}
		t := time.Unix(minute*60, 0).UTC()
		if t.Minute()%5 == 0 {
			e = service.scan(a, t)
		} else {
			text := "Lead tick: follow " + filepath.Join(filepath.Dir(a.Log), "LEAD-TICK.md") + " exactly. Stay quiet unless a milestone lands, the owner is needed, or something breaks."
			e = service.deliver(a, "tick:"+t.Format("200601021504"), text)
		}
		if errors.Is(e, errHeld) || errors.Is(e, errDeferred) {
			return false, nil
		}
		return e == nil, e
	}, dbos.WithStepName("agenda-slot"))
}

// Journal the scheduler cursor only after dispatch. Slot IDs deduplicate a
// restart between DBOS registration and the local cursor write.
func (s *Service) schedule(ctx dbos.Context, now int64) error {
	var previous int64
	err := s.state.QueryRow("SELECT minute FROM slots WHERE name='scheduler'").Scan(&previous)
	if err == sql.ErrNoRows {
		previous = now - 1
	} else if err != nil {
		return err
	}
	if previous >= now {
		return nil
	}
	for m := previous + 1; m <= now; m++ {
		minute := int(m % 60)
		slot, e := s.decision("slot", minute)
		if e != nil {
			return e
		}
		if slot == "watch" || slot == "tick" {
			h, e := dbos.RunWorkflow(ctx, watch, m, dbos.WithWorkflowID(fmt.Sprintf("slot-%d", m)))
			if e != nil {
				return e
			}
			if _, e = h.GetResult(); e != nil {
				fmt.Fprintln(os.Stderr, "agenda slot", m, e)
			}
		}
	}
	_, err = s.state.Exec("INSERT OR REPLACE INTO slots VALUES('scheduler',?)", now)
	return err
}

func (s *Service) ensureItems(ctx dbos.Context) error {
	// The SDK recovers pending workflows at launch. Never create a second poller.
	journal, e := sql.Open("sqlite", "file:"+s.journal()+"?mode=ro&_pragma=busy_timeout(5000)")
	if e != nil {
		return e
	}
	defer journal.Close()
	a, e := s.config()
	if e != nil {
		return e
	}
	log, e := os.ReadFile(a.Log)
	if e != nil {
		return e
	}
	for _, it := range a.Items {
		if closed(string(log), it.ID) {
			continue
		}
		var count int
		if e = journal.QueryRow("SELECT count(*) FROM workflow_status WHERE workflow_uuid=?", "agenda-"+it.ID).Scan(&count); e != nil {
			return e
		}
		if count != 0 {
			continue
		}
		if _, e = dbos.RunWorkflow(ctx, agendaItem, it.ID, dbos.WithWorkflowID("agenda-"+it.ID)); e != nil {
			return e
		}
	}
	return nil
}

type Job struct {
	Name, Cmd string
	Expect    int `json:"expect_rc"`
	Memory    int `json:"mem_g"`
	Timeout   int `json:"timeout_s"`
}
type Replay struct {
	Gate string
	Jobs []Job
}
type Outcome struct {
	Name, Log  string
	RC, Expect int
	Seconds    int64
}

func (r Replay) valid() bool {
	if !ident.MatchString(r.Gate) || len(r.Jobs) == 0 {
		return false
	}
	seen := map[string]bool{}
	for _, j := range r.Jobs {
		if !ident.MatchString(j.Name) || j.Cmd == "" || j.Memory < 0 || j.Timeout < 0 || seen[j.Name] {
			return false
		}
		seen[j.Name] = true
	}
	return true
}

func (s *Service) runJob(ctx context.Context, gate string, j Job) (Outcome, error) {
	out := Outcome{Name: j.Name, Expect: j.Expect, RC: -1}
	if j.Memory == 0 {
		j.Memory = 12
	}
	if j.Timeout == 0 {
		j.Timeout = 7200
	}
	if _, e := os.Stat(filepath.Join(os.Getenv("XDG_RUNTIME_DIR"), "disk-governor/STOP")); e == nil {
		return out, errors.New("disk governor STOP")
	}
	logs := filepath.Join(s.home, "replays")
	if e := os.MkdirAll(logs, 0700); e != nil {
		return out, e
	}
	out.Log = filepath.Join(logs, gate+"."+j.Name+".log")
	f, e := os.OpenFile(out.Log, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0600)
	if e != nil {
		return out, e
	}
	defer f.Close()
	// Only the operator's local replay file supplies shell code. Pane content is data.
	cmd := exec.CommandContext(ctx, "systemd-run", "--user", "--scope", "-q", "-p", fmt.Sprintf("MemoryMax=%dG", j.Memory), "-p", "MemorySwapMax=2G", "-p", "TasksMax=512", "--", "timeout", "--kill-after=10s", fmt.Sprintf("%ds", j.Timeout), "bash", "-c", ". ~/.config/ai-scratch/agent-env.sh >/dev/null 2>&1; export GIT_NO_LAZY_FETCH=1; "+j.Cmd)
	cmd.Dir = s.home
	cmd.Stdout = f
	cmd.Stderr = f
	start := time.Now()
	e = cmd.Run()
	out.Seconds = int64(time.Since(start).Round(time.Second) / time.Second)
	if ctx.Err() != nil {
		return out, ctx.Err()
	}
	if cmd.ProcessState == nil {
		return out, e
	}
	out.RC = cmd.ProcessState.ExitCode()
	if out.RC == 124 {
		out.RC = -1
	}
	return out, nil
}

func replay(ctx dbos.Context, r Replay) ([]Outcome, error) {
	if !r.valid() {
		return nil, errors.New("invalid replay")
	}
	var out []Outcome
	var parts []string
	verdict := "MATCHES EXPECTED"
	for _, j := range r.Jobs {
		v, e := dbos.RunAsStep(ctx, func(c context.Context) (Outcome, error) { return service.runJob(c, r.Gate, j) }, dbos.WithStepName(j.Name))
		if e != nil {
			return nil, e
		}
		if v.RC != v.Expect {
			verdict = "MISMATCH"
		}
		out = append(out, v)
		parts = append(parts, fmt.Sprintf("%s rc %d (want %d, %d s) log %s", v.Name, v.RC, v.Expect, v.Seconds, v.Log))
	}
	id, e := dbos.GetWorkflowID(ctx)
	if e != nil {
		return nil, e
	}
	_, e = dbos.RunAsStep(ctx, func(context.Context) (bool, error) {
		a, e := service.config()
		if e != nil {
			return false, e
		}
		e = service.deliver(a, "replay:"+r.Gate+":"+id, fmt.Sprintf("gate replay %s %s: %s", r.Gate, verdict, strings.Join(parts, ", ")))
		if errors.Is(e, errHeld) || errors.Is(e, errDeferred) {
			return false, nil
		}
		return e == nil, e
	}, dbos.WithStepName("report"))
	return out, e
}
