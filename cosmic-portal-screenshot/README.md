# Capturas de pantalla COSMIC rotas: portal Screenshot no encontrado

Máquina: pop-os · Fecha: 2026-11-28

## Síntoma

`cosmic-screenshot` crashea al instante al lanzarlo (PrintScreen no hace nada):

```
thread 'main' panicked at src/main.rs:76:10:
failed to send screenshot request: PortalNotFound(OwnedInterfaceName("org.freedesktop.portal.Screenshot"))
```

En el journal de `xdg-desktop-portal` solo aparecen líneas
`Choosing gtk.portal for ... as a last-resort fallback` — nunca
`Choosing cosmic.portal`.

## Causa raíz

`XDG_CURRENT_DESKTOP` no estaba definido en la sesión (verificado en
`systemctl --user show-environment` y en el environ de cosmic-comp: no estaba ni
allá). El backend COSMIC declara los portales que ofrece en
`/usr/share/xdg-desktop-portal/portals/cosmic.portal` con:

```
Interfaces=...org.freedesktop.impl.portal.Screenshot...
UseIn=COSMIC
```

Como `UseIn=COSMIC` nunca coincide con un `XDG_CURRENT_DESKTOP` vacío, el
frontend de xdg-desktop-portal descarta el backend COSMIC y solo usa los
fallbacks de `gtk.portal`, que NO provee la interfaz Screenshot → los clientes
reciben `PortalNotFound`.

Dos consecuencias adicionales observadas:

1. El backend cosmic quedaba **trabado**: recibía las peticiones
   (`Screenshot.Screenshot` devolvía el path del request) pero nunca emitía la
   señal `Response`. No bastaba con arreglar el env; había que reiniciar el
   backend también.
2. El frontend cachea los backends disponibles al arrancar → tras arreglar el
   env hay que reiniciar `xdg-desktop-portal.service`, no solo el backend.

## Fix

1. Persistente (sobrevive al reinicio) — `~/.config/environment.d/10-cosmic-desktop.conf`:

   ```
   XDG_CURRENT_DESKTOP=COSMIC
   XDG_SESSION_DESKTOP=cosmic
   ```

2. Sesión actual:

   ```
   systemctl --user set-environment XDG_CURRENT_DESKTOP=COSMIC
   systemctl --user restart xdg-desktop-portal.service
   systemctl --user stop org.freedesktop.impl.portal.desktop.cosmic.service  # se re-activa limpio por D-Bus
   ```

## Cómo verificar

1. Lanzar la app con el env de la sesión (desde SSH sin env de sesión):

   ```
   systemd-run --user --unit=cs-test --setenv=WAYLAND_DISPLAY=wayland-1 \
     --setenv=XDG_SESSION_TYPE=wayland --setenv=XDG_RUNTIME_DIR=/run/user/$(id -u) \
     /usr/bin/cosmic-screenshot
   ```

   Éxito: exit 0, sin panic, y aparece `~/Pictures/Screenshots/Screenshot_*.png`.

2. Confirmar que el frontend ya elige el backend correcto:

   ```
   journalctl --user -u xdg-desktop-portal -b | grep -c 'Choosing cosmic.portal'
   ```

   (antes: 0 y solo "last-resort fallback" de gtk).

Nota: no usar una llamada directa `gdbus call ... Screenshot.Screenshot` como
prueba — la señal `Response` no aparece de forma fiable en `gdbus monitor` aun
cuando la captura funciona; confiar en el archivo generado.

## Lecciones aprendidas

- El paquete estaba instalado y el unit del backend existía pero con otro
  nombre: `org.freedesktop.impl.portal.desktop.cosmic.service`
  (D-Bus activatable, static). `xdg-desktop-portal-cosmic.service` NO existe —
  verificar el nombre real antes de `systemctl --user start/status`.
- El frontend elige backends leyendo los `.portal` y cruzando `UseIn` con
  `XDG_CURRENT_DESKTOP` del entorno del user manager (no del proceso que llama).
  Un env de sesión incompleto rompe portales silenciosamente, con la app
  cliente como único síntoma visible.
- Diagnóstico ordenado que funcionó: (1) journal del cliente (panic exacto),
  (2) `busctl --user list | grep portal` para ver qué backends están vivos,
  (3) journal del frontend buscando "Choosing", (4) environ del servicio
  (`tr '\0' '\n' < /proc/<pid>/environ`) para el env real.
- `pgrep -x xdg-desktop-portal-cosmic` falla (nombre >15 chars); usar
  `systemctl --user show -p MainPID --value <unit>`.

## Restaurar

1. Crear `~/.config/environment.d/10-cosmic-desktop.conf` (copia en
   `archivos/10-cosmic-desktop.conf`).
2. Cerrar sesión y volver a entrar (o aplicar el paso 2 del Fix para la sesión
   en curso).
3. Verificar según la sección anterior.
