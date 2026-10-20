// Disposable local-only browser fixture: real built UI, no live API/accounts/ads.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname, resolve, sep } from 'node:path';
import { randomUUID } from 'node:crypto';
const root = resolve('dist'), seedId = randomUUID();
const auditPreview = process.argv.includes('--audit');
const socialPreview = process.argv.includes('--social') || auditPreview;
const initial = { potuzhno_v5_notice: 'accepted', potuzhno_v5_started: '1', potuzhno_v2_started: '1',
  potuzhno_v2_balance: '500', potuzhno_v2_inventory: '[]', potuzhno_v6_account: JSON.stringify({ nick: 'Rift QA' }),
  potuzhno_v6_game: JSON.stringify({ xp: 0, halloweenEvent: { pumpkinCoins: 25 } }) };
const shared = { leaderboard: [], events: [], rift: { maxHealth: 2500, health: 1744, hits: 9,
  recent: [{ name: 'Тестовий гравець', damage: 90 }] } };
if (auditPreview) initial.potuzhno_v2_inventory = JSON.stringify(['AWP | Gungnir', '★ Butterfly Knife | Doppler Phase 3', 'M4A4 | Howl'].map((name, i) => ({
  id: `accessibility-fixture-${i}`, name, price: 100 + i, img: '/assets/brand/potuzhno-mark.svg',
  weapon: name.split(' | ')[0], rarity: 'Covert', rarityColor: '#eb4b4b', wear: { code: 'FT', name: 'Field-Tested' }, addedAt: Date.now()
})));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml', '.mp3': 'audio/mpeg' };
const send = (res, code, value) => { res.writeHead(code, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }); res.end(JSON.stringify(value)); };
createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8800');
    if (url.pathname === '/') {
      const seed = `<script>if(localStorage.getItem('rift-qa-seed')!==${JSON.stringify(seedId)}){localStorage.clear();for(const[k,v]of Object.entries(${JSON.stringify(initial)}))localStorage.setItem(k,v);localStorage.setItem('rift-qa-seed',${JSON.stringify(seedId)})}</script>`;
      const controls = `<aside style="position:fixed;bottom:0;left:0;z-index:300;background:#14323b;padding:6px;color:white;font:12px system-ui">ЛОКАЛЬНИЙ ТЕСТ · оновлення події кожні 2 с · <button id="qaRiftRefresh">Оновити подію зараз</button><span id="qaRiftRefreshCount">0</span></aside><script>let qaRefreshes=0;function qaRefresh(){renderSeasonalEvent();document.getElementById('qaRiftRefreshCount').textContent=String(++qaRefreshes)}document.getElementById('qaRiftRefresh').addEventListener('click',qaRefresh);setInterval(qaRefresh,2000);</script>`;
      res.writeHead(200, { 'Content-Type': types['.html'], 'Cache-Control': 'no-store' });
      res.end((await readFile(resolve(root, 'index.html'), 'utf8')).replace('<head>', `<head>${seed}`).replace('</body>', (socialPreview ? '' : controls) + '</body>')); return;
    }
    if (url.pathname === '/api/community') {
      let raw = ''; for await (const chunk of req) raw += chunk;
      const pulse = raw && JSON.parse(raw)?.riftPulse;
      if (pulse) { const damage = Math.max(12, Math.min(90, pulse.damage)); shared.rift.health = Math.max(0, shared.rift.health - damage); shared.rift.hits++; shared.rift.recent.unshift({ name: 'Rift QA', damage }); }
      send(res, 200, shared); return;
    }
    if (url.pathname === '/api/steam/session') { send(res, 200, { connected: false }); return; }
    if (url.pathname.startsWith('/api/')) { send(res, 503, { error: 'Local isolated Rift fixture' }); return; }
    const path = resolve(root, `.${url.pathname}`);
    if (!path.startsWith(root + sep)) { send(res, 404, {}); return; }
    const data = await readFile(path); res.writeHead(200, { 'Content-Type': types[extname(path)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(data);
  } catch (e) { if (res.headersSent) return res.destroy(); send(res, 500, { error: e.message }); }
}).listen(8800, '127.0.0.1', () => console.log('Isolated Rift QA: http://127.0.0.1:8800/#hub (no real accounts or rewards)'));
