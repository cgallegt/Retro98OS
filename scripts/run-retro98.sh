#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/iso/RETRO98-OS-0.1.0-amd64.iso"

if [ ! -f "$ISO" ]; then
    echo "ERROR: Primero debes construir la ISO."
    exit 1
fi

if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    ACCEL=(-accel kvm -cpu host)
    echo "KVM: Aceleración por hardware habilitada"
else
    ACCEL=(-accel tcg -cpu max)
    echo "KVM: Emulación por software"
fi

echo "========================================"
echo " Iniciando RETRO98 OS"
echo " RAM: 3072 MB"
echo " CPU: 2 vCPU"
echo "========================================"

exec qemu-system-x86_64 \
    "${ACCEL[@]}" \
    -name "RETRO98 OS - Nostalgia" \
    -machine pc \
    -m 3072 \
    -smp 2 \
    -cdrom "$ISO" \
    -boot order=d \
    -vga std \
    -display gtk \
    -device virtio-net-pci,netdev=net0 \
    -netdev user,id=net0 \
    -rtc base=localtime
