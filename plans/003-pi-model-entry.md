# Plan 003: Remove the unservable SmolLM3 model entry from pi config

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- modules/home/pi.nix modules/system/services.nix`
> If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

`pi.nix` offers two local models (`minicpm`, `SmolLM3 3B`) on one
`llama-cpp` provider, but the backing `services.llama-cpp` server is pinned
to a single preset with `--models-max 1 --parallel 1`. Selecting SmolLM3 in
the pi CLI cannot succeed against this server, a dead menu choice that
confuses exactly when testing fallbacks. Deleting the entry (not enabling a
second slot, that is a VRAM/stability tradeoff for another day) is the
minimal fix.

## Current state

- `modules/home/pi.nix` (~lines 27-53): provider `llama-cpp`,
  `baseUrl = "http://127.0.0.1:8080/v1"`, `models = [ { id = "minicpm"; … }
  { id = "SmolLM3 3B"; name = "SmolLM3 3B (local)"; reasoning = false;
  contextWindow = 32768; maxTokens = 4096; samplingParams = { temperature
  = 0.7; }; } ]`.
- `modules/system/services.nix` (~lines 24-44): `modelsPreset` contains only
  `"minicpm"`; `extraFlags` includes `"--parallel" "1" "--models-max" "1"`.
- Keep the `minicpm` entry byte-identical (contextWindow 32768, maxTokens
  4096, temperature 0.3, reasoning true).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Verify | `nix flake check --no-build` | exit 0 |

## Scope

**In scope**:
- `modules/home/pi.nix` (delete the SmolLM3 object only)

**Out of scope** (do NOT touch):
- `modules/system/services.nix`, server stays single-slot by design.
- The `minicpm` entry, provider URL, or any other pi setting.
- Enabling parallel models / adding a second preset.

## Git workflow

- Branch: `advisor/003-pi-model-entry`
- One commit; message style matches repo: e.g.
  `fix: drop SmolLM3 entry the single-slot server cannot serve`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Delete the SmolLM3 model object

In `modules/home/pi.nix`, remove the entire `{ id = "SmolLM3 3B"; … }`
object from the provider's `models` list, leaving a single-element list with
`minicpm`. Preserve Nix formatting (this file uses tabs).

**Verify**: `grep -n "SmolLM3" modules/home/pi.nix` → no matches.

### Step 2: Evaluate

**Verify**: `nix flake check --no-build` → exit 0.

## Test plan

No test suite in this repo; evaluation is the gate. Runtime reselection
behavior (pi CLI model menu) is verified by hand after the next HM
activation, outside this plan's scope.

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `grep -rn "SmolLM3" modules/ hosts/ flake.nix` returns no matches
- [ ] The `minicpm` entry is unchanged (`git diff` shows deletion only)
- [ ] `nix flake check --no-build` exits 0
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- The server side changed (a second preset exists in `services.nix`, or
  `--models-max` is no longer 1), the premise flips and the right fix may
  be keeping the entry.
- `flake check` fails for reasons related to `pi.nix`.

## Maintenance notes

- If a second model is ever served (new preset + parallel slots), re-add the
  client entry in the same commit as the server change, never one without
  the other.
- The shared `32768` context window is hand-synced between `pi.nix` and
  `services.nix` `-c` flag; changing one means changing both.
