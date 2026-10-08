# Plan 006: Fill in RoundBox disk UUIDs on RoundBox hardware

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving to the
> next step. If anything in the "STOP conditions" section occurs, stop and
> report, do not improvise. When done, update the status row for this plan
> in `plans/README.md`, unless a reviewer dispatched you and told you they
> maintain the index.
>
> **Drift check (run first)**: `git diff --stat 0ca8155..HEAD -- hosts/RoundBox/hardware-configuration.nix`
> If the file changed since this plan was written, compare against the live
> content before proceeding; on a mismatch, treat it as a STOP condition.

## Status

- **Priority**: P1
- **Effort**: S
- **Risk**: LOW
- **Depends on**: none
- **Category**: tech-debt
- **Planned at**: commit `0ca8155`, 2026-10-07

## Why this matters

`hosts/RoundBox/hardware-configuration.nix` still contains the literal
placeholders `YOUR-ROOT-UUID` and `YOUR-BOOT-UUID`. RoundBox evaluates but
can never build or boot with these. This plan fills in the real UUIDs from
the machine itself. It MUST run on RoundBox (or with its disks visible).
UUIDs from any other machine are wrong.

## Current state

- `hosts/RoundBox/hardware-configuration.nix:17-24`:
  ```nix
  # You'll need to update these with your actual disk UUIDs
  fileSystems."/" =
    { device = "/dev/disk/by-uuid/YOUR-ROOT-UUID";
      fsType = "ext4";
    };

  fileSystems."/boot" =
    { device = "/dev/disk/by-uuid/YOUR-BOOT-UUID";
      fsType = "vfat";
      options = [ "fmask=0077" "dmask=0077" ];
    };
  ```
- File header says: regenerate with `nixos-generate-config`.
- Everything else in the file (kernel modules `xhci_pci ahci nvme
  usb_storage sd_mod`, `kvm-amd`, microcode) is genuine AMD-desktop content.
  Keep it. Replace ONLY the two device lines (or the whole file with fresh
  generator output, preserving the header comment).

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Identify disks | `ls -l /dev/disk/by-uuid/` | shows real UUIDs |
| Regenerate (pref.) | `sudo nixos-generate-config --show-hardware-config` | prints config with real UUIDs |
| Verify | `nix flake check --no-build` | exit 0 |

## Scope

**In scope**:
- `hosts/RoundBox/hardware-configuration.nix` (two device lines, or full
  regenerated body)

**Out of scope** (do NOT touch):
- `hosts/Sakura/*` (already has real UUIDs, confirmed, do not touch).
- Any other host, module, or flake file.

## Git workflow

- Branch: `advisor/006-roundbox-uuids`
- One commit; message style matches repo: e.g.
  `fix: real disk UUIDs for RoundBox hardware config`
- Do NOT push or open a PR unless the operator instructed it.

## Steps

### Step 1: Confirm you are on RoundBox

**Verify**: `hostname` → RoundBox (or the disks in
`/dev/disk/by-uuid/` are recognizably RoundBox's). If this is Sakura or any
other machine, STOP, UUIDs gathered here would brick the config.

### Step 2: Replace the placeholders

Preferred: `sudo nixos-generate-config --show-hardware-config`, take its
`fileSystems."/"` and `fileSystems."/boot"` `device` lines, and paste them
over the two placeholder lines, keeping `fsType` and `options` as they are.
Fallback: read UUIDs from `ls -l /dev/disk/by-uuid/` matched to the known
root/boot partitions and edit the two lines by hand.

**Verify**: `grep -n "YOUR-" hosts/RoundBox/hardware-configuration.nix` →
no matches; both device lines match `/dev/disk/by-uuid/<hex-with-dashes>/`.

### Step 3: Evaluate

**Verify**: `nix flake check --no-build` → exit 0.

## Test plan

Evaluation only. A real install/boot test on RoundBox is outside this plan
(needs the physical machine's install flow); evaluation success plus
well-formed UUID lines is the done bar.

## Done criteria

Machine-checkable. ALL must hold:

- [ ] `grep -c "YOUR-" hosts/RoundBox/hardware-configuration.nix` returns 0
- [ ] Both `device` lines parse as `/dev/disk/by-uuid/<uuid>`
- [ ] `nix flake check --no-build` exits 0
- [ ] No files outside the in-scope list are modified (`git status`)
- [ ] `plans/README.md` status row updated

## STOP conditions

Stop and report back (do not improvise) if:

- You are not on RoundBox (wrong-machine UUIDs are worse than placeholders).
- The generator output disagrees with the file beyond the two device lines
  (different kernel modules, filesystems), report the diff, don't freelance.
- The file already has real UUIDs (someone fixed it, close as REJECTED).

## Maintenance notes

- Machine #3 gets the same treatment: generate on the hardware, never copy
  UUIDs between hosts. (Future README host table should say this.)
