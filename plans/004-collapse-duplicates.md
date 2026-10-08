# Plan 004: Collapse four duplicated single-source declarations

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- modules/system/desktop.nix modules/system/steam.nix modules/system/sddm.nix modules/home/mango.nix hosts/Sakura/home.nix hosts/RoundBox/home.nix flake.nix`
> If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P2
- **Effort**: S
- **Risk**: LOW
- **Depends on**: 001 (touches `steam.nix`; run after 001 lands or rebase)
- **Category**: tech-debt
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

Four declarations each have two homes for one truth: portal mappings (system
+ home copies that already risk drift), the home import list (identical files
per host), the SDDM Qt package set (two lists 4 lines apart), and a Steam
"option" with one constant-`true` consumer. Each is a one-edit fix today and
a forgotten-second-edit bug tomorrow. All four are mechanical, verifiable by
`flake check` plus one graphical login.

## Current state

1. **Portals**: `modules/system/desktop.nix:63-71`
   (`xdg.portal.config.mango` with `lib.mkForce`, five mappings) duplicates
   `modules/home/mango.nix:341-348` (`mango-portals.conf`, same five
   mappings). Keep the system one (NixOS-native), delete the home one.
   Note: `hosts/Sakura/default.nix:20-23` has a Sakura-only
   `wlr.settings.screencast` fragment, leave it alone (out of scope).
2. **Home wrappers**: `hosts/Sakura/home.nix` and
   `hosts/RoundBox/home.nix` are byte-identical (verified by `diff`):
   ```nix
   { ... }:
   {
       imports = [
           ../../modules/home/shared.nix
           ../../modules/home/mango.nix
           ../../modules/home/opencode.nix
       ];
   }
   ```
   The per-host file is referenced from `flake.nix` `mkHost` via
   `./hosts/${hostName}/home.nix`. Replace both files' bodies with a single
   shared import, minimal approach: make each host file import one new
   `modules/home/default.nix` containing the three imports (two one-line
   host files + one 9-line shared file beats deleting the host files, which
   would require editing `flake.nix`'s host-file convention).
3. **SDDM packages**: `modules/system/sddm.nix:11-17` (`extraPackages`:
   enfield, qt5compat, qtmultimedia, qtsvg, qtvirtualkeyboard) overlaps
   `:21-25` (`environment.systemPackages`: enfield, qtsvg,
   qtvirtualkeyboard). Hoist into a `let` and reference from both.
4. **Steam option**: `modules/system/steam.nix:3-11` defines
   `options.desktop.steam.enable`, sole consumer
   `modules/system/desktop.nix:61` sets it unconditionally `true`, neither
   host mentions steam. Inline the `programs.steam` config into
   `desktop.nix`, delete `steam.nix`, remove it from imports (check where
   `steam.nix` is imported, likely `modules/system/default.nix` or
   `desktop.nix` imports; find and update).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Verify | `nix flake check --no-build` | exit 0 |

## Scope

**In scope**:
- `modules/system/desktop.nix`
- `modules/system/steam.nix` (delete)
- `modules/system/sddm.nix`
- `modules/home/mango.nix` (delete portal block only)
- `modules/home/default.nix` (create)
- `hosts/Sakura/home.nix`, `hosts/RoundBox/home.nix`
- The file that imports `steam.nix` (import-list edit only)

**Out of scope** (do NOT touch):
- `hosts/Sakura/default.nix:20-23` screencast fragment.
- `remotePlay`/`dedicatedServer` semantics (plan 001 owns those lines;
  rebase onto 001 first).
- Splitting `desktop.nix` by concern (a different, larger job).
- `flake.nix` host-file convention.

## Git workflow

- Branch: `advisor/004-collapse-duplicates`
- Commit per step (4 commits) or one commit; message style matches repo,
  e.g. `refactor: single-source portal config, home imports, sddm Qt set, steam`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Keep one portal declaration

Delete the `xdg.configFile."xdg-desktop-portal/mango-portals.conf"` block
(`mango.nix:341-348`), keeping system `xdg.portal.config.mango` untouched.

**Verify**: `grep -rn "mango-portals" modules/ hosts/` → no matches; `nix
flake check --no-build` → exit 0.

### Step 2: Share the home import list

Create `modules/home/default.nix` with the three imports; replace both host
`home.nix` bodies with `{ ... }: { imports = [ ../../modules/home/default.nix ]; };`
(adjust relative path depth: host files sit at `hosts/<H>/`, so the path is
correct as written).

**Verify**: `diff hosts/Sakura/home.nix hosts/RoundBox/home.nix` → identical;
`nix flake check --no-build` → exit 0.

### Step 3: Dedupe the SDDM Qt set

In `modules/system/sddm.nix`, hoist the common packages into a `let`
(e.g. `qtGreeterDeps = with pkgs.kdePackages; [ qtsvg qtvirtualkeyboard ];`
plus enfield) and reference from both `extraPackages` and
`environment.systemPackages`. If you discover both lists are required by
different mechanisms, keep both and add a one-line comment saying so
instead, then this step is a non-change, still a valid outcome.

**Verify**: `nix flake check --no-build` → exit 0; graphical login still
shows the enfield greeter (manual, next reboot, note in commit message it
is unverified until then if you cannot reboot).

### Step 4: Inline the Steam option

Move the `programs.steam` block into `modules/system/desktop.nix` next to
the existing `desktop.steam.enable = true;` line (replacing that line),
delete `modules/system/steam.nix`, and remove its import wherever listed.

**Verify**: `grep -rn "desktop.steam" modules/ hosts/` → no matches;
`nix flake check --no-build` → exit 0.

## Test plan

- `nix flake check --no-build` after every step (each step is independently
  verifiable and the tree is never broken between steps).
- Manual after next reboot/login (outside plan scope): portals behave
  (`xdg-desktop-portal` logs), greeter renders, Steam launches.

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `grep -rn "mango-portals" modules/ hosts/` returns no matches
- [ ] `grep -rn "desktop.steam\|steam.nix" modules/ hosts/ flake.nix` returns no matches
- [ ] `ls modules/system/steam.nix` → no such file
- [ ] `nix flake check --no-build` exits 0
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- Any "Current state" excerpt doesn't match (another plan moved it).
- Plan 001 hasn't landed and `steam.nix` contents differ from the excerpt
  (rebase onto 001 first, do not re-decide the firewall lines here).
- The SDDM package lists turn out load-bearing in both scopes for a reason
  you can't verify, comment instead of merging, and say so.
- `steam.nix` is imported from somewhere unexpected with additional
  consumers of the option.

## Maintenance notes

- Reintroduce `desktop.steam.enable` only when a host actually diverges.
- New home modules go in `modules/home/default.nix` once, never per host.
- New portal backends go in `xdg.portal.config` only.
