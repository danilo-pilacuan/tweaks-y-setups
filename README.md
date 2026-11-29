# tweaks-y-setups

Registro de configuraciones y setups del sistema (Pop!_OS 26.04, COSMIC). Cada setup documentado vive en su propia carpeta.

## Convenciones

- **Una carpeta por setup** (`<area>-<tema>/`), con:
  - `README.md`: problema, solución/architectura, lecciones aprendidas, cómo restaurar, cómo verificar.
  - `archivos/`: copia exacta de los archivos de configuración reales, con su destino documentado en el README.
- **Nunca commitear secretos**: contraseñas sudo, tokens, API keys, credenciales. Los secretos viven en `~/migracion-log/entorno-linux.env` (600) o `~/.hermes/.env`.
- Antes de cada push, revisar el diff: `git diff --staged | grep -iE 'password|token|secret|key'`.
- Los setups se restauran siguiendo el README de cada carpeta.

## Índice de setups

| Setup | Carpeta | Fecha |
|---|---|---|
| Audio: ALC897 dual-output (parlantes traseros + frontal independientes) | `audio-alc897-dual/` | 2026-11-25 |
| rEFInd: dual boot Windows/Pop!_OS + fix entrada duplicada | `boot-refind/` | 2026-11-27 |
| Capturas COSMIC rotas: portal Screenshot (XDG_CURRENT_DESKTOP ausente) | `cosmic-portal-screenshot/` | 2026-11-28 |
| Alt+Tab roto: autologin saltándose start-cosmic (entorno de sesión incompleto) | `cosmic-session-env/` | 2026-11-29 |
