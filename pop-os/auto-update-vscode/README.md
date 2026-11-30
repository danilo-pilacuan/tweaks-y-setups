# Auto-actualización de VS Code con unattended-upgrades (sin flatpak/snap)

Máquina: pop-os · Fecha: 2026-11-29

Objetivo: que VS Code (instalado por .deb) se actualice solo, sin descargar
.deb manualmente ni usar flatpak/snap, y SIN actualizar nada más del sistema
automáticamente.

## Cómo funciona

- `unattended-upgrades` se apoya en dos timers de systemd que ya trae apt:
  - `apt-daily.timer`: refresca la lista de paquetes una vez al día.
  - `apt-daily-upgrade.timer`: dispara el upgrade a las 06:00 + retraso
    aleatorio de 0-60 min. `Persistent=true` (si el PC estaba apagado, corre al
    encender) y `ConditionACPower=true` (se omite en batería).
- La whitelist es estricta: solo instala lo que coincida con el patrón.
- Al reemplazarse los archivos en disco, la app abierta sigue con la versión
  vieja en memoria; al cerrar y reabrir arranca la nueva. Nunca mata la sesión.

## Archivos

- `20auto-upgrades` → `/etc/apt/apt.conf.d/20auto-upgrades`
  Activa el ciclo diario (`Update-Package-Lists "1"`, `Unattended-Upgrade "1"`).
- `50unattended-upgrades` → `/etc/apt/apt.conf.d/50unattended-upgrades`
  `Allowed-Origins` VACIADA y whitelist moderna en `Origins-Pattern` con solo
  `"o=code stable"`.

## Puntos clave (por qué `o=code stable` y no otra cosa)

- El repo de VS Code (packages.microsoft.com/repos/code) tiene en su Release:
  `Origin: code stable` (con espacio, generado por aptly).
- En `Allowed-Origins` (formato legacy) NO sirve: el parser parte el string por
  espacios esperando `id:codename` y explota con `ValueError` ("not enough
  values to unpack"). Hay que usar la clave moderna `Origins-Pattern`, donde el
  valor viaja completo y se compara con fnmatch.
- Discriminar por suite NO basta: `microsoft-edge-stable` usa la misma suite
  `stable` y mismo site. El Origin exacto sí discrimina: `o=code stable`
  coincide solo con VS Code, no con `o=edge stable` (Edge), ni Docker
  (`o=Docker`), ni Tailscale (`o=Tailscale`), ni los repos de Pop (`o=Ubuntu`).

## Instalación

```
sudo apt install unattended-upgrades
sudo cp archivos/20auto-upgrades archivos/50unattended-upgrades /etc/apt/apt.conf.d/
```

## Verificación

```
sudo unattended-upgrade --dry-run --debug
```

Esperado: `Allowed origins are: o=code stable`, todos los demás índices con
`Marking not allowed ... pin -32768` (Pop, Edge, Docker, Tailscale, etc.),
y como único candidato `Checking: code=1.148.0-...`.

Logs de cada ronda: `/var/log/unattended-upgrades/unattended-upgrades.log`.

## Lecciones aprendidas

- Con repos de Microsoft vía aptly, el `Origin` contiene un espacio; el formato
  legacy `Allowed-Origins` no lo soporta (split por espacios). Usar siempre
  `Unattended-Upgrade::Origins-Pattern` con `o=<Origin completo>`.
- Antes de escribir la whitelist, listar los `Origin` reales de TODOS los repos
  activos (varios pueden compartir suite/site; en esta máquina Edge y code
  compartían suite `stable` y site `packages.microsoft.com`).
- `unattended-upgrades` es fail-safe: cualquier error de parseo de la whitelist
  lo crashea y no actualiza nada; verificar siempre con `--dry-run --debug`.
- El heredoc de bash pisa el pipe de `echo pass | sudo -S` (sudo recibe el
  script como contraseña). Generar el archivo en /tmp como usuario normal y
  copiarlo con `sudo install -m 644`.
