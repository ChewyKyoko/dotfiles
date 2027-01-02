# Windows 11 VM

Lightweight Windows 11 Pro VM on Sakura. Images live on the shared NTFS
partition, and the installer is built locally from an official Microsoft ISO
with Tiny11 Builder in Custom mode.

## Order of operations

1. In bare-metal Windows: do the prep below, build the Tiny11 ISO, shut down.
2. In Linux: apply the host config, mount `/mnt/windows`, start the NAT network.
3. Download virtio-win, create the qcow2, create the VM.

Applying the host config is safe before step 1. Only touching `/mnt/windows`
triggers the mount, and a pre-mount probe refuses hibernated or unclean
volumes.

## Prepare the Windows side first

A hibernated Windows volume must never be mounted read-write from Linux.
In the bare-metal Windows install:

```powershell
powercfg /h off
```

Also uncheck "Turn on fast startup" in Control Panel, Power Options, "Choose
what the power buttons do". Shut Windows down fully, never leave it hibernated.

`ntfs3` refuses to mount read-write while the volume's dirty flag is set, but
it has no separate hibernation check. A oneshot `ntfs-probe.service` therefore
runs `ntfs-3g.probe --readwrite` first; the mount unit requires it and disables
the read-only fallback. The probe rejects a valid `hiberfil.sys` (hibernation
or Fast Startup) and an unclean `$LogFile`, and never clears either. On a clean
volume it may apply ntfs-3g's benign `$TXF_DATA` residency fix. Never pass
`force` and never mount a volume Windows did not shut down cleanly. Access the
path or start `mnt-windows.automount`; do not run `mount`/`mount -a` by hand,
because that bypasses the probe.

## Host setup

`modules/nixos/virtualisation.nix` enables libvirt with QEMU as the
unprivileged `qemu-libvirtd` user, `qemu_kvm`, and `swtpm` (emulated TPM
2.0). The `virt-manager` GUI is not installed; manage domains with
`virsh` (`virt-install` runs on demand via `nix shell nixpkgs#virt-manager -c virt-install`). It also automounts the Windows NTFS partition at
`/mnt/windows`
only when something accesses it, owned by kyoko with a `0077` umask. QEMU is
confined to `/mnt/windows/vm` by the explicit modes set below.

Apply and re-login (the first login picks up the `libvirtd` and
`qemu-libvirtd` groups):

```bash
sudo nixos-rebuild switch --flake .#Sakura
```

Check the mount and free space. The first `ls` triggers the automount:

```bash
ls /mnt/windows
df -h /mnt/windows
systemctl status ntfs-probe.service
```

The probe runs again on every mount trigger (it is not left active). If it fails, the mount and the VM will
not start; check its journal for hibernation or unclean-shutdown errors.

Start the libvirt NAT network once. The setting persists in `/var/lib`:

```bash
sudo virsh net-autostart --network default
sudo virsh net-start --network default
```

## Build the installer

Microsoft ISO only:

- https://www.microsoft.com/software-download/windows11
- Choose Windows 11 (multi-edition ISO), x64. The download page shows the
  SHA-256 for the selected edition and language. Compare it with `sha256sum`.

Never use modified ISOs from third-party sites, pre-activated images, or
activation bypasses. The Tiny11 output below is only a local trim of the
genuine Microsoft ISO.

Tiny11 Builder (upstream: https://github.com/ntdevlabs/tiny11builder, latest
release `winui-v0.2.0`, published 2026-10-30):

1. Download `Tiny11Builder-0.2.0-win-x64.zip` and its `.sha256` sidecar from
   https://github.com/ntdevlabs/tiny11builder/releases/latest
   Expected SHA-256:
   `88f4b958d45b87601b3dbc97c089712a3cedc7820744f980379055de604b5766`
2. Verify, extract the whole ZIP, and run `Tiny11Builder.exe`. It always asks
   for Administrator and only edits a private copy of the image.
3. Pick **Custom**. Leave every advanced or irreversible option unchecked.
4. Keep: Defender, Windows Update, Windows Recovery, Microsoft Store, Edge and
   WebView2, all services, drivers, fonts, input methods, .NET, and the
   component store. Do not run WinSxS pruning.
5. Remove only consumer apps you do not use, for example Bing apps, Weather,
   News, Clipchamp, Xbox, Solitaire, Copilot, Skype, consumer Teams, Get Help,
   Get Started, Maps, People, Feedback Hub, Quick Assist, Dev Home, and the
   Outlook and Office hub launchers. Keep OneDrive if you use it.
6. Select Windows 11 Pro and write the ISO to `C:\vm\Win11-Tiny11.iso`.
7. Record the output SHA-256 the app reports.

Why the app and not the old PowerShell script: the app pins the Microsoft
`oscdimg` download by SHA-256 and embeds its templates. `tiny11maker.ps1`
downloads `autounattend.xml` from a moving branch at runtime and downloads
`oscdimg.exe` without a pinned hash. The app is still an unsigned binary from
a repository with no license file, so run it only on your own machine.

Fallback if the bare-metal Windows is unusable: install the plain official ISO
in the VM, run the builder inside that VM, then recreate the VM from the Tiny11
ISO. Slower, but it needs no Windows host.

systemd-boot does not list Windows by default. Use the firmware boot menu
(F12 on the ThinkPad) to boot the Windows partition for the build.

## virtio drivers

Windows Setup cannot see virtio disks until the driver is loaded. Download the
driver ISO on the host, version pinned by nixpkgs:

```bash
mkdir -p /mnt/windows/vm
curl -L -o /mnt/windows/vm/virtio-win.iso \
  https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/archive-virtio/virtio-win-0.1.285-1/virtio-win.iso
sha256sum /mnt/windows/vm/virtio-win.iso
```

Expected SHA-256:
`e14cf2b94492c3e925f0070ba7fdfedeb2048c91eea9c5a5afb30232a3976331`

Create the disk. It grows on demand, so 80 GiB is a ceiling, not an immediate
80 GiB write:

```bash
qemu-img create -f qcow2 /mnt/windows/vm/win11.qcow2 80G
```

The mount gives `qemu-libvirtd` nothing by default. Grant only what the VM
needs; these modes are stored in NTFS extended attributes and survive reboots:

```bash
chmod 0711 /mnt/windows /mnt/windows/vm
chgrp qemu-libvirtd /mnt/windows/vm/win11.qcow2
chmod 0660 /mnt/windows/vm/win11.qcow2
chmod 0644 /mnt/windows/vm/*.iso
```

`qemu-libvirtd` can traverse the two directories, read the ISOs, and read-write
the qcow2, but it cannot list directories or read any other Windows file. If a
Windows chkdsk or upgrade strips the attributes, the VM fails closed with
`EACCES`; reapply these commands.

Keep free space on `/mnt/windows` well above the ISO plus expected growth.

## Create the VM

Create the domain with `virt-install` (on demand via
`nix shell nixpkgs#virt-manager -c virt-install`) or `virsh` against
`qemu:///system` (the `virt-manager` GUI is not installed), configured as:

1. Install media: local ISO `Win11-Tiny11.iso`.
2. 6144 MiB RAM, 4 vCPU.
3. Firmware `UEFI x86_64: ... (secure boot)`, machine `q35`.
4. TPM: emulated, version 2.0.
5. Disk: the existing `/mnt/windows/vm/win11.qcow2` (create it beforehand
   with `qemu-img` if missing; do not let the installer create a new
   volume), bus VirtIO (not SATA).
6. A second SATA CD-ROM with `virtio-win.iso`.
7. NIC: virtio.
8. Add SMM and Hyper-V enlightenments to the domain XML. With the VM shut
   down:

```bash
sudo virsh edit win11
```

Use this `<features>` block and keep the existing `<acpi/>` and `<apic/>`:

```xml
<features>
  <acpi/>
  <apic/>
  <smm state='on'/>
  <hyperv mode='custom'>
    <relaxed state='on'/>
    <vapic state='on'/>
    <spinlocks state='on' retries='8191'/>
    <vpindex state='on'/>
    <runtime state='on'/>
    <synic state='on'/>
    <stimer state='on'/>
    <frequencies state='on'/>
  </hyperv>
</features>
```

Also make sure the clock has `<timer name='hypervclock' present='yes'/>` and
the CPU is `host-passthrough`.

10. Add a DAC seclabel to every `<source>` under `/mnt/windows` so libvirt
    leaves the file ownership alone:

```xml
<disk type='file' device='disk'>
  <source file='/mnt/windows/vm/win11.qcow2'>
    <seclabel model='dac' relabel='no'/>
  </source>
  ...
</disk>
```

`dynamic_ownership = 1` is still needed for libvirt's NVRAM file under
`/var/lib/libvirt/qemu/nvram`; without the per-source override, libvirt would
also chown the qcow2 and restore it to the owner it recorded before starting
(`kyoko:qemu-libvirtd` with the permissions above) after shutdown.

Start the install. At "Where do you want to install Windows":

1. Load driver, browse the virtio CD, and pick `viostor\w11\amd64` for the
   virtio disk. Pick `NetKVM\w11\amd64` if the network is missing.
2. Select the 80 GiB disk.

After the first boot, run `virtio-win-guest-tools.exe` from the virtio CD and
reboot, then detach the virtio CD. For clipboard sharing and automatic display
resize, install SPICE guest tools from https://www.spice-space.org/download/windows/spice-guest-tools/
and skip its bundled older virtio drivers if asked.

## Verify after switch

```bash
systemctl status ntfs-probe.service mnt-windows.automount
sudo virsh net-list --all
sudo virsh dominfo win11 | grep -i autostart
```

With the VM running, confirm QEMU dropped privileges and can only reach the
image:

```bash
ps -o user,group,args -C qemu-system-x86_64
sudo -u qemu-libvirtd test -r /mnt/windows/vm/win11.qcow2 && echo image-ok
sudo -u qemu-libvirtd ls /mnt/windows 2>/dev/null && echo LEAK || echo confined
ls -l /var/lib/libvirt/qemu/nvram/
```

The third command must print `confined` (0711 on `/mnt/windows` allows
traversal but not listing). The NVRAM file should be owned by `qemu-libvirtd`
while libvirt runs.

## Notes

- Launch/stop the VM with the `winrdp` hotkey (Super+Alt+W): it starts
  the VM if needed, opens RDP, and gracefully shuts the VM down (freeing
  RAM/CPU) when the RDP window closes or the hotkey is pressed again to
  cancel. Log: `~/.local/state/winrdp.log`; pidfile in
  `$XDG_RUNTIME_DIR/winrdp.pid` (fallback `${XDG_STATE_HOME:-$HOME/.local/state}/winrdp.pid`).
- QEMU's secure firmware supports Secure Boot and SMM, but its variables
  template starts with no keys enrolled, so Secure Boot stays in setup mode.
  Windows 11 installs fine with UEFI plus TPM 2.0. Enrolling keys is optional.
- Activation is yours to provide: use a legitimate Windows 11 Pro key. The
  laptop's OEM firmware license does not move into a VM, and the builder
  contains no activation bypass.
- The VM does not autostart. Do not enable per-domain autostart
  (`virsh autostart win11`): libvirt honors it even with
  `onBoot = "ignore"`. Verify
  with `sudo virsh dominfo win11 | grep Autostart`. Host shutdown sends ACPI
  shutdown to running guests.
- QEMU runs as `qemu-libvirtd`, not root, and can only reach `/mnt/windows/vm`.
  If a guest refuses to start, check `journalctl -u libvirtd`, `dmesg`, and
  `ls -l /mnt/windows/vm` for ownership or AppArmor denials.
- `/dev/kvm` and `/dev/vhost-net` are mode `0666` here, so `qemu-libvirtd`
  needs no `kvm` group. If a future udev change tightens them, add the user to
  `kvm`.
- qcow2 on NTFS over NVMe is usable but slower than ext4. If the VM feels
  I/O-bound, move the image to an ext4 volume later.
