namespace DbosImpl

-- Checked by openspec/changes/dbos-sqlite/extract.mjs
-- c3654fb00ee5acf065d596abb7da87f48fb9c3bef48bf24f2c631ffca9cfb790 libs/dbos/adapter.mbt
-- de56f294bb82ec65d2914c46d54ab3029e1948486b067c89c6beb37d1f886519 libs/dbos/proofs/decision.mbt
-- 414e17a68b2b4e5b1d6acfb1c1220863cb708fd8fe1b978dd4ace3be09047617 libs/dbos/cmd/main.mbt
-- 104d6631bb13b6e70ae79349b7c1149cd39c390c61b048153b44d57fa81c112e libs/dbos/host/main.go
-- 76ce13d8b3e1b1171697e7dacb70f3420bbe394f5fb2cadd21e9b95f0bc606cb libs/dbos/host/go.mod
-- 5b8634faae74143cce812575fac93cd51caefb5cb0e0a2dec6bb6b55cdc73beb libs/dbos/host/go.sum
-- 2592fd6f453915abf46bf885b4d7bb1dee317cd7c4542ce903ffddd6c462f575 libs/dbos/host/agenda/main.go
-- 4f34501a244d7503fccb4d491a2dfc08b687cad848b9b440a4c94ae968a340f1 libs/dbos/host/agenda/state.go
-- 7c8c1c24c497a312f9e70e2a0b223a025f69ef850a4f56cf96412aff416ff13c libs/dbos/host/agenda/workflows.go
-- cd93a678009fe503e10ce90b1324a24c6c96671e79939172b4a89b5b62b662c3 libs/dbos/agenda-transfer.sh
-- e8637abd93e8ae8071003b5ecf3e7e630d27d5679f57c039e4bc523e7dd8523a libs/dbos/switch.sh
-- f3f6255e9c3dfaebed44d19270cc9946e36bb7559e3dbd4131e96104976d7c33 plugins/library-adapters/dbos.adapter.json
-- 1c0f231acab3ec7f0553235358f2f30c4163b78ccef7f4dc32598d3cda89ac2c skills/dbos/SKILL.md
def directory := "dbos"
def file := "workflows.sqlite"
def program := "./bin/selune"
def skill := "dbos"
def enabled := true
def recovery := "herdr-lanes"
def advisory := true
def gate := false
def untrusted := true
def cpu := 2
def gpu := 1
def period := 5
def batch := 12
def legacyMode := "ro"
def betaMode := "ro"
-- End of extracted inputs

-- The planner's lexical checks, DBOS journal reads and OS calls are inputs
-- to these decisions. Keys are split into colon-free fields by lookup.
def accepts (op suite key rev : Bool) := if suite && key && rev then op else false

theorem grammar (op suite key rev : Bool) (bad : op = false ∨ suite = false ∨ key = false ∨ rev = false) :
    ¬ (accepts op suite key rev = true) := by
  simp [accepts] at *
  grind

inductive Request where | test | verify | snapshot
def steps : Request → List String
  | .test => ["test"]
  | .verify => ["test", "prove"]
  | .snapshot => ["dreamscape"]

inductive Effect where
  | print (id : String) (ordered : List String)
  | openStore (path : List String)
  | launch | retrieve | reject | alert | prompt | reserve | acknowledge
  | reuse (code : Int) | execute (name : String)
  | stop | sync | removeOverride | restoreCli | reload | start | check
  deriving DecidableEq

def dispatch (offline : Bool) (id : String) (kind : Request) (root : List String) :=
  if offline then [Effect.print id (steps kind)] else [.openStore (root ++ [directory, file]), .launch]

def printed (id : String) (kind : Request) (trace : List Effect) : Prop :=
  match kind with
  | .test => trace = [.print id ["test"]]
  | .verify => trace = [.print id ["test","prove"]]
  | .snapshot => trace = [.print id ["dreamscape"]]

theorem offline (id : String) (kind : Request) (root : List String) :
    printed id kind (dispatch true id kind root) := by
  cases kind <;> rfl

def identity (rev op suite key : String) := ["selune", "v1", rev, op, suite, key]

theorem binding (rev next op suite key other : String) (change : rev ≠ next ∨ key ≠ other) :
    identity rev op suite key ≠ identity next op suite other := by
  simp [identity]
  grind

theorem storage (root : List String) (id : String) (kind : Request) :
    Effect.openStore (root ++ ["dbos", "workflows.sqlite"]) ∈ dispatch false id kind root := by
  simp [dispatch, directory, file]

def acquire (busy failed : Bool) : List Effect :=
  if busy || failed then [.reject] else [.launch]

theorem exclusive (busy failed : Bool) (held : busy = true) :
    ¬ (Effect.launch ∈ acquire busy failed) := by
  simp [held, acquire]

-- The status operation records raw JSON only in the workflow result.
structure Snapshot where
  json : String
  authority : List Nat
  knowledge : List Nat
def record (ok : Bool) (json : String) (a k : List Nat) : Option Snapshot :=
  if ok then some ⟨json,a,k⟩ else none

theorem snapshot (ok : Bool) (json : String) (a k : List Nat) :
    (record ok json a k).map (fun s => (s.json, s.authority, s.knowledge)) = (if ok then some (json,a,k) else none) := by
  cases ok <;> rfl

def lookup (known : Bool) : List Effect :=
  if known then [.retrieve] else [.retrieve, .reject]

theorem missing (known : Bool) (absent : known = false) :
    ¬ (Effect.reject ∉ lookup known ∨ Effect.launch ∈ lookup known) := by
  simp [absent, lookup]

-- A failing final step permits a proper prefix, never a divergent one.
def validate (id stored : String) (plan actual : List String) (prior passed : Bool) : Bool :=
  decide (stored = id ∧ actual ≠ [] ∧ plan.take actual.length = actual ∧
    actual.length ≤ plan.length ∧ prior = true ∧ (passed = true → actual.length = plan.length))

theorem receipt (id stored : String) (plan actual : List String) (prior passed : Bool) (mismatch : id ≠ stored ∨ actual ≠ plan.take actual.length ∨ (passed = true ∧ actual ≠ plan) ∨ prior = false) :
    ¬ (validate id stored plan actual prior passed = true) := by
  intro h
  obtain ⟨rfl, _, eq, _, hp, len⟩ := of_decide_eq_true h
  rcases mismatch with h | h | ⟨ok,h⟩ | h
  · exact h rfl
  · exact h eq.symm
  · exact h (by simpa [len ok] using eq.symm)
  · simp [hp] at h

def commit (rev before after : String) := decide (rev = before) && decide (rev = after)

theorem drift (rev before after : String) (changed : before ≠ after) :
    ¬ (commit rev before after = true) := by
  simp [commit]
  grind

def discover (names : List String) :=
  if enabled then (skill,recovery) :: names.map (fun n => (n,"")) else names.map (fun n => (n,""))

theorem registered (names : List String) :
    ("dbos","herdr-lanes") ∈ discover names := by
  exact List.Mem.head _

def safePath (absolute link delimiters : Bool) :=
  if !absolute || delimiters then false else !link

theorem path (absolute link delimiters : Bool) (unsafePath : absolute = false ∨ link = true) :
    ¬ (safePath absolute link delimiters = true) := by
  rcases unsafePath with h|h <;> simp [safePath,h]

inductive Status where | pending | enqueued | delayed | success | cancelled | error deriving DecidableEq
def verdict (s : Status) (passed : Bool) : String × Nat :=
  match s with
  | .success => if passed then ("passed",0) else ("failed",1)
  | .cancelled => ("cancelled",1)
  | .error => ("tool-error",1)
  | _ => ("unknown",1)

theorem incomplete (s : Status) (passed : Bool) (active : s = Status.pending ∨ s = Status.enqueued ∨ s = Status.delayed) :
    (verdict s passed).1 = "unknown" ∧ (verdict s passed).2 ≠ 0 := by
  rcases active with h|h|h <;> subst s <;> simp [verdict]

-- Ordered DBOS RunAsStep calls. A journal hit never invokes the command.
def replay : List Int → List String → List Effect
  | _, [] => []
  | [], j::js => .execute j :: replay [] js
  | c::cs, _::js => .reuse c :: replay cs js

def resume (rc : Int) :=
  if rc = 0 then replay [rc] (steps .verify) else replay [rc] ["test"]

theorem verification (rc : Int) :
    resume rc = [Effect.reuse rc] ++ (if rc = 0 then [Effect.execute "prove"] else []) := by
  by_cases h : rc = 0 <;> simp [resume, h, steps, replay]

def argv (lib : String) (release : Bool) :=
  [program, "test", lib] ++ (if release then ["--","--release"] else [])

theorem invocation (lib : String) (release : Bool) :
    argv lib release = (if release then ["./bin/selune", "test", lib, "--", "--release"] else ["./bin/selune", "test", lib]) := by
  cases release <;> rfl

def authoritative (reference : Bool) (existing : Bool) :=
  if reference && gate && !advisory && !untrusted then true else existing

theorem advisoryOnly (reference existing : Bool) :
    authoritative reference existing = true ↔ existing = true := by
  cases reference <;> simp [authoritative,gate]

inductive Slot where | watch | tick | skip deriving DecidableEq
def slot (m : Nat) : Slot :=
  if m < 60 ∧ m % 5 = 0 then .watch else if m = 7 ∨ m = 27 ∨ m = 47 then .tick else .skip

theorem watch (m : Nat) :
    slot m = Slot.watch ↔ m < 60 ∧ m % 5 = 0 := by
  unfold slot
  split
  · simp_all <;> omega
  · split <;> simp_all <;> omega

theorem tick (m : Nat) :
    slot m = Slot.tick ↔ m = 7 ∨ m = 27 ∨ m = 47 := by
  unfold slot
  split
  · simp_all <;> omega
  · split <;> simp_all <;> omega

def route (expected : String) (lead : Option String) : List Effect :=
  if lead = some expected then [.reserve,.prompt,.acknowledge] else [.alert,.reject]

theorem wrongLead (expected : String) (lead : Option String) (wrong : lead ≠ some expected) :
    ¬ (Effect.prompt ∈ route expected lead ∨ Effect.alert ∉ route expected lead) := by
  simp [route,wrong]

def deliver (expected : String) (lead : Option String) (sent claimed : Bool) : List Effect :=
  if sent then [] else if claimed then [.alert] else route expected lead

theorem unique (expected : String) (lead : Option String) (sent claimed : Bool) (recorded : sent = true ∨ claimed = true) :
    Effect.prompt ∉ deliver expected lead sent claimed := by
  rcases recorded with h|h <;> simp [deliver,h]

abbrev Cursors := List String × List (String × Nat)
def persist (old : Cursors) (seen : List String) (offsets : List (String × Nat)) (acks : List Bool) :=
  if acks.all id then (seen ++ old.1, offsets) else old

theorem cursor (old : Cursors) (seen : List String) (offsets : List (String × Nat)) (acks : List Bool) :
    persist old seen offsets acks = (if false ∈ acks then old else (seen ++ old.1, offsets)) := by
  by_cases h : false ∈ acks
  · simp [persist,h,List.all_eq_true]
  · have ha : acks.all id = true := by
      simp only [List.all_eq_true]
      intro b hb
      cases b <;> simp_all
    simp [persist,h,ha]

def poll (now : Nat) (action flagged due : Bool) :=
  (now + period, if action && !flagged then 2 else if due then 1 else 0)

theorem lifecycle (now : Nat) (action flagged due : Bool) :
    (poll now action flagged due).1 - now = 5 ∧ ((poll now action flagged due).2 = 2 ↔ action = true ∧ flagged = false) ∧ ((poll now action flagged due).2 = 1 ↔ due = true ∧ ¬ (action = true ∧ flagged = false)) := by
  cases action <;> cases flagged <;> cases due <;> simp [poll,period]

def closed (entries : List String) (item : String) := entries.any (fun token => decide (token = item))

theorem done (entries : List String) (target item : String) :
    closed (target :: entries) item = true ↔ target = item ∨ closed entries item = true := by
  simp [closed]

def capacity (isGPU : Bool) := if isGPU then gpu else cpu
def admit (isGPU : Bool) (running : Nat) := decide (running < capacity isGPU)

theorem limits (isGPU : Bool) (running : Nat) :
    admit isGPU running = true ↔ running + 1 ≤ (if isGPU then 1 else 2) := by
  cases isGPU <;> simp [admit,capacity,gpu,cpu] <;> omega

abbrev Result := Int × Int × String
def report (results : List Result) :=
  (results.all (fun r => decide (r.1 = r.2.1)), results.map (fun r => (r.1,r.2.1,r.2.2)))

theorem reporting (results : List Result) :
    ((report results).1 = true ↔ ∀ r ∈ results, r.1 = r.2.1) ∧ (report results).2 = results := by
  simp [report,List.all_eq_true]

theorem recoveryOrder (saved : List Int) (completed : List String) (next : String) (rest : List String) (aligned : saved.length = completed.length) :
    replay saved (completed ++ next :: rest) = saved.map Effect.reuse ++ Effect.execute next :: replay [] rest := by
  induction saved generalizing completed with
  | nil => cases completed <;> simp_all [replay]
  | cons c cs ih =>
    cases completed with
    | nil => simp at aligned
    | cons j js =>
      simp only [List.length_cons, Nat.succ.injEq] at aligned
      simp [replay,ih js aligned]

abbrev Delivery := List String × Cursors
def migrate (state : Delivery) (journal : List Nat) (active existing : Bool) :=
  if active || existing then none else
    if legacyMode = "ro" then some (state,journal) else none

theorem transfer (state : Delivery) (journal : List Nat) (active existing : Bool) :
    migrate state journal active existing = some (state,journal) ↔ active = false ∧ existing = false := by
  cases active <;> cases existing <;> simp [migrate,legacyMode]

inductive Command where | status | done (item : String) | replay (name queue path : String) deriving DecidableEq
def parse : List String → Option Command
  | ["status"] => some .status
  | ["done",i] => some (.done i)
  | ["replay",g,q,p] => some (.replay g q p)
  | _ => none
def encode : Command → List String
  | .status => ["status"]
  | .done i => ["done",i]
  | .replay g q p => ["replay",g,q,p]

theorem commands (cmd : Command) :
    parse (encode cmd) = some cmd := by
  cases cmd <;> rfl

-- Every eligible message survives partitioning, including the final partial batch.
def chunks (xs : List String) : List (List String) :=
  if _h : xs = [] then [] else xs.take batch :: chunks (xs.drop batch)
termination_by xs.length
decreasing_by
  simp [batch]
  have := List.length_pos_iff.mpr _h
  omega

theorem signals (xs : List String) :
    (chunks xs).flatten = xs := by
  induction xs using chunks.induct with
  | case1 => simp [chunks]
  | case2 xs h ih => rw [chunks, dite_eq_right h, List.flatten_cons, ih, List.take_append_drop]

def restore (busy : Bool) (previous cli : String) (history : List Nat) :=
  if busy || decide (betaMode ≠ "ro") then none else
    some ([Effect.stop,.sync,.removeOverride,.restoreCli,.reload,.start,.check],previous,cli,history)

theorem rollback (busy : Bool) (previous cli : String) (history : List Nat) :
    restore busy previous cli history = some ([Effect.stop,Effect.sync,Effect.removeOverride,Effect.restoreCli,Effect.reload,Effect.start,Effect.check],previous,cli,history) ↔ busy = false := by
  cases busy <;> simp [restore,betaMode]

-- Premise controls

theorem grammarWitness : ∃ (op suite key rev : Bool), op = false ∨ suite = false ∨ key = false ∨ rev = false :=
  ⟨false, true, true, true, by decide⟩

theorem grammarDrop : ∃ (op suite key rev : Bool),
    (¬ (op = false ∨ suite = false ∨ key = false ∨ rev = false)) ∧ (¬ (¬ (accepts op suite key rev = true))) :=
  ⟨true, true, true, true, by decide⟩

theorem offlineWitness : ∃ (_id : String) (_kind : Request) (_root : List String), True :=
  ⟨"run", .verify, ["home"], True.intro⟩

theorem bindingWitness : ∃ (rev next _op _suite key other : String), rev ≠ next ∨ key ≠ other :=
  ⟨"a","b","test","dbos","k","k", by decide⟩

theorem bindingDrop : ∃ (rev next op suite key other : String),
    (¬ (rev ≠ next ∨ key ≠ other)) ∧ (¬ (identity rev op suite key ≠ identity next op suite other)) :=
  ⟨"a","a","test","dbos","k","k", by decide⟩

theorem storageWitness : ∃ (_root : List String) (_id : String) (_kind : Request), True :=
  ⟨["home"], "run", .test, True.intro⟩

theorem exclusiveWitness : ∃ (busy _failed : Bool), busy = true :=
  ⟨true,false, by decide⟩

theorem exclusiveDrop : ∃ (busy failed : Bool),
    (¬ (busy = true)) ∧ (¬ (¬ (Effect.launch ∈ acquire busy failed))) :=
  ⟨false,false, by decide⟩

theorem snapshotWitness : ∃ (_ok : Bool) (_json : String) (_a _k : List Nat), True :=
  ⟨true, "{}", [1], [2], True.intro⟩

theorem missingWitness : ∃ (known : Bool), known = false :=
  ⟨false, by decide⟩

theorem missingDrop : ∃ (known : Bool),
    (¬ (known = false)) ∧ (¬ (¬ (Effect.reject ∉ lookup known ∨ Effect.launch ∈ lookup known))) :=
  ⟨true, by decide⟩

theorem receiptWitness : ∃ (id stored : String) (plan actual : List String) (prior passed : Bool), id ≠ stored ∨ actual ≠ plan.take actual.length ∨ (passed = true ∧ actual ≠ plan) ∨ prior = false :=
  ⟨"a","b",["test"],["test"],true,true, by decide⟩

theorem receiptDrop : ∃ (id stored : String) (plan actual : List String) (prior passed : Bool),
    (¬ (id ≠ stored ∨ actual ≠ plan.take actual.length ∨ (passed = true ∧ actual ≠ plan) ∨ prior = false)) ∧ (¬ (¬ (validate id stored plan actual prior passed = true))) :=
  ⟨"a","a",["test"],["test"],true,true, by decide⟩

theorem driftWitness : ∃ (_rev before after : String), before ≠ after :=
  ⟨"a","a","b", by decide⟩

theorem driftDrop : ∃ (rev before after : String),
    (¬ (before ≠ after)) ∧ (¬ (¬ (commit rev before after = true))) :=
  ⟨"a","a","a", by decide⟩

theorem registeredWitness : ∃ (_names : List String), True :=
  ⟨["spec"], True.intro⟩

theorem pathWitness : ∃ (absolute link _delimiters : Bool), absolute = false ∨ link = true :=
  ⟨false,false,false, by decide⟩

theorem pathDrop : ∃ (absolute link delimiters : Bool),
    (¬ (absolute = false ∨ link = true)) ∧ (¬ (¬ (safePath absolute link delimiters = true))) :=
  ⟨true,false,false, by decide⟩

theorem incompleteWitness : ∃ (s : Status) (_passed : Bool), s = Status.pending ∨ s = Status.enqueued ∨ s = Status.delayed :=
  ⟨Status.pending,false, by decide⟩

theorem incompleteDrop : ∃ (s : Status) (passed : Bool),
    (¬ (s = Status.pending ∨ s = Status.enqueued ∨ s = Status.delayed)) ∧ (¬ ((verdict s passed).1 = "unknown" ∧ (verdict s passed).2 ≠ 0)) :=
  ⟨Status.success,true, by decide⟩

theorem verificationWitness : ∃ (_rc : Int), True :=
  ⟨0, True.intro⟩

theorem invocationWitness : ∃ (_lib : String) (_release : Bool), True :=
  ⟨"dbos",false, True.intro⟩

theorem advisoryOnlyWitness : ∃ (_reference _existing : Bool), True :=
  ⟨true,false, True.intro⟩

theorem watchWitness : ∃ (_m : Nat), True :=
  ⟨5, True.intro⟩

theorem tickWitness : ∃ (_m : Nat), True :=
  ⟨27, True.intro⟩

theorem wrongLeadWitness : ∃ (expected : String) (lead : Option String), lead ≠ some expected :=
  ⟨"lead",none, by decide⟩

theorem wrongLeadDrop : ∃ (expected : String) (lead : Option String),
    (¬ (lead ≠ some expected)) ∧ (¬ (¬ (Effect.prompt ∈ route expected lead ∨ Effect.alert ∉ route expected lead))) :=
  ⟨"lead",some "lead", by decide⟩

theorem uniqueWitness : ∃ (_expected : String) (_lead : Option String) (sent claimed : Bool), sent = true ∨ claimed = true :=
  ⟨"lead",some "lead",false,true, by decide⟩

theorem uniqueDrop : ∃ (expected : String) (lead : Option String) (sent claimed : Bool),
    (¬ (sent = true ∨ claimed = true)) ∧ (¬ (Effect.prompt ∉ deliver expected lead sent claimed)) :=
  ⟨"lead",some "lead",false,false, by decide⟩

theorem cursorWitness : ∃ (_old : Cursors) (_seen : List String) (_offsets : List (String × Nat)) (_acks : List Bool), True :=
  ⟨([],[]),["pane"],[("a",2)],[true], True.intro⟩

theorem lifecycleWitness : ∃ (_now : Nat) (_action _flagged _due : Bool), True :=
  ⟨5,true,false,true, True.intro⟩

theorem doneWitness : ∃ (_entries : List String) (_target _item : String), True :=
  ⟨["b"],"a","b", True.intro⟩

theorem limitsWitness : ∃ (_isGPU : Bool) (_running : Nat), True :=
  ⟨false,1, True.intro⟩

theorem reportingWitness : ∃ (_results : List Result), True :=
  ⟨[(7,7,"job.log")], True.intro⟩

theorem recoveryOrderWitness : ∃ (saved : List Int) (completed : List String) (_next : String) (_rest : List String), saved.length = completed.length :=
  ⟨[0],["a"],"b",[], by decide⟩

theorem recoveryOrderDrop : ∃ (saved : List Int) (completed : List String) (next : String) (rest : List String),
    (¬ (saved.length = completed.length)) ∧ (¬ (replay saved (completed ++ next :: rest) = saved.map Effect.reuse ++ Effect.execute next :: replay [] rest)) :=
  ⟨[],["a"],"b",[], by decide⟩

theorem transferWitness : ∃ (_state : Delivery) (_journal : List Nat) (_active _existing : Bool), True :=
  ⟨(["sent"],[],[]),[1],false,false, True.intro⟩

theorem commandsWitness : ∃ (_cmd : Command), True :=
  ⟨.replay "gate" "cpu" "jobs", True.intro⟩

theorem signalsWitness : ∃ (_xs : List String), True :=
  ⟨["idle","gone"], True.intro⟩

theorem rollbackWitness : ∃ (_busy : Bool) (_previous _cli : String) (_history : List Nat), True :=
  ⟨false,"unit","cli",[1], True.intro⟩

end DbosImpl
