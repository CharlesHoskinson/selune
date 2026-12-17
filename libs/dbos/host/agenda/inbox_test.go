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

func TestPinnedWatchRepeatObservationAndRetryIdempotency(t *testing.T) {
	s, a, _ := pinnedFixture(t, nil)
	a.Channels = []string{a.Log}
	start := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)

	// 1. Repeated identical channel observations 1 minute apart must advance offsets cleanly (Astra R2 blocker).
	for i := 0; i <= 3; i++ {
		if err := os.WriteFile(a.Log, []byte(strings.Repeat("READY update\n", i)), 0600); err != nil {
			t.Fatal(err)
		}
		if err := s.scan(a, start.Add(time.Duration(i)*time.Minute)); err != nil {
			t.Fatalf("scan %d failed: %v", i, err)
		}
		var pos, pending int
		if err := s.state.QueryRow("SELECT pos FROM offsets WHERE path=?", a.Log).Scan(&pos); err != nil {
			t.Fatal(err)
		}
		if err := s.state.QueryRow("SELECT count(*) FROM pending_watch").Scan(&pending); err != nil {
			t.Fatal(err)
		}
		if pos != i*13 || pending != 0 {
			t.Fatalf("scan %d: want pos=%d pending=0, got pos=%d pending=%d", i, i*13, pos, pending)
		}
	}
	var inboxCount int
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil || inboxCount != 3 {
		t.Fatalf("expected 3 lead_inbox rows after 3 distinct channel observations, got %d (err=%v)", inboxCount, err)
	}

	// 2. Same-minute repeated write with advancing offset also advances without conflict.
	if err := os.WriteFile(a.Log, []byte(strings.Repeat("READY update\n", 4)), 0600); err != nil {
		t.Fatal(err)
	}
	if err := s.scan(a, start.Add(3*time.Minute)); err != nil {
		t.Fatalf("same-minute scan failed: %v", err)
	}
	var pos int
	if err := s.state.QueryRow("SELECT pos FROM offsets WHERE path=?", a.Log).Scan(&pos); err != nil || pos != 52 {
		t.Fatalf("same-minute scan: want pos=52, got %d (err=%v)", pos, err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil || inboxCount != 4 {
		t.Fatalf("expected 4 lead_inbox rows after same-minute write, got %d", inboxCount)
	}

	// 3. Reprocessing one unchanged persisted watchBatch must be idempotent (zero duplicate deliveries).
	reprocessBatch := watchBatch{
		ID:       99,
		BatchKey: watchBatchKey(start.Add(10*time.Minute), []string{"ch/log: READY retry"}, map[string]int64{a.Log: 52}),
		Lead:     a.Lead,
		Time:     start.Add(10 * time.Minute),
		Messages: []string{"ch/log: READY retry"},
		Offsets:  map[string]int64{a.Log: 52},
	}
	if err := s.commitWatch(a, reprocessBatch, false); err != nil {
		t.Fatalf("first commitWatch (advance=false) failed: %v", err)
	}
	if err := s.commitWatch(a, reprocessBatch, false); err != nil {
		t.Fatalf("second commitWatch on unchanged batch must succeed idempotently: %v", err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil || inboxCount != 5 {
		t.Fatalf("reprocessing unchanged batch must not duplicate lead_inbox, got count=%d", inboxCount)
	}

	// 4. Pre-rollout legacy watchBatch (BatchKey == "") whose old "watch:<hash(body)>" key already
	// exists with an earlier timestamp must deliver cleanly without stalling.
	legacyBody := "ch/log: READY legacy-line"
	oldTime := start.Add(20 * time.Minute)
	oldRendered := "lane signals at " + oldTime.Format("15:04") + "Z (observations only): " + legacyBody
	if err := s.deliver(a, "watch:"+hash(legacyBody), oldRendered); err != nil {
		t.Fatalf("seed legacy watch key failed: %v", err)
	}
	legacyRetrySame := watchBatch{
		ID:       100,
		Lead:     a.Lead,
		Time:     oldTime,
		Messages: []string{legacyBody},
		Offsets:  map[string]int64{a.Log: 52},
	}
	if err := s.commitWatch(a, legacyRetrySame, false); err != nil {
		t.Fatalf("legacy pre-rollout batch matching already-deposited body must not fail: %v", err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil || inboxCount != 6 {
		t.Fatalf("matching legacy pre-rollout batch must not duplicate, got count=%d", inboxCount)
	}
	legacyNewTime := watchBatch{
		ID:       101,
		Lead:     a.Lead,
		Time:     start.Add(21 * time.Minute),
		Messages: []string{legacyBody},
		Offsets:  map[string]int64{a.Log: 52},
	}
	if err := s.commitWatch(a, legacyNewTime, false); err != nil {
		t.Fatalf("legacy pre-rollout batch with new minute must not stall: %v", err)
	}
	if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil || inboxCount != 7 {
		t.Fatalf("legacy pre-rollout batch with new minute must deposit once, got count=%d", inboxCount)
	}
	if _, err := os.Stat(a.VerdictsLog); !os.IsNotExist(err) {
		t.Fatalf("watch deliveries must never create or write verdicts_log, stat err=%v", err)
	}
}

func TestPinnedLegacyWatchConfirmationAndControls(t *testing.T) {
	// Exercises all persisted round-trip transitions for pre-rollout batches (Astra R3):
	// new (multi-chunk), matching, later, observed, settled, held, opaque-unconfirmed, and recipient-conflict.
	modes := []string{"new", "matching", "later", "observed", "settled", "held", "opaque_sent", "recipient_conflict"}
	for _, mode := range modes {
		t.Run(mode, func(t *testing.T) {
			s, a, _ := pinnedFixture(t, nil)
			body := "ch/log: READY status"
			key := "watch:" + hash(body)
			ts := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)
			b := watchBatch{
				Lead:     a.Lead,
				Time:     ts,
				Messages: []string{body},
				Offsets:  map[string]int64{a.Log: 13},
			}
			switch mode {
			case "new":
				for i := 1; i < 13; i++ {
					b.Messages = append(b.Messages, body)
				}
				b.BatchKey = watchBatchKey(ts, b.Messages, b.Offsets)
			case "matching", "later":
				if err := s.deliver(a, key, "lane signals at 12:00Z (observations only): "+body); err != nil {
					t.Fatal(err)
				}
				if mode == "later" {
					b.Time = ts.Add(time.Minute)
				}
			case "observed", "held", "settled":
				if _, err := s.state.Exec("INSERT INTO sent VALUES(?,?,?)", key, "sending", stamp(ts)); err != nil {
					t.Fatal(err)
				}
				if mode != "held" {
					orig := s.herdr
					s.herdr = func(args ...string) (string, error) {
						if len(args) > 0 && args[0] == "agent" {
							return "❯ " + deliveryMarker(key) + "lane signals at 12:00Z (observations only): " + body, nil
						}
						return orig(args...)
					}
				}
				if mode == "settled" {
					if err := s.reconcile(a); err != nil {
						t.Fatal(err)
					}
				}
			case "opaque_sent":
				// Pre-existing sent='sent' with no lead_inbox row and no legacy_confirmed record.
				if _, err := s.state.Exec("INSERT INTO sent VALUES(?,?,?)", key, "sent", stamp(ts)); err != nil {
					t.Fatal(err)
				}
			case "recipient_conflict":
				if _, err := s.state.Exec("INSERT INTO sent VALUES(?,?,?)", key, "sent", stamp(ts)); err != nil {
					t.Fatal(err)
				}
				if _, err := s.state.Exec(
					"INSERT INTO lead_inbox(key,body,lead,agent,tab,terminal,ts) VALUES(?,?,?,?,?,?,?)",
					key, "lane signals at 11:59Z (observations only): "+body, a.Lead, "codex", a.LeadTab, a.LeadTerminal, stamp(ts),
				); err != nil {
					t.Fatal(err)
				}
			}

			raw, err := json.Marshal(b)
			if err != nil {
				t.Fatal(err)
			}
			if _, err = s.state.Exec("INSERT INTO pending_watch(data) VALUES(?)", raw); err != nil {
				t.Fatal(err)
			}
			for i := 0; i < 2; i++ {
				var data []byte
				var r watchBatch
				var id int64
				if err = s.state.QueryRow("SELECT id,data FROM pending_watch").Scan(&id, &data); err != nil {
					t.Fatal(err)
				}
				if err = json.Unmarshal(data, &r); err != nil {
					t.Fatal(err)
				}
				r.ID = id
				err = s.commitWatch(a, r, i == 1)
				var count, pending int
				if e := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&count); e != nil {
					t.Fatal(e)
				}
				if e := s.state.QueryRow("SELECT count(*) FROM pending_watch").Scan(&pending); e != nil {
					t.Fatal(e)
				}
				switch mode {
				case "held", "opaque_sent":
					if !errors.Is(err, errHeld) || count != 0 || pending != 1 {
						t.Fatalf("mode=%s pass=%d: want errHeld count=0 pending=1, got err=%v count=%d pending=%d", mode, i, err, count, pending)
					}
				case "recipient_conflict":
					if err == nil || !strings.Contains(err.Error(), "conflicting report or recipient") || count != 1 || pending != 1 {
						t.Fatalf("mode=%s pass=%d: want recipient conflict count=1 pending=1, got err=%v count=%d pending=%d", mode, i, err, count, pending)
					}
				default:
					want := map[string]int{"new": 2, "matching": 1, "later": 2, "observed": 0, "settled": 0}[mode]
					if err != nil || count != want || pending != 1-i {
						t.Fatalf("mode=%s pass=%d: want err=nil count=%d pending=%d, got err=%v count=%d pending=%d", mode, i, want, 1-i, err, count, pending)
					}
				}
			}
		})
	}

	// Full scan() after reconcile() on a confirmed legacy observation must leave sent=1, inbox=0, pending=0.
	t.Run("scan_after_reconcile", func(t *testing.T) {
		s, a, _ := pinnedFixture(t, nil)
		a.Channels = []string{a.Log}
		if err := os.WriteFile(a.Log, []byte("READY status\n"), 0600); err != nil {
			t.Fatal(err)
		}
		body := filepath.Base(filepath.Dir(a.Log)) + "/" + filepath.Base(a.Log) + ": READY status"
		key := "watch:" + hash(body)
		ts := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)
		if _, err := s.state.Exec("INSERT INTO sent VALUES(?,?,?)", key, "sending", stamp(ts)); err != nil {
			t.Fatal(err)
		}
		raw, err := json.Marshal(watchBatch{
			Lead:     a.Lead,
			Time:     ts,
			Messages: []string{body},
			Offsets:  map[string]int64{a.Log: 13},
		})
		if err != nil {
			t.Fatal(err)
		}
		if _, err = s.state.Exec("INSERT INTO pending_watch(data) VALUES(?)", raw); err != nil {
			t.Fatal(err)
		}
		orig := s.herdr
		s.herdr = func(args ...string) (string, error) {
			if len(args) > 0 && args[0] == "agent" {
				return "❯ " + deliveryMarker(key) + "lane signals at 12:00Z (observations only): " + body, nil
			}
			return orig(args...)
		}
		if err := s.reconcile(a); err != nil {
			t.Fatal(err)
		}
		if err := s.scan(a, ts.Add(time.Minute)); err != nil {
			t.Fatalf("scan after reconcile failed: %v", err)
		}
		var sentCount, inboxCount, pendingCount int
		if err := s.state.QueryRow("SELECT count(*) FROM sent").Scan(&sentCount); err != nil {
			t.Fatal(err)
		}
		if err := s.state.QueryRow("SELECT count(*) FROM lead_inbox").Scan(&inboxCount); err != nil {
			t.Fatal(err)
		}
		if err := s.state.QueryRow("SELECT count(*) FROM pending_watch").Scan(&pendingCount); err != nil {
			t.Fatal(err)
		}
		if sentCount != 1 || inboxCount != 0 || pendingCount != 0 {
			t.Fatalf("want sent=1 inbox=0 pending=0, got sent=%d inbox=%d pending=%d", sentCount, inboxCount, pendingCount)
		}
	})

	// Two distinct same-body pre-rollout batches with only ONE terminal confirmation must settle ONLY
	// the first batch and HOLD the second without advancing past it — including on retry after the first
	// row is removed (Astra R4).
	t.Run("two_legacy_batches_one_confirmation", func(t *testing.T) {
		s, a, _ := pinnedFixture(t, nil)
		body := "ch/log: READY status"
		key := "watch:" + hash(body)
		ts := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)
		save := func(b watchBatch) {
			raw, err := json.Marshal(b)
			if err != nil {
				t.Fatal(err)
			}
			if _, err = s.state.Exec("INSERT INTO pending_watch(data) VALUES(?)", raw); err != nil {
				t.Fatal(err)
			}
		}
		save(watchBatch{Lead: a.Lead, Time: ts, Messages: []string{body}, Offsets: map[string]int64{a.Log: 13}})
		save(watchBatch{Lead: a.Lead, Time: ts.Add(time.Minute), Messages: []string{body}, Offsets: map[string]int64{a.Log: 26}})
		if _, err := s.state.Exec("INSERT INTO sent VALUES(?,?,?)", key, "sending", stamp(ts)); err != nil {
			t.Fatal(err)
		}
		orig := s.herdr
		s.herdr = func(args ...string) (string, error) {
			if len(args) > 0 && args[0] == "agent" {
				return "❯ " + deliveryMarker(key) + "lane signals at 12:00Z (observations only): " + body, nil
			}
			return orig(args...)
		}
		if err := s.reconcile(a); err != nil {
			t.Fatal(err)
		}
		// Pass 1: settles first batch (offset 13), holds second batch (offset must NOT advance to 26).
		err1 := s.scan(a, ts.Add(2*time.Minute))
		if !errors.Is(err1, errHeld) {
			t.Fatalf("pass 1: expected errHeld for second legacy batch, got %v", err1)
		}
		var pending, inbox, pos int
		if err := s.state.QueryRow(
			"SELECT (SELECT count(*) FROM pending_watch),(SELECT count(*) FROM lead_inbox),coalesce((SELECT pos FROM offsets WHERE path=?),0)",
			a.Log,
		).Scan(&pending, &inbox, &pos); err != nil {
			t.Fatal(err)
		}
		if pending != 1 || inbox != 0 || pos != 13 {
			t.Fatalf("pass 1: want pending=1 inbox=0 pos=13, got pending=%d inbox=%d pos=%d", pending, inbox, pos)
		}
		// Pass 2 (after first row is removed): second batch MUST STILL be held without advancing past 13.
		err2 := s.scan(a, ts.Add(3*time.Minute))
		if !errors.Is(err2, errHeld) {
			t.Fatalf("pass 2: expected errHeld to persist for second legacy batch, got %v", err2)
		}
		if err := s.state.QueryRow(
			"SELECT (SELECT count(*) FROM pending_watch),(SELECT count(*) FROM lead_inbox),coalesce((SELECT pos FROM offsets WHERE path=?),0)",
			a.Log,
		).Scan(&pending, &inbox, &pos); err != nil {
			t.Fatal(err)
		}
		if pending != 1 || inbox != 0 || pos != 13 {
			t.Fatalf("pass 2: want pending=1 inbox=0 pos=13, got pending=%d inbox=%d pos=%d", pending, inbox, pos)
		}
	})
}
