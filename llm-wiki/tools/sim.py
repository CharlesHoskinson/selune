#!/usr/bin/env python3
"""SIM: self-improvement memory for an LLM wiki (llm-wiki/). No LLM calls, stdlib only.

After Yu et al., "Self-Improvement Memory Enables Continual Recursive Self-Improvement"
(arXiv 2611.18856, sections 3.2-3.3, appendix D). Memory is grouped by a recurring problem
(root cause). Each attempt stores the edit and its rationale, a prediction written BEFORE the
next evaluation, the observed outcome written AFTER it, and provenance (date, audit, lane,
model). Identical root causes merge without loss of history. Readers read the full record.

Files:
  <wiki>/sim/<id>.md      one entry per root cause (front matter + attempts)
  <wiki>/sim/AUDITS.tsv   audits that closed (name, closed_at); an audit must observe older attempts
  <wiki>/SIM.md           generated: summary table, then the full record of every entry

  <wiki>/sim/metrics.json  metric registry: name -> {collector: argv | null, unit, description[, reason]}

Usage (all take --wiki DIR, the llm-wiki/ folder; default: $SIM_WIKI, the folder this script
sits in when it is llm-wiki/tools/, or the nearest llm-wiki/ above the working directory):
  sim.py new <id> --root-cause TEXT [--note TEXT]
  sim.py attempt <id> --edit TEXT --rationale TEXT --predict "metric op value" [--predict ...]
         --prov "date,audit,lane,model" (--evidence EV | --proposed --owner WHO [--due ISO])
         [--window 24h] [--supersedes N ...] [--backfilled] [--recorded ISO] [--ledger]
  sim.py deploy <id> <n> --evidence EV [--window 24h] [--supersedes N ...] [--at ISO]
  sim.py observe <id> <n> --observed TEXT --metric-value V|name=V [...] --source PATH
         [--met yes|no|unknown] [--at ISO] [--ledger]
  sim.py observe-due [--now ISO] [--dry-run] [--ledger] [--events PATH]
  sim.py merge <from-id> <into-id>
  sim.py audit <name> [--at ISO]
  sim.py index
  sim.py lint [--max-days N]
Evidence EV (what shows the edit shipped): commit:SHA[@REPO] | unit:NAME | path:PATH[@SHA256] |
ledger:EVENT-ID; without a prefix the kind is guessed (hex = commit in the current repo, *.service or
*.timer = unit, host/role/seq = ledger event, else a path). deploy checks it exists and writes it in
canonical form (commit with full sha and repo, path with its sha256).
observe-due: for each deployed attempt whose window [deployed_at, +window] has passed, run each predicted
metric's collector (argv + --since ISO --until ISO; prints one number; exit 3 = no data) and record
met/missed. Collector exit 3 (no data) waits one more window, then records unknown; exit 5 (the source
does not cover the window) leaves the attempt pending. The latest met attempt of an entry is checked
again each following window (- recheck:).
Proposed attempts past due+3 days close as abandoned. Events (MET, MISSED, STALE-PREDICTION) go to
--events PATH or $SIM_EVENTS (off by default) under an flock on <dir>/.lead-events.lock.
Status: fixed = the latest judged attempt met in 2 consecutive windows; regressed = it missed after an
earlier window met; else open.
Exit codes: 0 ok, 1 lint failed, 2 usage error, 3 refused (duplicate root cause, bad state).
"""
from __future__ import annotations

import argparse
import datetime as dt
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ID_RE = re.compile(r"^[a-z0-9][a-z0-9-]{1,60}$")
PRED_RE = re.compile(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*(<=|>=|==|!=|<|>)\s*(-?\d+(?:\.\d+)?)\s*$")
HEAD_RE = re.compile(r"^## A(\d+) \| (.*)$")
OPS = {"<": lambda a, b: a < b, "<=": lambda a, b: a <= b, ">": lambda a, b: a > b,
       ">=": lambda a, b: a >= b, "==": lambda a, b: a == b, "!=": lambda a, b: a != b}
# Known metrics (K15 workflow). Others are allowed; lint warns so that names stay consistent.
METRICS = {
    "parents_closed", "precut_rows_done", "review_latency_min", "fail_rate_pct", "procedural_fails",
    "integration_stall_min", "idle_seat_hours", "context_peak_k", "unanswered_questions",
    "monitor_gap_min", "lead_held_min", "lead_messages_day", "repeat_questions", "regen_fails",
    "rc0_receipts_no_suite", "overclaims_late", "false_clean", "restart_latency_min",
    "lanes_stopped_together", "model_drift_events", "rereviews_unchanged", "oom_kills",
    "briefs_missing_rules", "witness_rounds_lost", "decoupling_late", "guard_skew_boxes",
    "skill_load_failures", "codex_long_turns", "timers_lost", "synthesized_stamps",
}
MAX_LINES = 60
PENDING = "(pending)"
DASHES = re.compile("[—–]")
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
HOME_ABS = re.compile(r"(?<![~\w])/home/[A-Za-z0-9_.-]+/|/mnt/c/")
STATES = ("deployed", "proposed", "abandoned")
DEFAULT_WINDOW = "24h"
DUE_DAYS = 3          # default due date of a proposed attempt: recorded + 3 days
ABANDON_DAYS = 3      # observe-due closes a proposed attempt this long after its due date
FIXED_WINDOWS = 2     # consecutive met windows before an entry counts as fixed
WIN_RE = re.compile(r"^(\d+(?:\.\d+)?)([mhd])$")
WINDOW_TXT = re.compile(r"window (\S+)\.\.(\S+)")
UNIT_SUFFIX = (".service", ".timer", ".socket", ".path", ".target", ".mount")
LEDGER_ID = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/\d+$")


class SimError(Exception):
    def __init__(self, code: int, msg: str):
        super().__init__(msg)
        self.code = code


# ---------------------------------------------------------------- paths and time

def find_wiki(arg: str | None) -> Path:
    if arg:
        return Path(arg).expanduser().resolve()
    if os.environ.get("SIM_WIKI"):
        return Path(os.environ["SIM_WIKI"]).expanduser().resolve()
    here = Path(__file__).resolve().parent
    if here.name == "tools" and (here.parent / "wiki").is_dir():
        return here.parent
    for d in [Path.cwd(), *Path.cwd().parents]:
        if (d / "llm-wiki" / "wiki").is_dir():
            return d / "llm-wiki"
        if d.name == "llm-wiki" and (d / "wiki").is_dir():
            return d
    raise SimError(2, "no llm-wiki/ found: pass --wiki DIR or set SIM_WIKI")


def now_iso() -> str:
    return dt.datetime.now().astimezone().strftime("%Y-%m-%dT%H:%M")


def norm_ts(s: str) -> str:
    s = s.strip().replace(" ", "T")
    try:
        t = dt.datetime.fromisoformat(s)
    except ValueError as e:
        raise SimError(2, f"bad time '{s}': use YYYY-MM-DDTHH:MM") from e
    return t.strftime("%Y-%m-%dT%H:%M")


def to_dt(s: str) -> dt.datetime:
    """Parse an ISO time to a naive local datetime (SIM times are naive local time)."""
    s = s.strip().replace(" ", "T")
    if s.endswith("Z"):
        s = s[:-1] + "+00:00"
    t = dt.datetime.fromisoformat(s)
    return t.astimezone().replace(tzinfo=None) if t.tzinfo else t


def fmt(t: dt.datetime) -> str:
    return t.strftime("%Y-%m-%dT%H:%M")


def parse_window(s: str) -> dt.timedelta:
    m = WIN_RE.match(s.strip())
    if not m:
        raise SimError(2, f"window '{s}' is not N followed by m, h or d (for example 6h)")
    n = float(m.group(1))
    return {"m": dt.timedelta(minutes=n), "h": dt.timedelta(hours=n), "d": dt.timedelta(days=n)}[m.group(2)]


def home_rel(p: str) -> str:
    """Write a path from the home folder (~/...), as the wiki lint requires."""
    if not p:
        return p
    full = str(Path(p).expanduser())
    home = str(Path.home())
    return "~" + full[len(home):] if full == home or full.startswith(home + "/") else p


def resolve_repo_path(p: str, repo: Path | None = None) -> Path:
    """Resolve repo-relative paths against repo root when not rooted at / or ~."""
    if p.startswith(("~", "/")):
        return Path(p).expanduser()
    if repo is not None:
        return repo / p
    return Path(p)


def repo_rel(p: str, repo: Path | None = None) -> str:
    """Prefer a clean repo-relative path when inside repo, else fall back to home_rel."""
    if not p:
        return p
    if repo is not None:
        try:
            rel = resolve_repo_path(p, repo).resolve().relative_to(repo.resolve())
            return rel.as_posix()
        except ValueError:
            pass
    return home_rel(p)


def one_line(s: str) -> str:
    return " ".join(s.split())


def tidy(s: str) -> str:
    """One line of collector text that is safe in an entry: ~/ paths, no field separator, no dashes."""
    home = str(Path.home())
    s = one_line(s).replace(home + "/", "~/").replace("|", "/")
    return DASHES.sub("-", s)


def norm_cause(s: str) -> str:
    return one_line(s).casefold().rstrip(".")


# ---------------------------------------------------------------- entry model

class Attempt:
    def __init__(self, n: int, head: dict, fields: list[tuple[str, str]]):
        self.n = n
        self.head = head          # date, audit, lane, model, state, recorded, flags
        self.fields = fields      # ordered (key, value): edit, why, predict..., observed, merged_from

    def get(self, k: str) -> str:
        for key, v in self.fields:
            if key == k:
                return v
        return ""

    def all(self, k: str) -> list[str]:
        return [v for key, v in self.fields if key == k]

    def set(self, k: str, v: str) -> None:
        for i, (key, _) in enumerate(self.fields):
            if key == k:
                self.fields[i] = (k, v)
                return
        self.fields.append((k, v))

    @property
    def observed(self) -> str:
        return self.get("observed")

    @property
    def pending(self) -> bool:
        return self.observed in ("", PENDING)

    @property
    def verdict(self) -> str:
        """met, missed or unknown for an observed attempt; '' when pending."""
        if self.pending:
            return ""
        return self.observed.split(" | ")[1].strip() if " | " in self.observed else "unknown"

    @property
    def new_format(self) -> bool:
        """Written by sim.py with the evidence rules (it has a window field). Older attempts are grandfathered."""
        return bool(self.get("window"))

    @property
    def window(self) -> dt.timedelta:
        return parse_window(self.get("window") or DEFAULT_WINDOW)

    @property
    def start(self) -> str:
        return self.head.get("deployed_at") or self.head.get("recorded", "")

    @property
    def recheck(self) -> dict | None:
        """The latest later-window check: {at, verdict, end, streak}."""
        r = self.get("recheck")
        if not r:
            return None
        cols = r.split(" | ")
        m = WINDOW_TXT.search(r)
        sm = re.search(r"streak=(\d+)", r)
        return {"at": cols[0].strip(), "verdict": cols[1].strip() if len(cols) > 1 else "unknown",
                "end": m.group(2) if m else cols[0].strip(), "streak": int(sm.group(1)) if sm else 0}

    @property
    def final(self) -> str:
        """Verdict over all windows: missed when a later window missed, else the first observation's verdict."""
        rc = self.recheck
        if self.verdict == "met" and rc and rc["verdict"] == "missed":
            return "missed"
        return self.verdict

    @property
    def streak(self) -> int:
        """Consecutive met windows up to the latest one."""
        rc = self.recheck
        if rc:
            return rc["streak"]
        return 1 if self.verdict == "met" else 0

    @property
    def last_window_end(self) -> str:
        rc = self.recheck
        if rc:
            return rc["end"]
        m = WINDOW_TXT.search(self.observed)
        return m.group(2) if m else self.observed.split(" | ")[0].strip()

    def render(self) -> list[str]:
        h = self.head
        parts = [f"date={h.get('date', '')}", f"audit={h.get('audit', '')}", f"lane={h.get('lane', '')}",
                 f"model={h.get('model', '')}", f"state={h.get('state', 'deployed')}",
                 f"recorded={h.get('recorded', '')}"]
        if h.get("deployed_at"):
            parts.append(f"deployed_at={h['deployed_at']}")
        parts += h.get("flags", [])
        out = [f"## A{self.n} | " + " | ".join(parts)]
        out += [f"- {k}: {v}" for k, v in self.fields]
        return out


class Entry:
    def __init__(self, path: Path, meta: dict, notes: list[str], attempts: list[Attempt], nlines: int):
        self.path = path
        self.meta = meta
        self.notes = notes
        self.attempts = attempts
        self.nlines = nlines

    @property
    def id(self) -> str:
        return self.meta.get("id", self.path.stem)

    @property
    def aliases(self) -> list[str]:
        return [a.strip() for a in self.meta.get("aliases", "").split(",") if a.strip()]

    def status(self) -> str:
        """fixed: the latest judged attempt met in FIXED_WINDOWS consecutive windows. regressed: it missed
        after an earlier window (of any attempt, or of itself) met. Else open."""
        decided = [a for a in self.attempts if a.final in ("met", "missed")]
        if not decided:
            return "open"
        last = decided[-1]
        if last.final == "met":
            return "fixed" if last.streak >= FIXED_WINDOWS else "open"
        earlier_met = last.verdict == "met" or any(a.verdict == "met" for a in decided[:-1])
        return "regressed" if earlier_met else "open"

    def render(self) -> str:
        m = self.meta
        out = ["---", f"id: {m['id']}", f"root_cause: {m['root_cause']}", f"opened: {m.get('opened', '')}",
               f"aliases: {m.get('aliases', '')}", "---", f"# {m['id']}", ""]
        out += self.notes
        if self.notes and self.notes[-1] != "":
            out.append("")
        for a in self.attempts:
            out += a.render() + [""]
        return "\n".join(out).rstrip("\n") + "\n"

    def save(self) -> None:
        self.path.write_text(self.render(), encoding="utf-8")


def parse_entry(path: Path) -> Entry:
    lines = path.read_text(encoding="utf-8").splitlines()
    meta: dict = {}
    i = 0
    if lines and lines[0] == "---":
        i = 1
        while i < len(lines) and lines[i] != "---":
            if ":" in lines[i]:
                k, v = lines[i].split(":", 1)
                meta[k.strip()] = v.strip()
            i += 1
        i += 1
    notes: list[str] = []
    attempts: list[Attempt] = []
    cur: Attempt | None = None
    for line in lines[i:]:
        m = HEAD_RE.match(line)
        if m:
            head: dict = {"flags": []}
            for part in m.group(2).split(" | "):
                if "=" in part:
                    k, v = part.split("=", 1)
                    head[k.strip()] = v.strip()
                elif part.strip():
                    head["flags"].append(part.strip())
            cur = Attempt(int(m.group(1)), head, [])
            attempts.append(cur)
        elif cur is not None:
            fm = re.match(r"^- ([a-z_]+): ?(.*)$", line)
            if fm:
                cur.fields.append((fm.group(1), fm.group(2)))
        elif not line.startswith("# ") or notes:
            notes.append(line)
    while notes and notes[0] == "":
        notes.pop(0)
    while notes and notes[-1] == "":
        notes.pop()
    return Entry(path, meta, notes, attempts, len(lines))


def sim_dir(wiki: Path) -> Path:
    return wiki / "sim"


def entries(wiki: Path) -> list[Entry]:
    d = sim_dir(wiki)
    if not d.is_dir():
        return []
    return [parse_entry(p) for p in sorted(d.glob("*.md"))]


def alias_map(es: list[Entry]) -> dict[str, str]:
    return {a: e.id for e in es for a in e.aliases}


def load(wiki: Path, id_: str) -> Entry:
    es = entries(wiki)
    target = alias_map(es).get(id_, id_)
    for e in es:
        if e.id == target:
            if target != id_:
                print(f"note: {id_} was merged into {target}", file=sys.stderr)
            return e
    raise SimError(2, f"no SIM entry '{id_}': create it with `sim.py new {id_} --root-cause TEXT`")


def parse_prov(s: str) -> dict:
    parts = [p.strip() for p in s.split(",")]
    if len(parts) != 4 or not all(parts):
        raise SimError(2, f"--prov needs 4 comma-separated fields date,audit,lane,model; got '{s}'")
    if not re.match(r"^\d{4}-\d{2}-\d{2}$", parts[0]):
        raise SimError(2, f"--prov date '{parts[0]}' is not YYYY-MM-DD")
    if any("|" in p or "=" in p for p in parts):
        raise SimError(2, "--prov fields must not contain '|' or '='")
    return dict(zip(("date", "audit", "lane", "model"), parts))


def check_pred(p: str) -> tuple[str, str, float]:
    m = PRED_RE.match(p)
    if not m:
        raise SimError(2, f"--predict '{p}' is not 'metric op value' (op is < <= > >= == !=, value a number)")
    return m.group(1), m.group(2), float(m.group(3))


# ---------------------------------------------------------------- optional external ledger

def ledger_fact(key: str, value: str, source: str, subject: str) -> int:
    """Record one `fact` event (paths, ids and numbers only). Needs SF_ROLE=lead (writer table)."""
    if not os.environ.get("SF_ROLE"):
        raise SimError(2, "--ledger needs SF_ROLE (the fact writer is lead) and SF_ACTOR set")
    body = json.dumps({"key": key, "value": value, "source": source})
    sf = os.environ.get("SF_BIN", "sf")
    r = subprocess.run([sf, "append", "fact", "--subject", subject, "--body-file", "-"],
                       input=body, text=True, capture_output=True, check=False)
    sys.stdout.write(r.stdout)
    sys.stderr.write(r.stderr)
    if r.returncode == 5:
        print("ledger unavailable: sf kept the write locally (exit 5)", file=sys.stderr)
        return 0
    return r.returncode


# ---------------------------------------------------------------- metric registry

def registry_path(wiki: Path) -> Path:
    return sim_dir(wiki) / "metrics.json"


def load_registry(wiki: Path) -> dict | None:
    """The metric registry, or None when the wiki has none. Raises SimError(2) when it is malformed."""
    p = registry_path(wiki)
    if not p.exists():
        return None
    try:
        reg = json.loads(p.read_text(encoding="utf-8"))
    except json.JSONDecodeError as e:
        raise SimError(2, f"sim/metrics.json is not JSON: {e}") from e
    if not isinstance(reg, dict):
        raise SimError(2, "sim/metrics.json must map metric name -> {collector, unit, description}")
    return reg


def collector_problem(spec, repo: Path | None = None) -> str:
    """'' when the registry row is usable; else what is wrong. A null collector is not a problem here."""
    if not isinstance(spec, dict) or "collector" not in spec:
        return "row needs a 'collector' key (an argv list, or null with a 'reason')"
    argv = spec["collector"]
    if argv is None:
        return "" if spec.get("reason") else "collector is null and no 'reason' says why"
    if not isinstance(argv, list) or not argv or not all(isinstance(x, str) and x for x in argv):
        return "collector must be a non-empty argv list of strings"
    exe = os.path.expanduser(argv[0])
    exe_path = resolve_repo_path(argv[0], repo)
    if not (shutil.which(exe) or (exe_path.is_file() and os.access(exe_path, os.X_OK))):
        return f"missing collector: {argv[0]} is not an executable"
    for x in argv[1:]:
        if x.endswith((".py", ".sh", ".pl")) and not resolve_repo_path(x, repo).is_file():
            return f"missing collector: {x} does not exist"
    return ""


def run_collector(argv: list[str], since: str, until: str, repo: Path | None = None) -> tuple[str, str]:
    """Run one collector over [since, until]. Returns (kind, value_or_reason); kind is ok, nodata (exit 3:
    the source covers the window but has no data), nocover (exit 5: the source does not cover it) or error."""
    full = [
        str(resolve_repo_path(x, repo)) if (x.startswith("~") or x.endswith((".py", ".sh", ".pl"))) else x
        for x in argv
    ] + ["--since", since, "--until", until]
    try:
        r = subprocess.run(full, capture_output=True, text=True, check=False, timeout=300)
    except (OSError, subprocess.TimeoutExpired) as e:
        return "error", tidy(str(e))[:200]
    if r.returncode == 3:
        return "nodata", tidy(r.stderr)[:200] or "no data"
    if r.returncode == 5:
        return "nocover", tidy(r.stderr)[:200] or "source does not cover the window"
    out = r.stdout.split()
    if r.returncode != 0 or len(out) != 1:
        return "error", f"exit {r.returncode}: {tidy(r.stderr or r.stdout)[:200]}"
    try:
        float(out[0])
    except ValueError:
        return "error", f"output '{out[0][:40]}' is not a number"
    return "ok", out[0]


# ---------------------------------------------------------------- deployment evidence

def _git(repo: str, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", os.path.expanduser(repo), *args], capture_output=True, text=True, check=False)


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def canonical_evidence(raw: str, repo: Path | None = None) -> str:
    """Check that the evidence exists now and return it in canonical form. Raises SimError(3) if not found."""
    raw = raw.strip()
    kind, _, val = raw.partition(":")
    if kind not in ("commit", "unit", "path", "ledger") or not val:
        val = raw
        if LEDGER_ID.match(raw) and not resolve_repo_path(raw, repo).exists():
            kind = "ledger"
        elif raw.endswith(UNIT_SUFFIX) and "/" not in raw:
            kind = "unit"
        elif re.match(r"^[0-9a-f]{7,40}(@.+)?$", raw):
            kind = "commit"
        else:
            kind = "path"
    if kind == "commit":
        sha, _, git_repo = val.partition("@")
        git_repo = str(resolve_repo_path(git_repo, repo)) if git_repo else str(repo or ".")
        top = _git(git_repo, "rev-parse", "--show-toplevel")
        full = _git(git_repo, "rev-parse", "--verify", "--quiet", f"{sha}^{{commit}}")
        if top.returncode or full.returncode:
            raise SimError(3, f"evidence: no commit {sha} in repo {git_repo}")
        return f"commit:{full.stdout.strip()}@{repo_rel(top.stdout.strip(), repo)}"
    if kind == "unit":
        if not shutil.which("systemctl"):
            raise SimError(3, "evidence: systemctl not found, cannot check unit")
        if subprocess.run(["systemctl", "--user", "cat", val], capture_output=True, check=False).returncode:
            raise SimError(3, f"evidence: no user unit {val}")
        return f"unit:{val}"
    if kind == "ledger":
        sf = shutil.which(os.environ.get("SF_BIN", "sf"))
        if sf and subprocess.run([sf, "show", val], capture_output=True, check=False).returncode:
            raise SimError(3, f"evidence: no ledger event {val}")
        return f"ledger:{val}"
    path, _, want = val.partition("@")
    p = resolve_repo_path(path, repo).resolve()
    if not p.is_file():
        raise SimError(3, f"evidence: no file {path}")
    got = sha256_file(p)
    if want and want != got:
        raise SimError(3, f"evidence: {path} sha256 is {got}, not {want}")
    return f"path:{repo_rel(str(p), repo)}@{got}"


def verify_evidence(ev: str, repo: Path | None = None) -> tuple[str, str]:
    """Lint check of stored evidence: (ok|missing|changed|skip, message)."""
    kind, _, val = ev.partition(":")
    if kind == "commit":
        sha, _, git_repo = val.partition("@")
        target = str(resolve_repo_path(git_repo, repo)) if git_repo else str(repo or ".")
        if _git(target, "cat-file", "-e", f"{sha}^{{commit}}").returncode:
            return "missing", f"commit {sha} not found in {git_repo or '.'}"
        return "ok", ""
    if kind == "unit":
        if not shutil.which("systemctl"):
            return "skip", "systemctl not found"
        if subprocess.run(["systemctl", "--user", "cat", val], capture_output=True, check=False).returncode:
            return "missing", f"user unit {val} not found"
        return "ok", ""
    if kind == "ledger":
        sf = shutil.which(os.environ.get("SF_BIN", "sf"))
        if not sf:
            return "skip", "sf not found"
        if subprocess.run([sf, "show", val], capture_output=True, check=False).returncode:
            return "missing", f"ledger event {val} not found"
        return "ok", ""
    if kind == "path":
        path, _, want = val.partition("@")
        p = resolve_repo_path(path, repo)
        if not p.is_file():
            return "missing", f"file {path} not found"
        if want and sha256_file(p) != want:
            return "changed", f"file {path} changed since deploy (sha256 differs)"
        return "ok", ""
    return "missing", f"evidence '{ev}' has no kind (commit:, unit:, path:, ledger:)"


# ---------------------------------------------------------------- lead events (leadwatch log format)

def emit_events(path: Path, items: list[tuple[str, str]], source: str = "sim") -> list[int]:
    """Append numbered lines "seq ts source KIND text" under an flock on <dir>/.lead-events.lock.

    The seq continues from the log's last line, read under the lock. leadwatch (k15-leadwatch) does not
    take this lock and keeps its own seq counter in its state file, so its next line can reuse a seq
    written here (a duplicate number; a cursor reader that already passed it skips the leadwatch line).
    Enable events on the live log only after leadwatch reads the last seq under the same lock.
    """
    path.parent.mkdir(parents=True, exist_ok=True)
    seqs: list[int] = []
    with open(path.parent / ".lead-events.lock", "a") as lk:
        fcntl.flock(lk, fcntl.LOCK_EX)
        try:
            seq = 0
            if path.exists():
                with path.open("rb") as fh:
                    fh.seek(0, os.SEEK_END)
                    size = fh.tell()
                    fh.seek(max(0, size - 65536))
                    for line in reversed(fh.read().decode("utf-8", "replace").splitlines()):
                        m = re.match(r"^(\d+) ", line)
                        if m:
                            seq = int(m.group(1))
                            break
            with path.open("a", encoding="utf-8") as fh:
                for kind, text in items:
                    seq += 1
                    ts = dt.datetime.now().astimezone().isoformat(timespec="seconds")
                    fh.write(f"{seq} {ts} {source} {kind} {one_line(text)[:400]}\n")
                    seqs.append(seq)
        finally:
            fcntl.flock(lk, fcntl.LOCK_UN)
    return seqs


# ---------------------------------------------------------------- commands

def cmd_new(a, wiki: Path) -> int:
    if not ID_RE.match(a.id):
        raise SimError(2, f"id '{a.id}' must match {ID_RE.pattern}")
    es = entries(wiki)
    am = alias_map(es)
    if a.id in am:
        raise SimError(3, f"'{a.id}' is an alias of {am[a.id]}: cite {am[a.id]}")
    cause = one_line(a.root_cause)
    for e in es:
        if e.id == a.id:
            raise SimError(3, f"entry {a.id} exists: add an attempt instead")
        if norm_cause(e.meta.get("root_cause", "")) == norm_cause(cause):
            raise SimError(3, f"identical root cause exists in {e.id}: cite {e.id} (or `sim.py merge`)")
    sim_dir(wiki).mkdir(parents=True, exist_ok=True)
    e = Entry(sim_dir(wiki) / f"{a.id}.md",
              {"id": a.id, "root_cause": cause, "opened": a.opened or dt.date.today().isoformat(), "aliases": ""},
              [one_line(a.note)] if a.note else [], [], 0)
    e.save()
    print(f"new {a.id} -> {home_rel(str(e.path))}")
    return 0


def open_deployed(e: Entry, skip: int = 0) -> list[Attempt]:
    """Deployed attempts with no observation yet (other than attempt `skip`)."""
    return [x for x in e.attempts if x.n != skip and x.head.get("state", "deployed") == "deployed" and x.pending]


def supersede(e: Entry, ns: list[int], by: int, at: str) -> None:
    """Check the one-open-attempt rule and mark the listed attempts observed=superseded."""
    for n in ns:
        x = get_attempt(e, n)
        if x.head.get("state", "deployed") != "deployed" or not x.pending:
            raise SimError(3, f"{e.id} A{n} is not a deployed attempt without an observation: cannot supersede it")
    left = [x.n for x in open_deployed(e, skip=by) if x.n not in ns]
    if left:
        names = " ".join(f"A{n}" for n in left)
        raise SimError(3, f"{e.id} has deployed attempts with no observation ({names}): observe them first "
                          f"(`sim.py observe` or `sim.py observe-due`) or pass --supersedes N for each")
    for n in ns:
        get_attempt(e, n).set("observed", f"{at} | superseded | no-value | superseded by A{by} before its "
                                          f"window was judged | src sim.py")


def cmd_attempt(a, wiki: Path) -> int:
    e = load(wiki, a.id)
    for p in a.predict:
        check_pred(p)
    prov = parse_prov(a.prov)
    window = a.window or DEFAULT_WINDOW
    parse_window(window)
    n = max([x.n for x in e.attempts], default=0) + 1
    recorded = norm_ts(a.recorded) if a.recorded else now_iso()
    extra: list[tuple[str, str]] = [("window", window)]
    if a.proposed:
        if a.evidence:
            raise SimError(2, "--evidence belongs to a deployed attempt: give it to `sim.py deploy`")
        supersede(e, a.supersedes, n, recorded)
        if not a.owner or "|" in a.owner:
            raise SimError(2, "--proposed needs --owner WHO (the lane or role that ships it)")
        due = norm_ts(a.due) if a.due else fmt(to_dt(recorded) + dt.timedelta(days=DUE_DAYS))
        extra += [("owner", one_line(a.owner)), ("due", due)]
    else:
        if a.owner or a.due:
            raise SimError(2, "--owner and --due belong to a --proposed attempt")
        if not a.evidence:
            raise SimError(2, "a deployed attempt needs --evidence (commit:SHA[@REPO] | unit:NAME | path:PATH | "
                              "ledger:ID); record a planned edit with --proposed --owner WHO")
        extra.append(("evidence", canonical_evidence(a.evidence, wiki.parent)))
        supersede(e, a.supersedes, n, recorded)
    flags: list[str] = ["backfilled"] if a.backfilled else []
    head: dict = dict(prov, state="proposed" if a.proposed else "deployed", recorded=recorded, flags=flags)
    fields = [("edit", one_line(a.edit)), ("why", one_line(a.rationale))]
    fields += [("predict", one_line(p)) for p in a.predict]
    fields.append(("observed", PENDING))
    fields += extra
    e.attempts.append(Attempt(n, head, fields))
    e.save()
    print(f"{e.id} A{n} recorded ({head['state']}): predict {' and '.join(a.predict)}")
    if a.ledger:
        return ledger_fact(f"sim.{e.id}.A{n}.predict", " and ".join(one_line(p) for p in a.predict),
                           home_rel(str(e.path)), f"sim/{e.id}")
    return 0


def get_attempt(e: Entry, n: int) -> Attempt:
    for x in e.attempts:
        if x.n == n:
            return x
    raise SimError(2, f"{e.id} has no attempt A{n}")


def cmd_deploy(a, wiki: Path) -> int:
    e = load(wiki, a.id)
    x = get_attempt(e, a.n)
    if x.head.get("state") != "proposed":
        raise SimError(3, f"{e.id} A{a.n} is already {x.head.get('state')}")
    if a.window:
        parse_window(a.window)
    ev = canonical_evidence(a.evidence, wiki.parent)
    at = norm_ts(a.at) if a.at else now_iso()
    supersede(e, a.supersedes, a.n, at)
    x.head["state"] = "deployed"
    x.head["deployed_at"] = at
    x.set("window", a.window or x.get("window") or DEFAULT_WINDOW)
    x.set("evidence", ev)
    e.save()
    print(f"{e.id} A{a.n} deployed at {x.head['deployed_at']} (evidence {ev})")
    return 0


def judge(preds: list[str], values: list[str]) -> tuple[str, list[str]]:
    """Map the metric values to the predictions and return (met|missed|unknown, ['name=value', ...])."""
    parsed = [check_pred(p) for p in preds]
    named: dict[str, str] = {}
    bare: list[str] = []
    for v in values:
        if "=" in v:
            k, val = v.split("=", 1)
            named[k.strip()] = val.strip()
        else:
            bare.append(v.strip())
    if bare:
        if len(parsed) != 1 or named:
            raise SimError(2, "with more than one prediction, give each value as name=V")
        named[parsed[0][0]] = bare[0]
    shown = [f"{k}={v}" for k, v in named.items()]
    results = []
    for metric, op, want in parsed:
        if metric not in named:
            results.append(None)
            continue
        try:
            results.append(OPS[op](float(named[metric]), want))
        except ValueError:
            results.append(None)
    if any(r is False for r in results):
        return "missed", shown
    if results and all(r is True for r in results):
        return "met", shown
    return "unknown", shown


def cmd_observe(a, wiki: Path) -> int:
    e = load(wiki, a.id)
    x = get_attempt(e, a.n)
    if x.head.get("state") == "proposed":
        raise SimError(3, f"{e.id} A{a.n} is proposed, not deployed: run `sim.py deploy {e.id} {a.n}` first")
    if not x.pending and not a.force:
        raise SimError(3, f"{e.id} A{a.n} already has an observation (pass --force to replace it)")
    verdict, shown = judge(x.all("predict"), a.metric_value)
    if a.met:
        verdict = {"yes": "met", "no": "missed", "unknown": "unknown"}[a.met]
    at = norm_ts(a.at) if a.at else now_iso()
    src = repo_rel(a.source, wiki.parent)
    x.set("observed", " | ".join([at, verdict, " ".join(shown) or "no-value", one_line(a.observed), f"src {src}"]))
    e.save()
    print(f"{e.id} A{a.n} observed: {verdict} ({' '.join(shown)}); status now {e.status()}")
    if a.ledger:
        return ledger_fact(f"sim.{e.id}.A{a.n}.observed", f"{verdict} {' '.join(shown)}".strip(), src, f"sim/{e.id}")
    return 0


def proposed_due(x: Attempt) -> dt.datetime | None:
    try:
        return to_dt(x.get("due")) if x.get("due") else to_dt(x.head.get("recorded", "")) + dt.timedelta(days=DUE_DAYS)
    except ValueError:
        return None


def measure(x: Attempt, reg: dict, start: dt.datetime, end: dt.datetime, repo: Path | None = None) -> tuple[str, list[str], str, str]:
    """Run the collectors of every prediction of x over [start, end].
    Returns (ok|nocollector|nodata|nocover|error, ['name=value', ...], detail, source argv)."""
    vals: list[str] = []
    srcs: list[str] = []
    for p in x.all("predict"):
        metric = check_pred(p)[0]
        spec = reg.get(metric)
        if not isinstance(spec, dict) or not spec.get("collector") or collector_problem(spec, repo):
            why = (spec or {}).get("reason") if isinstance(spec, dict) else "not in sim/metrics.json"
            return "nocollector", [], f"{metric}: {why or collector_problem(spec, repo) or 'no collector'}", ""
    for p in x.all("predict"):
        metric = check_pred(p)[0]
        argv = reg[metric]["collector"]
        srcs.append(" ".join(repo_rel(v, repo) if v.startswith(("~", "/")) else v for v in argv))
        kind, out = run_collector(argv, start.isoformat(timespec="minutes"), end.isoformat(timespec="minutes"), repo)
        if kind != "ok":
            return kind, [], f"{metric}: {out}", "; ".join(dict.fromkeys(srcs))
        vals.append(f"{metric}={out}")
    return "ok", vals, "", "; ".join(dict.fromkeys(srcs))


def cmd_observe_due(a, wiki: Path) -> int:
    now = to_dt(a.now) if a.now else dt.datetime.now().replace(second=0, microsecond=0)
    reg = load_registry(wiki) or {}
    ev_path = a.events or os.environ.get("SIM_EVENTS") or ""
    ev_path = Path(ev_path).expanduser() if ev_path else None
    state_p = ev_path.with_name(ev_path.name + ".sim-state.json") if ev_path else None
    try:
        stale_seen = set(json.loads(state_p.read_text())) if state_p and state_p.exists() else set()
    except (OSError, json.JSONDecodeError):
        stale_seen = set()
    c = dict.fromkeys(("deployed", "due", "met", "missed", "unknown", "rechecked", "waiting", "nocollector",
                       "nodata", "nocover", "error", "overdue", "abandoned"), 0)
    events: list[tuple[str, str]] = []
    facts: list[tuple[str, str, str, str]] = []
    report: list[str] = []
    stamp = fmt(now)
    if a.ledger and not a.dry_run and not os.environ.get("SF_ROLE"):
        raise SimError(2, "--ledger needs SF_ROLE (the fact writer is lead) and SF_ACTOR set")
    for e in entries(wiki):
        changed = False
        judged = [x for x in e.attempts if x.final in ("met", "missed")]
        latest_judged = judged[-1] if judged else None
        for x in e.attempts:
            tag = f"{e.id} A{x.n}"
            state = x.head.get("state", "deployed")
            if state == "proposed":
                due = proposed_due(x)
                if due and now > due + dt.timedelta(days=ABANDON_DAYS):
                    c["abandoned"] += 1
                    owner = x.get("owner") or "no owner"
                    x.head["state"] = "abandoned"
                    x.set("observed", f"{stamp} | abandoned | no-value | proposed and not deployed by due+"
                                      f"{ABANDON_DAYS}d (due {fmt(due)}, owner {owner}) | src sim.py observe-due")
                    report.append(f"  abandoned {tag} (due {fmt(due)}, owner {owner})")
                    changed = True
                elif due and now > due:
                    c["overdue"] += 1
                    report.append(f"  overdue proposed {tag} (due {fmt(due)}, owner {x.get('owner') or 'none'})")
                    if f"{tag} due" not in stale_seen:
                        stale_seen.add(f"{tag} due")
                        events.append(("STALE-PREDICTION", (f"{tag} proposed, due {fmt(due)} passed "
                                       f"(owner {x.get('owner') or 'none'}): deploy it or let it expire")))
                continue
            if state != "deployed":
                continue
            recheck = (not x.pending and x is latest_judged and x.final == "met")
            if x.pending:
                c["deployed"] += 1
                try:
                    start = to_dt(x.start)
                except ValueError:
                    c["error"] += 1
                    report.append(f"  error {tag}: bad start time '{x.start}'")
                    continue
            elif recheck:
                try:
                    start = to_dt(x.last_window_end)
                except ValueError:
                    continue
            else:
                continue
            end = start + x.window
            if end > now:
                c["waiting"] += x.pending
                continue
            c["due"] += 1
            kind, vals, detail, src = measure(x, reg, start, end, wiki.parent)
            span = f"window {fmt(start)}..{fmt(end)}"
            if (kind == "nodata" or (kind == "nocover" and recheck)) and now >= end + x.window:
                metrics = [check_pred(p)[0] for p in x.all("predict")]
                kind, vals = "ok", [f"{m}=nodata" for m in metrics]
                src = f"{src} (no data for a full window after the window: {detail})"
            if kind != "ok":
                c[kind] += 1
                report.append(f"  {kind} {tag}{' recheck' if recheck else ''}: {detail}")
                if kind != "error" and x.pending and f"{tag} {kind}" not in stale_seen:
                    stale_seen.add(f"{tag} {kind}")
                    what = {"nocollector": "no collector", "nodata": "no data", "nocover": "source does not cover it"}
                    events.append(("STALE-PREDICTION", (f"{tag} {' and '.join(x.all('predict'))}: {span} passed, "
                                   f"{what[kind]} ({detail})")))
                continue
            verdict, shown = judge(x.all("predict"), vals)
            if x.pending:
                c[verdict] += 1
                x.set("observed", " | ".join([stamp, verdict, " ".join(shown), f"auto observe-due {span}",
                                              f"src {src}"]))
                key = "observed"
            else:
                c["rechecked"] += 1
                streak = x.streak + 1 if verdict == "met" else 0
                x.set("recheck", " | ".join([stamp, verdict, " ".join(shown), span, f"streak={streak}",
                                             f"src {src}"]))
                key = "recheck"
            changed = True
            report.append(f"  {verdict} {tag}{' recheck' if recheck else ''}: {' '.join(shown)} ({span})")
            if verdict in ("met", "missed"):
                events.append(("MET" if verdict == "met" else "MISSED",
                               (f"{tag} {' and '.join(x.all('predict'))}: {' '.join(shown)} {span}"
                                f"{' recheck' if recheck else ''}; status {e.status()}")))
            facts.append((f"sim.{e.id}.A{x.n}.{key}", f"{verdict} {' '.join(shown)}".strip(),
                          home_rel(str(e.path)), f"sim/{e.id}"))
        if changed and not a.dry_run:
            e.save()
    dry = " (dry run: nothing written)" if a.dry_run else ""
    for line in report:
        print(line)
    print(f"observe-due {stamp}{dry}: {c['deployed']} deployed pending, {c['due']} windows due, observed "
          f"{c['met'] + c['missed'] + c['unknown']} (met {c['met']}, missed {c['missed']}, unknown {c['unknown']}), "
          f"rechecked {c['rechecked']}, waiting {c['waiting']}, no collector {c['nocollector']}, no data {c['nodata']}, "
          f"no coverage {c['nocover']}, "
          f"errors {c['error']}, proposed overdue {c['overdue']}, abandoned {c['abandoned']}, "
          f"events {len(events) if ev_path else 'off'}")
    if a.dry_run:
        return 0
    if facts or c["abandoned"]:
        (wiki / "SIM.md").write_text(render_index(wiki), encoding="utf-8")
    if ev_path and events:
        emit_events(ev_path, events)
    if state_p and ev_path:
        state_p.write_text(json.dumps(sorted(stale_seen)), encoding="utf-8")
    rc = 0
    if a.ledger:
        for f in facts:
            rc = ledger_fact(*f) or rc
    return rc


def cmd_merge(a, wiki: Path) -> int:
    src, dst = load(wiki, a.src), load(wiki, a.dst)
    if src.id == dst.id:
        raise SimError(3, "an entry cannot merge into itself")
    n = max([x.n for x in dst.attempts], default=0)
    for x in src.attempts:
        n += 1
        x.fields.append(("merged_from", f"{src.id}/A{x.n}"))
        x.n = n
        dst.attempts.append(x)
    aliases = dst.aliases + [src.id] + src.aliases
    dst.meta["aliases"] = ", ".join(dict.fromkeys(aliases))
    dst.notes.append(f"Merged {src.id} ({now_iso()}): its root cause was \"{src.meta.get('root_cause', '')}\".")
    dst.notes += [ln for ln in src.notes if ln.strip()]
    dst.save()
    src.path.unlink()
    print(f"merged {src.id} into {dst.id}: {len(src.attempts)} attempts kept, alias recorded")
    return 0


def audits(wiki: Path) -> list[tuple[str, str]]:
    p = sim_dir(wiki) / "AUDITS.tsv"
    if not p.exists():
        return []
    rows = []
    for line in p.read_text(encoding="utf-8").splitlines()[1:]:
        cols = line.split("\t")
        if len(cols) >= 2:
            rows.append((cols[0], cols[1]))
    return rows


def cmd_audit(a, wiki: Path) -> int:
    p = sim_dir(wiki) / "AUDITS.tsv"
    sim_dir(wiki).mkdir(parents=True, exist_ok=True)
    if not p.exists():
        p.write_text("audit\tclosed_at\n", encoding="utf-8")
    if any(name == a.name for name, _ in audits(wiki)):
        raise SimError(3, f"audit {a.name} is already recorded")
    at = norm_ts(a.at) if a.at else now_iso()
    with p.open("a", encoding="utf-8") as fh:
        fh.write(f"{a.name}\t{at}\n")
    print(f"audit {a.name} closed at {at}: every older deployed attempt must now have an observation")
    return 0


def summary_row(e: Entry) -> str:
    last = e.attempts[-1] if e.attempts else None
    pend = sum(1 for x in e.attempts if x.pending)
    if last:
        tail = f"A{last.n} {last.head.get('date', '')} {last.head.get('state', '')}: {' and '.join(last.all('predict'))}"
        if not last.pending:
            tail += f", {last.final}" + (f" x{last.streak}" if last.final == "met" else "")
    else:
        tail = "none"
    return (f"| [{e.id}](sim/{e.id}.md) | {e.status()} | {len(e.attempts)} | {pend} | {tail} | "
            f"{e.meta.get('root_cause', '')} |")


def render_index(wiki: Path) -> str:
    es = entries(wiki)
    counts = {s: sum(1 for e in es if e.status() == s) for s in ("open", "regressed", "fixed")}
    out = ["# SIM: self-improvement memory", "",
           "Generated by `sim.py index`. Do not edit by hand. Read all of this file: the table, then the full record.",
           "Cite an id in every new brief, upgrade or audit finding. Write a prediction before you deploy a change.", "",
           f"Entries {len(es)}: open {counts['open']}, regressed {counts['regressed']}, fixed {counts['fixed']}.", "",
           "| id | status | attempts | pending | last attempt | root cause |", "|---|---|---|---|---|---|"]
    order = {"regressed": 0, "open": 1, "fixed": 2}
    es_sorted = sorted(es, key=lambda e: (order[e.status()], e.id))
    out += [summary_row(e) for e in es_sorted]
    out += ["", "## Full record", ""]
    for e in es_sorted:
        out.append(f"### {e.id} ({e.status()})")
        out.append(f"Root cause: {e.meta.get('root_cause', '')}")
        if e.aliases:
            out.append(f"Aliases: {', '.join(e.aliases)}")
        out += [ln for ln in e.notes if ln.strip()]
        for x in e.attempts:
            r = x.render()
            out.append("##" + r[0])   # "#### A<n> | ..." under the entry heading
            out += r[1:]
        out.append("")
    return "\n".join(out).rstrip("\n") + "\n"


def cmd_index(a, wiki: Path) -> int:
    (wiki / "SIM.md").write_text(render_index(wiki), encoding="utf-8")
    print(f"wrote {home_rel(str(wiki / 'SIM.md'))} ({len(entries(wiki))} entries)")
    return 0


def lint(wiki: Path, max_days: int = 7, today: dt.datetime | None = None) -> tuple[list[str], list[str]]:
    """Return (failures, warnings). Used by `sim.py lint` and by the wiki lint."""
    fails: list[str] = []
    warns: list[str] = []
    d = sim_dir(wiki)
    if not d.is_dir():
        return fails, warns
    es = entries(wiki)
    today = today or dt.datetime.now()
    closed = audits(wiki)
    seen: dict[str, str] = {}
    ids = {e.id for e in es}
    try:
        reg = load_registry(wiki)
    except SimError as err:
        fails.append(str(err))
        reg = {}
    if reg is None:
        if es:
            warns.append("no sim/metrics.json: observe-due cannot measure any prediction")
    else:
        for name, spec in sorted(reg.items()):
            prob = collector_problem(spec, wiki.parent)
            if prob:
                fails.append(f"sim/metrics.json {name}: {prob}")
    used_null: dict[str, int] = {}
    legacy_no_ev: list[str] = []
    legacy_no_owner: list[str] = []
    for e in es:
        rel = f"sim/{e.path.name}"
        if e.meta.get("id") != e.path.stem:
            fails.append(f"{rel}: front matter id '{e.meta.get('id')}' differs from the file name")
        if not e.meta.get("root_cause"):
            fails.append(f"{rel}: no root_cause")
        key = norm_cause(e.meta.get("root_cause", ""))
        if key and key in seen:
            fails.append(f"{rel}: same root cause as sim/{seen[key]}.md: merge them (`sim.py merge {e.id} {seen[key]}`)")
        seen.setdefault(key, e.id)
        for al in e.aliases:
            if al in ids:
                fails.append(f"{rel}: alias {al} still has its own file: merge it")
        if e.nlines > MAX_LINES:
            fails.append(f"{rel}: {e.nlines} lines (max {MAX_LINES}): shorten the notes or split the root cause")
        text = e.path.read_text(encoding="utf-8")
        for i, line in enumerate(text.splitlines(), 1):
            if DASHES.search(line):
                fails.append(f"{rel}:{i}: em or en dash")
            if EMAIL.search(line):
                fails.append(f"{rel}:{i}: email address")
            if HOME_ABS.search(line):
                fails.append(f"{rel}:{i}: absolute home path (write ~/)")
        nums = [x.n for x in e.attempts]
        if nums != list(range(1, len(nums) + 1)):
            fails.append(f"{rel}: attempt numbers {nums} are not 1..{len(nums)}")
        for x in e.attempts:
            tag = f"{rel} A{x.n}"
            preds = x.all("predict")
            if not preds:
                fails.append(f"{tag}: no prediction (write it before you deploy)")
            for p in preds:
                m = PRED_RE.match(p)
                if not m:
                    fails.append(f"{tag}: prediction '{p}' is not 'metric op value'")
                elif reg is None:
                    if m.group(1) not in METRICS:
                        warns.append(f"{tag}: metric '{m.group(1)}' is not in the known list")
                elif m.group(1) not in reg:
                    fails.append(f"{tag}: metric '{m.group(1)}' is not in sim/metrics.json (add a collector, "
                                 f"or null with a reason)")
                elif isinstance(reg[m.group(1)], dict) and reg[m.group(1)].get("collector") is None \
                        and x.head.get("state", "deployed") != "abandoned" and (x.pending or x is e.attempts[-1]):
                    used_null[m.group(1)] = used_null.get(m.group(1), 0) + 1
            for k in ("date", "audit", "lane", "model", "recorded"):
                if not x.head.get(k):
                    fails.append(f"{tag}: provenance field '{k}' is empty")
            if not x.get("edit") or not x.get("why"):
                fails.append(f"{tag}: edit or rationale (why) is empty")
            state = x.head.get("state", "deployed")
            if state not in STATES:
                fails.append(f"{tag}: state '{state}' is not one of {', '.join(STATES)}")
            if x.get("window"):
                try:
                    parse_window(x.get("window"))
                except SimError as err:
                    fails.append(f"{tag}: {err}")
            if state == "proposed" and not x.pending:
                fails.append(f"{tag}: proposed attempt has an observation (deploy it first)")
            if state == "abandoned" and x.pending:
                fails.append(f"{tag}: abandoned attempt has no closing observation")
            if state == "proposed":
                if not x.get("owner"):
                    (fails.append(f"{tag}: proposed attempt has no owner") if x.new_format
                     else legacy_no_owner.append(f"{e.id}/A{x.n}"))
                due = proposed_due(x)
                if due is None:
                    fails.append(f"{tag}: bad due time '{x.get('due')}'")
                elif today > due:
                    warns.append(f"{tag}: proposed, due {fmt(due)} passed (owner {x.get('owner') or 'none'}): "
                                 f"deploy it, or observe-due closes it as abandoned after {fmt(due + dt.timedelta(days=ABANDON_DAYS))}")
            if state == "deployed":
                ev = x.get("evidence")
                if not ev:
                    (fails.append(f"{tag}: deployed with no evidence (`sim.py deploy --evidence`)") if x.new_format
                     else legacy_no_ev.append(f"{e.id}/A{x.n}"))
                else:
                    st, msg = verify_evidence(ev, wiki.parent)
                    if st == "missing":
                        fails.append(f"{tag}: evidence not found: {msg}")
                    elif st == "changed":
                        warns.append(f"{tag}: {msg}")
            if state != "deployed" or not x.pending:
                continue
            since = x.head.get("deployed_at") or x.head.get("recorded", "")
            for name, at in closed:
                if name != x.head.get("audit") and at > since:
                    fails.append(f"{tag}: audit {name} closed at {at} with no observation (`sim.py observe {e.id} {x.n}`)")
                    break
            try:
                age = (today - dt.datetime.fromisoformat(since)).days
            except ValueError:
                fails.append(f"{tag}: bad recorded time '{since}'")
                continue
            if age > max_days:
                fails.append(f"{tag}: deployed {age} days ago with no observation (max {max_days})")
    for name, n in sorted(used_null.items()):
        why = reg.get(name, {}).get("reason", "") if isinstance(reg, dict) else ""
        warns.append(f"metric '{name}' has no collector ({n} open attempts cannot be observed automatically): {why}")
    if legacy_no_ev:
        warns.append(f"{len(legacy_no_ev)} deployed attempts from before the evidence rule have no evidence "
                     f"(grandfathered): {' '.join(legacy_no_ev)}")
    if legacy_no_owner:
        warns.append(f"{len(legacy_no_owner)} proposed attempts from before the expiry rule have no owner "
                     f"(due = recorded + {DUE_DAYS} days): {' '.join(legacy_no_owner)}")
    idx = wiki / "SIM.md"
    if es and (not idx.exists() or idx.read_text(encoding="utf-8") != render_index(wiki)):
        fails.append("SIM.md is missing or out of date: run `sim.py index`")
    return fails, warns


def cmd_lint(a, wiki: Path) -> int:
    fails, warns = lint(wiki, a.max_days)
    for w in warns:
        print(f"warn: {w}")
    for f in fails:
        print(f"FAIL: {f}")
    print(f"SIM lint: {len(entries(wiki))} entries, {len(fails)} failures, {len(warns)} warnings -> "
          + ("FAIL" if fails else "PASS"))
    return 1 if fails else 0


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="sim.py", description=__doc__.split("\n")[0])
    ap.add_argument("--wiki", help="the llm-wiki/ folder")
    sp = ap.add_subparsers(dest="cmd", required=True)
    s = sp.add_parser("new")
    s.add_argument("id")
    s.add_argument("--root-cause", required=True)
    s.add_argument("--note")
    s.add_argument("--opened", help="YYYY-MM-DD (default today)")
    s.set_defaults(f=cmd_new)
    s = sp.add_parser("attempt")
    s.add_argument("id")
    s.add_argument("--edit", required=True)
    s.add_argument("--rationale", required=True)
    s.add_argument("--predict", action="append", required=True)
    s.add_argument("--prov", required=True, help="date,audit,lane,model")
    s.add_argument("--proposed", action="store_true", help="chosen but not deployed yet (needs --owner)")
    s.add_argument("--owner", help="proposed: who ships it")
    s.add_argument("--due", help="proposed: ISO due time (default recorded + 3 days)")
    s.add_argument("--evidence", help="deployed: commit:SHA[@REPO] | unit:NAME | path:PATH[@SHA256] | ledger:ID")
    s.add_argument("--window", help=f"observation window, for example 6h or 2d (default {DEFAULT_WINDOW})")
    s.add_argument("--supersedes", type=int, action="append", default=[],
                   help="close older deployed attempt N with no observation as superseded")
    s.add_argument("--backfilled", action="store_true", help="the prediction was written after the change shipped")
    s.add_argument("--recorded", help="ISO time (default now)")
    s.add_argument("--ledger", action="store_true", help="also write an sf fact event")
    s.set_defaults(f=cmd_attempt)
    s = sp.add_parser("deploy")
    s.add_argument("id")
    s.add_argument("n", type=int)
    s.add_argument("--at")
    s.add_argument("--evidence", required=True,
                   help="commit:SHA[@REPO] | unit:NAME | path:PATH[@SHA256] | ledger:ID")
    s.add_argument("--window", help=f"observation window (default {DEFAULT_WINDOW})")
    s.add_argument("--supersedes", type=int, action="append", default=[])
    s.set_defaults(f=cmd_deploy)
    s = sp.add_parser("observe")
    s.add_argument("id")
    s.add_argument("n", type=int)
    s.add_argument("--observed", required=True)
    s.add_argument("--metric-value", action="append", default=[])
    s.add_argument("--source", required=True)
    s.add_argument("--met", choices=("yes", "no", "unknown"))
    s.add_argument("--at")
    s.add_argument("--force", action="store_true")
    s.add_argument("--ledger", action="store_true")
    s.set_defaults(f=cmd_observe)
    s = sp.add_parser("observe-due")
    s.add_argument("--now", help="ISO time to judge windows against (default now)")
    s.add_argument("--dry-run", action="store_true", help="run collectors, write nothing")
    s.add_argument("--ledger", action="store_true")
    s.add_argument("--events", help="append MET/MISSED/STALE-PREDICTION to this log (default $SIM_EVENTS; off)")
    s.set_defaults(f=cmd_observe_due)
    s = sp.add_parser("merge")
    s.add_argument("src")
    s.add_argument("dst")
    s.set_defaults(f=cmd_merge)
    s = sp.add_parser("audit")
    s.add_argument("name")
    s.add_argument("--at")
    s.set_defaults(f=cmd_audit)
    s = sp.add_parser("index")
    s.set_defaults(f=cmd_index)
    s = sp.add_parser("lint")
    s.add_argument("--max-days", type=int, default=7)
    s.set_defaults(f=cmd_lint)
    return ap


def main(argv: list[str] | None = None) -> int:
    a = build_parser().parse_args(argv)
    try:
        wiki = find_wiki(a.wiki)
        return a.f(a, wiki)
    except SimError as e:
        print(f"sim.py: {e}", file=sys.stderr)
        return e.code


if __name__ == "__main__":
    sys.exit(main())
