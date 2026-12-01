#!/usr/bin/env bash
# Re-empareja el Logitech K810 (o teclado BT similar) cuando BlueZ lo rechaza
# por "!bonded device" (Paired: yes / Bonded: no).
#
# Uso:  bash re-pair-k810.sh [MAC]
#       MAC por defecto: 00:1F:20:EB:20:56 (K810 de este Zenbook)
#
# ANTES de correr: pon el teclado en modo emparejamiento en un canal que NO
# recuerde este PC (mantener P2 o P3 ~3s hasta parpadeo rápido). Si se usa el
# canal que ya recuerda al host, el teclado se autoconecta y el pair del host
# falla con org.bluez.Error.AlreadyExists.
#
# Durante el pair, BlueZ mostrará "[agent] Passkey: NNNNNN": teclea ese código
# EN EL K810 y pulsa Enter en el teclado (~30s de ventana).

set -euo pipefail

MAC="${1:-00:1F:20:EB:20:56}"

echo "== Re-emparejando $MAC =="
echo ">> Teclado en modo emparejamiento (canal alternativo, LED parpadeando rápido)?"
sleep 2

bluetoothctl <<EOF
power on
agent KeyboardDisplay
default-agent
remove $MAC
scan on
pair $MAC
trust $MAC
connect $MAC
scan off
EOF

echo
echo "== Estado final =="
bluetoothctl info "$MAC" | grep -E "Paired|Bonded|Trusted|Connected"

if bluetoothctl info "$MAC" | grep -q "Bonded: yes"; then
    echo "OK: bond completo. El teclado debe teclear (verificar en /proc/bus/input/devices)."
else
    echo "FALLO: sin bond (Bonded: no). Reintentar: borrar de nuevo y emparejar desde"
    echo "el host en un canal que no recuerde al PC, y teclear el passkey a tiempo."
    exit 1
fi
