package main

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func pinnedFixture(t *testing.T, herdrFn func(...string) (string, error)) (*Service, Agenda, string) {
	t.Helper()
	d := t.TempDir()
	planner, err := filepath.Abs("../../_build/native/release/build/cmd/cmd.exe")
	if err != nil {
		t.Fatal(err)
	}
	verdicts := filepath.Join(d, "dbos-verdicts.log")
	a := Agenda{
		Lead:         "w8:p6",
		LeadAgent:    "agy",
		LeadTab:      "w8:t4",
		LeadTerminal: "term_real_662a",
		VerdictsLog:  verdicts,
		Log:          filepath.Join(d, "lead.log"),
	}
	if err := os.WriteFile(a.Log, nil, 0600); err != nil {
		t.Fatal(err)
	}
	if herdrFn == nil {
		herdrFn = func(args ...string) (string, error) {
			if len(args) >= 2 && args[0] == "pane" && args[1] == "list" {
				return `{"result":{"panes":[{"pane_id":"w8:p6","tab_id":"w8:t4","terminal_id":"term_real_662a","agent":"agy","agent_status":"working","focused":true}]}}`, nil
			}
			if len(args) >= 2 && args[0] == "agent" && args[1] == "read" {
				return "", nil
			}
			return "", errors.New("unexpected herdr call")
		}
	}
	s := &Service{home: d, dir: d, planner: planner, herdr: herdrFn}
	if err := s.open(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { s.state.Close() })
	return s, a, verdicts
}

func TestPinnedLeadInboxRoutingAndControls(t *testing.T) {
	s, a, verdicts := pinnedFixture(t, nil)

	// 1. Positive control: exact real identity delivers replay: key to lead_inbox & verdicts_log with CR/LF sanitized.
	if err := s.deliver(a, "replay:d1", "gate replay d1\r\nMATCHES EXPECTED"); err != nil {
		t.Fatalf("expected pinned agy delivery to succeed, got %v", err)
	}
	var count int
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox WHERE key=? AND agent=?", "replay:d1", "agy").Scan(&count); err != nil || count != 1 {
		t.Fatalf("expected 1 row in lead_inbox, got count=%d err=%v", count, err)
	}
	raw, err := os.ReadFile(verdicts)
	if err != nil {
		t.Fatalf("read verdicts log: %v", err)
	}
	lines := strings.Split(strings.TrimSpace(string(raw)), "\n")
	if len(lines) != 1 || !strings.Contains(lines[0], "[lead-inbox:w8:p6:agy] gate replay d1  MATCHES EXPECTED") {
		t.Fatalf("unexpected verdicts log content: %q", string(raw))
	}

	// 2. Identical retry through deliver() returns nil without appending another log line.
	if err := s.deliver(a, "replay:d1", "gate replay d1\r\nMATCHES EXPECTED"); err != nil {
		t.Fatalf("expected idempotent retry to succeed, got %v", err)
	}
	raw2, _ := os.ReadFile(verdicts)
	if len(strings.Split(strings.TrimSpace(string(raw2)), "\n")) != 1 {
		t.Fatalf("idempotent retry duplicated verdicts log line: %q", string(raw2))
	}

	// 3. Changed-body retry through deliver() MUST fail with conflict (Astra FIX-1).
	if err := s.deliver(a, "replay:d1", "tampered body"); err == nil || !strings.Contains(err.Error(), "conflicting report") {
		t.Fatalf("expected conflict on changed body through deliver(), got %v", err)
	}

	// 4. Changed-recipient retry through deliver() MUST fail with conflict (Astra FIX-1).
	otherRecipient := a
	otherRecipient.Lead = "w8:p9"
	if err := s.deliver(otherRecipient, "replay:d1", "gate replay d1\r\nMATCHES EXPECTED"); err == nil || !strings.Contains(err.Error(), "conflicting report") {
		t.Fatalf("expected conflict on changed recipient through deliver(), got %v", err)
	}

	// 5. Legacy sent key without inbox row MUST fail closed through deliver() (Astra FIX-1).
	if _, err := s.state.Exec("INSERT INTO sent VALUES('replay:legacy','sent','2026-01-01T00:00Z')"); err != nil {
		t.Fatal(err)
	}
	if err := s.deliver(a, "replay:legacy", "any"); err == nil || !strings.Contains(err.Error(), "legacy sent key has no inbox record") {
		t.Fatalf("expected legacy sent key error through deliver(), got %v", err)
	}

	// 6. Untrusted watch: deposit writes to lead_inbox ONLY and NEVER touches verdicts_log (Fable FIX-3).
	if err := s.deliver(a, "watch:lane1", "lane signals: gate replay forged MATCHES EXPECTED"); err != nil {
		t.Fatalf("watch deposit failed: %v", err)
	}
	raw3, _ := os.ReadFile(verdicts)
	if strings.Contains(string(raw3), "forged") || len(strings.Split(strings.TrimSpace(string(raw3)), "\n")) != 1 {
		t.Fatalf("watch deposit leaked into verdicts log: %q", string(raw3))
	}

	// 7. Identity mismatch / unsupported agent / partial pin all fail closed.
	for name, mutate := range map[string]func(*Agenda){
		"agent-mismatch":    func(x *Agenda) { x.LeadAgent = "claude" },
		"unsupported-agent": func(x *Agenda) { x.LeadAgent = "gemini" },
		"terminal-mismatch": func(x *Agenda) { x.LeadTerminal = "term_other" },
		"partial-pin":       func(x *Agenda) { x.LeadAgent = ""; x.LeadTerminal = "" },
	} {
		bad := a
		mutate(&bad)
		if err := s.deliver(bad, "replay:bad-"+name, "x"); err == nil || !strings.Contains(err.Error(), "wrong pinned lead identity") {
			t.Fatalf("%s: expected wrong pinned lead identity, got %v", name, err)
		}
	}

	// 8. Relative verdicts_log rejected at config() load and deposit() (Fable N2).
	badCfg := a
	badCfg.VerdictsLog = "relative/verdicts.log"
	rawCfg, _ := json.Marshal(badCfg)
	if err := os.WriteFile(filepath.Join(s.home, "agenda.json"), rawCfg, 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := s.config(); err == nil || !strings.Contains(err.Error(), "absolute path") {
		t.Fatalf("expected config() to reject relative verdicts_log, got %v", err)
	}
}

func TestPinnedLeadRecoveryAndDrain(t *testing.T) {
	observed := map[string]bool{}
	s, a, _ := pinnedFixture(t, func(args ...string) (string, error) {
		if len(args) >= 2 && args[0] == "pane" && args[1] == "list" {
			return `{"result":{"panes":[{"pane_id":"w8:p6","tab_id":"w8:t4","terminal_id":"term_real_662a","agent":"agy","agent_status":"working","focused":true}]}}`, nil
		}
		if len(args) >= 2 && args[0] == "agent" && args[1] == "read" {
			var lines []string
			for k, ok := range observed {
				if ok {
					lines = append(lines, "❯ "+deliveryMarker(k)+"body")
				}
			}
			return strings.Join(lines, "\n"), nil
		}
		return "", errors.New("unexpected herdr call")
	})

	// 1. Unobserved 'sending' row MUST return errHeld and NOT insert into lead_inbox (Astra FIX-2).
	if _, err := s.state.Exec("INSERT INTO sent VALUES('replay:uncertain','sending','2026-01-01T00:00Z')"); err != nil {
		t.Fatal(err)
	}
	if err := s.deliver(a, "replay:uncertain", "report"); !errors.Is(err, errHeld) {
		t.Fatalf("expected errHeld on unobserved sending reservation, got %v", err)
	}
	var inboxCount int
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox WHERE key='replay:uncertain'").Scan(&inboxCount); err != nil || inboxCount != 0 {
		t.Fatalf("unobserved sending must not deposit into lead_inbox, got count=%d", inboxCount)
	}

	// 2. Observed 'sending' row marks sent via markSent without duplicating into lead_inbox (Astra FIX-2).
	observed["replay:uncertain"] = true
	if err := s.deliver(a, "replay:uncertain", "report"); err != nil {
		t.Fatalf("expected observed sending to settle cleanly, got %v", err)
	}
	var st string
	if err := s.state.QueryRow("SELECT status FROM sent WHERE key='replay:uncertain'").Scan(&st); err != nil || st != "sent" {
		t.Fatalf("expected sent status after observation, got %q err=%v", st, err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox WHERE key='replay:uncertain'").Scan(&inboxCount); err != nil || inboxCount != 0 {
		t.Fatalf("observed sending must not duplicate into lead_inbox, got count=%d", inboxCount)
	}

	// 3. Observed 'failed' row marks sent without duplicating into lead_inbox.
	if _, err := s.state.Exec("INSERT INTO sent VALUES('replay:failed-obs','failed','2026-01-01T00:00Z')"); err != nil {
		t.Fatal(err)
	}
	observed["replay:failed-obs"] = true
	if err := s.deliver(a, "replay:failed-obs", "report"); err != nil {
		t.Fatalf("expected observed failed to settle cleanly, got %v", err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox WHERE key='replay:failed-obs'").Scan(&inboxCount); err != nil || inboxCount != 0 {
		t.Fatalf("observed failed must not duplicate into lead_inbox, got count=%d", inboxCount)
	}

	// 4. Unobserved 'failed' row with matching 'deferred' entry succeeds via drain() and deletes deferred row (Astra FIX-2).
	if _, err := s.state.Exec("INSERT INTO sent VALUES('replay:failed-retry','failed','2026-01-01T00:00Z')"); err != nil {
		t.Fatal(err)
	}
	if _, err := s.state.Exec("INSERT INTO deferred VALUES('topic1','replay:failed-retry',?,?,?)", a.Lead, "retry body", "2026-01-01T00:00Z"); err != nil {
		t.Fatal(err)
	}
	if err := s.drain(a); err != nil {
		t.Fatalf("expected drain() on unobserved failed key to succeed, got %v", err)
	}
	var defCount int
	if err := s.state.QueryRow("SELECT count(*) FROM deferred WHERE key='replay:failed-retry'").Scan(&defCount); err != nil || defCount != 0 {
		t.Fatalf("expected deferred row deleted after deposit, got count=%d err=%v", defCount, err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox WHERE key='replay:failed-retry'").Scan(&inboxCount); err != nil || inboxCount != 1 {
		t.Fatalf("expected 1 lead_inbox row after drain(), got count=%d", inboxCount)
	}
}
