# uptime-kuma v2 en la micro VPS: el wizard no avanza por túnel SSH (WS origin check)

- **Fecha:** 2026-11-30
- **Máquina:** VPS Oracle micro Ashburn (129.80.166.145), docker, headscale ya corriendo
- **Categoría:** monitoreo / red

## Problema

Uptime Kuma 2.5.12 desplegado en docker (`-p 127.0.0.1:3001:3001`), accedido vía
túnel SSH (`ssh -L 3101:localhost:3001`). El wizard de setup carga, pero al
enviar usuario/contraseña el botón "Create" no hace nada: sin error visible,
sin logs en el servidor, sin conexiones entrantes al 3001.

## Causa raíz

Kuma v2 activa por defecto `UPTIME_KUMA_WS_ORIGIN_CHECK = "cors-like"`
(server.js línea ~62): rechaza WebSockets cuyo header `Origin` no coincida con
el `Host` que ve el servidor. Con túnel SSH de puertos distintos, el navegador
manda `Origin: http://localhost:3101` y el servidor ve `Host: localhost:3001`
→ mismatch → socket.io rechazado en silencio. El formulario muere sin avisar.

Diagnóstico que lo delata: cero conexiones TCP establecidas en el puerto del
túnel durante el clic + cero logs del servidor + `grep WS_ORIGIN_CHECK /app/server/server.js`
dentro del contenedor.

## Solución

Recrear el contenedor con el chequeo desactivado:

```bash
docker rm -f uptime-kuma
docker run -d --name uptime-kuma --restart unless-stopped \
  -e UPTIME_KUMA_WS_ORIGIN_CHECK=bypass \
  -v uptime-kuma-data:/app/data \
  -p 127.0.0.1:3001:3001 \
  louislam/uptime-kuma:2
# verificar: docker logs uptime-kuma | grep -i origin -> "WebSocket Origin Check: bypass"
```

## Seguridad del bypass

Aceptable SOLO porque el puerto no es alcanzable desde internet (bind
127.0.0.1 en el VPS + acceso exclusivo por túnel SSH). El chequeo existe para
bloquear WebSockets cross-origin desde páginas maliciosas; con el bypass, esa
protección desaparece — no exponer nunca este puerto público ni por Caddy.

## Notas de la instalación

- La v1 (tag `louislam/uptime-kuma:1`) está EOL sin parches: usar SIEMPRE el
  tag `:2` (2.5.12 a la fecha).
- El 3001 LOCAL de pop-os es FreeLLMAPI: el túnel debe usar un puerto local
  distinto (`-L 3101:localhost:3001`) o el navegador abre la UI equivocada.
- Monitores iniciales: Headscale HTTP localhost:9090/health, Caddy TCP 8443,
  SSH TCP 22.
- FLUJO REAL del wizard v2.5: /setup-database (elegir DB: SQLite = btnradio3)
  -> migración (~1 min en micro 1 vCPU) -> /setup (admin) -> dashboard.
- Si el wizard "no avanza" pero el servidor SÍ procesa (ver docker logs:
  "Successfully logged in user..."), es un socket.io zombi del túnel viejo:
  matar el puente SSH, recargar fuerte y reconectar. Verificado 2026-11-30.

## Verificación

- `docker logs uptime-kuma` muestra `WebSocket Origin Check: bypass`
- El wizard avanza a dashboard tras crear el admin
- `docker stats` ~130MB RAM (presupuesto de la micro de 952MB lo tolera con swap 1GB)
