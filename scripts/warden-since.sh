#!/usr/bin/env bash
# Contributor comparison only. Run the same Warden binary against both trees.
set -euo pipefail
bin=$1
root=$2
shift 2
ref=
strict=false
while (($#)); do
  case "$1" in
    --since) ref=${2:?missing base revision}; shift 2 ;;
    --strict) strict=true; shift ;;
    --json) shift ;;
    *) echo "Unknown comparison flag $1" >&2; exit 2 ;;
  esac
done
export GIT_NO_LAZY_FETCH=1
cd "$root"
base=$(git rev-parse --verify --end-of-options "$ref^{commit}")
git merge-base --is-ancestor "$base" HEAD
count=$(git worktree list --porcelain | grep -c '^worktree ')
if ((count > 20)); then echo "Repository has $count worktrees" >&2; fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/selune-since.XXXXXXXX")
cleanup() {
  if [[ -e $tmp/base/.git ]]; then git worktree remove --force "$tmp/base" >&2 || return 1; fi
  rm -rf "${tmp:?}"
}
trap cleanup EXIT
git worktree add -q --detach "$tmp/base" "$base"
for name in base current; do
  tree=$root
  if [[ $name == base ]]; then tree="$tmp/base"; fi
  "$bin" tick --root "$tree" --json >"$tmp/$name.json"
  jq -e '.schema=="selune.warden.tick.v1" and (.findings|type=="array")' "$tmp/$name.json" >/dev/null
done
jq -n --arg base "$base" --argjson strict "$strict" --slurpfile old "$tmp/base.json" --slurpfile new "$tmp/current.json" '
  def normalize($root):
    .evidence |= (split($root)|join("<root>")) |
    if .id == "WD-MBTI-001" then .evidence |= gsub(" [(]mtime=[0-9]+[)]"; "") else . end;
  def host: .id|startswith("WD-HOST-");
  def issues: . as $tick | [.findings[] | select(host|not) | normalize($tick.repo_root)];
  ($old[0]|issues) as $baseline | ($new[0]|issues) as $current |
  ($current - $baseline) as $added |
  {base:$base, scope:"contributor", introduced:$added,
   existing:($current-$added), resolved:($baseline-$current),
   host:[$new[0].findings[]|select(host)],
   release_gate_pass:$new[0].gate_pass,
   comparison_pass:($added|all(.severity!="CRITICAL" and .severity!="HIGH" and
      (($strict|not) or .severity!="MEDIUM")))}' >"$tmp/result.json"
cat "$tmp/result.json"
jq -e '.comparison_pass' "$tmp/result.json" >/dev/null
