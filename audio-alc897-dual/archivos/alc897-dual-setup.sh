#!/bin/bash
# ALC897 dual-output: deja el codec con los dos jacks de salida activos e independientes.
#  - Jack verde (0x14, Line Out)  <- DAC 0x02 (canales 1-2)
#  - Jack frontal (0x1b, HP Out)  <- DAC 0x03 via mixer 0x0d (selector de conexion, canales 3-4)
# Lo invoca alc897-dual-codec.service (boot) y el hook de system-sleep (resume).

set -u
CARD_ID="Generic_1"
CNUM=""
for f in /proc/asound/card*/id; do
    if [ "$(cat "$f" 2>/dev/null)" = "$CARD_ID" ]; then
        CNUM=$(basename "$(dirname "$f")" | grep -o '[0-9]\+')
        break
    fi
done
[ -n "$CNUM" ] || { echo "alc897-dual: tarjeta $CARD_ID no encontrada" >&2; exit 1; }
HW="/dev/snd/hwC${CNUM}D0"

amixer -c "$CNUM" cset numid=1 1     >/dev/null   # Channel Mode: 4ch
amixer -c "$CNUM" cset numid=19 0    >/dev/null   # Auto-Mute Mode: Disabled
amixer -c "$CNUM" cset numid=3 on    >/dev/null   # Front Playback Switch (jack verde)
amixer -c "$CNUM" cset numid=5 on    >/dev/null   # Surround Playback Switch (ruta DAC 0x03)
amixer -c "$CNUM" cset numid=4 100%  >/dev/null   # Surround Playback Volume
amixer -c "$CNUM" cset numid=11 on   >/dev/null   # Headphone Playback Switch (jack frontal)
amixer -c "$CNUM" cset numid=2 100%  >/dev/null   # Front Playback Volume

# Selector de conexion del pin 0x1b -> indice 1 (0x0d, DAC 0x03)
if [ -x /usr/local/bin/hdaverb ]; then
    /usr/local/bin/hdaverb "$HW" 1b 701 1 >/dev/null 2>&1 || \
        echo "alc897-dual: aviso: no pude fijar el selector de conexion" >&2
fi
echo "alc897-dual: codec configurado (card $CNUM)"
