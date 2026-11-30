# Fix: audio muerto tras actualizar BIOS / driver OEM (Intel SST code 10)

**OS:** Windows 11 · **Equipo:** Lenovo ThinkPad E590 (i7-8565U) · **Fecha:** 2026-11-30
**Hardware:** Intel SST (PCI `VEN_8086&DEV_9DC8`), códec Synaptics/Conexant CX8070 (`HDAUDIO FUNC_01 VEN_14F1 DEV_1F86`, SUBSYS `17AA5073`)

## Problema

Tras flashear la BIOS (1.34 → 1.38) el audio dejó de salir con el driver OEM
(Synaptics/Conexant de Lenovo). Lo irónico: **cada vez que se formatea Windows,
el sonido funciona con el driver genérico de Microsoft** y deja de funcionar al
instalar el OEM.

**Causa raíz** (verificada con `Get-PnpDevice`):

- El audio no pasa directo: va por el DSP **Intel Smart Sound Technology (SST)**.
- El dispositivo `OED Intel Smart Sound` (`INTELAUDIO\DSP_CTLR_DEV_9DC8&VEN_8086&DEV_0222`)
  queda en **code 10 / CM_PROB_FAILED_START** con el driver Intel SST
  **10.23.0.4880 (2020)** (`oem30.inf`, y el bus en `oem12.inf`).
- Incompatibilidad documentada por Intel/Microsoft: drivers Intel SST viejos
  fallan en Windows 11 moderno.
- El driver **genérico** de Windows ignora el DSP por completo (camino HDAudio
  clásico) → funciona. El OEM depende del DSP → silencio. Por eso la "ironía":
  Windows Update instala el genérico primero tras cada formateo y suena; el
  OEM de Lenovo rompe el audio al instalarlo.

## Solución aplicada

Eliminar los paquetes Intel SST viejos para que Windows rebindee TODA la cadena
con sus drivers genéricos `hdaudio`/`hdaudbus` (el códec Synaptics queda
funcionando sobre la pila limpia):

```cmd
pnputil /delete-driver oem30.inf /uninstall /force
pnputil /delete-driver oem12.inf /uninstall /force
pnputil /scan-devices
```

(Ejecutar como administrador. Los números `oemNN.inf` pueden variar entre
instalaciones: identificarlos con `Get-PnpDeviceProperty` o el script incluido.)

## Verificación

- El dispositivo `OED ...` con error **desaparece** (ya no se enumera).
- Aparece `Dispositivo de High Definition Audio` con `hdaudio.inf` en OK y
  `Controladora de High Definition Audio` con `hdaudbus.inf` en OK.
- Endpoints activos: `Altavoces (High Definition Audio Device)` y
  `Micrófono (High Definition Audio Device)` en OK.
- El audio HDMI (`Sonido Intel para pantallas`, oem56) **no se toca** y sigue OK.

## Advertencias

- **No reinstalar el driver de audio de Lenovo** (Synaptics/Conexant): re-trae la
  dependencia del DSP roto y el sonido muere de nuevo. Rechazarlo también si
  Windows Update lo ofrece como opcional.
- Se pierden los extras del OEM (detección de jack fina, efectos); el stack
  genérico cubre parlantes, auriculares y micrófono sin problema.
- Reversible: reinstalar el paquete de audio de Lenovo devuelve el estado previo
  (y el problema).

## Script

`archivos/fix-audio-intel-sst.ps1`: diagnóstico + fix automatizado (como admin).
Detecta el OED en error, elimina los paquetes Intel SST 10.2x involucrados,
escanea dispositivos y reporta el estado final. No toca Synaptics ni HDMI.

## Lecciones

- "Funciona con el genérico, falla con el OEM" tras un cambio de BIOS = sospechar
  del stack SST/DSP, no del códec.
- El códec nunca fue el problema: `Synaptics Audio` figuraba OK todo el tiempo.
- Antes de culpar a la BIOS, revisar dispositivos `SYSTEM`/auxiliares del stack
  (`DSP_CTLR`, OED) que no aparecen como "audio" en el Administrador.
