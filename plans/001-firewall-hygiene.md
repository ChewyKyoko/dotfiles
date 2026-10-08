# Plan 001: Close unneeded firewall ports (SRCDS 27015, SSH 22)

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- modules/system/steam.nix modules/system/network.nix`
> If any in-scope file changed since this plan was written, compare the
> "Current state" excerpts against the live code before proceeding; on a
> mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: security
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

Two firewall holes exist for services that are not configured: Steam's
`dedicatedServer.openFirewall` opens TCP+UDP 27015 (including the SRCDS Rcon
remote-admin port) with no game server anywhere in the repo, and
`allowedTCPPorts` pre-opens SSH 22 while no host enables `services.openssh`.
Today nothing listens, so nothing breaks by closing them, but the rules
misdocument intent and will silently expose a listener the day one appears.

## Current state

- `modules/system/steam.nix`, sole Steam config, gated on
  `desktop.steam.enable` (always true, see plan 004):
  ```nix
  programs.steam = {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
  };
  ```
- `modules/system/network.nix`, firewall ports (lines ~8-12):
  ```nix
  allowedTCPPorts = [
      22      # ssh
      59010   # gpu-screen-recorder relay (msnap)
      59011   # gpu-screen-recorder relay (msnap)
      25565   # Minecraft server (LAN play)
  ];
  ```
- Verified: repo-wide grep for `openssh|sshd` in `*.nix` returns zero hits.
  `remotePlay.openFirewall` stays (Remote Play is a client feature, keep it).
  Port 25565 stays (documents LAN Minecraft play).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Verify | `nix flake check --no-build` | exit 0, both hosts evaluate |

## Scope

**In scope**:
- `modules/system/steam.nix`
- `modules/system/network.nix`

**Out of scope** (do NOT touch):
- `remotePlay.openFirewall`, client feature, keep.
- Ports 59010/59011/25565 and all UDP rules.
- Any `services.openssh` addition, out of scope; openssh enables its own
  firewall rule automatically if ever added.

## Git workflow

- Branch: `advisor/001-firewall-hygiene`
- One commit; message style matches repo (`git log --oneline`): e.g.
  `fix: close unneeded SRCDS and SSH firewall ports`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Drop the SRCDS firewall rule

In `modules/system/steam.nix`, delete the line
`dedicatedServer.openFirewall = true;`, keeping `enable` and
`remotePlay.openFirewall`.

**Verify**: `grep -n "dedicatedServer" modules/system/steam.nix` → no matches.

### Step 2: Drop the pre-opened SSH port

In `modules/system/network.nix`, delete the line `22      # ssh` from
`allowedTCPPorts`, keeping the other three entries and their comments.

**Verify**: `grep -n "allowedTCPPorts" -A6 modules/system/network.nix`
→ shows 59010, 59011, 25565 only.

### Step 3: Evaluate both hosts

**Verify**: `nix flake check --no-build` → exit 0.

## Test plan

No test suite exists in this repo (dotfiles repo; `flake check` is the gate).
Manual confirmation is a firewall-rules diff after the next system rebuild,
which is outside this plan's scope, evaluation success is sufficient here.

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `grep -rn "dedicatedServer" modules/` returns no matches
- [ ] `grep -n "22 " modules/system/network.nix` returns no matches
- [ ] `nix flake check --no-build` exits 0
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- The code at the locations in "Current state" doesn't match the excerpts.
- `flake check` fails for reasons related to these files.
- You find a host or module that actually enables `services.openssh` or a
  dedicated game server (the assumption "nothing listens" is false).

## Maintenance notes

- If a real SRCDS is ever hosted, scope it with interface rules instead of a
  global open.
- If sshd is ever enabled, `services.openssh.openFirewall` (default true)
  opens port 22 automatically, do not re-add a manual rule.
