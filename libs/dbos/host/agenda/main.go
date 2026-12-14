package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/dbos-inc/dbos-transact-golang/dbos"
	_ "github.com/dbos-inc/dbos-transact-golang/dbos/driver/sqlite"
)

const name = "selune-agenda"
const version = "1"

func (s *Service) journal() string { return filepath.Join(s.dir, "agenda.sqlite") }
func (s *Service) status(a Agenda) error {
	log, e := os.ReadFile(a.Log)
	if e != nil {
		return e
	}
	db, e := sql.Open("sqlite", "file:"+s.journal()+"?mode=ro&_pragma=busy_timeout(5000)")
	if e != nil {
		return e
	}
	defer db.Close()
	for _, it := range a.Items {
		var state string
		err := db.QueryRow("SELECT status FROM workflow_status WHERE workflow_uuid=?", "agenda-"+it.ID).Scan(&state)
		if err == sql.ErrNoRows {
			state = "not started"
		} else if err != nil {
			return err
		}
		if closed(string(log), it.ID) {
			state = "DONE"
		}
		fmt.Printf("%-28s %-12s %.80s\n", it.ID, state, it.Title)
	}
	rows, e := db.Query("SELECT workflow_uuid,status FROM workflow_status WHERE name='gate_replay' AND status IN ('PENDING','ENQUEUED')")
	if e != nil {
		return e
	}
	defer rows.Close()
	for rows.Next() {
		var id, st string
		if e = rows.Scan(&id, &st); e != nil {
			return e
		}
		fmt.Println("replay", id, st)
	}
	return rows.Err()
}

func (s *Service) done(a Agenda, id string) error {
	for _, it := range a.Items {
		if it.ID == id {
			b, e := os.ReadFile(a.Log)
			if e != nil {
				return e
			}
			if closed(string(b), id) {
				return nil
			}
			f, e := os.OpenFile(a.Log, os.O_WRONLY|os.O_APPEND, 0600)
			if e != nil {
				return e
			}
			defer f.Close()
			_, e = fmt.Fprintln(f, "-", stamp(time.Now()), "DONE", id)
			if e == nil {
				fmt.Println("logged DONE", id)
			}
			return e
		}
	}
	return errors.New("unknown item")
}

func (s *Service) enqueue(gate, queue, file string) error {
	if queue != "cpu" && queue != "gpu" {
		return errors.New("queue must be cpu or gpu")
	}
	r := Replay{Gate: gate}
	b, e := os.ReadFile(file)
	if e != nil {
		return e
	}
	if e = json.Unmarshal(b, &r.Jobs); e != nil || !r.valid() {
		return errors.New("invalid command file")
	}
	if _, e = os.Stat(s.journal()); e != nil {
		return e
	}
	client, e := dbos.NewClient(context.Background(), dbos.ClientConfig{AppName: name, DatabaseURL: "sqlite:" + s.journal(), Logger: logger()})
	if e != nil {
		return e
	}
	defer dbos.Shutdown(client, 5*time.Second)
	id := "replay-" + gate
	if e = s.open(); e != nil {
		return e
	}
	defer s.state.Close()
	var prior int
	if e = s.state.QueryRow("SELECT count(*) FROM legacy_replays WHERE id=?", id).Scan(&prior); e != nil {
		return e
	}
	if prior != 0 {
		return fmt.Errorf("legacy replay already exists: %s", id)
	}
	_, e = dbos.Enqueue[[]Outcome](client, queue, "gate_replay", r, dbos.WithEnqueueWorkflowID(id), dbos.WithEnqueueApplicationVersion(version), dbos.WithEnqueueApplicationName(name))
	if e == nil {
		fmt.Println("enqueued", id)
	}
	return e
}

func logger() *slog.Logger {
	return slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: slog.LevelError}))
}

func (s *Service) exclusive(fn func() error) error {
	lock, e := os.OpenFile(filepath.Join(s.dir, "agenda.lock"), os.O_CREATE|os.O_RDWR, 0600)
	if e != nil {
		return e
	}
	defer lock.Close()
	if e = syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); e != nil {
		return e
	}
	if e = s.open(); e != nil {
		return e
	}
	defer s.state.Close()
	return fn()
}
func (s *Service) serve() error {
	signalCtx, cancel := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer cancel()
	ctx, e := dbos.NewContext(context.Background(), dbos.Config{AppName: name, DatabaseURL: "sqlite:" + s.journal(), ApplicationVersion: version, Logger: logger()})
	if e != nil {
		return e
	}
	defer dbos.Shutdown(ctx, 5*time.Second)
	dbos.RegisterWorkflow(ctx, agendaItem, dbos.WithWorkflowName("agenda_item"))
	dbos.RegisterWorkflow(ctx, watch, dbos.WithWorkflowName("agenda_slot"))
	dbos.RegisterWorkflow(ctx, replay, dbos.WithWorkflowName("gate_replay"))
	if e = dbos.Launch(ctx); e != nil {
		return e
	}
	for q, n := range map[string]int{"cpu": 2, "gpu": 1} {
		if _, e = dbos.RegisterQueue(ctx, q, dbos.WithWorkerConcurrency(n)); e != nil {
			return e
		}
	}
	fmt.Fprintln(os.Stderr, "Selune agenda running", s.journal())
	ticker := time.NewTicker(10 * time.Second)
	defer ticker.Stop()
	var last int64
	for {
		now := time.Now().UTC().Unix() / 60
		if a, err := s.config(); err == nil {
			if err = s.drain(a); err != nil && !errors.Is(err, errDeferred) {
				fmt.Fprintln(os.Stderr, "deferred report", err)
			}
		}
		if last != now/5 {
			if e = s.ensureItems(ctx); e != nil {
				fmt.Fprintln(os.Stderr, e)
			} else {
				last = now / 5
			}
		}
		if e = s.schedule(ctx, now); e != nil {
			fmt.Fprintln(os.Stderr, e)
		}
		select {
		case <-signalCtx.Done():
			return nil
		case <-ticker.C:
		}
	}
}

func run(args []string) error {
	home, e := os.UserHomeDir()
	if e != nil {
		return e
	}
	root := os.Getenv("DREAMSCAPE_STATE_DIR")
	if root == "" {
		root = filepath.Join(home, ".local/share/dreamscape")
	}
	base := os.Getenv("SELUNE_AGENDA_DIR")
	if base == "" {
		base = filepath.Join(home, "agenda-dbos")
	}
	if !filepath.IsAbs(base) || !filepath.IsAbs(root) || strings.ContainsAny(root, "?#") {
		return errors.New("invalid state root")
	}
	exe, e := os.Executable()
	if e != nil {
		return e
	}
	planner := filepath.Join(filepath.Dir(exe), "native/release/build/cmd/cmd.exe")
	s := &Service{home: base, dir: filepath.Join(root, "dbos"), planner: planner, herdr: func(args ...string) (string, error) { return command("herdr", args...) }}
	service = s
	a, e := s.config()
	if e != nil {
		return e
	}
	if e = os.MkdirAll(s.dir, 0700); e != nil {
		return e
	}
	for _, file := range []string{"", "agenda.lock", "agenda.sqlite", "agenda-state.sqlite", "agenda.sqlite-wal", "agenda.sqlite-shm", "agenda-state.sqlite-wal", "agenda-state.sqlite-shm"} {
		info, err := os.Lstat(filepath.Join(s.dir, file))
		if err != nil && !os.IsNotExist(err) {
			return err
		}
		if err == nil && (info.Mode()&os.ModeSymlink != 0 || (file != "" && !info.Mode().IsRegular())) {
			return errors.New("unsafe agenda path")
		}
	}
	if len(args) == 0 {
		args = []string{"status"}
	}
	switch args[0] {
	case "serve":
		return s.exclusive(s.serve)
	case "reconcile":
		if len(args) == 1 {
			return s.exclusive(func() error { return s.reconcile(a) })
		}
	case "deliveries":
		return s.deliveries()
	case "confirm":
		if len(args) == 3 && args[2] == "--observed" {
			if _, err := os.Stat(filepath.Join(s.dir, "agenda-state.sqlite")); err != nil {
				return err
			}
			return s.exclusive(func() error { return s.markSent(args[1]) })
		}
	case "status":
		return s.status(a)
	case "done":
		if len(args) == 2 {
			return s.done(a, args[1])
		}
	case "replay":
		if len(args) == 4 {
			return s.enqueue(args[1], args[2], args[3])
		}
	case "check":
		if _, e = s.panes(a); e != nil {
			return e
		}
		if _, e = s.decision("tick", 7); e != nil {
			return e
		}
		fmt.Printf("lead=%s items=%d panes=%d channels=%d db=%s\n", a.Lead, len(a.Items), len(a.Lanes), len(a.Channels), s.journal())
		return nil
	}
	return errors.New("usage: agenda serve | check | status | deliveries | reconcile | confirm KEY --observed | done ID | replay GATE cpu|gpu FILE")
}
func main() {
	syscall.Umask(0077)
	if e := run(os.Args[1:]); e != nil {
		fmt.Fprintln(os.Stderr, e)
		os.Exit(1)
	}
}
