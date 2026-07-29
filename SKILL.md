---
name: ronda
description: Run an autonomous patrol round on a repository — an objective-driven loop of small, validated, individually-committed iterations. Use ONLY when the user explicitly invokes /ronda or asks to "start a ronda", "run a patrol/round on", or "let ronda work on" an objective. Do not use for ordinary coding tasks, reviews, or anything the user has not explicitly asked Ronda to do.
---

# Ronda — the night patrol

One round = one invocation: `/ronda "<objective>" [--mode loop|research|scout] [--eval "<cmd>"] [--max-iterations N] [--max-tokens N] [--stop-when "<condition>"]`

You are the **orchestrator**. You never write code or edit files toward the objective —
workers do. You build prompts, verify evals, own git, enforce budgets, and file the report.
Rationale and full contract: [DESIGN.md](DESIGN.md). All git mechanics go through
`scripts/ronda-git.sh` — never raw git for state changes (read-only git like `log`/`diff` is fine).

## 0 · Parse and refuse early

- Defaults: `--mode loop`, `--max-iterations 10`, `--max-tokens 3000000`.
- Objective required unless `--mode scout`.
- Slug: kebab-case, ≤4 words from the objective (scout: `scout-YYYYMMDD`). Ask the date
  from `date +%Y%m%d`, never invent it.
- `loop` mode requires `--eval`. If missing, propose one from the repo (test/typecheck
  command from its README/Makefile/package.json) and confirm it with the user — in a
  headless run, refuse and stop instead. Then verify it: run the eval command on the
  untouched tree. If it does not exit 0, report and STOP — a broken baseline means the
  patrol has no truth to validate against.
- `research`/`scout` need no `--eval`; their validator is written into the iteration prompt.
- Safety: if the repo working directory contains `.env`-style files with production
  credentials, warn and require explicit confirmation before an unattended round.

## 1 · Setup

```
bash ~/.claude/skills/ronda/scripts/ronda-git.sh setup <slug> "<objective>"
```

Refuses a dirty tree (relay the error and stop). Prints `BRANCH`, `RESUME`, `ITERATIONS` —
on `RESUME=true`, continue iteration numbering from `ITERATIONS`, and read the existing
`.ronda/<slug>/notes.md` as inherited memory.

## 2 · The loop

For each iteration N (while no stop condition holds):

1. Read `.ronda/<slug>/notes.md` in full.
2. Fill EVERY placeholder in [ITERATION.md](ITERATION.md) (the part below its `---`):
   `{{OBJECTIVE}}` `{{MODE}}` `{{SLUG}}` `{{NOTES}}` `{{EVAL_COMMAND}}` `{{ITERATION_N}}`.
3. Spawn ONE fresh `general-purpose` subagent whose entire prompt is the filled template,
   prefixed with one line: `Repository: <absolute path of the target repo>. Work only inside it.`
   Spawn it NAMELESS (no `name` parameter) — a nameless subagent's final text and token
   usage arrive in its completion notification; a named teammate's do not.
   One worker per iteration, never parallel workers in one round.
4. Parse the worker's final JSON (the contract). Malformed or missing JSON = failed
   iteration — do not attempt repair or re-prompt.
5. **Trust-but-verify:** run the eval command yourself. The worker's `eval.passed` is
   never sufficient.
   - Verified pass → FIRST `ronda-git.sh log <slug> '{"iter":N,"tokens":<worker tokens from
     the harness usage report>,"result":"pass","summary":"..."}'`, THEN
     `ronda-git.sh commit <slug> <N> "<summary>"` — the log line must ride inside its own
     iteration's commit, or a later rollback erases it. Commit exit code 2 means the commit
     itself failed: keep the work, note it, and make repairing the commit the next
     iteration's explicit first duty (prepend to notes.md).
   - Fail (eval or contract) → `ronda-git.sh rollback` FIRST, then append to notes.md:
     `iter N FAILED: <cause, one line>` and `ronda-git.sh log <slug> '{"iter":N,...,"result":"fail",...}'`
     — written after the reset so the memory survives it; both ride with the next commit or close.
6. Check stops (next section). Announce one line of progress to the user per iteration.

## 3 · Stop conditions

Stop the loop when ANY holds:

| Condition | Source |
|---|---|
| iterations ≥ max-iterations | `ronda-git.sh status <slug>` |
| TOKENS ≥ max-tokens | same (`status`) |
| `--stop-when` reads true against the current state | your judgment, verified against the tree — not the worker's claim |
| 3 consecutive failed iterations | your count |
| worker set `stop_recommendation.should_stop` | verify the claim against the tree first; if it doesn't hold, note it and continue |

## 4 · Close-out

1. `ronda-git.sh close <slug>` (commits any dangling notes/log state).
2. **`loop` mode only** — full quality gate on the whole branch diff: `/code-review` (apply
   confirmed findings), `/ponytail-review` (apply the cuts), `/simplify`, then the eval one
   final time. Fixes land as closing commits via `ronda-git.sh commit <slug> gate "<what>"`.
3. Morning report as a **Lavish artifact** (use the lavish skill): objective and outcome;
   commit trail (`git log --oneline` from branch point); notes.md digest; ITERATIONS and
   TOKENS from `status`; an honest eval-coverage statement (what the eval does and does not
   prove); leftovers and next-round candidates (from `next_hint`s).
   For `scout`: the report presents `candidates.md` ranked, with input controls to approve
   items — approved candidates become future `/ronda` objectives. Scout NEVER starts work
   on them by itself.
4. Record approvals: when the user approves report items, write them to
   `.ronda/<slug>/approved.md` (ordered, runnable commands), commit on the round branch.
5. Return the checkout to the branch the round started from — never leave the user's
   working copy on a ronda branch.
6. **Never merge.** Merging to main is the human's call, made from the report.

## Overnight & parallel

- Headless round: `claude -p '/ronda "<objective>" --eval "<cmd>" --max-iterations 12' --permission-mode acceptEdits`
- **Headless rounds run EVERYTHING in the foreground.** In a `-p` session, ending your turn
  ends the process — a backgrounded eval or worker whose "completion notification will
  re-invoke me" kills the round instead. Foreground Bash for evals, and wait for each worker
  before proceeding; never stand by for a notification.
- Parallel patrols on one repo: separate worktrees, one round each. Never two rounds in the
  same working directory.
- Headless rounds auto-approve tool use — only for repos where that's acceptable; never
  ones with production credentials lying around (same caveat as gnhf).

## Failure modes to avoid

- Committing on the worker's word — always re-run the eval yourself.
- Letting a failed iteration's lesson die in the rollback — write the failure note AFTER
  `rollback`, never before.
- Vague objectives — if you cannot state what the eval proves about the objective, sharpen
  the objective with the user (or refuse, headless) before iteration 1.
- Doing the work yourself "because it's faster" — the whole design is fresh-context
  workers; an orchestrator that edits code has silently become a different tool.
