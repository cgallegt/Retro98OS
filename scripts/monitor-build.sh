#!/bin/bash

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOG="$ROOT/build/build-v011.log"

while true; do
    clear

    printf '\033[1;32m'
    echo "================================================"
    echo "       RETRO98 OS - BUILD CONTROL CENTER"
    echo "                   v0.1.1"
    echo "================================================"
    printf '\033[0m'

    date

    echo
    echo "ESTADO DEL SERVICIO"
    systemctl show retro98-v011-r2 \
        -p ActiveState -p SubState \
        -p MainPID -p MemoryCurrent

    echo
    echo "FASE ACTUAL"

    if [ -f "$LOG" ]; then
        grep -E '^\[[0-9]{2}/10\]' "$LOG" | tail -1
    fi

    echo
    echo "RECURSOS"
    free -h
    df -h "$ROOT" | tail -1

    echo
    echo "PROCESOS DE COMPILACION"
    ps -eo pid,stat,etime,%cpu,comm |
        grep -E 'apt-get|dpkg|mksquashfs|xorriso|debootstrap'

    echo
    echo "PROCESOS SUSPENDIDOS"
    ps -eo pid,stat,etime,comm |
        awk '$2 ~ /^T/'

    echo
    echo "ULTIMA ACTIVIDAD"

    if [ -f "$LOG" ]; then
        NOW=$(date +%s)
        LAST=$(stat -c %Y "$LOG")
        AGE=$((NOW-LAST))

        echo "Ultima escritura: hace $AGE segundos"

        if [ "$AGE" -gt 120 ]; then
            echo "AVISO: Revisar actividad de procesos"
        fi

        echo
        tail -n 10 "$LOG"
    fi

    sleep 3
done
