# AGENTS.md: rules for AI agents working in this repo

Facts about hosts, IPs and history live in the homelab wiki (`~/src/homelab-wiki`, start at `index.md`). This file holds only rules for working here.

## Git
- `main` is protected. Always branch, push, then `gh pr create`. Never push to `main`.
- `origin/classic` is the intentional pre-dendritic fallback branch. Never suggest deleting it.

## Building and evaluating
- **Never run `nix build`, or even `nix eval ...toplevel.drvPath`, for a heavy host on the `hermes` VM.** The Hermes gateway lives there; it gets starved and force-restarted, and the build dies silently. Edit the `.nix`, then let GitHub Actions (`eval-hosts.yml`, `build.yml`) verify it.
- Heavy hosts (desktop, g5-5587: OnlyOffice, Electron, rpcs3) take over an hour to build fresh.
- Vendor-patched kernels (linux-surface, nixos-hardware microsoft-surface-*) have no binary cache. Build them on the fatboy runner (label `surface-builder`) via `surface-kernel-build.yml`.
- If attic.a5f.org returns repeated HTTP 522s and then "Nix daemon disconnected", retry with `--option substituters "https://cache.nixos.org"`.

## Structure
- Dendritic layout: every `.nix` file under `modules/` is a flake-parts module, auto-loaded. Hosts live in `modules/hosts/<host>/configuration.nix`; global nixpkgs config is in `modules/base/nixpkgs.nix`. See README.md.
- Prefer uniform changes across all hosts over per-host one-off overrides.
