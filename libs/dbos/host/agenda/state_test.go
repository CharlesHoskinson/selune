package main

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func fixture(t *testing.T) (*Service, Agenda, *[]string) {
	t.Helper()
	d := t.TempDir()
	planner, e := filepath.Abs("../../_build/native/release/build/cmd/cmd.exe")
	if e != nil {
		t.Fatal(e)
	}
	a := Agenda{Lead: "lead", Log: d + "/log", Lanes: map[string]string{"worker": "tests", "missing": "old"}, Channels: []string{d + "/channel"}, Items: []Item{{"abc", "review", "true", 5}, {"abc2", "other", "", 5}}}
	b, _ := json.Marshal(a)
	for path, data := range map[string][]byte{d + "/agenda.json": b, d + "/log": {}, d + "/channel": []byte("READY old\n")} {
		if e := os.WriteFile(path, data, 0600); e != nil {
			t.Fatal(e)
		}
	}
	var prompts []string
	s := &Service{home: d, dir: d, planner: planner, herdr: func(args ...string) (string, error) {
		switch args[1] {
		case "list":
			return `{"result":{"panes":[{"pane_id":"lead","agent":"claude","agent_status":"idle"},{"pane_id":"worker","agent_status":"idle"}]}}`, nil
		case "read":
			return "No blockers\nREADY new\n", nil
		case "prompt":
			if args[2] != "lead" {
				t.Fatal("wrong recipient")
			}
			prompts = append(prompts, args[3])
			return `{"result":{"type":"agent_prompted"}}`, nil
		}
		return "", errors.New("unexpected herdr call")
	}}
	if e = s.open(); e != nil {
		t.Fatal(e)
	}
	t.Cleanup(func() { s.state.Close() })
	return s, a, &prompts
}
func TestMinutes(t *testing.T) {
	s, _, _ := fixture(t)
	for m := 0; m < 60; m++ {
		slot, err := s.decision("slot", m)
		want := "skip"
		if m%5 == 0 {
			want = "watch"
		} else if m%20 == 7 {
			want = "tick"
		}
		if err != nil || slot != want {
			t.Fatalf("slot %d: %s %v", m, slot, err)
		}
		tick, e := s.decision("tick", m)
		if e != nil || (tick == "true") != (m%20 == 7) {
			t.Fatalf("minute %d: %v", m, e)
		}
	}
}
func TestWatch(t *testing.T) {
	s, a, p := fixture(t)
	now := time.Unix(1800000000, 0).UTC()
	if e := s.scan(a, now); e != nil {
		t.Fatal(e)
	}
	if len(*p) != 1 || !strings.Contains((*p)[0], "IDLE") || !strings.Contains((*p)[0], "pane is gone") || !strings.Contains((*p)[0], "READY new") || strings.Contains((*p)[0], "READY old") || strings.Contains((*p)[0], "No blockers") {
		t.Fatal(*p)
	}
	delete(a.Lanes, "missing")
	if e := s.scan(a, now); e != nil || len(*p) != 1 {
		t.Fatal(e, *p)
	}
	if e := os.WriteFile(a.Channels[0], []byte("READY old\nBLOCKED new\n"), 0600); e != nil {
		t.Fatal(e)
	}
	original := s.herdr
	s.herdr = func(args ...string) (string, error) {
		if args[1] == "prompt" {
			return "", errors.New("lost ack")
		}
		return original(args...)
	}
	if s.scan(a, now) == nil {
		t.Fatal("lost acknowledgement ignored")
	}
	var pos int
	if e := s.state.QueryRow("SELECT pos FROM offsets").Scan(&pos); e != nil || pos != 10 {
		t.Fatal(pos, e)
	}
	s.herdr = original
	if s.scan(a, now) == nil || len(*p) != 1 {
		t.Fatal("uncertain send retried")
	}
	if _, e := s.state.Exec("UPDATE sent SET status='sent' WHERE status='sending'"); e != nil {
		t.Fatal(e)
	}
	if e := s.scan(a, now); e != nil {
		t.Fatal(e)
	}
	if e := s.state.QueryRow("SELECT pos FROM offsets").Scan(&pos); e != nil || pos != 22 {
		t.Fatal(pos, e)
	}
	if e := os.WriteFile(a.Channels[0], []byte("429\n"), 0600); e != nil {
		t.Fatal(e)
	}
	if e := s.scan(a, now); e != nil || len(*p) != 2 || !strings.Contains((*p)[1], "429") {
		t.Fatal(e, *p)
	}
}
func TestWrongLead(t *testing.T) {
	s, a, p := fixture(t)
	a.Lead = "missing"
	if s.deliver(a, "x", "test") == nil || len(*p) != 0 {
		t.Fatal("sent to missing lead")
	}
	a.Lead = "worker"
	if s.deliver(a, "y", "test") == nil || len(*p) != 0 {
		t.Fatal("sent to wrong lead")
	}
	if _, e := os.Stat(s.home + "/OWNER-ALERT.md"); e != nil {
		t.Fatal(e)
	}
}
func TestLifecycle(t *testing.T) {
	s, a, p := fixture(t)
	now := time.Unix(1800000000, 0)
	for _, m := range []int{0, 1, 5} {
		done, e := s.item("abc", now.Add(time.Duration(m)*time.Minute))
		if e != nil || done {
			t.Fatal(done, e)
		}
	}
	if len(*p) != 2 || !strings.Contains((*p)[0], "ACTIONABLE") || !strings.Contains((*p)[1], "open item") {
		t.Fatal(*p)
	}
	if e := s.done(a, "abc"); e != nil {
		t.Fatal(e)
	}
	if e := s.done(a, "abc"); e != nil {
		t.Fatal(e)
	}
	for i := 0; i < 2; i++ {
		if done, e := s.item("abc", now); !done || e != nil {
			t.Fatal(e)
		}
	}
	if done, e := s.item("abc2", now); done || e != nil {
		t.Fatal("wrong item closed", e)
	}
	if len(*p) != 3 {
		t.Fatal(*p)
	}
}
func TestInputs(t *testing.T) {
	for _, name := range []string{"../x", "bad/name", ";cmd", "-flag", ""} {
		if (Replay{Gate: name, Jobs: []Job{{Name: "x", Cmd: "true"}}}).valid() {
			t.Fatal(name)
		}
	}
}
