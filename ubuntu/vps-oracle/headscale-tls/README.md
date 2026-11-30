# Headscale con TLS (Caddy + nip.io) en VPS Oracle — fix bug #15008 y MITM de CGNAT en 443

Fecha: 2026-11-30 · Máquina: VPS Oracle e2-micro `instance-20261129-1738` (us-ashburn-1, perfil OCI `ashburn`)

## Problema

Los clientes Tailscale no podían completar el registro contra el control-plane headscale propio
(`http://129.80.166.145:9090`). Síntomas en `journalctl -u tailscaled`:

```
control: controlhttp: forcing port 443 dial due to recent noise dial
Received error: register request: Post "https://...:9090/machine/register":
  all connection attempts failed (HTTP: TLS forced: no port 80 dialed,
  HTTPS: tls: first record does not look like a TLS handshake)
```

Dos causas combinadas:

1. **Bug tailscale#15008** (cliente 1.104.x): cuando falla un dial Noise por HTTP en claro, el
   HealthTracker fuerza TLS y el cliente queda atrapado intentando solo HTTPS contra un puerto
   que habla HTTP plano → bucle permanente. El texto `TLS forced: no port 80 dialed` es un
   sentinel decorativo; el fallo real es la cláusula HTTPS del mismo error.
2. **Un middlebox del CGNAT intercepta el puerto 443** hacia la IP del VPS para ciertos flujos:
   sirve un cert falso self-signed `CN=129.80.166.145` (sin SANs). Verificado: Google/Cloudflare
   limpios, puerto 9090 intacto, misma IP pública y ruta para las dos máquinas locales, pero el
   443 de una máquina siempre recibía el cert falso (probado con openssl, curl y Go, TLS 1.2 y 1.3).

## Solución / arquitectura

```
clientes tailscale ──https://headscale-129-80-166-145.nip.io:8443──▶ Caddy (host, :443/:8443)
                                                                       └─ reverse_proxy 127.0.0.1:9090 ──▶ headscale 0.29.7 (docker, 9090→8080)
```

- **Dominio**: `headscale-129-80-166-145.nip.io` (nip.io, gratis, sin registro; está en la Public
  Suffix List, así que Let's Encrypt da cupos propios por subdominio).
- **Caddy 2.6.2** instalado por apt en el host del VPS (NO en docker). Obtiene/renueva el cert LE
  solo (HTTP-01 por el 80; también respondió tls-alpn-01). Archivo: `archivos/Caddyfile`.
- **HTTP/1.1 only** (`servers { protocols h1 }`): el protocolo Noise de Tailscale necesita un
  stream limpio; si el proxy negocia h2 el handshake muere en silencio.
- **Puertos abiertos en tres capas**:
  1. Security List OCI (`ocid1.securitylist.oc1.iad.aaaaaaaaxxk4...`): TCP 80, 443, 8443
     (además de 22, 9090, 3478/udp que ya existían). Actualizada con `oci network security-list update`.
  2. iptables del VPS: REJECT manual en la regla 5 está **por encima** de las cadenas ufw, así que
     `ufw allow` NO basta para servicios del host: insertar ACCEPT antes del REJECT
     (`iptables -I INPUT 5 -p tcp -m multiport --dports 80,443 -j ACCEPT`, luego 8443).
  3. ufw: reglas añadidas igualmente por consistencia.
- **headscale**: `server_url: https://headscale-129-80-166-145.nip.io` en
  `~/headscale/config/config.yaml` (montado read-only en el contenedor) + `docker restart`.
- **Puerto 9090 HTTP sigue abierto en paralelo** (rollback inmediato).
- Clientes migrados con preauth key + `--force-reauth`:
  - Zenbook `192.168.3.23` → `https://headscale-...nip.io:8443` (100.64.0.2)
  - 3770S `192.168.3.132` (tailscaled nativo, no docker) → idem (100.64.0.1)
  - redmi-note-17 (Android, app F-Droid) → idem (100.64.0.3, registro interactivo)
  - pop-os → idem (100.64.0.4; salió del Tailscale oficial)
- **Por qué 8443 y no 443**: el MITM del CGNAT solo toca el 443; el 8443 llega limpio. El 443
  queda operativo para clientes que no sufran la interceptación.
- **Registro interactivo sin authkey** (Android): la app abre el login en el navegador y
  headscale imprime `headscale auth register --auth-id hskey-authreq-XXXX --user USERNAME`;
  se aprueba en el VPS con `docker exec headscale headscale auth register --auth-id ... --user dan`
  (el SSH del VPS es público, así que esto funciona desde cualquier red).
- **Authkey reusable de larga duración (365 días)** para el "modo viajero": URL + key guardadas
  en el gestor de contraseñas del teléfono; el valor NO se versiona en este repo público
  (vive en `~/my_workspace/experiments/headscale/NODES-VPS.md`). Crear con
  `preauthkeys create --user 1 --reusable --expiration 365d`; invalidar con
  `preauthkeys expire <key>` o `delete <key>`.

## Lecciones aprendidas

- `TLS forced: no port 80 dialed` = sentinel sin información; diagnosticar por la cláusula HTTPS.
  Un `systemctl restart tailscaled` limpia el estado forzado y re-habilita el dial en claro.
- La forma robusta de registrar clientes sin interacción: `headscale preauthkeys create --user <id>`
  en el servidor + `tailscale up --login-server=... --authkey=... --force-reauth`.
- Un reverse proxy delante de headscale debe forzar HTTP/1.1 (h2 rompe el Noise en silencio).
- En este VPS el REJECT manual de iptables anula las reglas ufw insertadas después: abrir puertos
  de servicios del host con `-I INPUT <antes del REJECT>`.
- OCI hace NAT 1:1 antes de la instancia: en tcpdump dentro del VPS el tráfico llega con la IP
  privada (10.0.0.174), filtrar por puerto, no por IP pública.
- Un MITM de CGNAT puede ser por-flujo (hash de hash de flujos): dos hosts con la misma IP pública
  y la misma ruta pueden recibir tratamiento distinto en el mismo puerto. Diagnosticar cambiando
  de puerto antes de culpar al servidor.
- nip.io no caduca ni se registra, pero es un tercero sin SLA: si desaparece, cambiar el nombre en
  el Caddyfile + `server_url` y re-registrar clientes (o pasar a dominio propio).

## Cómo restaurar (VPS nuevo o migrado)

1. Docker con headscale: `docker run -d --name headscale -p 9090:8080 -p 3478:3478/udp
   -v ~/headscale/config:/etc/headscale -v ~/headscale/data:/var/lib/headscale headscale/headscale:0.29.7`
   (config con `server_url: https://headscale-<IP-con-guiones>.nip.io`).
2. `sudo apt install caddy` y copiar `archivos/Caddyfile` a `/etc/caddy/Caddyfile`
   (sustituir el hostname si cambia la IP). `sudo systemctl restart caddy`.
3. Abrir 80/443/8443 en Security List OCI + iptables antes del REJECT + ufw.
4. Clientes: crear preauth key (`docker exec headscale headscale preauthkeys create --user 1
   --expiration 1h`) y `sudo tailscale up --login-server=https://headscale-...nip.io:8443
   --authkey=hskey-auth-... --force-reauth`.
5. Si un cliente cae en el bucle TLS-forzado: `sudo systemctl restart tailscaled` y reintentar.

## Cómo verificar

```bash
curl -s https://headscale-129-80-166-145.nip.io:8443/health   # {"status":"pass"}
curl -s https://headscale-129-80-166-145.nip.io/health        # ídem por 443
ssh <cliente> tailscale status                                 # sin warnings de health
ssh <cliente> tailscale ping 100.64.0.1                        # pong en <10ms
ssh <cliente> sudo systemctl restart tailscaled                # reconecta solo, 0 errores
openssl s_client -connect 129.80.166.145:443 -servername headscale-129-80-166-145.nip.io \
  </dev/null | openssl x509 -noout -subject -issuer            # Let's Encrypt, NO self-signed
```
