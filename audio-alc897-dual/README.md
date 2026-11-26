# Audio: ALC897 dual-output (Parlantes traseros + Parlante/Auriculares frontal independientes)

**Fecha:** 25-nov-2026 · **Equipo:** pop-os (Pop!_OS 26.04, COSMIC, PipeWire 1.6.11 + WirePlumber 0.5.13)
**Hardware:** Realtek ALC897 (Ryzen HD Audio Controller, `pci-0000:08:00.6`), parlante A en el jack verde trasero, parlante B en el jack frontal del gabinete.

## Problema

El panel de sonido de COSMIC mostraba 4 salidas analógicas confusas y todo el audio salía por el jack frontal: nada por la parte trasera. Además el usuario quiere elegir cuál de los dos parlantes suena (como en Windows), incluso ambos a la vez.

## Solución (arquitectura)

1. **Perfil Pro Audio forzado** en la tarjeta (`51-alc897-proaudio.conf`): expone un único sink ALSA de 4 canales (`pro-output-0`, posiciones AUX0-3) sin gestión de puertos de ACP.
2. **Codec retask**: `alc897-dual-codec.service` + `alc897-dual-setup.sh` dejan el codec en modo 4 canales con ambos jacks activos e independientes:
   - Jack verde (pin 0x14, Line Out) ← DAC 0x02 (canales 1-2)
   - Jack frontal (pin 0x1b, HP Out) ← DAC 0x03 vía mixer 0x0d (canales 3-4, `hdaverb 0x1b 701 1`)
   - Auto-Mute Mode deshabilitado (para que el frontal no silencie al verde)
   - Se aplica en boot (servicio) y en reanudación de suspensión (`system-sleep/alc897-dual.sh`)
3. **Dos sinks virtuales con loopback** (`60-alc897-dual.conf`):
   - `salida-parlantes` ("Parlantes (Line Out)") → AUX0/AUX1 → jack verde trasero
   - `salida-auriculares` ("Auriculares (Frontal)") → AUX2/AUX3 → jack frontal
   - Ambos con `stream.dont-remix = true` y target fijo a `pro-output-0`
4. **Limpieza del panel de COSMIC** (`52-alc897-hide-raw.conf`):
   - `pro-output-0` re-clasificado con `media.class = "Audio/Sink/Raw"` → sigue siendo un sink funcional pero COSMIC no lo lista
   - `pro-output-1` (SPDIF digital, en desuso) con `node.disabled = true`
   - Micrófono por defecto: restaurar a la webcam USB si el perfil Pro lo cambia

## Lección clave (pitfall)

COSMIC solo oculta nodos cuyo `media.class` es exactamente `Audio/Sink`, `Audio/Sink/Internal`, `Audio/Source`, `Audio/Source/Internal` o `Stream/Output/Audio` (ver `cosmic-pipewire/src/node.rs`). **`Audio/Sink/Internal` SÍ aparece en el panel** — la única forma de ocultar un sink sin destruirlo es darle cualquier otra clase (ej. `Audio/Sink/Raw`), que hace que el parser de COSMIC lo descarte (`_ => return None`).

## Archivos (carpeta `archivos/`)

| Archivo | Destino |
|---|---|
| `51-alc897-proaudio.conf` | `~/.config/wireplumber/wireplumber.conf.d/` |
| `52-alc897-hide-raw.conf` | `~/.config/wireplumber/wireplumber.conf.d/` |
| `60-alc897-dual.conf` | `~/.config/pipewire/pipewire.conf.d/` |
| `alc897-dual-setup.sh` | `/usr/local/bin/` (root, 755) |
| `alc897-dual-codec.service` | `/etc/systemd/system/` |
| `alc897-dual.sh` | `/usr/lib/systemd/system-sleep/` (root, 755) |

Dependencia: `hdaverb` (binario propio en `~/bin/hdaverb`, instalado también en `/usr/local/bin/hdaverb`).

## Restaurar desde cero

```bash
cd ~/repos/tweaks/audio-alc897-dual/archivos
install -m 644 51-alc897-proaudio.conf 52-alc897-hide-raw.conf ~/.config/wireplumber/wireplumber.conf.d/
install -m 644 60-alc897-dual.conf ~/.config/pipewire/pipewire.conf.d/
sudo install -m 755 alc897-dual-setup.sh /usr/local/bin/
sudo install -m 755 ~/bin/hdaverb /usr/local/bin/   # si no existe aún
sudo install -m 644 alc897-dual-codec.service /etc/systemd/system/
sudo install -m 755 alc897-dual.sh /usr/lib/systemd/system-sleep/
sudo systemctl daemon-reload && sudo systemctl enable --now alc897-dual-codec.service
# borrar el perfil guardado de esta tarjeta para que gane la regla pro-audio:
systemctl --user stop wireplumber
grep -v '0000_08_00.6' ~/.local/state/wireplumber/default-profile > /tmp/dp && mv /tmp/dp ~/.local/state/wireplumber/default-profile
systemctl --user start wireplumber
```

## Verificación

1. `pactl list sinks short` → solo `salida-parlantes`, `salida-auriculares` y el HDMI.
2. Panel de COSMIC → exactamente 3 salidas (Parlantes, Auriculares, HDMI/DP).
3. Tono de prueba por cada sink → debe sonar en el parlante correspondiente (verde trasero / frontal).
4. `systemctl is-enabled alc897-dual-codec.service` → `enabled`.
