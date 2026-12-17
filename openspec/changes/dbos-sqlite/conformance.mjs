// Compare the built production process with executable Lean definitions.
// Only whitelisted enums, parsed booleans/numbers and known plan fields can
// reach the generated Lean input. None of the examples use native_decide.
import {spawnSync, execFileSync} from 'node:child_process'
import {mkdtempSync, writeFileSync, rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import assert from 'node:assert/strict'
const binary = 'libs/dbos/_build/native/release/build/cmd/cmd.exe'
function call(...args) {
  const r = spawnSync(binary, args.map(String), {encoding:'utf8'})
  assert.equal(r.status, 0, args.join(' ')+' '+r.stderr)
  return r.stdout.trim()
}
const lines = ['import DbosImplementation','open DbosImpl']
function check(expr) { lines.push('example : '+expr+' := by decide') }
const bools = [false,true]
function bit(...args) {
  const result = call(...args)
  assert(['true','false'].includes(result))
  return result
}
for (let m = 0; m < 60; m++) {
  const actual = call('slot',m)
  assert(['tick','watch','skip'].includes(actual))
  check('slot '+m+' = Slot.'+actual)
  check('decide (slot '+m+' = Slot.tick) = '+bit('tick',m))
}
for (const a of bools) for (const b of bools) for (const c of bools) {
  const lead = a ? '(some "lead")' : 'none'
  check('decide (Effect.prompt ∈ deliver "lead" '+lead+' '+c+' '+b+') = '+bit('deliver',a,b,c))
  for (const closed of bools) {
    const action = call('item',closed,a,b,c)
    assert(/^[0123]$/.test(action))
    check('(if '+closed+' then 3 else (poll 0 '+a+' '+b+' '+c+').2) = '+action)
  }
}
for (const n of [1,2]) for (const k of [0,1,2]) for (const prior of bools) for (const passed of bools) {
  const steps = ['[]','["test"]','["test","prove"]']
  check('validate "id" "id" '+steps[n]+' '+steps[k]+' '+prior+' '+passed+' = '+bit('prefix',n,k,prior,passed))
}
for (const [kind,target,request] of [['verify','dbos','verify'],['verify','queue','verify'],['verify','ramdisk','verify'],['verify','coordinator','verify'],['test','dbos','test'],['dreamscape','status','snapshot']]) {
  const p = JSON.parse(call('plan',kind,target,'rev','key'))
  assert.equal(p.id,'selune:v1:rev:'+kind+':'+target+':key')
  assert.equal(p.suite,target)
  assert(p.steps.every(x=>['test','prove','dreamscape'].includes(x)))
  check('steps .'+request+' = '+JSON.stringify(p.steps))
  check('identity "rev" "'+kind+'" "'+target+'" "key" = '+JSON.stringify(p.id.split(':')))
}
for (const s of ['pending','delayed','enqueued','success']) for (const passed of bools) {
  const result = call('evidence',s.toUpperCase(),passed?'passed':'failed')
  assert(['unknown','passed','failed'].includes(result))
  check('(verdict .'+s+' '+passed+').1 = "'+result+'"')
}
for (const code of [-1,0,1,7]) {
  const result = call('outcome',code)
  assert.equal(result,code===0?'passed':code<0?'tool-error':'failed')
  check('decide (Effect.execute "prove" ∈ resume ('+code+')) = '+bit('advance','verify',result,1))
}
const dir = mkdtempSync(join(tmpdir(),'dbos-conformance-'))
try {
  const file = join(dir,'Conformance.lean')
  writeFileSync(file,lines.join('\n')+'\n')
  execFileSync('lake',['env','lean','-DwarningAsError=true',file],{cwd:'spec',stdio:'inherit'})
  console.log('Lean checked '+(lines.length-2)+' comparisons with the native planner')
} finally { rmSync(dir,{recursive:true}) }
