#!/usr/bin/env bash
# ronda-git.sh — deterministic git mechanics for the Ronda skill.
# setup <slug> <objective> | commit <slug> <iter> <summary> | rollback | log <slug> <json> | status <slug> | close <slug>
set -euo pipefail
die() { echo "ronda-git: $*" >&2; exit 1; }

cmd="${1:-}"; shift || true
case "$cmd" in
  setup)
    slug="${1:?slug required}"; objective="${2:?objective required}"
    branch="ronda/$slug"; dir=".ronda/$slug"
    [ -z "$(git status --porcelain)" ] || die "working tree not clean — commit or stash first"
    if git show-ref --verify --quiet "refs/heads/$branch"; then
      git checkout -q "$branch"
    else
      git checkout -qb "$branch"
    fi
    if [ -d "$dir" ]; then
      resume=true
    else
      resume=false
      mkdir -p "$dir"
      printf '%s\n' "$objective" > "$dir/objective.md"
      : > "$dir/notes.md"
      : > "$dir/log.jsonl"
      git add -A
      git commit -qm "ronda($slug): patrol begins"
    fi
    iters=0; [ -s "$dir/log.jsonl" ] && iters=$(wc -l < "$dir/log.jsonl" | tr -d ' ')
    echo "BRANCH=$branch"; echo "RESUME=$resume"; echo "ITERATIONS=$iters"
    ;;
  commit)
    slug="${1:?}"; iter="${2:?}"; summary="${3:?}"
    git add -A
    git commit -qm "ronda($slug) iter $iter: $summary" || exit 2
    ;;
  rollback)
    git reset --hard -q
    git clean -fdq
    ;;
  log)
    slug="${1:?}"; json="${2:?}"
    printf '%s\n' "$json" >> ".ronda/$slug/log.jsonl"
    ;;
  status)
    slug="${1:?}"; dir=".ronda/$slug"
    iters=0; [ -s "$dir/log.jsonl" ] && iters=$(wc -l < "$dir/log.jsonl" | tr -d ' ')
    tokens=$(jq -s '[.[].tokens // 0] | add // 0' "$dir/log.jsonl" 2>/dev/null || echo 0)
    echo "ITERATIONS=$iters"; echo "TOKENS=$tokens"
    ;;
  close)
    slug="${1:?}"
    if [ -n "$(git status --porcelain)" ]; then
      git add -A
      git commit -qm "ronda($slug): close patrol"
    fi
    ;;
  *) die "unknown subcommand: ${cmd:-<none>}" ;;
esac
