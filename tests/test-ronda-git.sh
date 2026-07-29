#!/usr/bin/env bash
# test-ronda-git.sh — asserts every ronda-git.sh subcommand against a temp repo.
set -uo pipefail
SCRIPT="$(cd "$(dirname "$0")/../scripts" 2>/dev/null && pwd)/ronda-git.sh"
PASS=0; FAIL=0
check() { if eval "$2"; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "FAIL: $1"; fi; }

REPO="$(mktemp -d)"; trap 'rm -rf "$REPO"' EXIT
cd "$REPO"
git init -q; git config user.email t@t; git config user.name t
echo hello > a.txt; git add -A; git commit -qm init

# setup: clean tree → branch + state + initial commit
out="$("$SCRIPT" setup night-test "reduce complexity")"
check "setup creates branch"        '[ "$(git branch --show-current)" = "ronda/night-test" ]'
check "setup writes objective"      'grep -q "reduce complexity" .ronda/night-test/objective.md'
check "setup makes initial commit"  'git log -1 --format=%s | grep -q "patrol begins"'
check "setup reports no resume"     'echo "$out" | grep -q "RESUME=false"'

# setup: dirty tree → refuse
echo dirty > b.txt
"$SCRIPT" setup other-round "x" 2>/dev/null && check "dirty refuse" false || check "dirty refuse" true
rm b.txt

# commit: records an iteration
echo change > a.txt
"$SCRIPT" commit night-test 1 "first change"
check "commit message"  'git log -1 --format=%s | grep -q "ronda(night-test) iter 1: first change"'
check "commit is clean" '[ -z "$(git status --porcelain)" ]'

# rollback: wipes tracked changes and untracked files
echo bad > a.txt; echo junk > untracked.txt
"$SCRIPT" rollback
check "rollback restores tracked"   '[ "$(cat a.txt)" = "change" ]'
check "rollback removes untracked"  '[ ! -f untracked.txt ]'

# log + status: iteration count and token sum
"$SCRIPT" log night-test '{"iter":1,"tokens":1200,"result":"pass"}'
"$SCRIPT" log night-test '{"iter":2,"tokens":800,"result":"fail"}'
st="$("$SCRIPT" status night-test)"
check "status iterations" 'echo "$st" | grep -q "ITERATIONS=2"'
check "status tokens"     'echo "$st" | grep -q "TOKENS=2000"'

# close: commits dirty state (log.jsonl is dirty from the log calls)
"$SCRIPT" close night-test
check "close commits state" 'git log -1 --format=%s | grep -q "close patrol"'
check "close leaves clean"  '[ -z "$(git status --porcelain)" ]'

# resume: second setup on same slug
git checkout -q main 2>/dev/null || git checkout -q master
out="$("$SCRIPT" setup night-test "reduce complexity")"
check "resume detected"   'echo "$out" | grep -q "RESUME=true"'
check "resume iterations" 'echo "$out" | grep -q "ITERATIONS=2"'

echo "passed=$PASS failed=$FAIL"; [ "$FAIL" -eq 0 ]
