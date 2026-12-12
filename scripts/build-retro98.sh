#!/usr/bin/env bash
set -Eeuo pipefail

sudo() {
    if [ "$(id -u)" -eq 0 ]; then
        if [ "${1:-}" = "-v" ]; then
            return 0
        fi
        "$@"
    else
        command sudo "$@"
    fi
}

export DEBIAN_FRONTEND=noninteractive
export APT_LISTCHANGES_FRONTEND=none
export NEEDRESTART_MODE=a


ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILDER="$ROOT/build/debian-builder"
WORK="$BUILDER/root/retro98-build"
SOURCE="$ROOT/vendor/Chicago95"
VERSION="0.1.0"
LOG="$ROOT/build/build-retro98.log"

mkdir -p "$ROOT/iso"

exec > >(tee -a "$LOG") 2>&1

progress() {
    printf '\n\033[1;36m[%3d%%] %s\033[0m\n' "$1" "$2"
}

trap 'echo "ERROR en línea $LINENO. Revisa: $LOG"' ERR

echo "========================================"
echo " RETRO98 OS - NOSTALGIA EDITION"
echo " Version: $VERSION"
echo "========================================"

progress 5 "Verificando requisitos"

sudo -v

if ! sudo test -x "$BUILDER/usr/bin/lb"; then
    echo "ERROR: Debian Live Build no está instalado."
    exit 1
fi

if [ ! -d "$SOURCE/Theme/Chicago95" ]; then
    echo "ERROR: No se encuentra Chicago95."
    exit 1
fi

progress 10 "Preparando entorno de construcción"

sudo mkdir -p "$WORK"

for fs in dev proc sys; do
    sudo mkdir -p "$BUILDER/$fs"

    if ! mountpoint -q "$BUILDER/$fs"; then
        sudo mount --rbind "/$fs" "$BUILDER/$fs"
        sudo mount --make-rslave "$BUILDER/$fs"
    fi
done

cleanup() {
    for fs in sys proc dev; do
        sudo umount -R "$BUILDER/$fs" 2>/dev/null || true
    done
}

trap cleanup EXIT

progress 15 "Configurando Debian 13"

sudo chroot "$BUILDER" /bin/bash -c '
    cd /root/retro98-build

    lb config \
        --distribution trixie \
        --architectures amd64 \
        --binary-images iso-hybrid \
        --archive-areas "main contrib non-free-firmware" \
        --debian-installer none \
        --iso-volume "RETRO98 OS 0.1" \
        --bootappend-live "boot=live components username=retro hostname=retro98 locales=es_CO.UTF-8 keyboard-layouts=latam"
'

progress 20 "Definiendo aplicaciones del sistema"

sudo mkdir -p "$WORK/config/package-lists"

sudo tee "$WORK/config/package-lists/retro98.list.chroot" > /dev/null <<'PACKAGES'
linux-image-amd64
live-boot
live-config
live-config-systemd
systemd-sysv
sudo
locales
xfce4
xfce4-goodies
lightdm
lightdm-gtk-greeter
xorg
network-manager
network-manager-gnome
firefox-esr
firefox-esr-l10n-es-es
mousepad
ristretto
thunar
xfce4-terminal
galculator
mtpaint
pavucontrol
pipewire
pipewire-pulse
wireplumber
fonts-liberation
desktop-file-utils
curl
git
python3
ca-certificates
PACKAGES

progress 30 "Integrando interfaz gráfica retro"

INC="$WORK/config/includes.chroot"

sudo mkdir -p \
    "$INC/usr/share/themes" \
    "$INC/usr/share/icons" \
    "$INC/usr/share/retro98" \
    "$INC/usr/local/bin" \
    "$INC/etc/xdg/autostart" \
    "$INC/etc/lightdm/lightdm.conf.d"

sudo cp -a "$SOURCE/Theme/Chicago95" \
    "$INC/usr/share/themes/"

sudo cp -a "$SOURCE/Icons/." \
    "$INC/usr/share/icons/"

sudo cp "$SOURCE/CREDITS" \
    "$INC/usr/share/retro98/CHICAGO95-CREDITS"

git -c "safe.directory=$SOURCE" -C "$SOURCE" rev-parse HEAD | \
    sudo tee "$INC/usr/share/retro98/CHICAGO95-REVISION"

progress 40 "Creando configuración del escritorio"

sudo tee "$INC/usr/local/bin/retro98-desktop" > /dev/null <<'DESKTOP'
#!/bin/bash

FLAG="$HOME/.config/retro98-initialized"
[ -f "$FLAG" ] && exit 0

mkdir -p "$HOME/.config"

setprop() {
    xfconf-query -c "$1" -p "$2" \
        -n -t "$3" -s "$4" 2>/dev/null || \
    xfconf-query -c "$1" -p "$2" -s "$4"
}

setprop xsettings /Net/ThemeName string Chicago95
setprop xsettings /Net/IconThemeName string Chicago95
setprop xsettings /Gtk/FontName string "Sans 10"
setprop xfwm4 /general/theme string Chicago95

setprop xfce4-panel /panels/panel-1/position string "p=8;x=0;y=0"
setprop xfce4-panel /panels/panel-1/size uint 32
setprop xfce4-panel /panels/panel-1/length uint 100

while IFS= read -r property; do
    xfconf-query -c xfce4-desktop \
        -p "$property" \
        -s /usr/share/retro98/wallpaper.svg || true
done < <(xfconf-query -c xfce4-desktop -l | grep '/last-image$')

xfdesktop --reload || true

touch "$FLAG"
DESKTOP

sudo chmod +x "$INC/usr/local/bin/retro98-desktop"

sudo tee "$INC/etc/xdg/autostart/retro98.desktop" > /dev/null <<'AUTOSTART'
[Desktop Entry]
Type=Application
Name=RETRO98 Desktop
Exec=/usr/local/bin/retro98-desktop
Terminal=false
OnlyShowIn=XFCE;
AUTOSTART

progress 45 "Creando identidad visual"

sudo tee "$INC/usr/share/retro98/wallpaper.svg" > /dev/null <<'WALLPAPER'
<svg xmlns="http://www.w3.org/2000/svg"
     width="1920" height="1080">
  <rect width="1920" height="1080" fill="#008080"/>
</svg>
WALLPAPER

sudo tee "$INC/etc/retro98-release" > /dev/null <<'RELEASE'
RETRO98 OS
Version 0.1.0
Nostalgia Edition
Architecture: AMD64
Base: Debian 13
RELEASE

sudo tee "$INC/etc/lightdm/lightdm.conf.d/50-retro98.conf" > /dev/null <<'LOGIN'
[Seat:*]
autologin-user=retro
autologin-user-timeout=0
user-session=xfce
LOGIN

progress 50 "Construyendo sistema operativo e ISO"

echo "Descargando paquetes y construyendo el sistema."
echo "Consulta el progreso en el registro de Live Build."

sudo chroot "$BUILDER" /bin/bash -c '
    cd /root/retro98-build
    DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none lb build
'

progress 90 "Verificando imagen arrancable"

ISO="$(sudo find "$WORK" -maxdepth 1 \
    -type f -name '*.iso' -print -quit)"

if [ -z "$ISO" ]; then
    echo "ERROR: No se generó la ISO."
    exit 1
fi

DEST="$ROOT/iso/RETRO98-OS-${VERSION}-amd64.iso"

sudo cp "$ISO" "$DEST"
sudo chown "$(id -u):$(id -g)" "$DEST"

progress 95 "Generando checksum SHA-256"

cd "$ROOT/iso"
sha256sum "$(basename "$DEST")" > "$(basename "$DEST").sha256"

progress 100 "RETRO98 OS construido correctamente"

ls -lh "$DEST"

echo "========================================"
echo " ISO LISTA PARA PRUEBAS"
echo " $DEST"
echo "========================================"
