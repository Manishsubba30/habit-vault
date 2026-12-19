// Minimal stand-in for Supabase's REST API (PostgREST): POST /rest/v1/rpc/<fn> with named JSON args,
// run as the public 'anon' role against the real database, errors returned as {code, message} with 400.
const http = require('http'), { Pool } = require('pg');
const pool = new Pool({ host: '127.0.0.1', user: 'postgres', password: 'pw', database: 'hvtest' });
const KEY = 'sb_publishable_TESTKEY';
const SIG = {
  hv_exists: ['p_id'], hv_get: ['p_id', 'p_token'], hv_put: ['p_id', 'p_token', 'p_data', 'p_base'], hv_rekey: ['p_id', 'p_token', 'p_new_token', 'p_data'],
  hv_delete: ['p_id', 'p_token'], hv_photo_put: ['p_id', 'p_token', 'p_photo', 'p_data'], hv_photo_get: ['p_id', 'p_token', 'p_photo'],
  hv_photo_list: ['p_id', 'p_token'], hv_photo_del: ['p_id', 'p_token', 'p_photo'],
  hv_social_put: ['p_id', 'p_token', 'p_name', 'p_card', 'p_progress'], hv_social_get: ['p_id', 'p_token'], hv_friend_add: ['p_id', 'p_token', 'p_code'],
  hv_friend_del: ['p_id', 'p_token', 'p_pid'], hv_code_new: ['p_id', 'p_token'], hv_cheer: ['p_id', 'p_token', 'p_to', 'p_emoji'],
  hv_challenge_new: ['p_id', 'p_token', 'p_title', 'p_target', 'p_starts', 'p_ends'], hv_challenge_join: ['p_id', 'p_token', 'p_code'],
  hv_challenge_leave: ['p_id', 'p_token', 'p_cid'], hv_social_off: ['p_id', 'p_token'],
};
let calls = 0;
http.createServer(async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*'); res.setHeader('Access-Control-Allow-Headers', 'apikey, authorization, content-type'); res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  if (req.method === 'OPTIONS'){ res.writeHead(204); return res.end(); }
  if (req.url === '/__stats'){ res.writeHead(200); return res.end(JSON.stringify({ calls })); }
  if (process.env.DOWN === '1' || require('fs').existsSync('/tmp/shim-down')){ res.writeHead(503); return res.end('{"message":"down"}'); }
  const m = req.url.match(/^\/rest\/v1\/rpc\/(\w+)$/);
  if (!m || req.method !== 'POST' || req.headers.apikey !== KEY){ res.writeHead(401); return res.end('{"message":"No API key found in request"}'); }
  let body = ''; for await (const c of req) body += c; calls++;
  const fn = m[1], sig = SIG[fn];
  if (!sig){ res.writeHead(404); return res.end('{"code":"PGRST202","message":"Could not find the function"}'); }
  let args; try { args = JSON.parse(body || '{}'); } catch { res.writeHead(400); return res.end('{"message":"bad json"}'); }
  const c = await pool.connect();
  try {
    await c.query('begin'); await c.query('set local role anon');
    const r = await c.query(`select public.${fn}(${sig.map((n, i) => `${n} => $${i + 1}`).join(', ')}) as v`, sig.map(n => args[n] ?? null));
    await c.query('commit');
    res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(r.rows[0].v ?? null));
  } catch (e){ await c.query('rollback').catch(() => {}); res.writeHead(400, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ code: e.code, message: e.message })); }
  finally { c.release(); }
}).listen(54321, () => console.log('shim on 54321'));
