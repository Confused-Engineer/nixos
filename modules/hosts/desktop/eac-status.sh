#!/usr/bin/env bash
# Run this AFTER rebooting into the "eac" specialisation (not the normal
# boot) to check EAC Linux v2's requirements against the live system.
# Companion to eac-checklist.md. Read-only -- makes no changes.
#
# Equivalent to CachyOS's `eac-status` (Arch-only, from cachyos-settings),
# which doesn't exist on NixOS -- this is a from-scratch re-implementation
# of the same checklist against standard tools (sbctl, systemd, sysctl,
# tpm2-tools) rather than CachyOS-specific scripts.
set -uo pipefail

pass=0
fail=0

ok() {
  printf '[ OK ] %s\n' "$1"
  pass=$((pass + 1))
}
bad() {
  printf '[FAIL] %s\n' "$1"
  fail=$((fail + 1))
}
info() {
  printf '[INFO] %s\n' "$1"
}

echo "== Kernel =="
kernel_release="$(uname -r)"
if [[ "$kernel_release" == *cachyos-eac* ]]; then
  ok "Running the signed EAC kernel ($kernel_release)"
else
  bad "Not running the EAC kernel (got: $kernel_release) -- did you boot the 'eac' Limine entry?"
fi

echo
echo "== Secure Boot (sbctl) =="
if command -v sbctl >/dev/null 2>&1; then
  sb_status="$(sudo sbctl status 2>&1 || true)"
  if echo "$sb_status" | grep -qi "Setup Mode:.*Disabled"; then
    ok "Setup Mode disabled"
  else
    bad "Setup Mode is NOT disabled -- $(echo "$sb_status" | grep -i 'Setup Mode')"
  fi
  if echo "$sb_status" | grep -qi "Secure Boot:.*Enabled"; then
    ok "Secure Boot enabled"
  else
    bad "Secure Boot is NOT enabled -- $(echo "$sb_status" | grep -i 'Secure Boot')"
  fi
  if sudo sbctl list-enrolled-keys 2>/dev/null | grep -qi "cachyos"; then
    ok "CachyOS EAC CA appears enrolled in db"
  else
    bad "CachyOS EAC CA not found in 'sbctl list-enrolled-keys' -- run the enroll command from eac-checklist.md step 2"
  fi
else
  bad "sbctl not found on PATH"
fi

echo
echo "== Boot chain verification (the genuinely uncertain one) =="
info "CachyOS's wiki states Limine does not verify+measure what it loads"
info "into the TPM the way EAC requires (systemd-boot does). Checking the"
info "TPM event log for which certificate actually verified this boot:"
if command -v tpm2_eventlog >/dev/null 2>&1; then
  sudo tpm2_eventlog /sys/kernel/security/tpm0/binary_bios_measurements 2>/dev/null \
    | grep -iE "cachyos|limine|systemd-boot" \
    || info "tpm2_eventlog found no cachyos/limine/systemd-boot strings -- inspect manually, this check is best-effort"
else
  info "tpm2_eventlog not installed -- can't auto-check; see eac-checklist.md step 4 for the manual fallback if Fortnite's own checks fail"
fi

echo
echo "== TPM 2.0 =="
if [[ -e /dev/tpmrm0 ]] || [[ -e /dev/tpm0 ]]; then
  ok "TPM device node present"
else
  bad "No /dev/tpm0 or /dev/tpmrm0 -- TPM not visible to the kernel"
fi

echo
echo "== Kernel lockdown =="
lockdown_file="/sys/kernel/security/lockdown"
if [[ -r "$lockdown_file" ]]; then
  lockdown_val="$(cat "$lockdown_file")"
  if [[ "$lockdown_val" == *"[integrity]"* ]]; then
    ok "Lockdown mode is 'integrity' ($lockdown_val)"
  else
    bad "Lockdown mode is not 'integrity' ($lockdown_val)"
  fi
else
  bad "Can't read $lockdown_file -- CONFIG_SECURITY_LOCKDOWN_LSM missing?"
fi

echo
echo "== Module signature enforcement =="
if [[ -r /sys/module/module/parameters/sig_enforce ]]; then
  sig_enforce="$(cat /sys/module/module/parameters/sig_enforce)"
  if [[ "$sig_enforce" == "Y" ]]; then
    ok "module.sig_enforce active"
  else
    bad "module.sig_enforce is NOT active ($sig_enforce)"
  fi
else
  bad "Can't read sig_enforce param"
fi

echo
echo "== Active LSMs =="
if [[ -r /sys/kernel/security/lsm ]]; then
  active_lsm="$(cat /sys/kernel/security/lsm)"
  info "Active: $active_lsm"
  for want in landlock lockdown yama integrity bpf; do
    if [[ ",$active_lsm," == *",$want,"* ]]; then
      ok "LSM '$want' active"
    else
      bad "LSM '$want' NOT active"
    fi
  done
else
  bad "Can't read /sys/kernel/security/lsm"
fi

echo
echo "== IOMMU =="
if dmesg 2>/dev/null | grep -qiE "AMD-Vi.*(enabled|Interrupt Remapping)"; then
  ok "AMD-Vi (IOMMU) enabled per dmesg"
elif dmesg 2>/dev/null | grep -qi "DMAR.*IOMMU enabled"; then
  ok "Intel IOMMU enabled per dmesg"
else
  bad "No AMD-Vi/Intel IOMMU enabled message found in dmesg -- check firmware setting"
fi
if grep -q "iommu.passthrough=0" /proc/cmdline 2>/dev/null; then
  ok "iommu.passthrough=0 on cmdline"
else
  bad "iommu.passthrough=0 missing from /proc/cmdline"
fi

echo
echo "== kexec disabled =="
kexec_val="$(sysctl -n kernel.kexec_load_disabled 2>/dev/null || echo "?")"
if [[ "$kexec_val" == "1" ]]; then
  ok "kernel.kexec_load_disabled=1"
else
  bad "kernel.kexec_load_disabled is '$kexec_val', expected 1"
fi

echo
echo "== NVIDIA driver (signed build) =="
if command -v nvidia-smi >/dev/null 2>&1; then
  driver_version="$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null || echo "?")"
  info "nvidia-smi reports driver $driver_version (confirm this matches nvidiaPackages.stable's version, not your normal driver's)"
  ok "nvidia-smi runs (driver loaded)"
else
  bad "nvidia-smi not found or failed -- NVIDIA driver may not have loaded under lockdown"
fi

echo
echo "== EAC systemd service (socket-activated, inactive until a game needs it) =="
if systemctl list-unit-files 2>/dev/null | grep -q "easyanticheat_eos"; then
  ok "easyanticheat_eos unit is installed"
  systemctl status easyanticheat_eos.socket --no-pager 2>&1 | head -5 || true
else
  bad "easyanticheat_eos unit not found -- chaotic.cachyos-eac.service.enable not applying?"
fi

echo
echo "================================"
echo "Passed: $pass   Failed: $fail"
if [[ "$fail" -eq 0 ]]; then
  echo "All automated checks passed. Try launching Fortnite."
else
  echo "Review the [FAIL] lines above before assuming Fortnite will work."
fi
