[![System Build](https://github.com/Confused-Engineer/nixos/actions/workflows/build.yml/badge.svg)](https://github.com/Confused-Engineer/nixos/actions/workflows/build.yml) [![Update Flake](https://github.com/Confused-Engineer/nixos/actions/workflows/flake-update.yml/badge.svg)](https://github.com/Confused-Engineer/nixos/actions/workflows/flake-update.yml)
# nixos

Multi-machine NixOS configuration in the [dendritic
pattern](https://github.com/mightyiam/dendritic): one flake, sixteen
hosts, where **every `.nix` file under `modules/` is a
[flake-parts](https://flake.parts) module** and is loaded automatically by
[import-tree](https://github.com/vic/import-tree). No file is imported by
path and there are no import lists to keep in sync. A file declares what it
contributes, and hosts pick the features they want by name.

## Layout

```
.
├── flake.nix                 # inputs only — outputs = import-tree ./modules
├── pkgs/<name>/package.nix   # custom packages (plain derivations, auto-discovered)
└── modules/                  # every file here is a flake-parts module
    ├── flake-parts.nix       # enables flake.modules, declares flake.lib, systems
    ├── pkgs-overlay.nix      # overlay exposing pkgs/<name> as pkgs.<name>
    ├── hosts.nix             # hosts.<name> -> flake.nixosConfigurations.<name>
    ├── lib/                  # flake.lib helpers (mkNvidiaSuspendFix, mkExt4DataMount)
    ├── profiles/             # what a kind of machine shares, one per role:
    │                         #   workstation-base, laptop-base,
    │                         #   server-base (all servers), server-vm (Proxmox VMs), server-lxc (LXCs)
    ├── nix/                  # nix and nixpkgs themselves: nixpkgs, attic-cache,
    │                         #   nix-gc, nix-gentle-builds, auto-upgrade
    ├── system/               # OS-level features: bootloader, locale, yubikey, cosmic-desktop
    ├── proxmox/              # proxmox-vm (VM disk layout + guest hardware), vm-data-disk
    ├── services/             # blocky, docker-socket-proxy, swarm-node, system-api
    ├── users/
    │   ├── david.nix         # david: account, david-base + david-workstation homes
    │   ├── home-manager.nix  # home-manager integration (gives david-base)
    │   └── ssh-keys.nix      # authorized SSH keys, single source (`config.sshKeys`)
    ├── apps/                 # firefox, flatpak, lact, steam, bash, mangohud, streamcontroller, hermes-gateway
    ├── hardware/             # xbox-controller, gpu-intel, gpu-nvidia, headset-arctis-nova-pro
    └── hosts/<host>/         # one directory per machine (see below)
        ├── desktop/  laptop/  g5-5587/  surface/
        ├── attic/            # atticd binary cache
        ├── server-template/  # disko-partitioned Proxmox VM template
        ├── controller/  music-assist/   # container hosts
        ├── dns/              # dns1 + dns2: Blocky DNS resolvers (LXC)
        ├── nextcloud/        # Nextcloud AIO (Docker) + NFS borg backups
        ├── swarm-nfs/        # NFS server for the swarm stacks (/mnt/configs)
        ├── hermes/           # headless Hermes agent VM (CLI + signal-cli)
        └── nixswarm/         # nixswarm-1/2/3: Docker Swarm nodes (NFS + keepalived VIP)
```

## How it fits together

- **Aspects.** A feature file publishes one or more modules into the
  `flake.modules.<class>.<name>` registry, e.g. `modules/apps/steam.nix`
  defines both `flake.modules.nixos.steam` and
  `flake.modules.homeManager.steam`. One feature, one file, every class
  it touches.
- **Importing an aspect turns it on.** No `enable` flags. A host lists
  what it wants:
  ```nix
  imports = with self.modules.nixos; [ nixpkgs attic-cache steam gpu-nvidia ... ];
  ```
- **Options are named after the aspect.** Anything an aspect lets a host
  tune lives under `custom.<aspect>.*`, e.g. `custom.firefox.privacy`,
  `custom.gpu-nvidia.open`, `custom.server-vm.containerEngine`,
  `custom.steam.shaderThreads`.
- **A host is a directory.** `modules/hosts/<host>/configuration.nix`
  declares `hosts.<host>` (`hosts.<host>.channel = "unstable";`, or `{ }`
  for stable `nixpkgs`) and the host module `flake.modules.nixos.<host>`;
  `modules/hosts.nix` turns each `hosts.<host>` into
  `flake.nixosConfigurations.<host>`. Groups of identical hosts
  (`nixswarm/`, `dns/`) generate their members from one file.
  Every other file in that directory (`hardware.nix`, `data-mounts.nix`,
  `docker-specialisation.nix`, `containers.nix`, `home.nix`, …) adds to the same
  `flake.modules.nixos.<host>`, and the module system merges them.
- **Shared values without relative imports.** Inside a module, other
  aspects are `self.modules.<class>.<name>`, helpers are
  `self.lib.<name>`, and SSH keys are the top-level `config.sshKeys.<person>`.
  Flake inputs are in scope as `inputs`, so NixOS and home-manager modules
  need no `specialArgs`.
- **Files import-tree skips.** Only `*.nix` files are loaded, and any path
  containing `/_` is ignored. Use a `_`-prefixed name for a plain Nix file
  that isn't a module. Non-Nix files (e.g. a `.env.example`) can sit
  anywhere.
- **Module order is part of the output.** List options
  (`environment.systemPackages`, `home.packages`, …) merge in module order,
  which changes derivation hashes. Host import lists follow a fixed order
  (base, apps, hardware, os, systemd) so they stay comparable. Reordering
  is harmless but will show up as a rebuild.

### Checking a refactor didn't change anything

Identical toplevel drvPaths mean identical systems. Don't evaluate every
host locally on a small VM (the hermes VM runs out of memory); let CI do it:

```bash
# Evaluate every host on a branch; the log prints each toplevel drvPath.
gh workflow run eval-hosts.yml --ref <branch>
# Pull "host hash" pairs out of a finished run, then `join` two runs' files.
gh run view <run-id> --log \
  | grep -oE '/nix/store/[a-z0-9]{32}-nixos-system-[a-z0-9-]+-[0-9]' \
  | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*-nixos-system-(.*)-[0-9]$|\2 \1|' \
  | sed 's/-lxc-proxmox//' | sort > run-<run-id>.txt
```

A changed hash only says *something* changed. To see what, evaluate the
options you care about on both commits and diff them, with memory capped
so the machine stays usable:

```bash
git worktree add /tmp/wt-main origin/main
systemd-run --user --wait --pipe -q -p MemoryMax=3G \
  nix eval --json /tmp/wt-main#nixosConfigurations.desktop.config \
  --apply 'c: map (p: p.name) c.home-manager.users.david.home.packages'
# ...same for the branch, then diff the sorted lists
```

On a real workstation, `nvd diff /run/current-system result` after a
`nixos-rebuild build` shows the package-level difference.

## Building

```bash
sudo nixos-rebuild switch --flake .#$(hostname)
```

Or pull straight from GitHub on any host:

```bash
sudo nixos-rebuild switch --flake github:Confused-Engineer/nixos#desktop --refresh
```

## Installing `server-template` (Proxmox VM)

`server-template` is a disko-partitioned Proxmox VM template — stable NixOS,
no home-manager, SSH-key-only login. Installed from the NixOS ISO's CLI,
not `nixos-rebuild`.

**In Proxmox first:** BIOS = OVMF (UEFI) with an EFI disk added, machine
type `q35`, SCSI controller `VirtIO SCSI single`, disk bus **SCSI** (so it
shows up as `/dev/sda`), QEMU Guest Agent enabled in Options, NixOS
minimal ISO attached. Give the VM **at least 4GB RAM** for the install —
the live ISO's root is a RAM-backed tmpfs, and evaluating this flake
fetches several inputs (`nixpkgs`, `nixpkgs-unstable`, `home-manager`,
etc.) into the store before it can build anything, which a 1–2GB installer
VM will run out of room for (`error: writing to file: No space left on
device`). You can lower the VM's RAM back down after install, once it's
running off the real disk.

Boot the ISO, then:

```bash
# 1. Become root, confirm networking (DHCP should just work)
sudo -i
ip a

# 2. Partition, format, and mount /dev/sda per disko.nix — DESTROYS existing data on sda
export NIX_CONFIG="experimental-features = nix-command flakes"
nix run github:nix-community/disko/latest -- \
  --mode disko \
  --flake 'github:Confused-Engineer/nixos#server-template'

# 3. Install the system (pulls the flake from GitHub, builds, installs to /mnt)
nixos-install --flake 'github:Confused-Engineer/nixos#server-template' --no-root-passwd

# 4. Reboot into the new system — remove the ISO from the VM first
reboot
```

After first boot, SSH in as `david` (password auth is disabled, so this or
the Proxmox console is the only way in), confirm `qemu-guest-agent` is
reporting (`systemctl status qemu-guest-agent`, check the IP shows under
the VM's Summary tab in Proxmox), then shut the VM down and convert it to
a template (right-click → **Convert to Template**).

Clones made from the template keep the `server-template` hostname/config
until either given Proxmox cloud-init metadata (Cloud-Init tab on the
clone) or rebuilt onto their own flake host entry.

## `hermes` (headless Hermes agent VM)

`modules/hosts/hermes` is a headless Proxmox VM for the Hermes agent
**CLI**, reached over SSH. No desktop session, display manager or
remote-desktop server. Unstable, lean home-manager (`hermes`,
`signal-cli`, nixd/nixfmt; david-base, not the workstation `david-workstation`).
SSH is key-only as `david`; root has no SSH.

**In Proxmox:** same as `server-template` (keep the default display for console access),
2+ cores, 4GB+ RAM, 40GB+ disk. Install with the `server-template`
procedure, substituting `#hermes` in both commands.

After first boot (SSH in as `david`, or use the Proxmox console):

```bash
passwd                          # replace the provisioning password (vmtest)
hermes setup                    # pick a provider / API keys (~/.hermes)
signal-cli link -n hermes       # link as a secondary device (scan the QR/URI on your phone)
hermes gateway setup            # choose Signal, URL http://127.0.0.1:8080
```

The signal-cli daemon (`signal-cli.service`) and the gateway
(`hermes-agent.service`) are declared user services, kept running by
linger. signal-cli reads its account number from `SIGNAL_ACCOUNT` in
`~/.hermes/.env`, the same file the gateway uses. No Signal or Hermes
secrets live in this repo.

## `nextcloud` (Nextcloud All-in-One)

`modules/hosts/nextcloud` is a `server-template` clone running **Nextcloud
AIO** on the real Docker daemon. It is a port of the old Docker Compose VM:
the same mastercontainer settings (`APACHE_PORT=11000`,
`NEXTCLOUD_DATADIR=/mnt/ncdata`, 75G upload limit), plus `dockerproxy` for
homepage. AIO manages its own containers. NixOS only provides Docker, the
mastercontainer, the datadir disk and the backup share. Traefik terminates TLS
for `nc.a5f.org` outside this repo and forwards to `:11000`. The AIO admin
interface is at `https://<VM IP>:8080` (self-signed).

**In Proxmox:** same as `server-template`, plus a **second SCSI disk** on
the same `VirtIO SCSI single` controller so it lands on `/dev/sdb`. disko
formats it and mounts it at `/mnt/ncdata`. Size it for the Nextcloud data,
and give the VM 4GB+ RAM and a 40GB+ OS disk for the AIO images. The
TrueNAS export `10.87.6.21:/mnt/Data/NC-Backup` has to allow the new VM's
IP. It is mounted at `/mnt/backup`.

Install with the standard `server-template` procedure, substituting
`#nextcloud` in both commands (disko wipes **both** `sda` and `sdb`).

**Moving over from the old VM** (AIO's own backup/restore):

1. On the old VM, in the AIO interface: stop containers, **Create backup**
   to `/mnt/backup`, and note the borg encryption password.
2. Shut the old VM down, or at least stop its containers, so the two
   instances never run at the same time.
3. On the new VM, open `https://<VM IP>:8080` and choose **restore former
   AIO instance from backup**. Use `/mnt/backup` and the borg password.
   `NEXTCLOUD_DATADIR` is the same `/mnt/ncdata`, which a restore requires.
4. Point Traefik's `nc.a5f.org` route at the new VM's IP, port 11000.

Thumbnail pre-generation (the old VM's crontab) runs as systemd timers on the host,
see `previews.nix`: `occ preview:pre-generate` every 10 minutes (paused 00:00-01:59 around the
nightly AIO backup) and `occ files:scan --all --generate-metadata` on Sundays
at 02:00. The host auto-upgrades and reboots on the 6th at 04:00. Check them with
`systemctl list-timers 'nextcloud-*'` and `journalctl -u nextcloud-preview-pregenerate`.
The Preview Generator app must be enabled in Nextcloud.

Homepage widget token (optional; kept out of this public repo):

```bash
echo 'homepage.widget.key=<token>' > /etc/nextcloud-aio.labels   # 0600, created by tmpfiles
systemctl restart docker-nextcloud-aio-mastercontainer
```

## `swarm-nfs` (NFS server for the swarm)

`modules/hosts/swarm-nfs` is a `server-template` clone that serves
`/mnt/configs` to the swarm stacks, replacing the Ubuntu swarm-nfs VM 1:1:
the same export line, `manage-gids`, 8 threads, v3 + v4. It uses DHCP; the
**10.87.6.20 reservation lives in UniFi**, and stacks address the share by
that IP.

**In Proxmox:** same as `server-template` (a ~16GB OS disk is plenty), plus
a **second SCSI disk** for the share on the same `VirtIO SCSI single`
controller, so it lands on `/dev/sdb`. disko formats it and mounts it at
`/mnt/configs`; enlarging it in Proxmox later grows it in place.
**Don't attach the old data disk until after install:** disko wipes sda AND
sdb. Install with the `server-template` procedure, substituting
`#swarm-nfs` in both commands.

**Copying the data over from the old disk** (restored from a swarm-nfs
backup, so the old VM stays untouched), with the swarm stopped:

```bash
# attach the restored old data disk as a third disk (sdc), then:
mkdir -p /mnt/old-configs
mount -o ro /dev/disk/by-uuid/2493caf9-c6fa-4f55-873d-114b439d3dbb /mnt/old-configs
nix shell nixpkgs#rsync -c rsync -aHAX --numeric-ids --info=progress2 \
  /mnt/old-configs/ /mnt/configs/
nix shell nixpkgs#rsync -c rsync -aHAXn --numeric-ids --checksum --delete -i \
  /mnt/old-configs/ /mnt/configs/        # verify: prints nothing when identical
umount /mnt/old-configs && rmdir /mnt/old-configs   # then detach sdc in Proxmox
```

**Cutover:** the old VM stays off; move the 10.87.6.20 UniFi reservation to
this VM's MAC (or give this VM the old MAC, `bc:24:11:88:f3:7f`), reboot it,
check `exportfs -v`, then start the swarm nodes.

## Adding a new custom package

1. Drop `pkgs/<name>/package.nix` with a `callPackage`-able derivation.
2. That's it. `modules/pkgs-overlay.nix` picks up every `pkgs/<name>/package.nix`
   automatically, so reference it as `pkgs.<name>` from any module.

## Adding a new aspect (feature)

1. Create `modules/<area>/<name>.nix` (any directory works, since import-tree
   loads it either way):
   ```nix
   {
     flake.modules.nixos.<name> =
       { lib, config, pkgs, ... }:
       {
         # Optional knobs for hosts to set:
         options.custom.<name>.someSetting = lib.mkOption { ... };

         config = { ... };
       };
   }
   ```
   Add `flake.modules.homeManager.<name>` in the same file if the feature
   has a per-user side too.
2. `git add` it. Flakes only see tracked files.
3. Add `<name>` to the `imports` list of each host that wants it.

## Adding a new host

1. Create `modules/hosts/<host>/configuration.nix` with `hosts.<host>`
   and `flake.modules.nixos.<host>`. Copy the closest existing host. For a server that is usually `modules/hosts/controller/`.
2. Optionally add more files to that directory, each defining
   `flake.modules.nixos.<host> = { ... };`. For a machine with real hardware,
   put the `nixos-generate-config --show-hardware-config` output in
   `hardware.nix`.
3. `git add` it, then `sudo nixos-rebuild switch --flake .#<host>`. Add the
   host to the CI matrix in `.github/workflows/` if it should be built
   daily.

## YubiKey U2F (login/sudo) on `desktop`

The `yubikey` aspect (imported by `desktop`, see
`modules/system/yubikey.nix`) lets a registered YubiKey satisfy
`login`, `sudo`, the COSMIC greeter/lock screen, and polkit prompts
(`pkexec`, GUI "authenticate" dialogs) by touching the key instead of
typing a password.

**Password is always a fallback, in every case.** `pam_u2f` is wired in
as PAM `sufficient`, never `required`: touching the key logs you in
immediately, but if the key is missing, unplugged, unregistered, or the
touch fails/times out, PAM just falls through to the normal password
prompt. There is no configuration here that can lock you out — worst
case, you type your password like before.

Importing the aspect only wires up the PAM stack; it does **not**
register a key. Nothing changes until you actually run the setup below
on the desktop.

### One-time setup (do this when you're ready)

1. Rebuild so the module (and `ykman`/`pamu2fcfg`) are installed:

   ```bash
   sudo nixos-rebuild switch --flake .#desktop
   ```

2. Plug in the YubiKey and confirm it's detected:

   ```bash
   ykman info
   ```

3. Register it for your user. `pamu2fcfg` prompts you to touch the key,
   then prints a line for `~/.config/Yubico/u2f_keys` (this file is
   per-user and is what `pam_u2f` checks on every login/sudo/polkit
   prompt system-wide):

   ```bash
   mkdir -p ~/.config/Yubico
   pamu2fcfg > ~/.config/Yubico/u2f_keys
   ```

4. **Strongly recommended:** register a second, backup key in case the
   first is lost or damaged. Swap keys, then append it to the *same*
   line (the file format is one line per user, keys colon-separated):

   ```bash
   printf ':' >> ~/.config/Yubico/u2f_keys
   pamu2fcfg -n | tr -d '\n' >> ~/.config/Yubico/u2f_keys
   echo >> ~/.config/Yubico/u2f_keys
   ```

5. Test it without logging out — open a new terminal:

   ```bash
   sudo -k && sudo true
   ```

   You should see "Please touch the device" and a green blink; touching
   it authorizes sudo with no password prompt. If you don't touch it
   (or unplug the key), it falls back to asking for your password.

6. Once sudo works, test login/lock-screen the same way (lock the
   session or switch to a VT and back) before relying on it.

Add more PAM service names to `custom.yubikey.pamServices` (e.g. a
screen locker with its own PAM service) if something else should also
accept the key.

## CI

- `flake-update.yml` (daily, 02:00): updates `flake.lock`, evaluates every
  host, builds one representative host per distinct closure on the
  self-hosted runners (pushing to attic), and pushes the lock update to
  `main` only if all of that passed. It then dispatches
  `surface-kernel-check.yml`.
- `build.yml` (daily, 05:00): rebuilds the same representative hosts
  against `main` and pushes them to attic.
- `eval-hosts.yml` (manual): evaluates every host on a chosen branch,
  without building. Use it to check a branch.
- `surface-kernel-check.yml` / `surface-kernel-build.yml`: surface's
  linux-surface kernel has no binary cache, so it's built separately on the
  dedicated `surface-builder` runner, and only when its kernel version
  actually changed.
