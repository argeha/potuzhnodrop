// Local visual fixture. Never deploy this server. It creates labelled dummy
// rectangles, never a Google ad loader, iframe, impression or click.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve, extname } from 'node:path';
import { Miniflare, convertV4MiniflareOptions } from 'miniflare';

const root = resolve(process.cwd());
const dist = resolve(root, 'dist');
const helper = await readFile(resolve(root, 'src/web-ads.mjs'), 'utf8');
const fixtureScript = `<script>
document.addEventListener('DOMContentLoaded', () => {
  function preview() {
    if (localStorage.getItem('potuzhno_v5_notice') !== 'accepted') return;
    document.documentElement.classList.add('web-ads-enabled');
    for (const id of ['webAdLeft', 'webAdRight']) {
      const rail = document.getElementById(id);
      rail.hidden = false;
      const content = document.getElementById(id + 'Content');
      content.innerHTML = '<div class="side-ad-unit" style="border:1px solid #39495c;background:linear-gradient(160deg,#142133,#0c131e);color:#9aacbf;align-content:center;text-align:center"><b>ТЕСТОВИЙ БЛОК</b><br>160 × 600<br><small>Без запиту до Google</small></div>';
    }
  }
  window.addEventListener('potuzhno:simulator-ready', preview);
  preview();
});
</script>`;
const html = (await readFile(resolve(dist, 'index.html'), 'utf8')).replace('</head>', `${fixtureScript}</head>`);
const mf = new Miniflare(convertV4MiniflareOptions({
  workers: [{
  name: 'ad-qa',
  compatibilityDate: '2026-09-20',
  modules: [
    { type: 'ESModule', path: resolve(root, 'qa-entry.mjs'), contents: `import {enableWebAds} from './src/web-ads.mjs'; export default {fetch(request,env){return enableWebAds(new Response(env.QA_HTML,{headers:{'content-type':'text/html; charset=utf-8','x-content-type-options':'nosniff'}}))}}` },
    { type: 'ESModule', path: resolve(root, 'src/web-ads.mjs'), contents: helper }
  ],
  bindings: { QA_HTML: html }
  }]
}));
const proof = await mf.dispatchFetch('https://potuzhnodrop.com/');
const processed = await proof.text();
const nonces = [...processed.matchAll(/<script[^>]*\bnonce="([^"]+)"/g)].map(match => match[1]);
assert.equal(nonces.length, (processed.match(/<script[\s>]/g) || []).length);
assert.equal(new Set(nonces).size, 1);
assert.ok(proof.headers.get('content-security-policy').includes(`'nonce-${nonces[0]}'`));
assert.match(processed, /<html[^>]*data-web-ads="enabled"/);
assert.equal(proof.headers.get('cache-control'), 'private, no-store');
console.log('Actual workerd HTMLRewriter integration passed: every script nonced, production flag, matching CSP and no-store.');

const viewer = `<!doctype html><meta charset="utf-8"><title>AdSense layout QA — no live ads</title>
<style>body{margin:0;background:#18202c;color:#e1e9f3;font:14px system-ui}nav{padding:12px;display:flex;gap:10px;align-items:center}button{padding:8px 14px;cursor:pointer}#stage{position:relative;overflow:hidden}iframe{border:0;transform-origin:top left;background:#080a0f}</style>
<nav>Лише тестові блоки — без Google <button data-width="1920">1920 × 1080</button><button data-width="1680">1680 × 1080</button><button data-width="1366">1366 × 900</button><button data-width="390">390 × 844</button><button id="scroll">Прокрутити 400px</button></nav>
<div id="stage"><iframe title="Локальна гра з тестовою рекламою" src="/qa/app#case" width="1920" height="1080"></iframe></div>
<script>const frame=document.querySelector('iframe'),stage=document.getElementById('stage');let width=1920;function layout(){const height=width===390?844:1080;frame.width=width;frame.height=height;const scale=Math.min(1,innerWidth/width);frame.style.transform='scale('+scale+')';stage.style.height=(height*scale)+'px'}document.querySelectorAll('[data-width]').forEach(button=>button.onclick=()=>{width=Number(button.dataset.width);layout()});document.getElementById('scroll').onclick=()=>frame.contentWindow.scrollBy(0,400);addEventListener('resize',layout);layout();</script>`;
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg', '.mp3': 'audio/mpeg', '.txt': 'text/plain' };
const server = createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8798');
    if (url.pathname === '/qa') { res.setHeader('content-type', 'text/html; charset=utf-8'); res.end(viewer); return; }
    if (url.pathname === '/qa/app') {
      const response = await mf.dispatchFetch('https://potuzhnodrop.com/');
      const headers = Object.fromEntries(response.headers);
      // Only this local fixture is embedded in its same-origin viewport viewer.
      headers['content-security-policy'] = headers['content-security-policy'].replace("frame-ancestors 'none'", "frame-ancestors 'self'");
      res.writeHead(response.status, headers);
      res.end(Buffer.from(await response.arrayBuffer())); return;
    }
    if (url.pathname.startsWith('/api/')) {
      res.writeHead(503, { 'content-type': 'application/json' }); res.end('{"error":"Isolated visual QA: no player API"}'); return;
    }
    const target = resolve(dist, `.${url.pathname}`);
    if (!target.startsWith(dist + '\\') && !target.startsWith(dist + '/')) { res.writeHead(404); res.end(); return; }
    const data = await readFile(target);
    res.writeHead(200, { 'content-type': types[extname(target)] || 'application/octet-stream', 'cache-control': 'no-store' });
    res.end(data);
  } catch { res.writeHead(404); res.end(); }
});
server.listen(8798, '127.0.0.1', () => console.log('Visual QA: http://127.0.0.1:8798/qa (dummy ads only)'));
process.on('SIGINT', async () => { server.close(); await mf.dispose(); process.exit(0); });
