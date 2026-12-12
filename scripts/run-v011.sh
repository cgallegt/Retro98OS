#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ISO="$ROOT/iso/RETRO98-OS-0.1.1-amd64.iso"

echo "========================================"
echo " RETRO98 OS v0.1.1 - NOSTALGIA FIX"
echo "========================================"

if [ ! -s "$ISO" ]; then
    echo "ERROR: No se encuentra la ISO"
    exit 1
fi

echo "[1/4] Verificando integridad SHA-256"

cd "$ROOT/iso"
sha256sum -c "$(basename "$ISO").sha256"

echo "[2/4] Configurando virtualizacion"

if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    ACCEL=(-accel kvm -cpu host)
    echo "KVM: ACTIVADO"
else
    ACCEL=(-accel tcg -cpu max)
    echo "KVM: NO DISPONIBLE"
fi

echo "[3/4] Configurando portapapeles"

AGENT=()

if qemu-system-x86_64 -chardev help 2>&1 |
    grep 'qemu-vdagent' >/dev/null; then

    AGENT=(
        -device virtio-serial-pci
        -chardev qemu-vdagent,id=vdagent,clipboard=on
        -device virtserialport,chardev=vdagent,name=com.redhat.spice.0
    )

    echo "Portapapeles: HABILITADO EN QEMU"
else
    echo "Portapapeles: NO DISPONIBLE"
fi

echo "[4/4] Iniciando RETRO98 OS"

exec qemu-system-x86_64 \
    "${ACCEL[@]}" \
    "${AGENT[@]}" \
    -name "RETRO98 OS v0.1.1 - Nostalgia Fix" \
    -machine pc \
    -m 3072 \
    -smp 2 \
    -cdrom "$ISO" \
    -boot order=d \
    -vga std \
    -display gtk \
    -nic user \
    -usb \
    -device usb-tablet \
    -audiodev pa,id=audio0 \
    -device ich9-intel-hda \
    -device hda-duplex,audiodev=audio0 \
    -monitor stdio
