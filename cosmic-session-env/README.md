# Alt+Tab no cambia de ventana: autologin saltándose start-cosmic

Máquina: pop-os · Fecha: 2026-11-29

Pariente del fix `cosmic-portal-screenshot/` (misma raíz: entorno de sesión
incompleto por autologin). Este fix es el definitivo de raíz; el del portal
arregla el síntoma en la sesión ya arrancada.

## Síntoma

Alt+Tab abre el selector de ventanas pero al soltar Alt no cambia de ventana.
Funcionaba al instalar COSMIC; dejó de funcionar tras crear el wrapper de
autologin para la espera del DRM.

## Causa raíz

El autologin de greetd (`/etc/greetd/cosmic-greeter.toml`,
`[initial_session]`) lanzaba el wrapper `/usr/local/bin/cosmic-session-wait.sh`
(creado para la carrera simpledrm vs amdgpu del boot), cuyo final era:

```
exec cosmic-session
```

Eso se salta `/usr/bin/start-cosmic`, el script que arma el entorno completo de
la sesión: exporta `XDG_CURRENT_DESKTOP`, `XDG_SESSION_DESKTOP`, `XDG_SESSION_TYPE`,
`DCONF_PROFILE=/usr/share/dconf/profile/cosmic`, `GDK_BACKEND`, `QT_QPA_PLATFORM`,
arranca gnome-keyring e importa el entorno al user manager
(`systemctl --user import-environment`).

Estado roto verificado en `/proc/$(pidof cosmic-comp)/environ`:
sin `XDG_CURRENT_DESKTOP`, sin `DCONF_PROFILE`, `XDG_SESSION_TYPE=tty`.
Bug upstream que lo documenta: pop-os/cosmic-epoch#972 — con el entorno
recortado, la rama "show" del launcher alt-tab falla silenciosamente
(sin panic, sin error de protocolo, sin capa layer-shell).

## Fix

Una línea en `/usr/local/bin/cosmic-session-wait.sh` (copia íntegra en
`archivos/cosmic-session-wait.sh`):

```
exec cosmic-session   →   exec start-cosmic
```

La espera de estabilización del DRM se conserva; solo cambia el lanzador final.
Aplica en el próximo login — para el autologin, un reinicio es la prueba real.

## Cómo verificar

1. Tras reiniciar, el environ de cosmic-comp debe tener las claves:

   ```
   tr '\0' '\n' < /proc/$(pidof cosmic-comp)/environ | grep -E 'XDG_CURRENT_DESKTOP|DCONF_PROFILE'
   ```

   Esperado: `XDG_CURRENT_DESKTOP=COSMIC` y `DCONF_PROFILE=/usr/share/dconf/profile/cosmic`.
   (Antes del fix: nada, y `XDG_SESSION_TYPE=tty`.)

2. Alt+Tab: abre el selector y, al soltar Alt, cambia de ventana.

## Lecciones aprendidas

- Con greetd + autologin, `cosmic-session` NUNCA debe lanzarse directo: siempre
  vía `start-cosmic`. Cualquier wrapper custom (esperas de boot, etc.) debe
  terminar en `exec start-cosmic`, no en `exec cosmic-session`.
- Un entorno de sesión incompleto rompe varias cosas a la vez y cada una parece
  un bug distinto (alt-tab roto, portal Screenshot "not found"); diagnosticar el
  environ del proceso afectado (`tr '\0' '\n' < /proc/<pid>/environ`) antes de
  buscar causas por componente.
- Para ver la pantalla a distancia al probar interacciones (selector que se
  cierra al soltar teclas), inyectar teclas + `cosmic-screenshot` sirve, pero
  exige mantener el debug breve y desinstalar la herramienta al terminar
  (wtype se usó y purgó).
