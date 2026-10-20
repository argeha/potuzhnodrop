// Local disposable profiles only. No production accounts, credentials or ads.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import { createPartnerFixture } from './test-partners.mjs';
const f = createPartnerFixture(), owner = await f.player('QA · Sabina');
const hub = (body) => f.internal('partner-program', '/__internal/partners', body);
await hub({ admin: true, action: 'save', code: 'SABINA', name: 'Сабіна · тестовий партнер', ownerId: owner.id, reward: 50, limit: 1000, enabled: true, expiresAt: Date.now() + 30 * 86400000 });
const recruit = await f.player('QA · Новачок');
await hub({ admin: true, action: 'save', kind: 'promo', code: 'VIEWERS2500', name: 'Для всіх глядачів', ownerId: '', reward: 2500, limit: 50, enabled: true, expiresAt: Date.now() + 30 * 86400000 });
for (let i = 0; i < 4; i++) {
  const visitor = await hub({ action: 'visit', code: 'SABINA', browserId: randomUUID() });
  const p = await f.player(`QA · ${i}`);
  await hub({ action: 'status', verifiedIdentity: { accountId: p.id, accountType: 'steam' }, ...visitor });
  if (i < 3) await hub({ action: 'claim', code: 'SABINA', revision: 1, verifiedIdentity: { accountId: p.id, accountType: 'steam' } });
}
const root = resolve('dist'), nonce = randomUUID();
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml', '.mp3': 'audio/mpeg' };
createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8799');
    const mode = url.searchParams.get('qa') || (req.headers.cookie || '').match(/partner_qa=(owner|recruit)/)?.[1] || 'owner';
    const p = mode === 'recruit' ? recruit : owner;
    if (url.pathname === '/') {
      const entry = await p.storage.get(p.key), account = { nick: entry.payload.account.nick, steamId: p.id,
        steamProfile: { steamId: p.id, name: entry.payload.account.nick, avatar: '', visibility: 'public' }, steamAccount: { steamId: p.id, revision: entry.revision, updatedAt: entry.updatedAt } };
      const initial = { potuzhno_v5_notice: 'accepted', potuzhno_v5_started: '1', potuzhno_v2_started: '1', potuzhno_v2_balance: String(entry.payload.balance), potuzhno_v2_inventory: '[]', potuzhno_v6_account: JSON.stringify(account), potuzhno_v6_game: JSON.stringify(entry.payload.gameState), potuzhno_v6_profile_tab: 'bonuses' };
      const seed = `<script>if(localStorage.getItem('partner-qa-seed')!==${JSON.stringify(nonce + mode)}){for(const[k,v]of Object.entries(${JSON.stringify(initial)}))localStorage.setItem(k,v);localStorage.removeItem('potuzhno_partner_claim_v1');localStorage.removeItem('potuzhno_v6_pending_wager');localStorage.setItem('partner-qa-seed',${JSON.stringify(nonce + mode)})}</script>`;
      const controls = '<div style="position:fixed;bottom:0;left:0;right:0;z-index:300;background:#14323b;padding:8px;color:white;font:12px system-ui">ІЗОЛЬОВАНИЙ ТЕСТ · вигадані акаунти · <a href="/?qa=owner#profile">Партнер</a> · <a href="/?qa=recruit&amp;ref=sabina#profile">Новачок</a> · <a href="/admin">Адмінка</a></div>';
      const html = (await readFile(resolve(root, 'index.html'), 'utf8')).replace('<head>', `<head>${seed}`).replace('</body>', `${controls}</body>`);
      res.writeHead(200, { 'Content-Type': types['.html'], 'Set-Cookie': [`partner_qa=${mode}; Path=/; SameSite=Lax`, `${p.cookie}; Path=/; SameSite=Lax`], 'Cache-Control': 'no-store' }); res.end(html); return;
    }
    if (url.pathname === '/api/steam/session') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ connected: true, steamId: p.id, profile: { steamId: p.id, name: `QA · ${mode}`, avatar: '', visibility: 'public' }, expiresAt: Date.now() + 86400000 })); return; }
    if (url.pathname === '/api/catalog/skins') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end('[]'); return; }
    if (['/api/partners', '/api/steam/account', '/api/runtime-config'].includes(url.pathname) || url.pathname.startsWith('/api/admin/')) {
      let raw = ''; for await (const chunk of req) raw += chunk;
      const result = await f.request(url.pathname + url.search, raw ? JSON.parse(raw) : null, req.headers.cookie || '');
      res.writeHead(result.status, { 'Content-Type': 'application/json', ...(result.cookie ? { 'Set-Cookie': `${result.cookie}; Path=/api/admin; HttpOnly; SameSite=Strict` } : {}) }); res.end(JSON.stringify(result)); return;
    }
    if (url.pathname.startsWith('/api/')) { res.writeHead(503, { 'Content-Type': 'application/json' }); res.end('{"error":"Isolated fixture: no real APIs"}'); return; }
    const path = resolve(root, url.pathname === '/admin' ? 'admin.html' : `.${url.pathname}`);
    if (!path.startsWith(root + '\\') && !path.startsWith(root + '/')) { res.writeHead(404); res.end(); return; }
    const contents = await readFile(path); res.writeHead(200, { 'Content-Type': types[extname(path)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(contents);
  } catch (e) { if (res.headersSent) return res.destroy(); res.writeHead(500, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ error: e.message })); }
}).listen(8799, '127.0.0.1', () => console.log('Isolated partners QA: http://127.0.0.1:8799/#profile (fixture password is defined in test-partners.mjs only)'));
