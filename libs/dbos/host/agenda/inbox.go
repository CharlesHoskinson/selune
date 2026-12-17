package main

import (
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

func (a Agenda) pinnedInbox() bool {
	return a.LeadAgent != "" || a.LeadTab != "" || a.LeadTerminal != ""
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
