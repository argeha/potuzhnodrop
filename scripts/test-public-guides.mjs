import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { guideLanguages, guideIds, guidePath, publicGuides } from '../content/public-guides.mjs';
import { renderPublicGuide, publicGuideUrls } from './build-public-guides.mjs';
import { calculateGuideOdds, formatGuideProbability } from '../js/public-guide.js';
const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const release = JSON.parse(read('release.json'));

for (const lang of guideLanguages) for (const id of guideIds) {
  const html = renderPublicGuide(id, lang);
  assert.ok(html.includes(`<html lang="${lang}">`));
  assert.ok(html.includes(`rel="canonical" href="https://potuzhnodrop.com${guidePath(id, lang)}"`));
  assert.equal((html.match(/<h1>/g) || []).length, 1);
  assert.equal((html.match(/rel="alternate"/g) || []).length, 6);
  assert.equal((html.match(/<section class="card"/g) || []).length, publicGuides[id].sections.length);
  for (const section of publicGuides[id].sections) {
    assert.ok(html.includes(`<section class="card" id="${section.id}">`));
    assert.ok(html.includes(section.title[guideLanguages.indexOf(lang)]));
    for (const row of section.paragraphs) assert.equal(row.length, 5);
  }
  assert.doesNotMatch(html, /src="[^"\n]*(?:adsbygoogle|js\/app|googleapis|fundingchoices)|data-ad-slot|aggregateRating|http-equiv="refresh"/);
  if (id !== 'odds') assert.doesNotMatch(html, /<script[^>]+src=/);
  assert.ok(html.includes('mailto:iekssex3@gmail.com'));
  assert.ok(html.includes('https://t.me/potuzhnodropp'));
  for (const target of guideIds) assert.ok(html.includes(`href="${guidePath(target, lang)}"`));
  if (process.argv.includes('--built')) {
    const built = read(`dist${guidePath(id, lang)}.html`);
    assert.ok(built.includes(`rel="canonical" href="https://potuzhnodrop.com${guidePath(id, lang)}"`));
    assert.ok(built.includes(`${release.id}-`));
  }
}
assert.equal(new Set(publicGuideUrls()).size, 15);
for (const id of ['cases', 'battles']) {
  const jpg = readFileSync(new URL(`../assets/guides/${id}.jpg`, import.meta.url));
  assert.equal(jpg.readUInt16BE(0), 0xffd8, 'Use real screenshot format');
  assert.ok(jpg.length > 20000);
}
const app = read('js/app.js');
const ctx = vm.createContext({});
for (const name of ['UPGRADE_RETURN_RATE', 'CHANCE_MAX', 'CHANCE_MIN']) {
  const line = app.match(new RegExp(`^const ${name} = [^;]+;`, 'm'))?.[0];
  assert.ok(line, name); vm.runInContext(line, ctx);
}
const start = app.indexOf('function calcChance('), end = app.indexOf('\n}', start) + 2;
assert.ok(start > 0 && end > start); vm.runInContext(app.slice(start, end), ctx);
for (const [input, target] of [[45, 67.5], [10, 11], [1, 100000], [200, 500]]) {
  assert.equal(calculateGuideOdds(input, target, 3).chance, ctx.calcChance(input, target) / 100,
    'The educational calculator must match the unchanged production formula');
}
const example = calculateGuideOdds(45, 67.5, 3);
assert.ok(Math.abs(example.atLeastOne - .936) < 1e-12);
assert.ok(Math.abs(example.allFail - .064) < 1e-12);
for (const args of [[0, 2, 3], [1, 1, 3], [2, 1, 3], [NaN, 2, 3], [1, Infinity, 3], [1, 2, 0], [1, 2, 1.5], [1, 2, 1001]]) {
  assert.equal(calculateGuideOdds(...args), null);
}
for (const lang of guideLanguages) {
  assert.match(formatGuideProbability(calculateGuideOdds(10, 11, 1000).atLeastOne, lang), /^>/);
  assert.match(formatGuideProbability(calculateGuideOdds(10, 11, 1000).allFail, lang), /^</);
}
assert.doesNotMatch(read('js/public-guide.js'), /fetch\(|localStorage|sessionStorage|Math\.random|setInterval|setTimeout|adsbygoogle/);
const index = read('index.html');
const home = index.slice(index.indexOf('id="publicHome"'), index.indexOf('<!-- RISK -->'));
assert.match(index, /<body class="[^"]*\bpublic-home-active\b/);
assert.match(home, /<h1[^>]*>Потужно Дроп<\/h1>/);
for (const path of ['/about', '/guide', '/odds', '/privacy']) assert.ok(home.includes(`href="${path}"`));
assert.ok(home.includes('src="/assets/guides/cases.jpg"'));
const notice = index.slice(index.indexOf('id="riskNotice"'), index.indexOf('<!-- HEADER -->'));
for (const id of guideIds) assert.ok(notice.includes(`href="https://potuzhnodrop.com/${id}"`));
assert.ok(notice.includes('id="riskConsent"') && notice.includes('disabled onclick="acceptRiskNotice()"'));
console.log('Public guides passed: 15 complete static pages, five languages, genuine images, visible pre-game links, no ads or account access, calculator parity with production and no fake guarantees.');
