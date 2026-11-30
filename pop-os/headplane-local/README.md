# headplane local: panel de administración de headscale sin exponer el VPS

- **Fecha:** 2026-11-30
- **Máquina:** pop-os (Docker) — administrando el headscale del VPS Oracle (Ashburn)
- **Relacionado:** `ubuntu/vps-oracle/headscale-tls`

## Problema

Headplane (GUI de headscale) corriendo en el VPS comeria ~117MB de los 952MB
de la micro E2.1.Micro, y exponerlo a internet agrandaria la superficie de
ataque del plano de control.

## Solución

Correr headplane en pop-os (local, bind 127.0.0.1) hablando por API con el
headscale remoto. El panel nunca sale a internet.

```bash
# 1. API key (generarla EN el VPS, 90 dias; rotar al expirar)
ssh ubuntu@129.80.166.145 'cd ~/headscale && \
  docker compose exec -T headscale headscale apikeys create --expiration 90d -o json'

# 2. Config local (plantilla en archivos/config-template.yaml)
#    Llenar api_key + cookie_secret (EXACTAMENTE 32 chars) y guardar en 600.
mkdir -p ~/headplane && chmod 700 ~/headplane
nano ~/headplane/config.yaml && chmod 600 ~/headplane/config.yaml

# 3. Contenedor
docker run -d --name headplane --restart unless-stopped \
  -p 127.0.0.1:9091:3000 \
  -v ~/headplane/config.yaml:/etc/headplane/config.yaml:ro \
  ghcr.io/tale/headplane:latest
```

## Trampas conocidas

- `server.cookie_secure` es `true` por defecto: el login falla en HTTP con
  "Configuration Issue: secure cookies". Con bind en 127.0.0.1 es seguro poner
  `cookie_secure: false`.
- `cookie_secret` debe medir exactamente 32 caracteres.
- La UI esta en `/admin` (la raiz `/` da 404 — no es error).
- `headscale.api_key` se lee SOLO al arrancar: tras rotarla, `docker restart headplane`.
- En el login del panel se pega la MISMA API key (la `hskey-api-...`). NO es la
  authkey de nodos (`hskey-auth-...`) — claves distintas para cosas distintas.
- El modo remoto (por API) administra nodos/usuarios/claves/ACLs; las funciones
  que piden socket de Docker del VPS no estan.

## Consumo medido

117 MiB RAM en pop-os (0.75% de 16GB); imagen 399MB en disco. En la micro
(1GB) seria ~12% — por eso va local.

## Verificación

- `docker logs headplane` -> "Connected to Headscale 0.29.7"
- `curl -o /dev/null -w '%{http_code}' http://localhost:9091/admin` -> 200/302
