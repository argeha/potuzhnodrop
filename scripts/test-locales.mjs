import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { messages } from '../locales/messages.mjs';

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const codes = ['uk', 'en', 'pl', 'es', 'de'];
const catalogs = Object.fromEntries(codes.map(code => [code, JSON.parse(read(`js/locales/${code}.json`))]));
for (const [index, code] of codes.entries()) {
  assert.deepEqual(Object.keys(catalogs[code]).sort(), messages.map(row => row[0]).sort());
  for (const row of messages) assert.equal(catalogs[code][row[0]], row[index], `Regenerate stale ${code} translation: ${row[0]}`);
}
const runtime = read('js/i18n.js');
assert.doesNotMatch(runtime, /innerHTML\s*=|location\.reload|setInterval|XMLHttpRequest|eval\(/);
assert.ok(runtime.includes("attributeFilter: attributes"), 'Do not observe animation styles/classes');
assert.ok(runtime.includes('.public-profile-hero h3,.lb-row p.truncate'), 'Never translate public nicknames or leaderboard identities');
assert.match(read('js/app.js'), /entry\.isYou \? '' : 'data-i18n-ignore'/, 'Other Royale participant names remain opaque');
assert.ok(read('scripts/build-assets.mjs').includes("cp(join(projectRoot, 'js', 'locales')"));
assert.ok(read('index.html').indexOf('/js/i18n.js') < read('index.html').indexOf('/js/app.js'));

class Text {
  nodeType = 3;
  isConnected = true;
  constructor(value) { this.nodeValue = value; }
  get textContent() { return this.nodeValue; }
  set textContent(value) { this.nodeValue = value; }
  cloneNode() { return new Text(this.nodeValue); }
}
class Element {
  nodeType = 1;
  isConnected = true;
  dataset = {};
  attributes = new Map();
  childNodes = [];
  scrollTop = 419;
  constructor(tagName = 'DIV', id = '') { this.tagName = tagName; this.id = id; }
  append(...nodes) { nodes.forEach(node => { node.parentElement = this; node.parentNode = this; this.childNodes.push(node); }); }
  appendChild(node) { this.append(node); return node; }
  set textContent(value) { this.childNodes = []; if (value) this.append(new Text(value)); }
  get textContent() { return this.childNodes.map(node => node.textContent).join(''); }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  getAttribute(name) { return this.attributes.get(name) ?? null; }
  closest() {
    if (['SCRIPT', 'STYLE', 'NOSCRIPT', 'SVG', 'CANVAS', 'CODE', 'PRE', 'TEXTAREA'].includes(this.tagName)
        || Object.hasOwn(this.dataset, 'i18nIgnore') || this.id.endsWith('Name')) return this;
    return this.parentElement?.closest() || null;
  }
  cloneNode() {
    const copy = new Element(this.tagName, this.id);
    copy.attributes = new Map(this.attributes);
    copy.dataset = { ...this.dataset };
    copy.append(...this.childNodes.map(node => node.cloneNode(true)));
    return copy;
  }
  get innerHTML() { return this.childNodes.map(node => node.nodeType === 3 ? node.nodeValue : `<${node.tagName.toLowerCase()}>${node.innerHTML}</${node.tagName.toLowerCase()}>`).join(''); }
}
function context({ initial = 'uk', slowGerman = false, unavailable = false, blockedStorage = false } = {}) {
  const body = new Element('BODY');
  const label = new Element('H3'); label.append(new Text('Налаштування'));
  const button = new Element('BUTTON'); button.setAttribute('title', 'Відкрити налаштування');
  const nickname = new Element('INPUT'); nickname.value = 'Налаштування'; nickname.setAttribute('placeholder', 'Потужний гравець');
  const name = new Element('SPAN', 'profileName'); name.append(new Text('Налаштування'));
  const price = new Element('STRONG'); price.append(new Text('7,000 PC'));
  const consent = new Element('INPUT'); consent.checked = false;
  const status = new Element('P', 'languageStatus');
  body.append(label, button, nickname, name, price, consent, status);
  const storage = new Map([
    ['potuzhno_language_v1', initial],
    ['potuzhno_v2_balance', '7000'], ['potuzhno_v2_inventory', '[{"id":"keep"}]'], ['potuzhno_v5_notice', 'not-accepted']
  ]);
  const before = JSON.stringify([...storage].filter(([key]) => key !== 'potuzhno_language_v1'));
  const select = { value: initial };
  const panel = new Element();
  const listeners = new Map();
  const calls = [];
  let observer, resolveGerman, walks = 0;
  const doc = {
    title: 'Потужно Дроп (Potuzhno Drop) — симулятор кейсів CS2',
    readyState: 'loading', body, documentElement: { lang: 'uk' }, activeElement: nickname,
    querySelector: selector => selector === '.settings-dialog-content' ? panel : null,
    querySelectorAll: () => [select],
    getElementById: id => id === 'languageStatus' ? status : id === 'accountModal' ? {} : null,
    addEventListener: (event, listener) => listeners.set(event, listener),
    createTreeWalker(root, mask, filter) {
      walks++;
      const nodes = [];
      function visit(parent) {
        for (const child of parent.childNodes || []) {
          if (filter.acceptNode(child) === 2) continue;
          nodes.push(child);
          if (child.nodeType === 1) visit(child);
        }
      }
      visit(root);
      return { nextNode: () => nodes.shift() || null };
    }
  };
  class Observer {
    constructor(callback) { this.callback = callback; observer = this; }
    observe(target, options) { this.target = target; this.options = options; }
  }
  const sandbox = vm.createContext({
    document: doc, queueMicrotask, MutationObserver: Observer,
    CustomEvent: class { constructor(type, options) { this.type = type; this.detail = options.detail; } },
    localStorage: {
      getItem: key => { if (blockedStorage) throw new Error('Storage blocked'); return storage.get(key); },
      setItem: (key, value) => { if (blockedStorage) throw new Error('Storage blocked'); storage.set(key, value); }
    },
    fetch: async (url, options) => {
      calls.push({ url, options });
      const code = url.match(/^\/js\/locales\/(en|pl|es|de)\.json\?v=/)?.[1];
      assert.ok(code, 'Only a supported bundled locale can be fetched');
      assert.equal(options.credentials, 'omit', 'No account cookies or tokens in language requests');
      if (unavailable) throw new Error('Offline');
      if (slowGerman && code === 'de') await new Promise(resolve => { resolveGerman = resolve; });
      return { ok: true, json: async () => catalogs[code] };
    },
    window: { POTUZHNO_RELEASE: { buildId: 'fixture-build' }, dispatchEvent() {} }
  });
  vm.runInContext(runtime, sandbox);
  return { api: sandbox.window.PotuzhnoI18n, label, button, nickname, name, price, consent, storage, before,
    select, panel, doc, calls, start: () => listeners.get('DOMContentLoaded')(), get observer() { return observer; },
    get walks() { return walks; }, releaseGerman: () => resolveGerman() };
}

const fixture = context();
await fixture.api.ready;
fixture.start();
assert.equal(fixture.walks, 0, 'Ukrainian must not scan the whole page at startup');
for (const code of ['en', 'pl', 'es', 'de', 'uk', 'en']) {
  assert.equal(await fixture.api.setLanguage(code), true);
  assert.equal(fixture.doc.documentElement.lang, code);
  assert.equal(fixture.select.value, code);
  assert.equal(fixture.storage.get(fixture.api.storageKey), code);
  assert.equal(fixture.label.textContent, catalogs[code]['Налаштування']);
  assert.equal(fixture.button.getAttribute('title'), catalogs[code]['Відкрити налаштування']);
  assert.equal(fixture.nickname.getAttribute('placeholder'), catalogs[code]['Потужний гравець']);
  assert.equal(fixture.nickname.value, 'Налаштування', 'Never translate editable player input');
  assert.equal(fixture.name.textContent, 'Налаштування', 'Never translate a nickname even if it matches UI copy');
  assert.equal(fixture.price.textContent, '7,000 PC', 'Never alter prices');
  assert.equal(fixture.doc.activeElement, fixture.nickname, 'Keep keyboard focus');
  assert.equal(fixture.panel.scrollTop, 419, 'Keep settings scroll');
  assert.equal(fixture.consent.checked, false, 'Language is not acceptance of the simulator notice');
  assert.equal(JSON.stringify([...fixture.storage].filter(([key]) => key !== fixture.api.storageKey)), fixture.before);
}
assert.equal(fixture.calls.length, 4, 'Cache each language locally in the running client');
assert.equal(fixture.api.sourceText(fixture.label), 'Налаштування');
assert.equal(fixture.api.sourceHtml(fixture.label), 'Налаштування', 'Season copy must keep canonical source rather than a previous language');
assert.equal(fixture.api.translate('  Продати за 6,300 PC  '), '  Sell for 6,300 PC  ');
assert.equal(fixture.api.translate('Skyline | Doppler Phase 3'), 'Skyline | Doppler Phase 3');
assert.equal(fixture.api.translate('Невідомий новий текст'), 'Невідомий новий текст', 'Safe source fallback');
assert.equal(fixture.api.translate('Сезон: Сигнал · ФАЗА СКАНУВАННЯ'), 'Season: Signal · SCANNING PHASE');
assert.equal(fixture.api.translate('Наступний сигнал: Перший імпульс · Зіграй раунд або відкрий кейс'), 'Next signal: First pulse · Play a round or open a case');
assert.equal(fixture.api.translate('Щоденний календар · серія 0 дн.'), 'Daily calendar · 0-day streak', 'Specific phrases precede generic units');
assert.equal(fixture.api.translate('Скидання через 1 д.'), 'Resets in 1 d');
assert.equal(fixture.api.translate('Маніяк кейсів'), 'Case fanatic', 'Do not capture untranslated UI as a count');
assert.equal(fixture.api.translate('Не вдалося зберегти Steam-прогрес.'), 'Could not save Steam progress.');
assert.equal(fixture.api.translate('Гість завершує раунд із добіркою AWP. Ти втратив 2 скінів.'), 'Гість ends the round with AWP. You lost 2 skins.', 'Keep player identity opaque in dynamic sentences');
assert.equal(fixture.api.translate(' · сайт і Android'), ' · website and Android');
for (const file of ['index.html', 'privacy.html', 'account-delete.html']) {
  const html = read(file).replace(/<!--[^]*?-->/g, '').replace(/<(script|style)[^>]*>[^]*?<\/\1>/g, '')
    .replace(/<(span|a)\b[^>]*\bdata-i18n-ignore\b[^>]*>[^]*?<\/\1>/g, '<span></span>'); // Keep separate text-node boundaries.
  const fragments = [...html.matchAll(/(?:title|placeholder|aria-label|alt)="([^"<>]*)"/g)].map(match => match[1]);
  fragments.push(...html.replace(/<[^>]*>/g, '\0').split('\0'));
  for (const raw of fragments) {
    const value = raw.replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/\s+/g, ' ').trim();
    if (!/[А-Яа-яІіЇїЄєҐґ]/.test(value) || value === 'ПОТУЖНО DROP') continue;
    assert.notEqual(fixture.api.translate(value), value, `Static UI lacks a translation in ${file}: ${value}`);
  }
}
const priorWalks = fixture.walks;
fixture.label.childNodes[0].nodeValue = 'Завантаження…';
fixture.observer.callback([{ type: 'characterData', target: fixture.label.childNodes[0] }]);
await Promise.resolve();
assert.equal(fixture.label.textContent, 'Loading…', 'Translate freshly rendered states');
const afterWalks = fixture.walks;
fixture.observer.callback([{ type: 'characterData', target: fixture.label.childNodes[0] }]);
await Promise.resolve();
assert.equal(fixture.walks, afterWalks, 'Do not rescan on our own translation echo');
assert.equal(priorWalks, afterWalks, 'A text change must not walk a full subtree');
const fetchCount = fixture.calls.length;
for (const invalid of ['ru', '__proto__', '../../account', 'EN']) assert.equal(await fixture.api.setLanguage(invalid), false);
assert.equal(fixture.calls.length, fetchCount);

const reload = context({ initial: 'de' }); await reload.api.ready;
assert.equal(reload.api.language, 'de', 'Restore language after restart, including Android');
assert.equal(reload.label.textContent, 'Einstellungen');
const offline = context({ unavailable: true }); await offline.api.ready;
assert.equal(await offline.api.setLanguage('pl'), false);
assert.equal(offline.api.language, 'uk');
assert.equal(offline.storage.get(offline.api.storageKey), 'uk');
const blocked = context({ blockedStorage: true }); await blocked.api.ready;
assert.equal(await blocked.api.setLanguage('es'), true, 'Blocked storage must not break this session');
const race = context({ slowGerman: true }); await race.api.ready;
const german = race.api.setLanguage('de');
await race.api.setLanguage('es');
race.releaseGerman();
assert.equal(await german, false);
assert.equal(race.api.language, 'es', 'Last selection wins during slow loading');
assert.equal(race.storage.get(race.api.storageKey), 'es');
console.log(`Localisation passed: ${messages.length} messages / 5 languages, reversible dynamic UI, protected identity/prices/saves, cache/race/offline safety and no mutation-loop rescans.`);
