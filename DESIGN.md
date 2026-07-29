# Ronda — design spec (approved 2026-07-29)

The night patrol for your repos. A **global Claude Code skill** (`/ronda`) that takes one
objective and patrols in small, validated, individually-committed iterations, then files a
morning report. Inspired by [gnhf](https://github.com/kunchenguid/gnhf); rebuilt as a pure
skill on Rinaldo's stack. Design approved via Lavish artifact review on 2026-07-29.

## Form factor

Pure skill at `~/.claude/skills/ronda/` — no npm package, no external process, no telemetry.
The orchestrator (the invoking session, interactive or headless) never writes code itself:
it builds iteration prompts, spawns workers, verifies evals, commits or rolls back, and
decides when to stop. Workers are fresh subagents per iteration (Sonnet, via the existing
`CLAUDE_CODE_SUBAGENT_MODEL` setup) — fresh context per iteration is the same guarantee as
gnhf's fresh CLI invocations, with the expensive burn in the cheap model.

Executor decision: **in-session subagents via the Agent tool** (not shelling out to
`claude -p` per iteration). Rationale: harness-reported per-worker token usage enables real
budget enforcement; hooks and permissions apply natively; no nested-headless fragility. The
cost (round dies with the session) is mitigated because overnight rounds run the whole round
headless and every finished iteration is already a commit — a dead round loses at most one
iteration.

## A round

One round = one `/ronda` invocation.

1. **Setup** — require a clean git tree (else refuse with instructions); create or reuse
   branch `ronda/<slug>`; create `.ronda/<slug>/` containing `objective.md`, `notes.md`,
   `log.jsonl`. **State is committed on the ronda branch** (decision): versioned with the
   work, inspectable in the morning, gone when the branch is deleted after merge.
2. **Iterate** — build the iteration prompt (objective + full `notes.md` + iteration
   contract); spawn a fresh worker subagent that makes ONE small change, runs the eval,
   appends learnings/failed approaches to `notes.md`, and returns the contract JSON.
3. **Verify (trust-but-verify)** — the orchestrator re-runs `eval.command` itself.
   `eval.passed` in the worker's JSON is never trusted. Only a verified pass commits.
4. **Commit or rollback** — pass: `git commit` with message `ronda(<slug>) iter N: <summary>`
   (includes the `.ronda/` state changes). Fail: `git reset --hard`, failure + cause noted in
   `notes.md` (the note is written after the reset and committed with the next successful
   iteration, or in a state-only commit if the round ends). gnhf's exception is preserved: if
   the *commit itself* fails, the work is kept and the next iteration is asked to repair.
5. **Stop** — see stop conditions.
6. **Final quality gate** (`loop` mode only) — full `/code-review` + `/ponytail-review` +
   `/simplify` + relevant tests over the whole branch diff; fixes land as closing commits.
   (Per-iteration cost stays low: iterations validate with the eval command only.
   `research` and `scout` rounds skip the code gate and end with their report.)
7. **Morning report** — a Lavish artifact (decision: Lavish only, no push notification):
   commit trail, notes digest, tokens/time spent, eval coverage statement, leftovers /
   next-round candidates. Merging to main stays a human decision made from the report.

## Iteration contract

Every worker must end with exactly this JSON (malformed = failed iteration):

```json
{
  "summary": "one-line description of the change",
  "files_changed": ["path/a", "path/b"],
  "eval": { "command": "bun test web", "passed": true, "output_tail": "112 pass, 0 fail" },
  "notes_appended": true,
  "stop_recommendation": { "should_stop": false, "reason": "" },
  "next_hint": "optional pointer for the next iteration"
}
```

## Modes

| Mode | Objective | Iteration does | Validator | Output |
|---|---|---|---|---|
| `loop` (default) | Verifiable code objective | One small code change | Eval command (tests/typecheck/custom), re-run by orchestrator | Commit trail on `ronda/<slug>` |
| `research` | A question | One research pass (web + code + docs) deepening `.ronda/<slug>/dossier.md` | Open-questions checklist in the dossier — each iteration must close or honestly add questions | Dossier on branch + Lavish report |
| `scout` | None — Ronda finds them | Studies the repo: complexity hotspots, dead code, coverage gaps, TODO debt | Every candidate must cite evidence (files, metrics) | Ranked candidates (value · effort · risk) in a Lavish artifact with approve controls. **Approval-only: scout never starts work by itself.** |

`loop` mode refuses objectives that lack a verifiable eval and suggests sharpening them
(scout exists to generate well-bounded objectives).

## Stop conditions & defaults

| Condition | Default | Behavior |
|---|---|---|
| `--max-iterations N` | 10 | Stop before iteration N+1 |
| `--max-tokens N` | **3M** (decision; mandatory, never unbounded) | Accumulated from harness-reported worker usage; checked before each iteration |
| `--stop-when "…"` | — | Natural-language condition judged by the orchestrator after each iteration |
| 3 consecutive failures | always on | Round aborts; failures documented in notes.md and the report |
| Ctrl+C / session death | — | Safe: state lives on the branch. Re-running the same `/ronda` resumes — reuses branch + notes.md, continues the iteration count from `log.jsonl` |

## Overnight & parallel

- Headless round: `claude -p '/ronda "<objective>" --max-iterations 12' --permission-mode acceptEdits`
- Parallel patrols: N simultaneous rounds on one repo via harness-native worktree isolation.
- Safety stance (gnhf's caveat kept verbatim in the skill): headless rounds auto-approve tool
  use — point Ronda only at repos where that's acceptable; never ones with production
  credentials in `.env`.

## Kept / dropped / added vs gnhf

**Kept:** small committed iterations; fresh context per iteration; `notes.md` memory;
commit-or-rollback; commit-failure repair exception; hard caps; worktree parallelism.
**Dropped:** npm CLI; `git push no-mistakes` (replaced by the user's own quality gate);
telemetry; bespoke worktree code.
**Added:** trust-but-verify evals; real token accounting; cheap workers
(plan-big-execute-small); `research` and `scout` modes; Lavish morning report.

## Risks (stated, accepted)

- Objective quality rules output quality — mitigated by the eval-refusal rule and scout mode.
- N commits is still N commits to audit — the gate and report reduce, not eliminate, review.
- Headless permission surface — repo choice is the control.
- The eval command is the only truth the loop has; weak tests = weak patrols. The report
  states eval coverage explicitly.
