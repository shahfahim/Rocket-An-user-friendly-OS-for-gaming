#!/bin/bash
# Boots the ISO in a UEFI VM with a fake-Windows disk attached, for install testing.
# Usage: run-install-vm.sh <iso|--disk-only> <disk.img> [--headless]
#   <iso>        boot the live ISO (install flow)
#   --disk-only  boot the installed disk (post-install checks)
#   --headless   no window; drive it through the QMP socket (tests/install/qmp.py)
# State (OVMF vars, QMP socket, serial log) lives in /var/tmp/rocket-vm/.
set -euo pipefail

iso=${1:?usage: run-install-vm.sh <iso|--disk-only> <disk.img> [--headless]}
disk=${2:?missing disk image}
mode=${3:-}

state=/var/tmp/rocket-vm
mkdir -p "$state"
# One set of NVRAM vars per disk, so GRUB's boot entry survives reboots.
vars="$state/$(basename "$disk").vars.fd"
[[ -f $vars ]] || cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$vars"
rm -f "$state/qmp.sock"

display=(-display gtk)
[[ $mode == --headless ]] && display=(-display none)

# cache=none (O_DIRECT): guest disk I/O bypasses the WSL page cache, so the WSL VM
# doesn't balloon and push the Windows page file (which may sit on a full C:).
boot=()
[[ $iso != --disk-only ]] && boot=(-drive file="$iso",media=cdrom,readonly=on,cache=none,aio=native)

exec qemu-system-x86_64 -machine q35 -enable-kvm -cpu host -m 4G -smp 4 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$vars" \
    -drive file="$disk",format=raw,if=none,id=d0,cache=none,aio=native -device nvme,drive=d0,serial=rocket0 \
    "${boot[@]}" \
    -vga std -device qemu-xhci -device usb-tablet -device usb-kbd \
    -nic user,model=virtio-net-pci \
    -serial file:"$state/serial.log" \
    -qmp unix:"$state/qmp.sock",server=on,wait=off \
    "${display[@]}"
