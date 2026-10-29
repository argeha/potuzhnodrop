import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { publicGuideUrls, renderPublicGuide } from './build-public-guides.mjs';
import { guideLanguages, guideIds, guidePath } from '../content/public-guides.mjs';

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const origin = 'https://potuzhnodrop.com';
// Cloudflare serves these HTML files at extensionless URLs. Do not submit
// fragments, redirects, admin URLs, API routes or player data in the sitemap.
const publicPages = new Map([
  ['index.html', `${origin}/`],
  ['privacy.html', `${origin}/privacy`],
  ['account-delete.html', `${origin}/account-delete`]
]);
for (const lang of guideLanguages) for (const id of guideIds) {
  publicPages.set(`${guidePath(id, lang).slice(1)}.html`, `${origin}${guidePath(id, lang)}`);
}
const app = read('js/app.js');
const titleDeclaration = app.match(/^const SITE_SEARCH_TITLE = [^\n]+/m)?.[0];
assert.ok(titleDeclaration, 'One consistent title for the home page');

function verifyPublicFiles(prefix = '') {
  const home = read(`${prefix}index.html`);
  for (const [file, url] of publicPages) {
    const guide = publicGuideUrls().includes(url);
    const path = new URL(url).pathname.split('/').filter(Boolean);
    const page = guide && !prefix ? renderPublicGuide(path.at(-1), path.length > 1 ? path[0] : 'uk') : read(`${prefix}${file}`);
    const head = page.match(/<head>([\s\S]*?)<\/head>/i)?.[1];
    assert.ok(head, file);
    const adsenseTags = [...head.matchAll(/<meta name="google-adsense-account" content="(ca-pub-\d{16})">/g)];
    assert.equal(adsenseTags.length, 1, `${file} exposes the verification tag in the initial head`);
    assert.equal(adsenseTags[0][1], 'ca-pub-5100179483730394', 'Use the public publisher ID supplied by the owner');
    assert.doesNotMatch(page, /<script[^>]+src=["'][^"']*(?:adsbygoogle|googlesyndication|fundingchoices)/i,
      'Google code is dynamically gated by the production-only advertising runtime');
    assert.doesNotMatch(page, /\bdata-ad-(?:client|slot)\s*=/,
      'Ad slots must be created only by the gated runtime after the CMP decision');
    const canonicals = [...head.matchAll(/<link\s+rel="canonical"\s+href="([^"]+)"\s*>/g)];
    assert.equal(canonicals.length, 1, `${file} has one canonical in the initial HTML`);
    assert.equal(canonicals[0][1], url, file);
    assert.ok(head.includes('<meta name="description" content="'), `${file} has a useful description`);
    assert.ok(!/<meta[^>]+name="robots"[^>]+content="[^"]*noindex/i.test(head), `${file} is not noindexed`);
    assert.ok(!/<meta[^>]+http-equiv="refresh"/i.test(head), 'No client redirect: preserve old browser and Android sessions');
  }
  const ld = [...home.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)];
  assert.equal(ld.length, 1);
  const website = JSON.parse(ld[0][1]);
  assert.equal(website['@context'], 'https://schema.org');
  assert.equal(website['@type'], 'WebSite');
  assert.equal(website.url, `${origin}/`);
  assert.equal(website.name, 'Потужно Дроп');
  assert.equal(website.inLanguage, 'uk');
  assert.ok(website.alternateName.includes('Potuzhno Drop'));
  assert.ok(website.alternateName.includes('potuzhnodrop'));
  assert.ok(!('aggregateRating' in website), 'No fabricated ratings or review markup');
  assert.ok(home.includes(`<meta property="og:url" content="${origin}/">`));
  assert.ok(home.includes(`<meta property="og:site_name" content="${website.name}">`));

  const sitemap = read(`${prefix}sitemap.xml`);
  assert.match(sitemap, /^<\?xml version="1.0" encoding="UTF-8"\?>/);
  assert.ok(sitemap.includes('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'));
  const locations = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map(match => match[1]);
  assert.deepEqual(locations, [...publicPages.values()]);
  assert.equal(new Set(locations).size, locations.length);
  for (const location of locations) {
    const url = new URL(location);
    assert.equal(url.origin, origin); assert.equal(url.hash, ''); assert.equal(url.search, '');
    assert.ok(!url.pathname.endsWith('.html'), 'Use final URLs, not Cloudflare HTML redirects');
  }
  assert.ok(!sitemap.includes('<lastmod>'), 'Do not invent fresh modification dates on every build');
  const robots = read(`${prefix}robots.txt`).replace(/\r\n/g, '\n');
  assert.match(robots, /^User-agent: \*$/m);
  assert.match(robots, /^Allow: \/$/m);
  assert.ok(!/^Disallow:\s*\//m.test(robots), 'Keep CSS, JS and public rendering API resources crawlable');
  assert.ok(robots.includes(`Sitemap: ${origin}/sitemap.xml`));
  assert.ok(!/<(?:!doctype|html)/i.test(robots), 'A 200 HTML SPA fallback is not robots.txt');
  const headers = read(`${prefix}_headers`).replace(/\r\n/g, '\n');
  assert.ok(headers.includes('/robots.txt\n  Content-Type: text/plain; charset=utf-8'));
  assert.ok(headers.includes('/sitemap.xml\n  Content-Type: application/xml; charset=utf-8'));
  assert.ok(!/X-Robots-Tag:\s*noindex/i.test(headers), 'Do not noindex all public assets');
  assert.match(read(`${prefix}admin.html`), /<meta name="robots" content="noindex, nofollow">/);
  assert.ok(!read(`${prefix}admin.html`).includes('google-adsense-account'), 'Admin is not an ad placement');
}

verifyPublicFiles();
const start = app.indexOf('function getDocumentTitle(');
const end = app.indexOf('function getActiveBrandName(', start);
assert.ok(start > 0 && end > start);
const ctx = vm.createContext({
  getPageDisplayTitle: id => ({ case: 'Кейси', profile: 'Профіль', tasks: 'Завдання' })[id],
  getActiveBrandName: () => ctx.brand, brand: 'ПОТУЖНО DROP'
});
vm.runInContext(`${titleDeclaration}\n${app.slice(start, end)}`, ctx);
const homeTitle = read('index.html').match(/<title>([^<]+)<\/title>/)[1];
for (const brand of ['ПОТУЖНО DROP', 'NIGHTFALL DROP', 'ICEWIRE DROP']) {
  ctx.brand = brand;
  assert.equal(ctx.getDocumentTitle('hub'), homeTitle, 'Seasonal rendering must not overwrite the home search identity');
  assert.equal(ctx.getDocumentTitle('case'), `Кейси · ${brand} · Potuzhno Drop`);
}
assert.equal((app.match(/document\.title = getDocumentTitle\(/g) || []).length, 4,
  'Navigation, event preview, language changes and daily refresh share the title policy');
ctx.PotuzhnoI18n = { translate: text => text === 'Кейси' ? 'Cases' : text };
assert.equal(ctx.getDocumentTitle('case'), 'Cases · ICEWIRE DROP · Potuzhno Drop');
assert.ok(!/querySelector\([^\n]*canonical|setAttribute\(['"]rel['"],\s*['"]canonical/.test(app),
  'Hash navigation never rewrites the canonical');
assert.match(read('wrangler.jsonc'), /"workers_dev":\s*true/);
assert.ok(read('js/mobile-config.js').includes('https://potuzhnodrop.argeha3.workers.dev'));
assert.ok(read('scripts/build-assets.mjs').includes("const DEFAULT_MOBILE_API_ORIGIN = 'https://potuzhnodrop.argeha3.workers.dev'"));
for (const file of ['robots.txt', 'sitemap.xml']) {
  assert.ok(read('scripts/build-assets.mjs').includes(`copyFile(join(projectRoot, '${file}'), join(outputDir, '${file}'))`),
    `Ship ${file} as a real asset rather than SPA fallback HTML`);
}
if (process.argv.includes('--built')) verifyPublicFiles('dist/');
console.log('Search visibility passed: real robots/sitemap assets, final public URLs only, static canonicals, valid WebSite identity, stable seasonal titles, admin noindex and unchanged Android API origin.');
