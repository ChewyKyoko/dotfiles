# MiniCPM5-2B scaffold for Pi

Small, composable reliability layers for driving Pi with a 2B local model.
Pi stays the runtime; everything here is deterministic code plus short
instruction texts. No new tools are hidden from or added to the model beyond
what each file documents.

## Files

| Path | What |
|---|---|
| `guards.ts` | Hard guards: read-guard (nonexistent paths), read-guard-edit (read-first), write-guard (no clobber), tool-gating (arg validation + consecutive-repeat detection), turn-cap (abort past `SCAFFOLD_MAX_TURNS`, default 40, one warning 5 turns out), output validators (em-dash repair, ANSI-strip on bash results) |
| `permit.ts` | Bash permission gate: whitelist + every chain segment judged, shell writes refused, inline-code/fenced git/systemctl verbs refused with retry recipes. `SCAFFOLD_PERMIT=accept-all` skips. Adapted from little-coder's permission-gate (Apache-2.0) |
| `snapshot.ts` | Pre-edit backup: first edit/write per file per run copies contents to `~/.pi/snapshots/`. Best-effort, never blocks. `SCAFFOLD_SNAPSHOT=0` disables |
| `watchdog.ts` | Mid-run context watchdog: triggers pi's own compaction at `SCAFFOLD_COMPACT_AT_PERCENT` (default 80) with a 3-turn cooldown; shares the guards flag |
| `skills.ts` | Forced core skills every turn + dynamic selection (max 2) via `before_agent_start` tail message; system prompt untouched; identical blocks deduped, never resent |
| `state.ts` | Compact `.ai/minicpm-state.json` (goal/phase/evidence) + success-claim verification against test evidence |
| `think.ts` | Nudge after idle heavy-thinking turns (configurable budget) |
| `lib/shared.ts` | All pure logic (tested) |
| `lib/skills/*.md` | 4 forced + 12 dynamic skills, 50–150 tokens each |
| `lib/example-models.json` | Example MiniCPM5-2B provider/model config |
| `lib/skills/tools/*.md` | Per-tool usage cards (read, edit, write, bash). The erroring tool's card wins; else the most recently used tool's card. Shares the 2-slot dynamic budget. |
| `tests/scaffold.test.ts` | 26+ unit tests: `node --test tests/` |
| `bench/` | Benchmark harness: `bench.sh [task...]`, fixtures in `tasks/` |

## Env flags (also the benchmark matrix)

| File | Flag | Configs using it |
|---|---|---|
| skills | `SCAFFOLD_SKILLS=off\|forced\|all` (default `all`) | A=off, B=forced, C–F=all |
| guards | `SCAFFOLD_GUARDS=0` disables (also disables watchdog + turn-cap) | A–C off, D–F on |
| watchdog | `SCAFFOLD_COMPACT_AT_PERCENT` (default 80; ≤0/≥100 disables), 3-turn cooldown | D–F on |
| turn-cap | `SCAFFOLD_MAX_TURNS` (default 40, 0 disables) | D–F on |
| permit | `SCAFFOLD_PERMIT=accept-all` skips the bash gate | controlled runs only |
| state | `SCAFFOLD_STATE=0` disables | A–D off, E–F on |
| think | `SCAFFOLD_THINK=0` disables | A–E off, F on |
| think | `SCAFFOLD_THINK_BUDGET_CHARS` (default 7000), `SCAFFOLD_THINK_MAX_IDLE_TURNS` (default 2) | tuning |

The installed `pi-small-model-addons` package stays active in every config as
the constant baseline. Deliberately NOT duplicated here: write-vs-edit blocking
beyond the clobber check, repetition-cycle abort (addon covers both, with its
own tests). Our `write-guard`/`loop-guard` are thin single-call checks with
retry recipes, not run-aborts — they compose rather than double-report.

## Skill model

- **Forced** (every turn): read-first, small-diff, test-it, prove-it.
- **Phase-forced**: derived per turn from recent activity (PLANNING/INSPECTING/EDITING/TESTING/RECOVERING/DONE); e.g. RECOVERING pulls fix-it + debug.
- **Dynamic**: keyword/task/phase scoring, top 2, each ≤300 tokens.
- `state-sync` injects only when `.ai/minicpm-state.json` has content.
- Injection is a `display:false` tail message in `before_agent_start`.
  The static system prompt prefix is never rewritten (cache-friendly).

## State

`<cwd>/.ai/minicpm-state.json`: goal, phase, action, inspected[], changed[],
decisions[], failedAttempts[], testStatus, blocker, nextAction. Written only on
test results, edits, and reads of new files — never full history. Reloaded every
session, so it survives compaction.

## Verification rule

A success claim ("fixed", "tests pass", …) is supported only by a passing test
recorded AFTER the last edit. Otherwise the model gets exactly one correction
per edit. Supported claims and non-claims pass silently.

## Benchmark

Needs the local llama.cpp service up (`sudo systemctl start llama-cpp`,
then `pi -p "..."` for a smoke test). The `bench/` harness from the
original scaffold doc never landed here.

## Tests

```bash
node -e "import('$HOME/.pi/agent/extensions/lib/shared.ts').then(...)"
```

Pure logic in `lib/shared.ts` imports clean under node 24 type-stripping;
the 30-case gate matrix (whitelist, chains, redirects, inline code,
pipes, systemctl/git verbs) passes. No test runner committed; the
`tests/` and `bench/` rows from the original scaffold doc never landed
here, so they are out until someone writes them.
