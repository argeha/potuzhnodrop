// Read-only post-deploy verification. Never authenticates or mutates a profile.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { guideLanguages, guideIds, guidePath } from '../content/public-guides.mjs';
const release = JSON.parse(await readFile('dist/release.json', 'utf8'));
const hash = bytes => createHash('sha256').update(bytes).digest('hex');
// The custom domain may append Cloudflare's managed JavaScript detection.
// Keep that security feature intact; compare our HTML after recognizing only
// this specific injected footer script, not arbitrary scripts or differences.
const publisherHtml = html => html.replace(/<script>\(function\(\)\{function c\(\)[\s\S]*?<\/script>(?=<\/body>)/, script =>
  script.includes('/cdn-cgi/challenge-platform/scripts/jsd/main.js') && script.includes('window.__CF$cv$params') ? '' : script);
for (const origin of ['https://potuzhnodrop.com', 'https://potuzhnodrop.argeha3.workers.dev']) {
  const get = path => fetch(origin + path, { headers: { 'Cache-Control': 'no-cache' } });
  const manifest = await (await get('/release.json')).json();
  assert.equal(manifest.id, release.id); assert.equal(manifest.buildId, release.buildId);
  const paths = guideLanguages.flatMap(lang => guideIds.map(id => guidePath(id, lang)));
  // Bound concurrency instead of firing a burst at the Worker.
  for (let i = 0; i < paths.length; i += 5) await Promise.all(paths.slice(i, i + 5).map(async path => {
    const response = await get(path); assert.equal(response.status, 200, path);
    assert.ok(response.headers.get('content-type').includes('text/html'));
    const html = await response.text();
    assert.ok(html.includes(`rel="canonical" href="https://potuzhnodrop.com${path}"`));
    assert.equal(hash(publisherHtml(html)), hash(await readFile(`dist${path}.html`)), path + ' is the real static page');
  }));
  for (const path of ['/css/public-guide.css', '/js/public-guide.js', '/js/ads.js', '/js/app.js', '/css/style.css', '/sitemap.xml', '/assets/guides/cases.jpg', '/assets/guides/battles.jpg']) {
    const response = await get(path); assert.equal(response.status, 200, path);
    assert.equal(hash(Buffer.from(await response.arrayBuffer())), hash(await readFile('dist' + path)), path);
  }
  const home = await (await get('/')).text();
  assert.ok(home.includes(release.id + '-' + release.buildId.slice(0, 12)));
  for (const id of guideIds) assert.ok(home.includes(`href="https://potuzhnodrop.com/${id}"`));
  assert.ok(home.includes('id="riskConsent"'));
  console.log(`${origin}: ${release.id} / ${release.buildId.slice(0, 12)}, 15 real pages, 8 matching assets, sitemap and pre-game links verified.`);
}
