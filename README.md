# 🌙 Ronda

**The night patrol for your repos.** A [Claude Code](https://claude.com/claude-code) skill that
takes one objective and works it autonomously in small, validated, individually-committed
iterations — then files a morning report you review in the browser.

```
/ronda "riduci la complessità del modulo X" --eval "make test" --max-iterations 5
```

Inspired by [gnhf](https://github.com/kunchenguid/gnhf), rebuilt as a **pure skill**: no CLI to
install, no external process, no telemetry. The orchestrator (your Claude Code session) never
writes code — fresh worker subagents do, one small change per iteration, with fresh context
every time and `notes.md` as the loop's only memory.

## Install

```sh
npx skills add rinaldofesta/ronda -g
```

Or copy this repo into `~/.claude/skills/ronda/`.

## How a round runs

1. **Setup** — refuses a dirty tree; creates branch `ronda/<slug>` and committed state under
   `.ronda/<slug>/` (`objective.md`, `notes.md`, `log.jsonl`).
2. **Iterate** — a fresh worker subagent makes ONE small change, runs the eval, appends
   learnings (including failed approaches) to `notes.md`, and returns a strict JSON contract.
3. **Trust-but-verify** — the orchestrator re-runs the eval command itself. The worker's
   "passed" is never sufficient. Verified pass → commit; fail → `git reset --hard`, with the
   failure note written *after* the reset so the lesson survives.
4. **Stop** — max iterations (default 10), token budget (default 3M, from harness-reported
   worker usage — mandatory, never unbounded), a natural-language `--stop-when`, or 3
   consecutive failures.
5. **Close-out** — a full review gate over the whole branch diff, then a morning report as an
   interactive [Lavish](https://github.com/kunchenguid/lavish-axi) artifact: commit trail,
   notes digest, tokens spent, an honest statement of what the eval does and doesn't prove.
   **Ronda never merges** — that's your call, made from the report.

## Modes

| Mode | Objective | Output |
|---|---|---|
| `loop` (default) | A verifiable code objective — refused without a working `--eval` | Commit trail on `ronda/<slug>` |
| `research` | A question | A dossier deepened per iteration, committed on the branch |
| `scout` | None — Ronda proposes them | Ranked, evidence-cited candidate objectives with approve controls. Scout never starts work by itself. |

## Overnight & parallel

```sh
claude -p '/ronda "raise coverage of module X to 80%" --eval "make test" --max-iterations 12' \
  --permission-mode acceptEdits
```

Parallel patrols on one repo: one worktree per round, never two rounds in the same working
directory. Every finished iteration is already a commit — a dead round loses at most one
iteration, and re-running the same `/ronda` resumes from the branch.

**Safety, stated plainly:** headless rounds auto-approve tool use. Point Ronda only at repos
where that's acceptable — never one with production credentials sitting in `.env`. Objective
quality rules output quality: if the eval can't prove anything about the objective, Ronda is
designed to refuse rather than drift.

## What's in the box

- `SKILL.md` — the orchestration loop (this is the "code")
- `ITERATION.md` — the worker prompt template + JSON contract
- `scripts/ronda-git.sh` — deterministic git mechanics (setup/commit/rollback/log/status/close), test-driven
- `tests/test-ronda-git.sh` — 15 assertions against a temp repo
- `DESIGN.md` — the full design rationale

## Credits

Loop design (small committed iterations, notes-as-memory, commit-or-rollback, hard caps) comes
from [kunchenguid/gnhf](https://github.com/kunchenguid/gnhf). Ronda trades gnhf's CLI for a
skill, adds trust-but-verify eval re-runs, real token accounting, research/scout modes, and the
Lavish morning report.

*Ronda — la ronda notturna. Wake up to a report, not a surprise.*

## License

MIT
