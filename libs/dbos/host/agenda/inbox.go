package main

import (
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"
)

func (a Agenda) pinnedInbox() bool {
	return a.LeadAgent != "" || a.LeadTab != "" || a.LeadTerminal != ""
}

// watchBatchKey derives a stable observation identity for a newly staged watch
// batch from its persisted timestamp, canonical channel offsets, and messages
// (never from SQLite pending_watch.id, which can be reused after deletion).
func watchBatchKey(t time.Time, msgs []string, offsets map[string]int64) string {
	var b strings.Builder
	b.WriteString(t.UTC().Format(time.RFC3339Nano))
	paths := make([]string, 0, len(offsets))
	for p := range offsets {
		paths = append(paths, p)
	}
	sort.Strings(paths)
	for _, p := range paths {
		fmt.Fprintf(&b, "\x00%s=%d", p, offsets[p])
	}
	for _, m := range msgs {
		b.WriteByte(0)
		b.WriteString(m)
	}
	return hash(b.String())
}

func legacyChunkSig(b watchBatch, chunk int, rendered string) string {
	return fmt.Sprintf("%s:%d:%s", watchBatchKey(b.Time, b.Messages, b.Offsets), chunk, hash(rendered))
}

func (s *Service) claimLegacyConfirmation(legacyKey, sig string) error {
	res, err := s.state.Exec(
		`INSERT INTO legacy_claims(key,batch_sig,ts) VALUES(?,?,?)
 ON CONFLICT(key) DO UPDATE SET key=excluded.key WHERE batch_sig=excluded.batch_sig`,
		legacyKey, sig, stamp(time.Now()),
	)
	if err != nil {
		return err
	}
	n, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if n != 1 {
		return fmt.Errorf("%w: legacy watch key %s already settled for another batch", errHeld, legacyKey)
	}
	return nil
}

// deliverWatchChunk delivers chunk `chunk` of a persisted watch batch.
// New batches carry a persisted BatchKey so retries reuse the exact key while
// repeated observations at later timestamps or offsets receive distinct keys.
// Pre-rollout legacy batches (BatchKey == "") distinguish:
//   - a prior pinned inbox deposit with the same recipient (idempotent if body
//     matches, or a distinct watch:legacy key if the rendered timestamp differs),
//   - a legacy terminal delivery confirmed via markSent/reconcile (bound 1-to-1
//     to one durable batch+chunk via legacy_claims so a single confirmation can
//     never silently clear a second distinct observation),
//   - an opaque legacy sent row without inbox or confirmation evidence (held
//     for explicit reconciliation, never silently minting a new key),
//   - recipient conflicts and database errors (returned directly).
func (s *Service) deliverWatchChunk(a Agenda, b watchBatch, chunk int, body, rendered string) error {
	if b.BatchKey != "" {
		key := fmt.Sprintf("watch:%s:%d:%s", b.BatchKey, chunk, hash(rendered))
		return s.deliver(a, key, rendered)
	}
	legacyKey := "watch:" + hash(body)
	if !a.pinnedInbox() {
		return s.deliver(a, legacyKey, rendered)
	}
	sig := legacyChunkSig(b, chunk, rendered)
	var status string
	err := s.state.QueryRow("SELECT status FROM sent WHERE key=?", legacyKey).Scan(&status)
	if err == sql.ErrNoRows {
		key := fmt.Sprintf("watch:legacy:%d:%s", chunk, hash(b.Time.UTC().Format(time.RFC3339Nano)+"\x00"+rendered))
		return s.deliver(a, key, rendered)
	}
	if err != nil {
		return err
	}
	if status == "sending" || status == "failed" {
		if err := s.deliver(a, legacyKey, rendered); err != nil {
			return err
		}
		// If deliver settled a legacy terminal send via observed->markSent,
		// bind that single confirmation to this exact batch and chunk so a
		// later queued legacy batch with the same body cannot reuse it.
		var confirmedTS string
		if qerr := s.state.QueryRow("SELECT ts FROM legacy_confirmed WHERE key=?", legacyKey).Scan(&confirmedTS); qerr == nil {
			return s.claimLegacyConfirmation(legacyKey, sig)
		} else if qerr != sql.ErrNoRows {
			return qerr
		}
		return nil
	}
	if status != "sent" {
		return errors.New("unknown delivery status")
	}
	var storedBody, lead, agent, tab, terminal string
	err = s.state.QueryRow(
		`SELECT body, lead, agent, tab, terminal FROM lead_inbox WHERE key=?`,
		legacyKey,
	).Scan(&storedBody, &lead, &agent, &tab, &terminal)
	if err == nil {
		if lead != a.Lead || agent != a.LeadAgent || tab != a.LeadTab || terminal != a.LeadTerminal {
			return errors.New("conflicting report or recipient")
		}
		if storedBody == rendered {
			return nil
		}
		key := fmt.Sprintf("watch:legacy:%d:%s", chunk, hash(b.Time.UTC().Format(time.RFC3339Nano)+"\x00"+rendered))
		return s.deliver(a, key, rendered)
	}
	if err != sql.ErrNoRows {
		return err
	}
	var confirmedTS string
	err = s.state.QueryRow("SELECT ts FROM legacy_confirmed WHERE key=?", legacyKey).Scan(&confirmedTS)
	if err == nil {
		return s.claimLegacyConfirmation(legacyKey, sig)
	}
	if err != sql.ErrNoRows {
		return err
	}
	return fmt.Errorf("%w: legacy watch key %s has no inbox record", errHeld, legacyKey)
}

// verifyInboxMatch checks an already-sent key against the pinned lead_inbox
// table. Only an exact match on body and full destination tuple returns nil
// (without appending another verdicts log line). Legacy sent keys without an
// inbox row and conflicting payloads/recipients fail closed.
func (s *Service) verifyInboxMatch(a Agenda, key, body string) error {
	var storedBody, lead, agent, tab, terminal string
	err := s.state.QueryRow(
		`SELECT body, lead, agent, tab, terminal FROM lead_inbox WHERE key=?`,
		key,
	).Scan(&storedBody, &lead, &agent, &tab, &terminal)
	if err == sql.ErrNoRows {
		return errors.New("legacy sent key has no inbox record")
	}
	if err != nil {
		return err
	}
	if storedBody != body || lead != a.Lead || agent != a.LeadAgent || tab != a.LeadTab || terminal != a.LeadTerminal {
		return errors.New("conflicting report or recipient")
	}
	return nil
}

// deposit atomically records a pinned lead inbox delivery and marks the key
// as deposited (`sent` in SQLite means deposited into lead_inbox, not read or
// acknowledged by the recipient). It never spoofs agent identity or claims a
// prompt was typed into the terminal. Only keys prefixed with "replay:" are
// mirrored to VerdictsLog (with CR/LF sanitized) so untrusted watch/lane text
// can never forge a replay verdict line.
func (s *Service) deposit(a Agenda, key, body string) error {
	if a.VerdictsLog != "" && !filepath.IsAbs(a.VerdictsLog) {
		return errors.New("verdicts_log must be an absolute path")
	}
	now := stamp(time.Now())
	tx, err := s.state.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	result, err := tx.Exec(`INSERT INTO lead_inbox(key,body,lead,agent,tab,terminal,ts) VALUES(?,?,?,?,?,?,?)
 ON CONFLICT(key) DO UPDATE SET key=excluded.key
 WHERE body=excluded.body AND lead=excluded.lead AND agent=excluded.agent AND tab=excluded.tab AND terminal=excluded.terminal`,
		key, body, a.Lead, a.LeadAgent, a.LeadTab, a.LeadTerminal, now)
	if err != nil {
		return err
	}
	n, err := result.RowsAffected()
	if err != nil || n != 1 {
		return errors.New("conflicting report or recipient")
	}
	sentRes, err := tx.Exec(`INSERT INTO sent(key,status,ts) VALUES(?,?,?)
 ON CONFLICT(key) DO UPDATE SET status='sent',ts=excluded.ts WHERE sent.status='failed'`, key, "sent", now)
	if err != nil {
		return err
	}
	sn, err := sentRes.RowsAffected()
	if err != nil || sn != 1 {
		return errors.New("cannot overwrite non-failed sent reservation")
	}
	if _, err := tx.Exec("DELETE FROM deferred WHERE key=?", key); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	if a.VerdictsLog != "" && strings.HasPrefix(key, "replay:") {
		sanitized := strings.NewReplacer("\r", " ", "\n", " ").Replace(body)
		f, err := os.OpenFile(a.VerdictsLog, os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600)
		if err != nil {
			s.alert(a, "verdicts_log open failed for "+key+": "+err.Error())
			return nil
		}
		defer f.Close()
		if _, err = fmt.Fprintf(f, "[%s] [lead-inbox:%s:%s] %s\n", time.Now().UTC().Format(time.RFC3339), a.Lead, a.LeadAgent, sanitized); err != nil {
			s.alert(a, "verdicts_log append failed for "+key+": "+err.Error())
		}
	}
	return nil
}
