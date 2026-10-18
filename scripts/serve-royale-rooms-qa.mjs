// Isolated visual test: actual client + actual Worker Royale code, memory only.
// Never deploy. No real player API, saves, live ads or production POST requests.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import { resolve, extname } from 'node:path';
import worker, { PotuzhnoState } from '../src/worker.mjs';
class MemoryStorage {
  values = new Map(); queue = Promise.resolve();
  async get(key) { return structuredClone(this.values.get(key)); }
  async put(key, value) { this.values.set(key, structuredClone(value)); }
  async transaction(fn) {
    const task = this.queue.then(async () => {
      const copy = new Map(structuredClone([...this.values]));
      const result = await fn({ get: async key => structuredClone(copy.get(key)), put: async (key, value) => copy.set(key, structuredClone(value)) });
      this.values = copy; return result;
    });
    this.queue = task.catch(() => {}); return task;
  }
}
const objects = new Map();
const env = {
  POTUZHNO_RATE_LIMIT: { idFromName: name => name, get: () => ({ fetch: async () => Response.json({ allowed: true }) }) },
  POTUZHNO_STATE: { idFromName: name => name, get(name) {
    if (!objects.has(name)) objects.set(name, new PotuzhnoState({ storage: new MemoryStorage() }, env));
    return { fetch: request => objects.get(name).fetch(request) };
  } }
};
const root = resolve(process.cwd(), 'dist');
const source = await readFile(resolve(process.cwd(), 'js/app.js'), 'utf8');
const image = source.match(/'USP-S \| Kill Confirmed': '(https[^']+)'/)[1];
const stake = { name: 'USP-S | Kill Confirmed', img: image, price: 160, wear: { code: 'FT' } };
const who = name => ({ name, deviceId: randomUUID(), ticketId: randomUUID(), stakes: [stake] });
async function post(body) {
  return worker.fetch(new Request('https://fixture.invalid/api/royale', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
  }), env);
}
for (const [name, capacity] of [['QA · Falcon', 3], ['QA · Oskar', 5]]) await post({ action: 'room-create', ...who(name), capacity });
let guestCount = 0;
const controls = `<div style="position:fixed;bottom:0;left:0;right:0;z-index:300;background:#13333e;border-top:1px solid #67e8f9;padding:10px;display:flex;gap:15px;align-items:center;font:12px system-ui;color:white"><b>ІЗОЛЬОВАНИЙ ТЕСТ · не справжні акаунти</b><button id="qaAddGuest" style="padding:8px 14px;background:#f6c64a;color:#16202d;border-radius:7px">Додати тестового гравця</button><span id="qaStatus"></span></div>
<script>document.getElementById('qaAddGuest').onclick=async()=>{const roomId=royaleLiveTicket?.roomId||royaleSelectedRoomId;if(!roomId){document.getElementById('qaStatus').textContent='Спочатку обери кімнату';return}const response=await fetch('/qa/add-player',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({roomId})});const data=await response.json();document.getElementById('qaStatus').textContent=data.error||('Учасників: '+data.participants.length+'/'+data.maxPlayers);await refreshLiveRoyale()};</script>`;
const html = (await readFile(resolve(root, 'index.html'), 'utf8')).replace('</body>', `${controls}</body>`);
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.mp3': 'audio/mpeg' };
const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8799');
    if (url.pathname === '/') { res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }); res.end(html); return; }
    if (url.pathname === '/api/royale' || url.pathname === '/qa/add-player') {
      let text = ''; for await (const chunk of req) text += chunk;
      const body = JSON.parse(text);
      const response = await post(url.pathname === '/qa/add-player' ? { action: 'room-join', ...who(`QA · Guest ${++guestCount}`), roomId: body.roomId } : body);
      res.writeHead(response.status, { 'content-type': 'application/json' }); res.end(await response.text()); return;
    }
    if (url.pathname.startsWith('/api/')) { res.writeHead(503, { 'content-type': 'application/json' }); res.end('{"error":"Isolated QA: no player API"}'); return; }
    const target = resolve(root, `.${url.pathname}`);
    if (!target.startsWith(root + '\\') && !target.startsWith(root + '/')) { res.writeHead(404); res.end(); return; }
    const data = await readFile(target);
    res.writeHead(200, { 'content-type': types[extname(target)] || 'application/octet-stream', 'cache-control': 'no-store' }); res.end(data);
  } catch { res.writeHead(400, { 'content-type': 'application/json' }); res.end('{"error":"Invalid QA request"}'); }
});
server.listen(8799, '127.0.0.1', () => console.log('Isolated Royale UI: http://127.0.0.1:8799/#royale'));
