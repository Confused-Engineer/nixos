# EAC Linux v2 (Fortnite) on `desktop` — checklist

Companion to `eac-kernel.nix`. Steps in order; each one builds on the last.
Rapidly moving target (EAC v2/Fortnite beta started 2026-12-02) — re-check
against `eacv2-nixos-watch`'s weekly reports before relying on this long-term.

## 1. Build and switch to pick up the branch

```sh
git checkout feat/desktop-cachyos-kernel-specialisation
sudo nixos-rebuild switch --flake .#desktop --accept-flake-config
```

This builds the normal system *and* every specialisation (including `eac`),
and sets the new generation as default in Limine's menu. Nothing about your
day-to-day boot changes yet — Limine stays the default, "eac" just becomes an
additional menu entry.

## 2. One-time Secure Boot key enrollment

Still on the normal (non-eac) system:

```sh
sudo sbctl status   # must already show: Setup Mode: Disabled, Secure Boot: Enabled
nix run "github:chaotic-cx/nyx/<rev pinned in flake.lock>#linux_cachyos-eac-bin.enroll"
```

Appends the CachyOS EAC CA to the same `db` Limine's `secureBoot.enable`
already manages. Safe to re-run — it no-ops if already enrolled. If
`sbctl status` doesn't show Secure Boot already enabled, you have a bigger
pre-existing setup gap than this checklist covers; fix that first.

## 3. Reboot into the `eac` specialisation

Pick "eac" from the Limine menu (not the normal default entry).

## 4. Run the verification script

```sh
./modules/hosts/desktop/eac-status.sh
```

See its own output for pass/fail on each check. **The one item this can't
fully resolve ahead of time, and the single biggest open question in this
whole setup:** CachyOS's own wiki states Limine does *not* perform the
boot-time verification-and-TPM-measurement of what it loads that EAC
requires (systemd-boot does). On NixOS, specialisations don't get their own
separate bootloader install — only the outer system's install script ever
runs — so it's genuinely unverified whether booting `eac` via Limine
satisfies that requirement the way chaotic-nyx's module assumes (which looks
built around systemd-boot being the host's *primary* bootloader, not a
Limine host with a signed-kernel specialisation). The script's TPM
event-log check is the only way to actually answer this on real hardware;
`nix eval` cannot.

If that check fails: the fallback is replicating CachyOS's Arch-native
approach manually — install the signed systemd-boot to its own directory on
the ESP and create a genuinely separate UEFI firmware boot entry for it
(`efibootmgr`), bypassing Limine entirely for the EAC boot path — rather
than relying on chaotic-nyx's module to do this on a Limine host.

## 5. Install Fortnite and test

Still inside the `eac` boot: launch **Epic Games Launcher** (added to this
specialisation's `environment.systemPackages`), sign in, install Fortnite,
launch it. Known NixOS-specific failure mode to watch for (seen in the wild
on a different flake targeting the same problem): EAC's installer step can
fail with *"Easy Anti-Cheat service installation failed with 13"* even when
every boot-chain check passes, because Epic's installer can't run from
inside Proton on NixOS directly. chaotic-nyx's `cachyos-eac.service.enable`
(on by default here) is specifically built to work around this via
`nix-ld` + a pre-installed systemd service — if Fortnite still hits error 13,
check `systemctl status easyanticheat_eos` first.

## 6. Reboot back to normal

Reboot, pick the default (non-eac) Limine entry. Nothing about the normal
system changed.
