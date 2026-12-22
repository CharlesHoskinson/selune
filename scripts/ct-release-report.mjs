// Read only committed blobs. Never execute a selected revision or a harness.
import { execFileSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { parseArgs } from 'node:util'

const { values } = parseArgs({ options: {
  revision: { type: 'string', default: 'HEAD' },
  'harness-digests': { type: 'string' }
} })
const git = (...args) => execFileSync('git', args, {
  maxBuffer: 32 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe']
})
const revision = git('rev-parse', '--verify', '--end-of-options',
  values.revision + '^{commit}').toString().trim()
const supplied = values['harness-digests']
const binaries = supplied ? JSON.parse(readFileSync(resolve(process.env.SELUNE_REPORT_CWD ?? process.cwd(), supplied), 'utf8')) : {}
const valid = d => typeof d === 'string' && /^sha256:[0-9a-f]{64}$/.test(d)
if (!binaries || typeof binaries !== 'object' || Array.isArray(binaries) ||
    Object.entries(binaries).some(([k, v]) => !['aarch64','x86_64'].includes(k) || !valid(v))) {
  throw Error('Expected independent sha256:<hex> digests keyed by aarch64 or x86_64')
}
const sha = b => 'sha256:' + createHash('sha256').update(b).digest('hex')
const cache = new Map()
function blob(path) {
  if (!path || !/^[a-zA-Z0-9_./+-]+$/.test(path) ||
      path.split('/').some(x => !x || x === '.' || x === '..')) return null
  if (!cache.has(path)) {
    try { cache.set(path, git('cat-file', 'blob', revision + ':' + path)) }
    catch { cache.set(path, null) }
  }
  return cache.get(path)
}
const dir = 'openspec/changes/selune-ecdsa/'
const ledger = blob(dir + 'obligations.mars')?.toString() ?? ''
const block = name => ledger.match(new RegExp('^' + name + ':\\s*$(.*?)^end\\s*$', 'ms'))?.[1] ?? ''
const evidence = block('evidence EvNativeCtReceipt')
const requirement = 'Ecdsa024NativeCtReceipt'
const status = block('requirement ' + requirement).match(/^\s*status\s+(\w+)/m)?.[1] ?? 'unknown'
const lock = blob('toolchain.lock')
const version = key => lock?.toString().match(new RegExp('^' + key + ' = "([^"]+)"','m'))?.[1] ?? null
const field = key => evidence.split('\n').map(s => s.trim()).find(s => s.startsWith(key + ' ')) ?? ''
const quoted = key => field(key).match(/"([^"]+)"/)?.[1] ?? null
function sources(files) {
  if (!Array.isArray(files) || !files.includes('libs/crypto_ffi/csrc/mbcrypto.c') ||
      new Set(files).size !== files.length) return null
  let manifest = ''
  for (const file of files) {
    if (typeof file !== 'string') return null
    const bytes = blob(file)
    if (!bytes) return null
    manifest += sha(bytes).slice(7) + '  ' + file + '\n'
  }
  return sha(manifest)
}
function compare(recorded, release) {
  const result = !valid(recorded) || !valid(release) ? 'unknown' :
    recorded === release ? 'match' : 'mismatch'
  return { recorded: recorded ?? null, release: release ?? null, result }
}
function summarize([key, hashKey, load]) {
  const rel = quoted(key)
  const path = rel ? dir + rel : null
  const bytes = blob(path)
  const pin = hashKey ? quoted(hashKey) : field(key).match(/sha256 "(\w+)"/)?.[1]
  const integrity = compare(pin && 'sha256:' + pin, bytes && sha(bytes))
  let r
  try { r = JSON.parse(bytes?.toString() ?? '') } catch { r = null }
  const arch = r?.clock_and_hardware?.uname_machine ?? null
  const tuple = r?.tuple ?? {}
  const provenance = r?.digest_provenance ?? {}
  const tools = String(tuple.toolchain_version ?? '')
  const toolchain = compare(tools.match(/(?:^|;)tc:(sha256:[a-f0-9]{64})(?:;|$)/)?.[1], lock && sha(lock))
  const source = compare(tuple.source_digest, sources(provenance.canonical_source_files))
  const binary = compare(tuple.binary_digest, binaries[arch])
  const checks = { toolchain, source, binary }
  const reasons = Object.entries(checks).filter(([, c]) => c.result !== 'match')
    .map(([k, c]) => k + ' ' + c.result)
  if (integrity.result !== 'match') reasons.push('receipt integrity ' + integrity.result)
  if (!['aarch64', 'x86_64'].includes(arch)) reasons.push('unknown architecture')
  if (tuple.source_digest !== provenance.source_digest ||
      tuple.binary_digest !== provenance.binary_digest) reasons.push('inconsistent receipt digests')
  const classification = Object.values(checks).some(c => c.result === 'mismatch') ?
    'historical' : reasons.length ? 'unknown' : 'current'
  return {
    path, url: path && 'https://github.com/CharlesHoskinson/selune/blob/' + revision + '/' + path,
    arch, load, verdict: r?.gate_validation?.verdict ?? null, tier: r?.evidence_tier ?? null,
    requirement_status: status, integrity, checks, classification, reasons,
    recorded_versions: { moonc: tools.match(/moonc=([^;]+)/)?.[1] ?? null,
      clang: tools.match(/clang=([^;]+)/)?.[1] ?? null }
  }
}
const receipts = [
  ['file', null, 'idle'],
  ['x-receipt.saturated-receipt', 'x-receipt.saturated-sha256', '16 workers'],
  ['x-receipt.huginn-receipt', 'x-receipt.huginn-sha256', 'idle'],
  ['x-receipt.huginn-saturated-receipt', 'x-receipt.huginn-saturated-sha256', '16 workers']
].map(summarize)
console.log(JSON.stringify({
  revision, requirement, status, release_versions: { moonc: version('moonc'), clang: version('clang') },
  receipts
}, null, 2))
