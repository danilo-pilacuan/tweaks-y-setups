# Infraestructura Oracle Cloud + red multi-máquina (plan, estado y roadmap)

- **Fecha:** 2026-11-30
- **Alcance:** cómo está montado todo el ecosistema de servidores/VPN, qué decisiones
  se tomaron y qué falta. El detalle operativo de cada pieza vive en los tweaks
  enlazados al final.

## Arquitectura

```
   Internet
      |
   VPS Oracle micro (Ashburn)          <- unico punto publico
   headscale 0.29.7 (docker, 14MB) + DERP 3478/udp
   Caddy TLS nip.io:8443  (HTTPS del plano de control)
      |  tailnet propia (4 nodos, IPs 100.64.0.x)
      +-- pop-os        (dev, FreeLLMAPI, headplane, snipers)
      +-- docker-3770s  (docker pesado; SSD 120GB raiz, HDD 500GB blobs pend.)
      +-- zenbook       (laptop movil)
      +-- redmi-note-17 (celular)
      +-- (futuro) Jetson Nano 24/7: WoL brain + exit node
      +-- (futuro) A1 4 OCPU/24GB cuando el sniper la cace: CI/computo
```

Principio: **el VPS solo enruta** (headscale 14MB + Caddy ~40MB sobre 952MB);
los servicios pesados viven en las cajas de casa detrás de la tailnet.
Acceso admin (headplane) solo desde pop-os/tailnet, nunca público.

## OCI: cuentas, límites y reglas de oro

- **Dos tenancies Always Free** (nada puede cobrar jamás sin "Upgrade to Paid"):
  - `sa-bogota-1` (perfil CLI `DEFAULT`): red lista, sin instancias, caza A1 1/6GB
  - `us-ashburn-1` (perfil CLI `ashburn`): **micro E2.1.Micro activa** (129.80.166.145),
    caza A1 4/24GB con 3 ADs
- **Regla #1: NUNCA presionar "Upgrade to Paid".** Es la única vía de cobro.
- Asignaciones Always Free por tenancy: 2× E2.1.Micro (1GB), A1 total 4 OCPU/24GB,
  200GB block storage, LB 10Mbps.
- **A1 aún no conseguida** ("Out of capacity" crónico): dos snipers systemd --user
  reintentando automáticamente (`a1-sniper.timer` Bogotá cada 30min,
  `a1-ashburn.timer` Ashburn cada 10min, 1 petición real por corrida, log en
  `~/my_workspace/logs/`, auto-stop + notificación al lograr).
- Riesgo real = **reclamación por idle** (p95 CPU/red <20% por 7 días → aviso →
  reclaim): mitigar dando carga real (backups, CI) al servidor.
- Secretos: solo en `~/.oci/config` (600) y `~/migracion-log/entorno-linux.env`.
  Nunca en este repo público.

## Historia del aprovisionamiento (orden real)

1. Cuentas + claves API OCI (openssl, sin passphrase) y `~/.oci/config` por perfil
2. Red VCN + subnet + IGW + Security List (22, 9090/tcp, 3478/udp) — en Bogotá
   hubo cuota IGW=1 atascada por un IGW huérfano
3. Micro Ubuntu 24.04 (amd64) creada en Ashburn; llave SSH ed25519 registrada
4. En la micro: ufw espejo de la Security List, docker.io, kit headscale copiado
   desde `~/my_workspace/experiments/headscale/`
5. headscale 0.29.7 en docker: host 9090→cont 8080, DERP 3478/udp,
   `docker-compose.override.yml` con el mapeo público
6. TLS con Caddy + dominio nip.io:8443 — detalle y trampas (MITM del CGNAT en
   443, bug tailscale#15008, HTTP/1.1 forzado) en `ubuntu/vps-oracle/headscale-tls/`
7. headplane de administración corre **en pop-os** (no en la micro): ver
   `pop-os/headplane-local/`
8. Registro de nodos con authkey reusable 365d: 3770s (100.64.0.1), zenbook
   (100.64.0.2), redmi (100.64.0.3), pop-os migrado desde el SaaS oficial (100.64.0.4)
9. FreeLLMAPI optimizada en paralelo: GLM-USFQ prioridad 1 de fallback, pools
   google reseteados, nemotron :free en primera línea — ver
   `pop-os/freellmapi-fallback/`

## Lecciones de la caza OCI

- "Out of capacity" en A1 es crónico en todas las regiones probadas; la única
  estrategia que funciona es reintento automatizado persistente (timers), no manual.
- 1 petición real por corrida (`--no-retry` del SDK): los reintentos internos
  del SDK encadenan 429 en cascada.
- Rotar ADs (Ashburn tiene 3) y no parecer bot: cadencias >= 10 min.
- El control plane de OCI devuelve `InternalError` transitorios durante horas:
  son del lado de Oracle, no de la cuenta.

## Roadmap pendiente

- [ ] Dominio barato propio (candidato `dhive.top` ~$1/año en Porkbun/Spaceship)
      → DNS en Cloudflare Free → wildcard A → Caddy wildcard+Let's Encrypt →
      migrar de nip.io a subdominios propios (`vpn.<dominio>`)
- [ ] Registrar la Jetson Nano como nodo 24/7 + **exit node** (rol: cerebro WoL,
      freellmapi 24/7, salida a internet del tailnet)
- [ ] Backup diario del estado de headscale (4 archivos) VPS→casa — FASE 0b de
      `~/my_workspace/experiments/headscale/PLAN-VPS.md`
- [ ] Conectar el HDD 500GB en el 3770S → partición ext4 `/srv/blobs` con noatime
      + smartd (setup base ya aplicado: `ubuntu/docker-3770s/base-setup/`)
- [ ] A1: los snipers siguen; al caer, provisionarla como nodo de computo/CI
- [ ] Limpieza final: retirar headscale legacy de pop-os (contenedor exited) y
      decidir el destino de la tailnet vieja del SaaS oficial (`dan12metal@`)
- [ ] (Opcional) Budget alert de $1 en OCI como cinturón extra anti-cobros

## Mapa de documentos

| Documento | Dónde | Qué contiene |
|---|---|---|
| Plan original VPN | `~/my_workspace/experiments/headscale/PLAN-VPS.md` | FASE 0-6, variante playit.gg, checklist final |
| Nodos y llaves | `~/my_workspace/experiments/headscale/NODES-VPS.md` (LOCAL, no público) | authkeys, pasos por dispositivo |
| Skill headscale-tls-vps | skill Hermes `linux/headscale-tls-vps` | diagnóstico, trampas CGNAT/15008, rollback |
| Tweak TLS del VPS | `ubuntu/vps-oracle/headscale-tls/` (este repo) | Caddyfile, bug #15008, MITM CGNAT |
| Tweaks aplicados | `index.json` de este repo | registro máquina-legible |
