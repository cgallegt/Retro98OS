#!/usr/bin/env bash
set -Eeuo pipefail

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export DEBIAN_FRONTEND=noninteractive

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILDER="$ROOT/build/debian-builder"
WORK="$BUILDER/root/retro98-v011-r3"
SOURCE="$ROOT/vendor/Chicago95"
LOG="$ROOT/build/build-v011.log"
VERSION="0.1.1"

START=$(date +%s)

if [ "$(id -u)" -ne 0 ]; then
    echo "Ejecutar mediante systemd-run como root"
    exit 1
fi

exec > >(tee -a "$LOG") 2>&1

phase() {
    ELAPSED=$(( $(date +%s) - START ))
    printf '\n[%s] [%s segundos] %s\n' "$1" "$ELAPSED" "$2"
}

trap 'echo "ERROR: Linea $LINENO. Revisar $LOG"' ERR

mount --make-rprivate /

phase "01/10" "Verificando requisitos"

test -x "$BUILDER/usr/bin/lb"
test -d "$SOURCE/Theme/Chicago95"

mkdir -p "$ROOT/iso" "$WORK"

if [ -e "$WORK/.build-started" ]; then
    echo "ERROR: Este directorio ya contiene una compilacion."
    echo "Revisar y limpiar mediante lb clean antes de reintentar."
    exit 1
fi

touch "$WORK/.build-started"

phase "02/10" "Preparando Debian Builder"

for fs in dev proc sys; do
    mkdir -p "$BUILDER/$fs"
    if ! mountpoint -q "$BUILDER/$fs"; then
        mount --rbind "/$fs" "$BUILDER/$fs"
        mount --make-rslave "$BUILDER/$fs"
    fi
done

cleanup() {
    for fs in sys proc dev; do
        umount -R "$BUILDER/$fs" 2>/dev/null || true
    done
}
trap cleanup EXIT

phase "03/10" "Configurando construccion limpia"

chroot "$BUILDER" bash -c '
cd /root/retro98-v011-r3 || exit 1

lb config \
    --distribution trixie \
    --architectures amd64 \
    --binary-images iso-hybrid \
    --archive-areas "main contrib non-free-firmware" \
    --debian-installer none \
    --cache-stages bootstrap \
    --iso-volume "RETRO98 OS 0.1.1" \
    --bootappend-live "boot=live components username=retro hostname=retro98 locales=es_CO.UTF-8 keyboard-layouts=latam"
'

phase "04/10" "Configurando aplicaciones"

mkdir -p "$WORK/config/package-lists"

cat > "$WORK/config/package-lists/retro98.list.chroot" <<'PKG'
linux-image-amd64
live-boot
live-config
live-config-systemd
systemd-sysv
sudo
locales
xfce4
xfce4-goodies
xfce4-settings
xfce4-terminal
lightdm
lightdm-gtk-greeter
xorg
xserver-xorg-input-all
xserver-xorg-input-libinput
x11-xserver-utils
xinput
network-manager
network-manager-gnome
firefox-esr
firefox-esr-l10n-es-es
mousepad
ristretto
thunar
galculator
mtpaint
aisleriot
gnome-mines
gnome-mahjongg
spice-vdagent
wine
wine64
pavucontrol
pipewire
pipewire-pulse
wireplumber
fonts-liberation
fonts-dejavu
desktop-file-utils
curl
git
python3
ca-certificates
kmod
PKG

phase "05/10" "Integrando escritorio RETRO98"

INC="$WORK/config/includes.chroot"

mkdir -p \
    "$INC/usr/share/themes" \
    "$INC/usr/share/icons" \
    "$INC/usr/share/retro98" \
    "$INC/usr/local/bin" \
    "$INC/etc/skel/.config" \
    "$INC/etc/xdg/autostart" \
    "$INC/etc/modules-load.d"

cp -a "$SOURCE/Theme/Chicago95" \
    "$INC/usr/share/themes/"

cp -a "$SOURCE/Icons/." \
    "$INC/usr/share/icons/"

cp "$SOURCE/CREDITS" \
    "$INC/usr/share/retro98/CHICAGO95-CREDITS"

printf 'evdev\n' > "$INC/etc/modules-load.d/retro98.conf"

if [ -f "$ROOT/desktop/desktop.tar.gz" ]; then
    echo "Recuperando configuracion anterior"
    tar -tzf "$ROOT/desktop/desktop.tar.gz"
    tar --no-same-owner --no-same-permissions \
        -xzf "$ROOT/desktop/desktop.tar.gz" \
        -C "$INC/etc/skel/.config"
fi

cat > "$INC/usr/share/retro98/wallpaper.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg"
     width="1920" height="1080">
<rect width="1920" height="1080" fill="#008080"/>
</svg>
SVG

cat > "$INC/etc/retro98-release" <<'REL'
RETRO98 OS
Version 0.1.1
Nostalgia Fix
Base: Debian 13
Architecture: AMD64
REL

cat > "$INC/usr/local/bin/retro98-desktop" <<'DESK'
#!/bin/bash

FLAG="$HOME/.config/retro98-v011"
[ -f "$FLAG" ] && exit 0

sleep 5

setprop() {
    xfconf-query -c "$1" -p "$2" \
        -n -t "$3" -s "$4" 2>/dev/null ||
    xfconf-query -c "$1" -p "$2" -s "$4"
}

setprop xsettings /Net/ThemeName string Chicago95
setprop xsettings /Net/IconThemeName string Chicago95
setprop xsettings /Gtk/FontName string "Sans 10"
setprop xfwm4 /general/theme string Chicago95
setprop xfce4-desktop /desktop-icons/icon-size int 32

while IFS= read -r property; do
    xfconf-query -c xfce4-desktop -p "$property" \
        -s /usr/share/retro98/wallpaper.svg
done < <(xfconf-query -c xfce4-desktop -l | grep '/last-image$')

xfconf-query -c xfce4-panel -p /panels -r
xfconf-query -c xfce4-panel -p /panels \
    -n -a -t int -s 1

for plugin in $(xfconf-query -c xfce4-panel -l |
    grep -E '^/plugins/plugin-[0-9]+$'); do
    if [ "$(xfconf-query -c xfce4-panel -p "$plugin")" = "applicationsmenu" ]; then
        setprop xfce4-panel "$plugin/button-title" string Inicio
        setprop xfce4-panel "$plugin/show-button-title" bool true
    fi
done

xfce4-panel --restart
xfdesktop --reload

touch "$FLAG"
DESK

chmod 755 "$INC/usr/local/bin/retro98-desktop"

cat > "$INC/etc/xdg/autostart/retro98.desktop" <<'AUTO'
[Desktop Entry]
Type=Application
Name=RETRO98 Desktop
Exec=/usr/local/bin/retro98-desktop
Terminal=false
OnlyShowIn=XFCE;
AUTO

phase "06/10" "Construyendo sistema operativo"

chroot "$BUILDER" bash -c '
cd /root/retro98-v011-r3 || exit 1
DEBIAN_FRONTEND=noninteractive lb build
'

phase "07/10" "Localizando ISO candidata"

ISO=$(find "$WORK" -maxdepth 1 \
    -type f -name '*.iso' -print -quit)

test -n "$ISO"
test -s "$ISO"

phase "08/10" "Validando contenido real de la ISO"

CHECK=$(mktemp -d "$ROOT/build/quality.XXXXXX")

xorriso -osirrox on -indev "$ISO" \
    -extract /live "$CHECK/live"

test -s "$CHECK/live/filesystem.squashfs"
test -s "$CHECK/live/vmlinuz"
test -s "$CHECK/live/initrd.img"

KERNEL=""

for image in "$CHECK"/live/vmlinuz-*; do
    [ -f "$image" ] || continue
    if cmp -s "$image" "$CHECK/live/vmlinuz"; then
        KERNEL="${image##*/vmlinuz-}"
        break
    fi
done

test -n "$KERNEL"

echo "Kernel de arranque: $KERNEL"

cmp "$CHECK/live/initrd.img" \
    "$CHECK/live/initrd.img-$KERNEL"

unsquashfs -ll "$CHECK/live/filesystem.squashfs" \
    > "$CHECK/filesystem-manifest.txt"

grep -F "/modules/$KERNEL/kernel/drivers/input/evdev.ko" \
    "$CHECK/filesystem-manifest.txt"

grep -E 'squashfs-root/usr/sbin/start-stop-daemon$' \
    "$CHECK/filesystem-manifest.txt"

for app in xfce4-terminal xfce4-display-settings \
           thunar firefox-esr wine sol; do
    echo "Validando aplicacion: $app"
    grep -E "squashfs-root/usr/(bin|games)/${app}$" \
        "$CHECK/filesystem-manifest.txt"
done

phase "09/10" "Generando artefacto candidato"

DEST="$ROOT/iso/RETRO98-OS-${VERSION}-amd64.iso"

cp "$ISO" "$DEST"
chown --reference="$ROOT" "$DEST"

cd "$ROOT/iso"

sha256sum "$(basename "$DEST")" \
    > "$(basename "$DEST").sha256"

chown --reference="$ROOT" "$(basename "$DEST").sha256"

phase "10/10" "Construccion finalizada"

echo "===================================="
echo " RETRO98 OS v$VERSION"
echo " VALIDACIONES ESTATICAS: PASS"
echo " PRUEBAS FUNCIONALES: PENDIENTES"
echo "===================================="

ls -lh "$DEST"
