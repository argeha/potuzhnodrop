// Static localhost preview only. No account, gameplay or production API writes.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve, extname, sep } from 'node:path';
const root = resolve('dist');
const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.svg': 'image/svg+xml', '.jpg': 'image/jpeg', '.png': 'image/png' };
createServer(async (req, res) => {
  try {
    const url = new URL(req.url, 'http://127.0.0.1:8802');
    if (req.method !== 'GET' || url.pathname.startsWith('/api/')) {
      res.writeHead(404, { 'Content-Type': 'application/json' }); res.end('{"error":"Static preview only"}'); return;
    }
    let path = resolve(root, '.' + decodeURIComponent(url.pathname));
    if (path !== root && !path.startsWith(root + sep)) throw new Error('Path outside preview');
    if (path === root) path = resolve(root, 'index.html');
    else if (!extname(path)) path += '.html';
    const contents = await readFile(path);
    res.writeHead(200, { 'Content-Type': types[extname(path)] || 'application/octet-stream', 'Cache-Control': 'no-store' }); res.end(contents);
  } catch { res.writeHead(404); res.end('Not found'); }
}).listen(8802, '127.0.0.1', () => console.log('Static guide preview: http://127.0.0.1:8802/about'));
