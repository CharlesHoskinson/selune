// Extract the reviewed adapter's literals and ordered effect sites. This is a
// fail-closed source bridge for this revision, not a general Go interpreter.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
process.chdir(fileURLToPath(new URL('../../../', import.meta.url)))
const read = p => fs.readFileSync(p, 'utf8')
const sha = p => createHash('sha256').update(fs.readFileSync(p)).digest('hex')
const path = 'spec/DbosImplementation.lean'
const host = read('libs/dbos/host/main.go')
const worker = read('libs/dbos/host/agenda/workflows.go')
const state = read('libs/dbos/host/agenda/state.go')
const cli = read('libs/dbos/host/agenda/main.go')
const transfer = read('libs/dbos/agenda-transfer.sh')
const installer = read('libs/dbos/switch.sh')
function capture(text, re) {
  const m = re.exec(text)
  assert(m, String(re))
  return m[1]
}
function sites(text, markers) {
  let pos = 0
  for (const marker of markers) {
    const index = text.indexOf(marker, pos)
    assert(index >= pos, marker)
    pos = index + marker.length
  }
}
function workflow() {
  sites(host, ['if args[0] == "plan"', 'return json.NewEncoder(os.Stdout).Encode(p)', 'DREAMSCAPE_STATE_DIR',
    '!filepath.IsAbs(root)', 'checkPath(file+suffix, false)', 'dbos.NewClient(', 'dbos.RetrieveWorkflow[Result]', '} else {',
    'syscall.LOCK_EX|syscall.LOCK_NB', 'return fmt.Errorf("DBOS executor lock', 'dbos.Launch(', 'dbos.RunWorkflow('])
  sites(host, ['rev != in.Revision', 'args := []string{name, in.Target}', 'exec.CommandContext(ctx, "./bin/selune", args...)',
    'cmd.Output()', 'json.Valid(b)', 's.Snapshot = b', 'now != in.Revision', 'return s, errors.New("checkout changed during step")'])
  sites(host, ['r.ID != p.ID', 's.Name != p.Steps[i]', 'previousOK = false', 'moon("prefix"', 'r.Outcome != last.Outcome'])
  sites(host, ['moon("advance"', 'dbos.RunAsStep(', 'step.Outcome != "passed"', 'break'])
  return {
    directory: capture(host, /dir := filepath.Join\(root, "([^\x22]+)"/),
    file: capture(host, /file := filepath.Join\(dir, "([^\x22]+)"/),
    program: capture(host, /exec.CommandContext\(ctx, "([^\x22]+)"/),
  }
}
function registry() {
  const skill = JSON.parse(read('skills/MANIFEST.json')).skills.find(s => s.id === 'dbos')
  assert.equal(sha(skill.path), skill.sha256)
  assert(JSON.parse(read('.claude-plugin/plugin.json')).skills.includes('./'+skill.dir))
  const boundary = JSON.parse(read('plugins/library-adapters/dbos.adapter.json')).trust_boundary
  return {skill: skill.id, enabled: skill.status === 'active', recovery: capture(read(skill.path), /Follow \*\*([^*]+)/),
    advisory: boundary.advisory_only, gate: boundary.authoritative_commit_gate, untrusted: boundary.untrusted}
}
function agenda() {
  sites(state, ['m[a.Lead].Agent != "claude"', 's.alert(', 'return nil, errors.New("wrong lead identity")'])
  sites(state, ['s.sendMu.Lock()', 'SELECT status FROM sent', 's.panes(a)', 's.decision("deliver"', 'INSERT INTO sent',
    's.herdr("agent", "prompt"', "UPDATE sent SET status='sent'"])
  sites(state, ['pane is gone', 'IDLE lane', 'signalLine.MatchString(line)', 'for _, path := range a.Channels',
    'signalLine.MatchString(line)', 's.deliver(a, "watch:', 'return held', 's.state.Begin()', 'INTO offsets', 'INTO seen', 'tx.Commit()'])
  sites(worker, ['w == "DONE" && i+1 < len(words) && words[i+1] == id', 'if !done && it.Actionable != ""',
    'command("bash", "-c", it.Actionable)', 's.decision("item"', 't.Unix()-last >= period', 'dbos.Sleep('])
  sites(worker, ['s.decision("slot", minute)', 'slot == "watch" || slot == "tick"', 'dbos.RunWorkflow(ctx, watch, m'])
  sites(worker, ['for _, j := range r.Jobs', 'dbos.RunAsStep(', 'service.runJob(c, r.Gate, j)', 'dbos.WithStepName(j.Name)',
    'v.RC != v.Expect', 'v.Name, v.RC, v.Expect, v.Seconds, v.Log', 'service.deliver('])
  sites(cli, ['dbos.RegisterQueue(ctx, q, dbos.WithWorkerConcurrency(n))', 'case "status":', 's.status(a)',
    'case "done":', 's.done(a, args[1])', 'case "replay":', 's.enqueue(args[1], args[2], args[3])'])
  return {cpu: +capture(cli, /"cpu": (\d+)/), gpu: +capture(cli, /"gpu": (\d+)/),
    period: +capture(worker, /dbos.Sleep\(ctx, (\d+)\*time.Minute/),
    batch: +capture(state, /start \+= (\d+)/)}
}
function migration() {
  sites(transfer, ['idle "$legacy"', 'sqlite3 -readonly "$state" ".backup', 'file:$legacy?mode=ro', 'ln "$tmp" "$copy"',
    'file:$copy?mode=ro', 'FROM beta.sent', 'FROM beta.offsets', 'FROM beta.seen', 'COMMIT'])
  sites(installer, ['restore(){', 'control stop', '"$here/transfer" rollback', 'unlink "$override"', 'cp -p "$backup/agenda_cli.py"',
    'mv "$cli.restore" "$cli"', 'control daemon-reload', 'control start', 'control is-active'])
  return {legacyMode: capture(transfer, /file:\$legacy\?mode=(\w+)/), betaMode: capture(transfer, /file:\$copy\?mode=(\w+)/)}
}
const inputs = ['adapter.mbt','proofs/decision.mbt','cmd/main.mbt','host/main.go','host/go.mod','host/go.sum',
  'host/agenda/main.go','host/agenda/state.go','host/agenda/workflows.go','agenda-transfer.sh','switch.sh'].map(p=>'libs/dbos/'+p)
inputs.push('plugins/library-adapters/dbos.adapter.json','skills/dbos/SKILL.md')
const header = ['namespace DbosImpl', '', '-- Checked by openspec/changes/dbos-sqlite/extract.mjs',
  ...inputs.map(p => '-- '+sha(p)+' '+p),
  ...Object.entries({...workflow(), ...registry(), ...agenda(), ...migration()}).map(([k,v])=>'def '+k+' := '+JSON.stringify(v)),
  '-- End of extracted inputs', ''].join('\n')
if (process.argv[2] === '--print') process.stdout.write(header)
else assert(read(path).startsWith(header), 'Production inputs changed. Review extraction and proofs before repinning.')
