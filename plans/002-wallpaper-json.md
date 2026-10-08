# Plan 002: Write wallpaper-state.json with jq instead of unescaped heredoc

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- modules/home/quickshell/conf/scripts/set-theme modules/home/mango.nix`
> If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

Two writers persist the wallpaper choice as JSON via shell heredoc with the
raw path interpolated. A wallpaper filename containing `"`, `\`, or a
newline produces invalid JSON, so `shell.qml`'s FileView/JsonAdapter watcher
fails to parse and the wallpaper silently stays stale. Generating the JSON
with `jq --arg` fixes both writers identically with zero behavior change for
normal paths.

## Current state

- `modules/home/quickshell/conf/scripts/set-theme` (lines ~18-20):
  ```sh
  cat > "$CACHE_DIR/wallpaper-state.json" <<EOF
  {"wallpaper_path": "$WALLPAPER"}
  EOF
  ```
- `modules/home/mango.nix` (lines ~333-335, inside the autostart script):
  ```sh
  cat > "$CACHE_DIR/wallpaper-state.json" << EOF
  {"wallpaper_path": "$WALLPAPER"}
  EOF
  ```
- `jq` availability: `jq` is already a declared dependency of the screenshot
  stack (`modules/home/shared.nix` lists it for msnap), so no new dependency
  is introduced by using it here.
- Repo convention: shell scripts live under
  `modules/home/quickshell/conf/scripts/`; the mango autostart script is an
  inline string in `mango.nix` (keep it inline, do not extract it).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Verify eval | `nix flake check --no-build` | exit 0 |
| Verify JSON | `echo ... \| jq empty` idiom in steps | exit 0 |

## Scope

**In scope**:
- `modules/home/quickshell/conf/scripts/set-theme`
- `modules/home/mango.nix` (only the heredoc block; nothing else)

**Out of scope** (do NOT touch):
- The plain-text `current-wallpaper` writes next to each heredoc.
- `shell.qml` / `Wallpaper.qml` consumers.
- Extracting the mango autostart script into its own file.

## Git workflow

- Branch: `advisor/002-wallpaper-json`
- One commit; message style matches repo: e.g.
  `fix: escape wallpaper path via jq in both state writers`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Fix set-theme

In `modules/home/quickshell/conf/scripts/set-theme`, replace the heredoc:
```sh
cat > "$CACHE_DIR/wallpaper-state.json" <<EOF
{"wallpaper_path": "$WALLPAPER"}
EOF
```
with:
```sh
jq -n --arg p "$WALLPAPER" '{wallpaper_path: $p}' > "$CACHE_DIR/wallpaper-state.json"
```

**Verify**: `bash -n modules/home/quickshell/conf/scripts/set-theme` → exit 0,
and simulate: `WALLPAPER='a"b\c' CACHE_DIR=/tmp/wptest bash -c` the relevant
lines (or replicate inline) then `jq empty /tmp/wptest/wallpaper-state.json`
→ exit 0 and content `{"wallpaper_path":"a\"b\\c"}`.

### Step 2: Fix the mango autostart writer

Apply the identical replacement to the heredoc inside `modules/home/mango.nix`
(~line 333), preserving the surrounding Nix string indentation.

**Verify**: `nix flake check --no-build` → exit 0 (proves the Nix string
still evaluates).

### Step 3: Confirm no other unescaped writer exists

**Verify**: `grep -rn "wallpaper_path" --include="*" modules/ | grep -v jq`
→ only comments or the two fixed sites remain (both now using jq).

## Test plan

- `bash -n` on `set-theme` (syntax).
- Adversarial-path simulation from Step 1 (`a"b\c`): valid JSON out.
- `nix flake check --no-build`: both hosts still evaluate (covers mango.nix).

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `grep -rn 'wallpaper_path": "\$' modules/` returns no matches
  (no raw interpolation into JSON remains)
- [ ] `bash -n modules/home/quickshell/conf/scripts/set-theme` exits 0
- [ ] `nix flake check --no-build` exits 0
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- The heredocs in "Current state" don't match (already fixed or moved).
- `jq` is not resolvable in the runtime PATH of these scripts (then say where
  it is missing instead of adding a dependency yourself).
- `flake check` fails for reasons related to `mango.nix`.

## Maintenance notes

- If a third wallpaper writer appears, it must use the same `jq --arg`
  pattern, grep for `wallpaper-state.json` in review.
- The plain-text `current-wallpaper` file needs no escaping (consumed via
  `cat`, not parsed).
