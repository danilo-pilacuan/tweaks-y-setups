# tweaks-y-setups

Registro de tweaks y setups de **todas** mis máquinas — no solo Pop!_OS.
Cada tweak documentado vive en su propia carpeta y está indexado en
[`index.json`](index.json) para búsqueda por agentes/IA.

## Estructura

```
<os>/<maquina>/<area>-<tema>/      una carpeta por tweak
  README.md                        problema, causa raiz, solucion, restauracion,
                                   verificacion y lecciones
  archivos/                        copia exacta de los archivos reales, con su
                                   destino documentado en el README
index.json                         registro maquina-legible de todos los tweaks
```

Sistemas operativos actuales: `pop-os/` (Pop!_OS 26.04, COSMIC),
`windows/` (Windows 11), `ubuntu/` (Lubuntu / Ubuntu server).
Máquinas: `pop-os` (desktop AMD), `lenovo-e590` (ThinkPad E590, i7-8565U),
`zenbook-ux3402za` (ASUS Zenbook UX3402ZA, Lubuntu), `docker-3770s`,
`vps-oracle`.

## Convenciones

- **Una carpeta por tweak** (`<os>/<maquina>/<area>-<tema>/`), con:
  - `README.md`: problema, causa raíz, solución, lecciones aprendidas, cómo restaurar, cómo verificar.
  - `archivos/`: copia exacta de los archivos de configuración reales, con su destino documentado en el README.
- **Nunca commitear secretos**: contraseñas sudo, tokens, API keys, credenciales. Los secretos viven en `~/migracion-log/entorno-linux.env` (600) o `~/.hermes/.env`.
- Antes de cada push, revisar el diff: `git diff --staged | grep -iE 'password|token|secret|key'`.
- Los tweaks se restauran siguiendo el README de cada carpeta.
- **Cada tweak nuevo debe agregarse también a `index.json`.**

## Índice humano

| OS | Tweak | Carpeta | Fecha |
|---|---|---|---|
| Pop!_OS | Audio: ALC897 dual-output (parlantes traseros + frontal independientes) | `pop-os/audio-alc897-dual/` | 2026-11-25 |
| Pop!_OS | rEFInd: dual boot Windows/Pop!_OS + fix entrada duplicada | `pop-os/boot-refind/` | 2026-11-27 |
| Pop!_OS | Capturas COSMIC rotas: portal Screenshot (XDG_CURRENT_DESKTOP ausente) | `pop-os/cosmic-portal-screenshot/` | 2026-11-28 |
| Pop!_OS | Alt+Tab roto: autologin saltándose start-cosmic (entorno de sesión incompleto) | `pop-os/cosmic-session-env/` | 2026-11-29 |
| Pop!_OS | Auto-actualización de VS Code con unattended-upgrades | `pop-os/auto-update-vscode/` | 2026-11-29 |
| Windows | Audio muerto tras BIOS update: Intel SST code 10 → pila genérica | `windows/lenovo-e590/audio-intel-sst-generic/` | 2026-11-30 |
| Windows | Techo térmico 65 °C → 85 °C (offset TCC=35 que impone la BIOS) | `windows/lenovo-e590/tcc-offset-fix/` | 2026-11-30 |
| Ubuntu (VPS) | Headscale con TLS en VPS Oracle (Caddy + nip.io): bug #15008 y MITM de CGNAT en 443 | `ubuntu/vps-oracle/headscale-tls/` | 2026-11-30 |
| Ubuntu (3770S) | Base server: noatime + zram 25% + hostname docker-3770s | `ubuntu/docker-3770s/base-setup/` | 2026-11-30 |
| Pop!_OS | headplane local: panel de headscale sin exponer el VPS | `pop-os/headplane-local/` | 2026-11-30 |
| Pop!_OS | FreeLLMAPI: GLM-USFQ a prioridad 1, pools google, nemotron :free | `pop-os/freellmapi-fallback/` | 2026-11-30 |
| Ubuntu (VPS) | Uptime Kuma v2: wizard muerto por túnel SSH → WS origin check bypass | `ubuntu/vps-oracle/uptime-kuma-ws-origin/` | 2026-11-30 |
| Ubuntu (Zenbook) | Teclado BT K810 "conectado" pero no teclea: BlueZ exige bond → re-emparejar desde el host con paskey | `ubuntu/zenbook-ux3402za/bluetooth-k810-bond/` | 2026-12-01 |
| **Plan** | **Infraestructura Oracle Cloud + red multi-máquina: arquitectura, historia y roadmap** | [`ubuntu/vps-oracle/PLAN.md`](ubuntu/vps-oracle/PLAN.md) | 2026-11-30 |

## Búsqueda por agentes / IA

[`index.json`](index.json) es el registro máquina-legible: un array `tweaks`
con `id`, `os`, `machine`, `category`, `tags`, `symptom`, `root_cause`,
`solution`, `risk`, `requires_root`, `requires_reboot`, `verified`, `readme`,
`files`, `related` y `external`. El campo `symptom` está escrito para buscar
**por síntoma** (p. ej. "alt+tab no cambia de ventana", "code 10 audio",
"throttling con cpu frío") y `readme` apunta al detalle completo.

Ejemplos de consulta:

- "¿por qué el cpu hace throttle a 65 °C?" → `category=thermal` o `tags~tcc-offset`
  → `windows/lenovo-e590/tcc-offset-fix/README.md`
- "el printscreen no hace nada" → `symptom~printscreen`
  → `pop-os/cosmic-portal-screenshot/README.md`

Al agregar un tweak: usar el objeto `schema` dentro de `index.json` como
plantilla, llenarlo y colocar la carpeta en `<os>/<maquina>/<area>-<tema>/`.

## Repos relacionados

- [thinkpad-fan-control](https://github.com/danilo-pilacuan/thinkpad-fan-control):
  herramienta completa (GUI + CLI) de control de ventilador y fix térmico del E590.
