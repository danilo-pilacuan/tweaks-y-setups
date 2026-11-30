// fllm-apply.js — optimización FreeLLMAPI (GLM-USFQ prio 1, pools google, nemotron free)
// Uso: docker exec -i freellmapi-freellmapi-1 node < fllm-apply.js
// Ejecuta todo en UNA transacción; crea backup online antes de tocar nada.
const Database = require('better-sqlite3');

(async () => {
const db = new Database('/app/server/data/freeapi.db');
await db.backup('/app/server/data/freeapi.db.bak-prechain');
console.log('BACKUP OK: freeapi.db.bak-prechain');

const tx = db.transaction(() => {
  // 1. Resetear pools de Google (quedaban en 0 sin estrategia)
  const g = db.prepare(`UPDATE provider_quota_state
    SET remaining_value = COALESCE(limit_value, 1000),
        reset_at = datetime('now', '+1 day'),
        reset_strategy = 'daily',
        updated_at = datetime('now')
    WHERE platform = 'google'`).run();
  console.log('1. pools google actualizados:', g.changes);

  // 2. GLM-USFQ como prioridad 1 de la cadena
  const usfqKey = db.prepare("SELECT id FROM api_keys WHERE base_url LIKE '%usfq%'").get();
  if (!usfqKey) throw new Error('no encontre key usfq');
  const glm = db.prepare(`SELECT id FROM models WHERE platform='custom' AND key_id=? AND model_id='zai-org/GLM-5.3-Flash'`).get(usfqKey.id);
  if (!glm) throw new Error('no encontre modelo GLM de la key usfq');
  db.prepare(`UPDATE fallback_config SET priority = 1 WHERE model_db_id = ?`).run(glm.id);
  console.log('2. GLM-USFQ (model_db ' + glm.id + ') => prioridad 1');

  // 3. Nemotron free de OpenRouter a posiciones de primera-linea fallback
  const targets = [
    ['nvidia/nemotron-3-ultra-550b-a55b:free', 60],
    ['nvidia/nemotron-3.5-lightning:free', 61],
    ['nvidia/nemotron-3.5-super-vl:free', 62],
    ['nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free', 63],
  ];
  for (const [mid, prio] of targets) {
    const row = db.prepare(`SELECT id FROM models WHERE platform='openrouter' AND model_id=?`).get(mid);
    if (!row) { console.log('3. falta en catalogo:', mid); continue; }
    db.prepare(`UPDATE models SET enabled = 1 WHERE id = ?`).run(row.id);
    const existing = db.prepare(`SELECT id FROM fallback_config WHERE model_db_id = ?`).get(row.id);
    if (existing) db.prepare(`UPDATE fallback_config SET priority = ?, enabled = 1 WHERE model_db_id = ?`).run(prio, row.id);
    else db.prepare(`INSERT INTO fallback_config (model_db_id, priority, enabled) VALUES (?, ?, 1)`).run(row.id, prio);
    console.log('3. ' + mid + ' => prioridad ' + prio);
    const pm = db.prepare(`SELECT id FROM profile_models WHERE profile_id=2 AND model_db_id=?`).get(row.id);
    if (!pm) db.prepare(`INSERT INTO profile_models (profile_id, model_db_id, priority, enabled) VALUES (2, ?, ?, 1)`).run(row.id, prio);
  }

  const chain = db.prepare(`SELECT fc.priority, m.platform, m.model_id FROM fallback_config fc JOIN models m ON m.id=fc.model_db_id WHERE fc.priority <= 62 AND fc.enabled=1 ORDER BY fc.priority LIMIT 8`).all();
  console.log('== CADENA RESULTANTE (top) ==');
  for (const c of chain) console.log(c.priority, c.platform + '/' + c.model_id);
});

try { tx(); } catch (e) { console.error('ROLLBACK:', e.message); process.exit(1); }
db.close();
console.log('APLICADO OK');
})();
