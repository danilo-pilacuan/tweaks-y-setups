# Fix: techo térmico del CPU clavado en 65 °C (offset TCC que impone la BIOS)

**OS:** Windows 10/11 · **Equipo:** Lenovo ThinkPad E590 (i7-8565U) · **Fecha:** 2026-11-30
**Impacto:** ~30 % de rendimiento sostenido perdido · **Riesgo:** medio (escribe MSRs)

## Problema

Después de flashear la BIOS (en mi caso 1.34 → 1.38 para revivir una BIOS
muerta), Lenovo restaura `TccActivationOffset = 35`. Ese offset baja el techo
térmico del CPU a `TjMax − 35` = **65 °C** (el i7-8565U tiene TjMax 100 °C).
Resultado: el CPU entra en thermal throttling a los 65 °C, mucho antes de que
el ventilador o el disipador lleguen a su límite real, y el rendimiento
sostenido se desploma.

No es un problema de disipación: es un valor de firmware demasiado conservador
que la BIOS re-aplica en **cada arranque** (y no se puede cambiar desde el setup
de Lenovo en la serie E).

## Diagnóstico

Leer `MSR_TEMPERATURE_TARGET (0x1A2)`:

```
TjMax  = (msr >> 16) & 0xFF    -> 100
offset = (msr >> 24) & 0x3F    -> 35   <-- el culpable
lock   = (msr >> 31) & 1       -> 0    (si estuviera en 1, la BIOS no deja tocarlo)
```

Verificar el throttling real con `MSR IA32_THERM_STATUS (0x19C)` bit 0 por
núcleo, y la temperatura con `IA32_PACKAGE_THERM_STATUS (0x1B1)` bits 22:16.

## Solución

Bajar el offset a **15** (techo 85 °C) escribiendo el MSR 0x1A2 en **todos los
procesadores lógicos** (el registro es de alcance core; en HT el valor es
idempotente entre hermanos). La escritura requiere acceso ring0: el script usa
el driver `LibreHardwareMonitor.sys` (fork de WinRing0, MPL-2.0) para los
IOCTLs de lectura/escritura de MSRs.

Como la BIOS lo restaura en cada boot, el fix debe reaplicarse:
- Tarea programada `TPCC-FixTCC` al iniciar sesión (idempotente: solo escribe
  si `offset > target` y el registro no está bloqueado), y/o
- **Watchdog** si hay una herramienta corriendo: se observó que el offset puede
  volver a 35 **sin reiniciar** (causa no identificada, firmware/software de
  Lenovo); la GUI de
  [thinkpad-fan-control](https://github.com/danilo-pilacuan/thinkpad-fan-control)
  lo repone en ≤5 s.

## Uso

1. Copia `LibreHardwareMonitor.sys` (del ZIP portable de
   [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor))
   junto a `fix_tcc.ps1`.
2. `powershell -ExecutionPolicy Bypass -File fix_tcc.ps1` (como administrador).
   - `-Target 15` es el default; objetivo configurable (`-Target N`, 0-63).
   - Lee `fix_tcc_target.txt` (si existe junto al script) para fijar el target
     persistente.
3. Registrar la tarea al logon:
   `schtasks /create /tn TPCC-FixTCC /tr "powershell -ExecutionPolicy Bypass -WindowStyle Hidden -File <ruta>\fix_tcc.ps1" /sc onlogon /rl highest /f`

## Verificación

- El log `fix_tcc.log` registra `read: TjMax=100 offset=35 lock=0 ceiling=65C`
  → `write -> offset=15 ceiling=85C OK`.
- Benchmark: antes del fix el CPU sostenía ~2.35 GHz con throttling constante;
  después sostiene frecuencias mucho mayores con techo 85 °C.
- Herramienta completa (GUI + CLI con RPM del ventilador, temps por núcleo,
  watchdog del offset): [thinkpad-fan-control](https://github.com/danilo-pilacuan/thinkpad-fan-control).

## Lecciones

- Un flasheo de BIOS restaura *todos* los valores de firmware, incluyendo
  límites térmicos que no aparecen en el setup.
- El "throttling misterioso" con temperaturas bajas casi siempre vive en el
  MSR 0x1A2 (offset TCC), no en el disipador.
- La corrección no sobrevive sola: el firmware la pisa en cada boot → cualquier
  fix real debe ser una tarea/servicio idempotente al arranque.
