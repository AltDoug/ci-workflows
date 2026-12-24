#!/usr/bin/env bash
# Runs the notes gate of test.yml, as it stands there, on small pull requests: "<change> -> <runs the tests?>".
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
awk '/^ *run: [|]$/ && gate {on = 1; next} /- id: gate/ {gate = 1} on && /[^ ]/ && substr($0, 1, 10) !~ /^ *$/ {exit} on {print substr($0, 11)}' \
  "$root/.github/workflows/test.yml" >"$work/gate.sh"
grep -q 'GITHUB_OUTPUT' "$work/gate.sh" || { echo "the gate was not found in test.yml"; exit 1; }
g() { git -C "$work/repo" -c user.name=t -c user.email=t@t "$@"; }
bad=0
check() {  # <expected code=…> <event> <notes-skip> <shell that changes files>
  rm -rf "$work/repo"; mkdir -p "$work/repo"; g init -q -b main
  (cd "$work/repo" && mkdir -p docs src .planning/a app/.planning/b && for f in docs/a.md src/a.ts README.md .planning/a/x.md app/.planning/b/y.md app/.planning/b/z.mjs app/notes.md; do echo one >"$f"; done)
  g add -A; g commit -qm base; g switch -qc topic
  (cd "$work/repo" && eval "$4"); g add -A; g commit -qm change
  g switch -q main; g merge -q --no-ff -m merge topic
  : >"$work/out"
  (cd "$work/repo" && EVENT=$2 NOTES_SKIP=$3 GITHUB_OUTPUT="$work/out" bash -eo pipefail "$work/gate.sh" >/dev/null)
  if [ "$(cat "$work/out")" = "code=$1" ]; then echo "ok   $4 ($2, $3)"; else echo "FAIL $4 ($2, $3): $(cat "$work/out")"; bad=1; fi
}
check false pull_request true 'echo two >docs/a.md'
check false pull_request true 'echo two >README.md'
check false pull_request true 'echo two >.planning/a/x.md; echo new >app/.planning/b/new.md'
check false pull_request true 'echo two >docs/a.md; echo two >app/.planning/b/y.md'
check true pull_request true 'echo two >app/.planning/b/z.mjs'
check true pull_request true 'rm app/.planning/b/y.md'
check true pull_request true 'mv app/.planning/b/y.md app/.planning/b/renamed.md'
check true pull_request true 'echo two >app/notes.md'
check true pull_request true 'echo two >.planning/a/x.md; echo two >src/a.ts'
check true pull_request false 'echo two >docs/a.md'
check true push true 'echo two >docs/a.md'
exit "$bad"
