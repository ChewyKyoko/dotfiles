# Plan 005: Add a one-command check for runtime scripts and emoji logic

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- modules/home/quickshell/conf/scripts modules/home/quickshell/conf/utilities/emoji README.md AGENTS.md`
> If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: tests
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

`nix flake check` never executes the repo's runtime logic: four shell
scripts (clipboard pipeline, thumbnail generation, theme switching, emoji
DB download) and the emoji filter/parse JS fail silently at runtime
(empty UI, no signal before or after deploy). The gate is one command:
`bash -n` + shellcheck over the scripts, `node --test` asserts over the two
pure JS functions, covers the actual gap without chasing coverage
percentages on a dotfiles repo. Explicit non-goal: QML coverage, test
frameworks, fixtures.

## Current state

- Scripts (all under `modules/home/quickshell/conf/scripts/`):
  `cliphist-visual.sh`, `download_emojis.sh`, `generate-thumbs.sh`,
  `set-theme` (extensionless, include it explicitly, globs like `*.sh`
  miss it).
- `modules/home/quickshell/conf/utilities/emoji/EmojiLogic.js` exports (at
  least) two pure functions: `filterEmojis(baseItems, queryStr)` (line 1)
  and `parseEmojiJson(textBody)` (line 31). Check the file's export style
  before writing the test (CommonJS `module.exports` vs ES `export`,
  match it. `node --test` handles either with the right import syntax).
- `shellcheck` is NOT installed on this machine; `node` IS
  (`/etc/profiles/per-user/kyoko/bin/node`). Run shellcheck ephemerally via
  `nix shell nixpkgs#shellcheck --command sh -c '…'`, do NOT add it to any
  package list (minimalist: no new committed dependency for a check tool).
- `README.md` (27 lines, apps list + credits) and `AGENTS.md` (5 lines, git
  policy only) have no verification section, the gate must be documented
  in both, in one line each, or the next agent won't find it.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Syntax | `bash -n <script>` | exit 0 per script |
| Lint | `nix shell nixpkgs#shellcheck --command sh -c 'shellcheck <scripts>'` | exit 0, no findings |
| JS tests | `node --test <testfile>` | all pass |
| Eval gate | `nix flake check --no-build` | exit 0 |

## Scope

**In scope** (files you may create/modify):
- Create: `modules/home/quickshell/conf/utilities/emoji/EmojiLogic.test.js`
  (or `.mjs` to match the source module style, decide in Step 2)
- Modify: `README.md` (one-line gate mention), `AGENTS.md` (one-line gate
  mention)
- Read-only everything else.

**Out of scope** (do NOT touch):
- Any production code change (scripts, JS, QML, Nix), this plan is
  additive checks only. If a check finds a real bug, report it; do not fix
  it here.
- Adding shellcheck/node to `home.packages` or `systemPackages`.
- QML tests, frameworks, CI config.

## Git workflow

- Branch: `advisor/005-script-checks`
- One commit; message style matches repo: e.g.
  `chore: static checks for runtime scripts and emoji logic`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Syntax-check all four scripts

Run `bash -n` over each of the four scripts (name `set-theme` explicitly).

**Verify**: all four exit 0.

### Step 2: Shellcheck all four scripts

Run shellcheck ephemerally:
`nix shell nixpkgs#shellcheck --command sh -c 'shellcheck modules/home/quickshell/conf/scripts/cliphist-visual.sh modules/home/quickshell/conf/scripts/download_emojis.sh modules/home/quickshell/conf/scripts/generate-thumbs.sh modules/home/quickshell/conf/scripts/set-theme'`

**Verify**: exit 0 with no warnings. If warnings appear that are clearly
false positives for this environment, you may add at most one
`# shellcheck disable=` line per warning with the code justified, but a
clean pass with zero disables is the expected outcome; more than three
disables is a STOP (reassess rather than annotating everything).

### Step 3: Add node asserts for the two pure functions

Read `EmojiLogic.js` fully (it is small). Write
`modules/home/quickshell/conf/utilities/emoji/EmojiLogic.test.js` using
only `node:test` + `node:assert/strict` (stdlib only, no framework).
Cover exactly: `filterEmojis` empty-query returns all, non-matching query
returns empty, case-insensitivity; `parseEmojiJson` valid input parses to
expected shape, invalid JSON throws. 5-6 asserts total. Match the source
file's module style for the import.

**Verify**: `node --test
modules/home/quickshell/conf/utilities/emoji/EmojiLogic.test.js` → all
pass, and the output shows the new test count.

### Step 4: Document the gate in one line each

Append to `README.md` and `AGENTS.md` a single line naming the check
command, e.g.: ``Static checks: `bash -n` + `shellcheck` over
`modules/home/quickshell/conf/scripts/*` and `node --test` on
`EmojiLogic.test.js`.`` Keep each file's existing style (terse).

**Verify**: `grep -c "shellcheck" README.md AGENTS.md` → at least 1 each.

## Test plan

The new test file IS the test plan for JS; Steps 1-2 are the test plan for
shell. No further tests.

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `bash -n` exits 0 on all four scripts
- [ ] shellcheck (ephemeral) reports zero findings on all four scripts
- [ ] `node --test` on the new test file passes (≥5 asserts)
- [ ] `nix flake check --no-build` exits 0 (nothing in eval broken)
- [ ] README.md and AGENTS.md each mention the gate
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- `EmojiLogic.js` has no pure importable functions (file shape differs from
  "Current state"), do not test QML-bound code instead.
- A check surfaces a real bug in a script, report it, don't fix it here.
- Shellcheck needs more than three disables, or `nix shell` cannot fetch
  shellcheck (offline), report and fall back to `bash -n` only.
- Any step requires touching production code or adding a package.

## Maintenance notes

- New scripts under `conf/scripts/` must pass the same two commands.
  Point reviewers at this plan to enforce it.
- If emoji logic grows beyond pure functions, revisit (QML testing is a
  different job, explicitly deferred).
