#!/usr/bin/env bash
set -xeuo pipefail

# Check for pre-reqs
command -v qemu-system-x86_64 >/dev/null || exit 10

# Copy vars to temp location
OVMF_VARS_TMP="$(mktemp)"
trap 'rm -f "${OVMF_VARS_TMP}"' EXIT
cp -fv "OVMF_VARS_CUSTOM.json" "${OVMF_VARS_TMP}"
sudo chown root:root "${OVMF_VARS_TMP}"

# Based on example on:
#   https://ubuntu.com/server/docs/how-to/virtualisation/sev-snp/
# and tuned for the AMD EPYC 7B13 platform.
#
# Read the host value to add to cbitpos and the value to add to reduced-phys-bits:
#   cpuid -1 -l 0x8000001f | grep -E "encryption bit|reduction"
#
# Adding the rdinit explicitly despite baking it into the UKI since
# for some reason it wasn't applying with some kernels when I try
# booting it in QEMU.
#
# Using `pc` as the machine rather than `q35` as I think I was hitting
# this issue despite it supposedly being fixed upstream:
#   https://github.com/AMDESE/AMDSEV/issues/236
sudo qemu-system-x86_64 \
    -name apkotest \
    -machine pc,confidential-guest-support=sev0,memory-backend=ram1,smm=off,vmport=off,accel=kvm \
    -cpu EPYC-v3 \
    -smp 6 \
    -m 6G \
    -bios /usr/share/ovmf/OVMF.amdsev.fd \
    -object memory-backend-memfd,id=ram1,size=6G,share=true,prealloc=false \
    -object sev-snp-guest,id=sev0,cbitpos=51,reduced-phys-bits=5,kernel-hashes=on \
    -display none \
    -serial mon:stdio \
    -device uefi-vars-x64,jsonfile="${OVMF_VARS_TMP}" \
    -kernel output/apko_uki.efi -append "rdinit=/sbin/init console=ttyS0"
