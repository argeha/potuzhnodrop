// Disposable localhost-only integration test. Real client and Worker, memory
// profiles, no production writes, no ads or real player sessions.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve, extname } from 'node:path';
import { createCaseBattleFixture } from './test-case-battle.mjs';
const response = await fetch('https://potuzhnodrop.com/api/catalog/skins');
if (!response.ok) throw new Error('Public catalogue unavailable for QA');
const skins = await response.json();
const fixture = createCaseBattleFixture(skins);
const player = await fixture.player('QA · Argeha');
const load = await fixture.post('/api/profile/sync', { ...player, action: 'load' });
const account = { nick: 'QA · Argeha', cloud: { id: player.accountId, recoveryCode: player.recoveryCode, revision: load.revision, updatedAt: load.updatedAt } };
const root = resolve('dist');
// Explicit test-only emulation for automation browsers which force reduced
// motion. Never included in dist or applied to the production application.
const motionPreview = process.argv.includes('--motion-preview');
const motionSeed = motionPreview ? `<script>if(location.hostname==='127.0.0.1'){const nativeMedia=window.matchMedia.bind(window);window.matchMedia=query=>{const media=nativeMedia(query);return /prefers-reduced-motion/.test(query)?new Proxy(media,{get(target,key){if(key==='matches')return false;const value=Reflect.get(target,key,target);return typeof value==='function'?value.bind(target):value}}):media}}</script>` : '';
const motionStyles = motionPreview ? `html body:not(.performance-lite) #cbArenaContent .cb-reel-belt.is-rolling{animation:cb-reel-loop 2.4s linear infinite!important;animation-duration:2.4s!important;animation-iteration-count:infinite!important}html body:not(.performance-lite) #cbArenaContent .cb-opening-case{display:grid!important;animation:cb-case-open .85s cubic-bezier(.2,.7,.3,1) both!important;animation-duration:.85s!important}html body:not(.performance-lite) #cbArenaContent .cb-drop.is-landing .cb-opening-case{display:none!important}` : '';
const initial = { potuzhno_v5_notice: 'accepted', potuzhno_v5_started: '1', potuzhno_v2_started: '1', potuzhno_v2_balance: '100000', potuzhno_v2_inventory: '[]', potuzhno_v6_account: JSON.stringify(account), potuzhno_v6_game: JSON.stringify(load.payload.gameState) };
const seed = `<script>if(localStorage.getItem('cb-qa-seeded')!==${JSON.stringify(player.ticketId)}){for(const[k,v]of Object.entries(${JSON.stringify(initial)}))localStorage.setItem(k,v);localStorage.removeItem('potuzhno_case_battle_pending_v1');localStorage.removeItem('potuzhno_v6_pending_wager');localStorage.setItem('cb-qa-seeded',${JSON.stringify(player.ticketId)})}</script>`;
const controls = `<div style="position:fixed;bottom:0;left:0;right:0;z-index:300;background:#17343c;border-top:1px solid #64dbea;padding:8px;display:flex;align-items:center;gap:12px;color:white;font:11px system-ui"><b>ІЗОЛЬОВАНИЙ ТЕСТ · не справжні акаунти</b><button id="cbQaJoin" style="background:#e9c467;color:#121b26;padding:9px;border-radius:6px">Додати тестового гравця</button><span id="cbQaStatus"></span></div><script>document.getElementById('cbQaJoin').onclick=async()=>{const roomId=document.getElementById('cbArenaContent').dataset.roomId;const r=await fetch('/qa/join',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({roomId})});const d=await r.json();document.getElementById('cbQaStatus').textContent=d.error||('Учасників: '+d.room.players.length+'/'+d.room.capacity)}</script>`;
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.mp3': 'audio/mpeg', '.woff2': 'font/woff2' };
let guests = 0;
createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8798');
    if (url.pathname === '/') {
      const html = (await readFile(resolve(root, 'index.html'), 'utf8')).replace('<head>', `<head>${motionSeed}${seed}`).replace('</body>', `${controls}${motionPreview ? '<div style="position:fixed;top:72px;right:12px;z-index:200;color:#f2cd80;background:#162230;padding:7px;border-radius:6px;font:10px system-ui">ІЗОЛЬОВАНИЙ ТЕСТ РУХУ</div>' : ''}</body>`);
      res.writeHead(200, { 'Content-Type': types['.html'], 'Cache-Control': 'no-store' }); res.end(html); return;
    }
    if (url.pathname === '/api/catalog/skins') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(skins)); return; }
    if (url.pathname === '/api/runtime-config') { res.writeHead(200, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ config: { features: {}, economy: {} } })); return; }
    if (['/api/case-battle', '/api/profile/sync', '/qa/join'].includes(url.pathname)) {
      let raw = ''; for await (const chunk of req) raw += chunk;
      const body = JSON.parse(raw);
      let result;
      if (url.pathname === '/qa/join') {
        const guest = await fixture.player(`QA · Guest ${++guests}`);
        const view = await fixture.cb(null, 'status', { roomId: body.roomId });
        result = await fixture.cb(guest, 'join', { roomId: body.roomId, expectedCost: view.room?.cost });
      } else result = await fixture.post(url.pathname, body);
      res.writeHead(result.httpStatus, { 'Content-Type': 'application/json' }); res.end(JSON.stringify(result)); return;
    }
    if (url.pathname.startsWith('/api/')) { res.writeHead(503, { 'Content-Type': 'application/json' }); res.end('{"error":"Isolated QA: no player API"}'); return; }
    const path = resolve(root, `.${url.pathname}`);
    if (!path.startsWith(root + '\\') && !path.startsWith(root + '/')) { res.writeHead(404); res.end(); return; }
    const data = await readFile(path);
    res.writeHead(200, { 'Content-Type': types[extname(path)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(url.pathname === '/css/style.css' ? Buffer.concat([data, Buffer.from(motionStyles)]) : data);
  } catch (e) { if (res.headersSent) { res.destroy(); return; } res.writeHead(400, { 'Content-Type': 'application/json' }); res.end(JSON.stringify({ error: e.message })); }
}).listen(8798, '127.0.0.1', () => console.log('Isolated Case Battle: http://127.0.0.1:8798/#casebattle'));
