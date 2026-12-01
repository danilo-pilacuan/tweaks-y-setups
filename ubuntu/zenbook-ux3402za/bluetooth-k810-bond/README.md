# Teclado BT Logitech K810 "conectado" pero no teclea: BlueZ rechaza HID sin bond

Máquina: zenbook-ux3402za (ASUS Zenbook UX3402ZA, Lubuntu 26.04) · Fecha: 2026-12-01

## Síntoma

El K810 aparece como **Connected: yes** en `bluetoothctl`, pero nada de lo que
se teclea llega a la sesión. No hay dispositivo de entrada en
`/proc/bus/input/devices` para el teclado.

En el log (`journalctl -u bluetooth`) se repite cada ~60s:

```
bluetoothd[1043]: profiles/input/device.c:hidp_add_connection()
    Rejected connection from !bonded device /org/bluez/hci0/dev_00_1F_20_EB_20_56
```

Y `bluetoothctl info` muestra la combinación venenosa:

```
Paired: yes
Bonded: no      <-- este es el problema
```

## Causa raíz

`Paired` y `Bonded` no son lo mismo: *paired* = hay clave de enlace; *bonded* =
la clave se guardó como enlace permanente (emparejamiento con bonding). Desde
BlueZ moderno, el plugin de entrada (`profiles/input/device.c`,
`ClassicBondedOnly`) **rechaza la conexión HIDP de todo dispositivo classic que
no esté bondado** — medida anti-spoofing: sin bond, cualquier dispositivo
podría hacerse pasar por un teclado.

El emparejamiento anterior había quedado a medias (`Paired: yes / Bonded: no`)
porque lo inició el PROPIO teclado (conexión entrante al entrar en modo
pairing), que compite con el pair iniciado desde el host y completa sin bonding.
El teclado "conecta" (ACL), pero cada intento de usar HID es rechazado.

## Solución

Borrar el dispositivo y re-emparejar desde el HOST con un agente que pida el
paskey, hasta conseguir `Bonded: yes`. Script completo en
`archivos/re-pair-k810.sh` (copia de lo ejecutado a mano):

```bash
bluetoothctl
  agent KeyboardDisplay      # clave: agente capaz de mostrar el paskey de 6 dígitos
  default-agent
  remove 00:1F:20:EB:20:56
  scan on
  pair 00:1F:20:EB:20:56     # aparece "[agent] Passkey: NNNNNN"
  trust 00:1F:20:EB:20:56
  connect 00:1F:20:EB:20:56
```

El paskey se teclea **en el K810** + Enter (igual que pide Windows), con ~30s
de ventana antes de que expire.

### Dos trampas encontradas

1. **Carrera con la autoconexión del teclado.** Si el canal activo del K810 ya
   recuerda a este PC, al entrar en modo pairing el teclado se autoconecta al
   instante y lanza su propio emparejamiento entrante; el `pair` del host
   falla con `org.bluez.Error.AlreadyExists` y el entrante vuelve a quedar
   sin bond. **Solución: usar un canal alternativo (P2/P3) que no recuerde al
   host**, para que el emparejamiento lo inicie el PC limpiamente.

2. **Ventana del paskey.** El passkey se muestra una vez y el par expira a los
   ~30s (luego muestra "Disconnected ... terminated by local host"). Si no se
   teclea a tiempo, simplemente repetir `pair` (genera paskey nuevo).

### Estado final correcto

```
Paired: yes
Bonded: yes     <- imprescindible
Trusted: yes
Connected: yes
```

y el kernel registra el dispositivo de entrada real (`event16` en este caso):

```
$ grep -A5 -i k810 /proc/bus/input/devices
N: Name="Logitech K810 Keyboard"
H: Handlers=sysrq kbd event16 leds
```

## Cómo restaurar (si vuelve a pasar)

1. `bluetoothctl remove <MAC>` (borra el emparejamiento a medias).
2. Teclado en modo emparejamiento en canal que no recuerde a este PC.
3. `bash archivos/re-pair-k810.sh` (o la secuencia manual de arriba).
4. Verificar `Bonded: yes` y que el teclado teclea.

Nota: cada equipo (Windows, este Linux) debería tener su propio canal
P1/P2/P3 del K810; compartir canal entre máquinas provoca justo esta carrera.

**OJO: la GUI (Blueman/panel del escritorio) es el origen probable del estado
roto** — el emparejamiento inicial hecho por GUI quedó Paired: yes / Bonded: no.
Para (re)emparejar este teclado, ir directo al script; la GUI solo sirve para
conectar/desconectar dispositivos YA bondados o para periféricos que no sean
teclado HID classic.

## Cómo verificar

```bash
bluetoothctl info 00:1F:20:EB:20:56 | grep -E "Paired|Bonded|Trusted|Connected"
grep -i k810 /proc/bus/input/devices        # debe existir Handlers=... kbd
journalctl -u bluetooth --since "5 min ago" | grep -i "rejected"   # no debe aparecer
```

## Lecciones aprendidas

- Teclado BT "conectado pero mudo" en Linux = mirar `Bonded` en
  `bluetoothctl info` y "Rejected connection from !bonded device" en el log.
  `trust` NO lo arregla: trusted ≠ bonded.
- El emparejamiento debe iniciar el HOST. El pairing entrante de un periférico
  Logitech con canal ya memorizado completa sin bonding y deja el mismo estado
  roto.
- Para teclados legacy (el K810 pide código tipo Windows), el agente debe ser
  `KeyboardDisplay`; con el agente por defecto el flujo no pide el código y el
  par no se completa con bond.
- Instalar `gh` sin sudo: binario oficial a `~/.local/bin` desde
  github.com/cli/cli/releases.
