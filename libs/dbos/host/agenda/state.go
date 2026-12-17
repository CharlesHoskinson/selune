// The agenda uses a DBOS journal and a separate transactional delivery ledger.
// Only operator-owned agenda files and replay requests contain executable code.
package main

import (
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	_ "modernc.org/sqlite"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
	"sync"
	"time"
)

type Item struct {
	ID, Title, Actionable string
	Minutes               int `json:"remind_min"`
}
type Agenda struct {
	Lead         string `json:"lead_pane"`
	LeadAgent    string `json:"lead_agent,omitempty"`
	LeadTab      string `json:"lead_tab,omitempty"`
	LeadTerminal string `json:"lead_terminal,omitempty"`
	VerdictsLog  string `json:"verdicts_log,omitempty"`
	Log          string `json:"lead_log"`
	Lanes        map[string]string
	Channels     []string
	Items        []Item
}
type Pane struct {
	ID       string `json:"pane_id"`
	Tab      string `json:"tab_id"`
	Terminal string `json:"terminal_id"`
	Agent    string
	Status   string `json:"agent_status"`
	Focused  bool   `json:"focused"`
}
type Service struct {
	home, dir, planner string
	state              *sql.DB
	sendMu             sync.Mutex
	scanMu             sync.Mutex
	herdr              func(...string) (string, error)
}

var ident = regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9_.-]*$`)

func hash(s string) string     { return fmt.Sprintf("%x", sha256.Sum256([]byte(s)))[:16] }
func stamp(t time.Time) string { return t.UTC().Format("2006-01-02T15:04Z") }
func (s *Service) config() (Agenda, error) {
	var a Agenda
	b, e := os.ReadFile(filepath.Join(s.home, "agenda.json"))
	if e != nil {
		return a, e
	}
	if e = json.Unmarshal(b, &a); e != nil {
		return a, e
	}
	if a.Lead == "" || !filepath.IsAbs(a.Log) {
		return a, errors.New("missing lead pane or absolute lead log")
	}
	if a.VerdictsLog != "" && !filepath.IsAbs(a.VerdictsLog) {
		return a, errors.New("verdicts_log must be an absolute path")
	}
	if a.pinnedInbox() {
		validAgent := a.LeadAgent == "agy" || a.LeadAgent == "codex" || a.LeadAgent == "claude"
		if !validAgent || a.LeadTab == "" || a.LeadTerminal == "" {
			return a, errors.New("incomplete or unsupported pinned lead configuration")
		}
	}
	seen := map[string]bool{}
	for i, it := range a.Items {
		if !ident.MatchString(it.ID) || seen[it.ID] || it.Minutes < 0 {
			return a, errors.New("invalid or duplicate item")
		}
		seen[it.ID] = true
		if it.Minutes == 0 {
			a.Items[i].Minutes = 60
		}
	}
	return a, nil
}

func (s *Service) open() error {
	db, e := sql.Open("sqlite", filepath.Join(s.dir, "agenda-state.sqlite")+"?_pragma=busy_timeout(30000)")
	if e != nil {
		return e
	}
	db.SetMaxOpenConns(1)
	s.state = db
	_, e = db.Exec(`CREATE TABLE IF NOT EXISTS sent(key TEXT PRIMARY KEY,status TEXT,ts TEXT);
 CREATE TABLE IF NOT EXISTS legacy_confirmed(key TEXT PRIMARY KEY,ts TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS legacy_claims(key TEXT PRIMARY KEY,batch_sig TEXT NOT NULL,ts TEXT NOT NULL);
 CREATE TABLE IF NOT EXISTS lead_inbox(key TEXT PRIMARY KEY,body TEXT NOT NULL,lead TEXT NOT NULL,agent TEXT NOT NULL,tab TEXT NOT NULL,terminal TEXT NOT NULL,ts TEXT NOT NULL,ack TEXT);
 CREATE TABLE IF NOT EXISTS seen(key TEXT PRIMARY KEY,ts TEXT);
 CREATE TABLE IF NOT EXISTS offsets(path TEXT PRIMARY KEY,pos INTEGER);
 CREATE TABLE IF NOT EXISTS legacy_replays(id TEXT PRIMARY KEY);
 CREATE TABLE IF NOT EXISTS clocks(id TEXT PRIMARY KEY,last INTEGER);
 CREATE TABLE IF NOT EXISTS failures(id INTEGER PRIMARY KEY, attempts INTEGER, last_notice INTEGER);
 CREATE TABLE IF NOT EXISTS pending_watch(id INTEGER PRIMARY KEY, data BLOB NOT NULL);
 CREATE TABLE IF NOT EXISTS deferred(topic TEXT PRIMARY KEY, key TEXT UNIQUE, lead TEXT, body TEXT, ts TEXT);
 CREATE TABLE IF NOT EXISTS delivery_notes(key TEXT PRIMARY KEY,reason TEXT);
 CREATE TABLE IF NOT EXISTS slots(name TEXT PRIMARY KEY,minute INTEGER);`)
	return e
}

func (s *Service) decision(op string, args ...any) (string, error) {
	argv := []string{op}
	for _, v := range args {
		argv = append(argv, fmt.Sprint(v))
	}
	b, e := exec.Command(s.planner, argv...).Output()
	return strings.TrimSpace(string(b)), e
}
func command(name string, args ...string) (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	b, e := exec.CommandContext(ctx, name, args...).Output()
	if name == "herdr" && e != nil && len(b) == 0 {
		var exit *exec.ExitError
		if errors.As(e, &exit) {
			b = exit.Stderr
		}
	}
	return string(b), e
}
func (s *Service) alert(a Agenda, msg string) {
	f, e := os.OpenFile(filepath.Join(filepath.Dir(a.Log), "OWNER-ALERT.md"), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0600)
	if e != nil {
		fmt.Fprintln(os.Stderr, e)
		return
	}
	defer f.Close()
	fmt.Fprintln(f, "-", stamp(time.Now()), msg)
}
func (s *Service) panes(a Agenda) (map[string]Pane, error) {
	var list struct{ Result struct{ Panes []Pane } }
	raw, e := s.herdr("pane", "list")
	if e != nil || json.Unmarshal([]byte(raw), &list) != nil {
		s.alert(a, "herdr pane list failed")
		return nil, errors.New("cannot read panes")
	}
	m := map[string]Pane{}
	for _, p := range list.Result.Panes {
		m[p.ID] = p
	}
	if a.LeadAgent != "" || a.LeadTab != "" || a.LeadTerminal != "" {
		p, ok := m[a.Lead]
		validAgent := a.LeadAgent == "agy" || a.LeadAgent == "codex" || a.LeadAgent == "claude"
		if !ok || !validAgent || a.LeadTab == "" || a.LeadTerminal == "" || p.Agent != a.LeadAgent || p.Tab != a.LeadTab || p.Terminal != a.LeadTerminal {
			s.alert(a, "pinned lead pane "+a.Lead+" identity mismatch")
			return nil, errors.New("wrong pinned lead identity")
		}
		return m, nil
	}
	if m[a.Lead].Agent != "claude" {
		s.alert(a, "lead pane "+a.Lead+" missing or not Claude")
		return nil, errors.New("wrong lead identity")
	}
	return m, nil
}
func (s *Service) deliver(a Agenda, key, text string) (result error) {
	s.sendMu.Lock()
	defer s.sendMu.Unlock()
	defer func() {
		if result != nil && !errors.Is(result, errWaiting) {
			s.noteDelivery(result)
		}
	}()
	var status string
	e := s.state.QueryRow("SELECT status FROM sent WHERE key=?", key).Scan(&status)
	if e != nil && e != sql.ErrNoRows {
		return e
	}
	if status == "sent" {
		if a.pinnedInbox() {
			return s.verifyInboxMatch(a, key, text)
		}
		return nil
	}
	if status != "" && status != "sending" && status != "failed" {
		return errors.New("unknown delivery status")
	}
	panes, e := s.panes(a)
	if e != nil {
		return e
	}
	if status == "failed" || status == "sending" {
		found, err := s.observed(a, key)
		if found {
			return s.markSent(key)
		}
		if status == "sending" {
			return errHeld
		}
		if err != nil {
			return errWaiting
		}
	}
	allow, e := s.decision("deliver", true, status == "sending", status == "sent")
	if e != nil {
		return e
	}
	if allow != "true" {
		return errHeld
	}
	if a.pinnedInbox() {
		return s.deposit(a, key, text)
	}
	lead := panes[a.Lead]
	if s.waitForInput(lead) {
		return s.deferPrompt(a, key, text, "lead unavailable")
	}
	// Claim before calling herdr. Every crash after this point is ambiguous.
	claim, e := s.state.Exec("INSERT INTO sent VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET status=excluded.status,ts=excluded.ts WHERE sent.status='failed'", key, "sending", stamp(time.Now()))
	if e != nil {
		return e
	}
	if n, err := claim.RowsAffected(); err != nil || n != 1 {
		return errHeld
	}
	raw, callErr := s.herdr("agent", "prompt", a.Lead, deliveryMarker(key)+text, "--wait", "--until", "working", "--until", "blocked", "--timeout", "10000")
	var response struct {
		Result struct{ Type string }
		Error  struct {
			Code string
			Type string
		}
	}
	decoded := json.Unmarshal([]byte(raw), &response) == nil
	if callErr != nil && (errors.Is(callErr, exec.ErrNotFound) || errors.Is(callErr, os.ErrNotExist) || (decoded && (response.Error.Code == "agent_blocked" || response.Error.Type == "agent_blocked") && response.Result.Type == "")) {
		// This is the only rejection herdr documents as occurring before input.
		reason := "herdr executable missing"
		if decoded {
			reason = "herdr agent_blocked before input"
		}
		return s.deferPrompt(a, key, text, reason)
	}
	if callErr != nil || !decoded || response.Result.Type != "agent_prompted" || response.Error.Code != "" || response.Error.Type != "" {
		reason := "unrecognized acknowledgement"
		if callErr != nil {
			reason = callErr.Error()
		}
		if diag := diagnostic(callErr, raw); diag != "" {
			reason += ": " + diag
		}
		switch response.Error.Code {
		case "agent_prompt_stalled", "timeout", "agent_not_idle":
			reason = response.Error.Code
		}
		if _, e = s.state.Exec("INSERT OR REPLACE INTO delivery_notes VALUES(?,?)", key, reason); e != nil {
			return e
		}
		s.alert(a, "cannot confirm lead delivery "+key+" ("+reason+"). Inspect pane history before confirming.")
		return fmt.Errorf("%w: %s (%s)", errHeld, key, reason)
	}
	if e = s.markSent(key); e != nil {
		return e
	}
	_, e = s.state.Exec("UPDATE failures SET attempts=0 WHERE id=1")
	return e
}

var signalLine = regexp.MustCompile(`(?i)\b(READY|GATE READY|FROZEN|BLOCKED|BLOCKER|NEEDS? (THE )?LEAD|QUESTION|FINDING|STALL|quota|429|can't be shown|cyber_policy|usage limit)\b`)
var skip = regexp.MustCompile(`(?i)no blockers?|▸ Ran|^\s*[│└]|Ran [0-9]+ commands`)
var busy = regexp.MustCompile(`Agent\(worker|Swarm\(|Working \(|Waiting for background`)

func excerpt(line string) string {
	r := []rune(strings.TrimSpace(line))
	if len(r) > 220 {
		r = r[:220]
	}
	return string(r)
}
func (s *Service) scan(a Agenda, t time.Time) error {
	s.scanMu.Lock()
	defer s.scanMu.Unlock()
	// Stage new signals behind unresolved batches. Only the acknowledged
	// prefix updates authoritative cursors. New batches can still be delivered.
	rows, err := s.state.Query("SELECT id,data FROM pending_watch ORDER BY id")
	if err != nil {
		return err
	}
	var batches []watchBatch
	shadow := map[string]int64{}
	staged := map[string]bool{}
	for rows.Next() {
		var id int64
		var data []byte
		var prior watchBatch
		if err = rows.Scan(&id, &data); err != nil {
			rows.Close()
			return err
		}
		if err = json.Unmarshal(data, &prior); err != nil {
			rows.Close()
			return err
		}
		prior.ID = id
		batches = append(batches, prior)
		for k, v := range prior.Offsets {
			shadow[k] = v
		}
		for _, k := range prior.Keys {
			staged[k] = true
		}
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return err
	}
	panes, e := s.panes(a)
	if e != nil {
		return e
	}
	var msgs, keys, ids []string
	offsets := map[string]int64{}
	for pid := range a.Lanes {
		ids = append(ids, pid)
	}
	sort.Strings(ids)
	add := func(key, msg string) error {
		if staged[key] {
			return nil
		}
		var one int
		err := s.state.QueryRow("SELECT 1 FROM seen WHERE key=?", key).Scan(&one)
		if err == sql.ErrNoRows {
			staged[key] = true
			msgs = append(msgs, msg)
			keys = append(keys, key)
			return nil
		}
		return err
	}
	for _, pid := range ids {
		p, ok := panes[pid]
		label := a.Lanes[pid] + " (" + pid + ")"
		if !ok {
			if e = add("gone:"+pid+":"+t.Format("2006010215"), "lane "+label+" pane is gone"); e != nil {
				return e
			}
			continue
		}
		tail, err := s.herdr("pane", "read", pid, "--source", "visible", "--lines", "40")
		if err != nil {
			return err
		}
		if (p.Status == "idle" || p.Status == "done") && !busy.MatchString(tail) {
			if e = add(fmt.Sprintf("idle:%s:%s%d", pid, t.Format("2006010215"), t.Minute()/20), "IDLE lane "+label+": check for next work"); e != nil {
				return e
			}
		}
		lines := strings.Split(strings.TrimRight(tail, "\n"), "\n")
		if len(lines) > 25 {
			lines = lines[len(lines)-25:]
		}
		for _, line := range lines {
			if signalLine.MatchString(line) && !skip.MatchString(line) {
				if e = add("pane:"+pid+":"+hash(strings.TrimSpace(line)), label+" "+p.Status+": "+excerpt(line)); e != nil {
					return e
				}
			}
		}
	}
	for _, path := range a.Channels {
		f, err := os.Open(path)
		if os.IsNotExist(err) {
			continue
		}
		if err != nil {
			return err
		}
		info, err := f.Stat()
		if err != nil {
			f.Close()
			return err
		}
		var pos int64
		err = s.state.QueryRow("SELECT pos FROM offsets WHERE path=?", path).Scan(&pos)
		if err == sql.ErrNoRows {
			pos = info.Size()
		} else if err != nil {
			f.Close()
			return err
		}
		if v, ok := shadow[path]; ok {
			pos = v
		}
		if pos > info.Size() {
			pos = 0
		}
		// Bound memory and advance only over the bytes actually read.
		b, err := io.ReadAll(io.NewSectionReader(f, pos, min(info.Size()-pos, 1<<20)))
		f.Close()
		if err != nil {
			return err
		}
		for _, line := range strings.Split(string(b), "\n") {
			if signalLine.MatchString(line) && !skip.MatchString(line) {
				msgs = append(msgs, filepath.Base(filepath.Dir(path))+"/"+filepath.Base(path)+": "+excerpt(line))
			}
		}
		offsets[path] = pos + int64(len(b))
	}
	batch := watchBatch{
		BatchKey: watchBatchKey(t, msgs, offsets),
		Lead:     a.Lead,
		Time:     t,
		Messages: msgs,
		Keys:     keys,
		Offsets:  offsets,
	}
	if len(msgs) > 0 || len(batches) == 0 {
		data, err := json.Marshal(batch)
		if err != nil {
			return err
		}
		r, err := s.state.Exec("INSERT INTO pending_watch(data) VALUES(?)", data)
		if err != nil {
			return err
		}
		batch.ID, err = r.LastInsertId()
		if err != nil {
			return err
		}
		batches = append(batches, batch)
	}
	var held error
	for _, b := range batches {
		if err := s.commitWatch(a, b, held == nil); err != nil && held == nil {
			held = err
		}
	}
	return held
}

// Keep batch boundaries and cursors fixed across acknowledgement loss or restart.
type watchBatch struct {
	ID             int64
	BatchKey       string `json:",omitempty"`
	Lead           string
	Time           time.Time
	Messages, Keys []string
	Offsets        map[string]int64
}

func (s *Service) commitWatch(a Agenda, b watchBatch, advance bool) error {
	if b.Lead != a.Lead {
		return errors.New("watch recipient changed")
	}
	msgs, keys, offsets, t := b.Messages, b.Keys, b.Offsets, b.Time
	var held error
	skipped := 0
	for start := 0; start < len(msgs); start += 12 {
		body := strings.Join(msgs[start:min(start+12, len(msgs))], " | ")
		rendered := "lane signals at " + t.Format("15:04") + "Z (observations only): " + body
		if err := s.deliverWatchChunk(a, b, start/12, body, rendered); err != nil {
			skipped++
			if held == nil {
				held = err
			}
		}
	}
	if skipped > 0 {
		fmt.Fprintf(os.Stderr, "agenda watch %d: %d batches held\n", b.ID, skipped)
	}
	if held != nil || !advance {
		return held
	}
	tx, e := s.state.Begin()
	if e != nil {
		return e
	}
	defer tx.Rollback()
	for path, pos := range offsets {
		if _, e = tx.Exec("INSERT OR REPLACE INTO offsets VALUES(?,?)", path, pos); e != nil {
			return e
		}
	}
	for _, key := range keys {
		if _, e = tx.Exec("INSERT OR IGNORE INTO seen VALUES(?,?)", key, stamp(t)); e != nil {
			return e
		}
	}
	if _, e = tx.Exec("DELETE FROM pending_watch WHERE id=?", b.ID); e != nil {
		return e
	}
	return tx.Commit()
}

// A deferred prompt was definitely not submitted. An uncertain one may
// already be in the pane and must never enter the retry queue.
var errDeferred = errors.New("delivery deferred")
var errWaiting = fmt.Errorf("%w: waiting for an available pane", errDeferred)
var errHeld = errors.New("delivery awaiting operator confirmation")

func (s *Service) deferPrompt(a Agenda, key, text, reason string) error {
	tx, err := s.state.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if reason != "lead unavailable" {
		if _, err = tx.Exec("INSERT OR REPLACE INTO delivery_notes VALUES(?,?)", key, reason); err != nil {
			return err
		}
		if _, err = tx.Exec("UPDATE sent SET status='failed' WHERE key=? AND status='sending'", key); err != nil {
			return err
		}
	}
	// Watches own a frozen batch. Items re-evaluate DONE and predicates on
	// their next poll. Only ticks and replay reports need a separate queue.
	if strings.HasPrefix(key, "tick:") || strings.HasPrefix(key, "replay:") {
		topic := key
		if strings.HasPrefix(key, "tick:") {
			topic = "tick:" + a.Lead
		}
		if _, err = tx.Exec("INSERT OR REPLACE INTO deferred VALUES(?,?,?,?,?)", topic, key, a.Lead, text, stamp(time.Now())); err != nil {
			return err
		}
	}
	if err = tx.Commit(); err != nil {
		return err
	}
	if reason == "lead unavailable" {
		return errWaiting
	}
	return fmt.Errorf("%w: %s", errDeferred, reason)
}

func (s *Service) markSent(key string) error {
	now := stamp(time.Now())
	tx, err := s.state.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	r, err := tx.Exec("UPDATE sent SET status='sent',ts=? WHERE key=? AND status IN ('sending','failed')", now, key)
	if err != nil {
		return err
	}
	if n, e := r.RowsAffected(); e != nil || n != 1 {
		return errors.New("no outstanding reservation for that key")
	}
	if _, err = tx.Exec("INSERT OR REPLACE INTO legacy_confirmed(key,ts) VALUES(?,?)", key, now); err != nil {
		return err
	}
	if _, err = tx.Exec("DELETE FROM deferred WHERE key=?", key); err != nil {
		return err
	}
	return tx.Commit()
}

// Drain one definitely-unsent report per scheduler pass. Never redirect
// reports if the configured recipient changes.
func (s *Service) drain(a Agenda) error {
	var key, body string
	err := s.state.QueryRow(`SELECT d.key,d.body FROM deferred d LEFT JOIN sent s ON s.key=d.key
 WHERE d.lead=? AND (s.key IS NULL OR s.status='failed') ORDER BY d.rowid LIMIT 1`, a.Lead).Scan(&key, &body)
	if err == sql.ErrNoRows {
		return nil
	}
	if err != nil {
		return err
	}
	return s.deliver(a, key, body)
}

// This command is read-only and works against the original beta schema.
func (s *Service) deliveries() error {
	db, e := sql.Open("sqlite", "file:"+filepath.Join(s.dir, "agenda-state.sqlite")+"?mode=ro&_pragma=busy_timeout(5000)")
	if e != nil {
		return e
	}
	defer db.Close()
	var upgraded int
	if e = db.QueryRow("SELECT count(*) FROM sqlite_master WHERE type='table' AND name IN ('deferred','delivery_notes')").Scan(&upgraded); e != nil {
		return e
	}
	q := "SELECT key,ts,'uncertain','inspect pane history' FROM sent WHERE status='sending'"
	if upgraded == 2 {
		q = `SELECT s.key,s.ts,CASE WHEN s.status='failed' THEN 'failed' ELSE 'uncertain' END,coalesce(n.reason,'inspect pane history') FROM sent s LEFT JOIN delivery_notes n USING(key) WHERE s.status IN ('sending','failed')
 UNION ALL SELECT d.key,d.ts,'deferred','awaiting lead' FROM deferred d LEFT JOIN sent s USING(key) WHERE s.key IS NULL`
	}
	rows, e := db.Query(q + " ORDER BY 2,1")
	if e != nil {
		return e
	}
	defer rows.Close()
	for rows.Next() {
		var k, ts, status, reason string
		if e = rows.Scan(&k, &ts, &status, &reason); e != nil {
			return e
		}
		fmt.Printf("%s\t%s\t%s\t%s\n", ts, status, k, reason)
	}
	return rows.Err()
}

// Only a matching input marker is positive evidence. History may be
// truncated. Its absence never clears an ambiguous reservation.
func deliveryMarker(key string) string { return "[agenda-dbos] [" + hash(key) + "] " }

func (s *Service) observed(a Agenda, key string) (bool, error) {
	history, err := s.herdr("agent", "read", a.Lead, "--source", "recent-unwrapped", "--lines", "200", "--format", "text")
	if err != nil {
		return false, err
	}
	for _, line := range strings.Split(history, "\n") {
		line = strings.TrimSpace(line)
		if strings.HasPrefix(line, "❯") && strings.HasPrefix(strings.TrimSpace(strings.TrimPrefix(line, "❯")), deliveryMarker(key)) {
			return true, nil
		}
	}
	return false, nil
}

func (s *Service) reconcile(a Agenda) error {
	if _, err := s.panes(a); err != nil {
		return err
	}
	rows, err := s.state.Query("SELECT key FROM sent WHERE status IN ('sending','failed') ORDER BY key")
	if err != nil {
		return err
	}
	var keys []string
	for rows.Next() {
		var k string
		if err = rows.Scan(&k); err != nil {
			rows.Close()
			return err
		}
		keys = append(keys, k)
	}
	rows.Close()
	if err = rows.Err(); err != nil {
		return err
	}
	confirmed := 0
	for _, k := range keys {
		found, err := s.observed(a, k)
		if err != nil {
			return err
		}
		if found {
			if err = s.markSent(k); err != nil {
				return err
			}
			confirmed++
		}
	}
	fmt.Printf("confirmed=%d outstanding=%d\n", confirmed, len(keys)-confirmed)
	return nil
}

// Alert via the workspace notification surface, independent of prompt
// admission in the lead pane. Persist the cooldown across service restarts.
func (s *Service) noteDelivery(result error) {
	now := time.Now().Unix()
	var n, last int64
	if err := s.state.QueryRow(`INSERT INTO failures VALUES(1,1,0)
 ON CONFLICT(id) DO UPDATE SET attempts=attempts+1 RETURNING attempts,last_notice`).Scan(&n, &last); err != nil {
		fmt.Fprintln(os.Stderr, "delivery health", err)
		return
	}
	if n < 3 || now-last < 900 {
		return
	}
	if _, err := s.state.Exec("UPDATE failures SET last_notice=? WHERE id=1", now); err != nil {
		fmt.Fprintln(os.Stderr, err)
		return
	}
	if _, err := s.herdr("notification", "show", "Selune agenda needs attention", "--body", "Lead deliveries are blocked or unconfirmed. Inspect selune dbos agenda deliveries.", "--sound", "request"); err != nil {
		fmt.Fprintln(os.Stderr, "owner notification failed", err, result)
	}
}

// Retain transport diagnostics without copying terminal output or the
// prompt into the owner file. Unrecognized output cannot authorize retry.
func diagnostic(err error, raw string) string {
	var exit *exec.ExitError
	if errors.As(err, &exit) && len(exit.Stderr) > 0 {
		raw = string(exit.Stderr)
	}
	raw = strings.ToLower(raw)
	for _, cause := range []string{"agent_blocked", "agent_prompt_stalled", "agent_not_idle", "connection refused", "broken pipe", "no such file or directory", "permission denied", "timed out", "timeout", "connection reset by peer", "context deadline exceeded", "agent not found", "pane not found"} {
		if strings.Contains(raw, cause) {
			return "herdr: " + cause
		}
	}
	if strings.TrimSpace(raw) == "false" {
		return "herdr: false"
	}
	if raw != "" {
		return "unclassified herdr output (redacted)"
	}
	return ""
}

// Focus alone is normal for the lead. Protect a draft in the active
// editor, ignoring prior submitted lines above the last prompt glyph.
func (s *Service) waitForInput(lead Pane) bool {
	switch lead.Status {
	case "idle", "done", "working":
	default:
		return true
	}
	if !lead.Focused {
		return false
	}
	visible, e := s.herdr("agent", "read", lead.ID, "--source", "visible", "--lines", "12", "--format", "text")
	if e != nil {
		return true
	}
	lines := strings.Split(visible, "\n")
	for i := len(lines) - 1; i >= 0; i-- {
		line := strings.TrimSpace(lines[i])
		if rest, ok := strings.CutPrefix(line, "❯"); ok {
			return strings.TrimSpace(rest) != ""
		}
	}
	return false
}
