# FreeLLMAPI: GLM-USFQ a prioridad 1 + pools Google reseteados + nemotron free

- **Fecha:** 2026-11-30
- **Máquina:** pop-os (contenedor `freellmapi-freellmapi-1`, puerto 3001, DB sqlite en volumen)
- **Categoría:** enrutado LLM / optimización de free tiers

## Problema

El proxy tenia 43 plataformas y 733 modelos, pero la cadena de fallback
arrancaba por Gemini (rpd=20, conservador) y el caballo de batalla real
(GLM via USFQ, 124M tokens/mes de historial sano) estaba enterrado en la
prioridad 668 de 733. Ademas los pools de quota de Google quedaban en
`remaining: 0` con `reset_strategy: unknown` (sin reset_at), lo que podia
dejar los Gemini bloqueados para siempre.

## Solución (SQL sobre la DB del volumen, con backup previo)

```js
// 1. Backup online (incluye WAL)
db.backup('/app/server/data/freeapi.db.bak-prechain');

// 2. Resetear pools de Google
UPDATE provider_quota_state
  SET remaining_value = COALESCE(limit_value, 1000),
      reset_at = datetime('now','+1 day'), reset_strategy = 'daily',
      updated_at = datetime('now')
  WHERE platform = 'google';

// 3. GLM-USFQ como prioridad 1 de la cadena
//    (model_db id de platform='custom' + key con base_url usfq,
//     model_id = 'zai-org/GLM-5.3-Flash')
UPDATE fallback_config SET priority = 1 WHERE model_db_id = <id>;

// 4. Nemotron :free de OpenRouter a posiciones 60-63 (primera linea fallback)
//    y agregarlos al profile 'Agents256k' (profile_models)
```

Script completo ejecutado en transaccion: `archivos/fllm-apply.js` (se corre
con `docker exec -i freellmapi-freellmapi-1 node < fllm-apply.js`).
Backup: `freeapi.db.bak-prechain` queda en el volumen para rollback.

## Cadena resultante (top)

GLM-USFQ (prio 1) -> gemini-2.5-flash -> glm-4.5-flash -> codestral ->
gemini-lite -> cohere -> llama-3.3-70b (cloudflare) -> gpt-oss-120b (groq) ->
... -> nemotron :free (prio 60-63: ultra-550b 1M ctx, lightning, super-vl, nano-omni)

## Mejoras recomendadas pendientes

- Completar `rpd_limit` por plataforma (groq=14400/dia, openrouter=50, cohere=33)
  para que el scheduler rote por presupuesto y no por fallo.
- El catalogo free de OpenRouter rota: revisar modelos :free mensualmente.
- NOTA del directorio free-llm-api (revisado 2026-08): Novita ya no tiene nada
  gratis; llama-3.3-70b/llama-3.1-8b salieron del free tier de Groq; en
  Cloudflare, kimi-k2.6/glm-5.2/deepseek-v4-pro estan FUERA de los 10k neurons
  gratis (verificar que el enrutado no los use).

## Verificación

```bash
docker exec freellmapi-freellmapi-1 node -e "
const db=require('better-sqlite3')('/app/server/data/freeapi.db',{readonly:true});
console.log(db.prepare('SELECT fc.priority, m.platform, m.model_id FROM \
fallback_config fc JOIN models m ON m.id=fc.model_db_id WHERE fc.priority<=3').all());"
# -> fila 1: custom/zai-org/GLM-5.3-Flash
```
