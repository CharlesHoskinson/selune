package main

import (
	"errors"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"
)

const ack = `{"result":{"type":"agent_prompted"}}`
const refused = `{"error":{"code":"agent_blocked"}}`

func checkState(t *testing.T, s *Service, key, want string) {
	t.Helper()
	var status string
	if err := s.state.QueryRow("SELECT status FROM sent WHERE key=?", key).Scan(&status); err != nil || status != want {
		t.Fatalf("%s: got %s, want %s (%v)", key, status, want, err)
	}
}

func TestDefiniteRejectionAndRetry(t *testing.T) {
	s, a, _ := fixture(t)
	original := s.herdr
	calls, reads := 0, 0
	s.herdr = func(args ...string) (string, error) {
		switch args[1] {
		case "read":
			reads++
			return "prior unrelated text", nil
		case "prompt":
			calls++
			if calls == 1 {
				return refused, errors.New("exit status 1")
			}
			if reads != 1 {
				t.Fatal("retry before history read")
			}
			return ack, nil
		}
		return original(args...)
	}
	if err := s.deliver(a, "tick:1", "first"); !errors.Is(err, errDeferred) {
		t.Fatal(err)
	}
	checkState(t, s, "tick:1", "failed")
	if err := s.state.Close(); err != nil {
		t.Fatal(err)
	}
	if err := s.open(); err != nil {
		t.Fatal(err)
	}
	if err := s.drain(a); err != nil {
		t.Fatal(err)
	}
	checkState(t, s, "tick:1", "sent")
	if err := s.drain(a); err != nil || calls != 2 {
		t.Fatal(calls, err)
	}
}

func TestAmbiguityAndEscalation(t *testing.T) {
	s, a, _ := fixture(t)
	original := s.herdr
	calls, alerts := 0, 0
	history := ""
	s.herdr = func(args ...string) (string, error) {
		switch args[1] {
		case "read":
			return history, nil
		case "show":
			alerts++
			return "", nil
		case "prompt":
			calls++
			return "false", &exec.ExitError{Stderr: []byte("broken pipe: private prompt")}
		}
		return original(args...)
	}
	key := "rem:a:1"
	if s.deliver(a, key, "notice") == nil {
		t.Fatal("missed ambiguous send")
	}
	checkState(t, s, key, "sending")
	history = "quoted " + deliveryMarker(key) + "notice"
	for i := 0; i < 5; i++ {
		if !errors.Is(s.deliver(a, key, "notice"), errHeld) {
			t.Fatal("reservation lost")
		}
	}
	if calls != 1 || alerts != 1 {
		t.Fatal(calls, alerts)
	}
	note, e := os.ReadFile(s.home + "/OWNER-ALERT.md")
	if e != nil || !strings.Contains(string(note), "broken pipe") || strings.Contains(string(note), "private prompt") || strings.Count(string(note), "cannot confirm") != 1 {
		t.Fatal(string(note), e)
	}
	history = "❯ " + deliveryMarker(key) + "notice"
	if err := s.reconcile(a); err != nil {
		t.Fatal(err)
	}
	checkState(t, s, key, "sent")
	if err := s.deliver(a, key, "notice"); err != nil || calls != 1 {
		t.Fatal(calls, err)
	}
	if s.markSent("unknown") == nil {
		t.Fatal("confirmed nonexistent reservation")
	}
}

func TestHeldBatchIsolated(t *testing.T) {
	s, a, p := fixture(t)
	a.Lanes = nil
	tm := time.Unix(1800000000, 0)
	if err := s.scan(a, tm); err != nil {
		t.Fatal(err)
	}
	path := a.Channels[0]
	initial := "READY old\n" + strings.Repeat("READY first\n", 12) + "READY second\n"
	if err := os.WriteFile(path, []byte(initial), 0600); err != nil {
		t.Fatal(err)
	}
	original := s.herdr
	first := ""
	s.herdr = func(args ...string) (string, error) {
		if args[1] == "prompt" && strings.Contains(args[3], "READY first") {
			if first != "" {
				t.Fatal("first batch resent")
			}
			first = args[3]
			return "", errors.New("lost acknowledgement")
		}
		return original(args...)
	}
	if s.scan(a, tm) == nil || len(*p) != 1 || !strings.Contains((*p)[0], "READY second") {
		t.Fatal(*p)
	}
	if e := os.WriteFile(path, []byte(initial+"READY third\n"), 0600); e != nil {
		t.Fatal(e)
	}
	if e := s.scan(a, tm); !errors.Is(e, errHeld) || len(*p) != 2 || !strings.Contains((*p)[1], "READY third") {
		t.Fatal(e, *p)
	}
	var pos int
	if e := s.state.QueryRow("SELECT pos FROM offsets").Scan(&pos); e != nil || pos != 10 {
		t.Fatal("premature offset", pos, e)
	}
	s.herdr = func(args ...string) (string, error) {
		if args[1] == "read" {
			return "❯ " + first, nil
		}
		return original(args...)
	}
	if err := s.scan(a, tm); err != nil || len(*p) != 2 {
		t.Fatal(err, *p)
	}
	if e := s.state.QueryRow("SELECT pos FROM offsets").Scan(&pos); e != nil || pos != len(initial+"READY third\n") {
		t.Fatal(pos, e)
	}
}

func TestBlockedPaneAndFalseAcknowledgement(t *testing.T) {
	s, a, p := fixture(t)
	original := s.herdr
	s.herdr = func(args ...string) (string, error) {
		if args[1] == "list" {
			return `{"result":{"panes":[{"pane_id":"lead","agent":"claude","agent_status":"blocked"}]}}`, nil
		}
		return original(args...)
	}
	for _, key := range []string{"tick:1", "tick:1", "tick:1", "tick:2"} {
		if err := s.deliver(a, key, key); !errors.Is(err, errDeferred) {
			t.Fatal(err)
		}
	}
	if len(*p) != 0 {
		t.Fatal("submitted to blocked pane")
	}
	s.herdr = original
	if e := s.drain(a); e != nil || len(*p) != 1 || !strings.Contains((*p)[0], "tick:2") {
		t.Fatal(e, *p)
	}
	s.herdr = func(args ...string) (string, error) {
		if args[1] == "prompt" {
			return "false", nil
		}
		return original(args...)
	}
	if s.deliver(a, "bad", "x") == nil {
		t.Fatal("accepted invalid reply")
	}
	checkState(t, s, "bad", "sending")
}

func TestFocusedLeadAndDraft(t *testing.T) {
	s, a, p := fixture(t)
	original := s.herdr
	visible := "❯ submitted\n❯ editing"
	notices := 0
	s.herdr = func(args ...string) (string, error) {
		switch args[1] {
		case "list":
			return `{"result":{"panes":[{"pane_id":"lead","agent":"claude","agent_status":"idle","focused":true}]}}`, nil
		case "read":
			return visible, nil
		case "show":
			notices++
			return "", nil
		}
		return original(args...)
	}
	for i := 0; i < 5; i++ {
		if err := s.deliver(a, "tick:1", "draft"); !errors.Is(err, errDeferred) {
			t.Fatal(err)
		}
	}
	var n int
	if e := s.state.QueryRow("SELECT count(*) FROM failures").Scan(&n); e != nil || n != 0 || notices != 0 || len(*p) != 0 {
		t.Fatal(e, n, notices, *p)
	}
	visible = "❯ submitted\n❯ \n─────────"
	if err := s.drain(a); err != nil || len(*p) != 1 {
		t.Fatal(err, *p)
	}
	checkState(t, s, "tick:1", "sent")
}
