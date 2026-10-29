import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { isWebAdPage, enableWebAds, webAdPolicy } from '../src/web-ads.mjs';

const read = path => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8');
const runtime = read('js/ads.js');
const html = read('index.html');

function fixture(options = {}) {
  const events = new Map();
  const observers = [];
  const scripts = [];
  const nodes = new Map();
  const listen = (type, handler) => events.set(type, handler);
  class Element {
    hidden = true;
    attrs = new Map();
    style = {};
    children = [];
    classes = new Set();
    classList = { add: name => this.classes.add(name), remove: name => this.classes.delete(name), contains: name => this.classes.has(name) };
    addEventListener(type, handler) { this[type] = handler; }
    appendChild(child) { this.children.push(child); child.parent = this; }
    setAttribute(key, value) { this.attrs.set(key, value); }
    getAttribute(key) { return this.attrs.get(key); }
    getBoundingClientRect() { return { width: options.badWidth ? 0 : 160, height: 600 }; }
    remove() { this.parent.children = this.parent.children.filter(child => child !== this); }
  }
  for (const id of ['webAdLeft', 'webAdRight', 'webAdLeftContent', 'webAdRightContent', 'adPrivacyButton', 'cbLobby', 'cbCatalog', 'casesCatalogGrid']) nodes.set(id, new Element());
  const media = { matches: options.wide !== false, addEventListener: listen };
  const storage = { value: options.accepted === false ? null : 'accepted', getItem() { return this.value; } };
  const root = new Element(); root.dataset = { webAds: options.enabled === false ? '' : 'enabled' };
  if (options.battleRunning) nodes.get('cbLobby').classList.add('hidden');
  const document = {
    body: { dataset: { page: options.page || 'case' } }, modalOpen: Boolean(options.modalOpen), populated: options.populated !== false,
    documentElement: root, currentScript: { nonce: 'server-nonce' }, hidden: options.hidden || false,
    readyState: 'complete', getElementById: id => nodes.get(id), createElement: () => new Element(),
    querySelector(selector) { return selector.startsWith('.modal-backdrop') ? (this.modalOpen ? {} : null) : (this.populated ? {} : null); },
    querySelectorAll() { return []; },
    head: { appendChild: script => scripts.push(script) }, addEventListener: listen
  };
  const window = { matchMedia: () => media, addEventListener: listen,
    PotuzhnoMobile: { isNative: Boolean(options.native) }, Capacitor: { isNativePlatform: () => Boolean(options.capacitor) } };
  window.self = window;
  window.top = options.framed ? {} : window;
  const context = vm.createContext({ window, document, localStorage: storage,
    navigator: { userAgent: options.ua || 'Desktop browser' },
    location: { protocol: options.protocol || 'https:', hostname: options.host || 'potuzhnodrop.com', search: options.search || '' },
    URLSearchParams, MutationObserver: class {
      constructor(callback) { this.callback = callback; observers.push(this); }
      observe(element) { this.element = element; }
      disconnect() { this.disconnected = true; }
    }
  });
  vm.runInContext(runtime, context);
  const emit = type => events.get(type)?.();
  const callback = type => {
    const queue = window.googlefc?.callbackQueue;
    if (!queue) return;
    // Model the live ready queue: newly queued API calls run after readiness.
    queue.push = entry => { if (typeof entry === 'function') { entry(); return queue.length; } return Array.prototype.push.call(queue, entry); };
    queue.forEach(entry => entry[type]?.());
  };
  return { window, document, nodes, media, scripts, events, observers, storage, emit, callback };
}

for (const options of [{ native: true }, { capacitor: true }, { ua: 'Android; wv)' }, { host: 'localhost' },
  { host: 'potuzhnodrop.argeha3.workers.dev' }, { host: 'example.com' }, { enabled: false }, { protocol: 'http:' },
  { framed: true }, { wide: false }, { hidden: true }, { accepted: false }, { page: 'hub' }, { page: 'profile' },
  { page: 'about' }, { page: 'tasks' }, { page: 'casebattle', battleRunning: true }, { populated: false }, { modalOpen: true }]) {
  const test = fixture(options);
  assert.equal(test.scripts.length, 0, JSON.stringify(options));
  assert.equal(test.window.adsbygoogle, undefined, 'No request for an ineligible/blocked page');
}
const test = fixture();
assert.equal(test.scripts.length, 1);
assert.equal(test.scripts[0].nonce, 'server-nonce');
assert.equal(test.scripts[0].async, true);
assert.equal(test.scripts[0].crossOrigin, 'anonymous');
assert.equal(test.scripts[0].src, 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-5100179483730394');
assert.equal(test.window.adsbygoogle, undefined, 'No ad units while consent is unknown');
test.window.googlefc.showRevocationMessage = () => { test.revoked = (test.revoked || 0) + 1; };
test.callback('CONSENT_API_READY');
assert.equal(test.nodes.get('adPrivacyButton').hidden, false);
test.nodes.get('adPrivacyButton').click();
assert.equal(test.revoked, 1);
assert.equal(test.window.adsbygoogle, undefined, 'API ready alone is not a consent decision');
test.callback('CONSENT_DATA_READY');
assert.equal(test.window.adsbygoogle.length, 2);
for (const id of ['webAdLeft', 'webAdRight']) {
  const unit = test.nodes.get(`${id}Content`).children[0];
  assert.equal(test.nodes.get(id).hidden, false);
  assert.equal(unit.getAttribute('data-ad-client'), 'ca-pub-5100179483730394');
  assert.equal(unit.getAttribute('data-ad-slot'), '5915118680');
  assert.equal(unit.getAttribute('data-ad-format'), undefined);
  assert.equal(unit.getAttribute('data-full-width-responsive'), undefined);
  assert.match(unit.style.cssText, /width:160px;height:600px/);
  assert.match(html, new RegExp(`data-i18n-ignore id="${id}Content"`), 'Translations never modify ad content');
}
for (let index = 0; index < 10; index++) {
  test.emit('change'); test.emit('visibilitychange'); test.emit('potuzhno:simulator-ready'); test.callback('CONSENT_DATA_READY');
}
assert.equal(test.scripts.length, 1);
assert.equal(test.window.adsbygoogle.length, 2, 'At most two pushes per page, no refresh or navigation impressions');
assert.equal(test.events.has('hashchange'), true);
for (const page of ['hub', 'profile', 'tasks', 'about', 'case']) {
  test.document.body.dataset.page = page; test.emit('hashchange');
  assert.equal(test.nodes.get('webAdLeft').hidden, page !== 'case');
}
test.document.modalOpen = true; test.emit('potuzhno:modalchange');
assert.equal(test.nodes.get('webAdLeft').hidden, true, 'Hide units behind a dialog immediately');
test.document.modalOpen = false; test.emit('potuzhno:modalchange');
assert.equal(test.nodes.get('webAdLeft').hidden, false);
test.document.body.dataset.page = 'casebattle'; test.emit('hashchange');
assert.equal(test.nodes.get('webAdLeft').hidden, false, 'Populated battle lobby can show the existing unit');
test.nodes.get('cbLobby').classList.add('hidden'); test.observers[0].callback();
assert.equal(test.nodes.get('webAdLeft').hidden, true, 'A battle arena never shows units');
test.nodes.get('cbLobby').classList.remove('hidden'); test.observers[0].callback();
assert.equal(test.window.adsbygoogle.length, 2, 'Restoring a unit does not request another ad');
assert.doesNotMatch(runtime, /setInterval|setTimeout|\.balance\s*[+=]|consentGiven|gdprApplies\s*=/);
const observer = test.observers.find(item => item.element === test.nodes.get('webAdLeftContent').children[0]);
observer.element.setAttribute('data-ad-status', 'unfilled'); observer.callback();
assert.equal(test.nodes.get('webAdLeft').hidden, true);
assert.equal(observer.disconnected, true);
test.emit('change');
assert.equal(test.window.adsbygoogle.length, 2, 'An unfilled unit is not retried');
assert.equal(test.nodes.get('webAdLeft').hidden, true, 'An unfilled unit stays hidden after navigation');

const failed = fixture(); failed.scripts[0].onerror(); failed.callback('CONSENT_DATA_READY'); failed.emit('change');
assert.equal(failed.scripts.length, 1); assert.equal(failed.window.adsbygoogle, undefined);
const invalidWidth = fixture({ badWidth: true }); invalidWidth.callback('CONSENT_DATA_READY');
assert.equal(invalidWidth.window.adsbygoogle, undefined, 'Never push a zero-width unit');
const deferred = fixture({ wide: false }); deferred.media.matches = true; deferred.emit('change');
assert.equal(deferred.scripts.length, 1);
const empty = fixture({ populated: false }); empty.document.populated = true; empty.observers[0].callback();
assert.equal(empty.scripts.length, 1, 'Start only after real catalogue cards appear');
const notice = fixture({ accepted: false }); notice.storage.value = 'accepted'; notice.emit('potuzhno:simulator-ready');
assert.equal(notice.scripts.length, 1, 'The simulator acknowledgement only starts the CMP loader, not ads');
assert.equal(notice.window.adsbygoogle, undefined);
const privacy = fixture({ wide: false, accepted: false, search: '?adprivacy=1' });
assert.equal(privacy.scripts.length, 1, 'An explicit privacy link can reopen the CMP without running ads');
let revocations = 0;
privacy.window.googlefc.showRevocationMessage = () => revocations++;
privacy.callback('CONSENT_API_READY'); privacy.callback('CONSENT_API_READY'); privacy.callback('CONSENT_DATA_READY');
assert.equal(revocations, 1); assert.equal(privacy.window.adsbygoogle, undefined);

const request = (url, options = {}) => new Request(url, { headers: { 'user-agent': 'Mozilla/5.0 Chrome/140.0.0.0 Safari/537.36' }, ...options });
for (const path of ['/', '/index.html']) assert.equal(isWebAdPage(request(`https://potuzhnodrop.com${path}`)), true);
for (const url of ['https://potuzhnodrop.com/admin', 'https://potuzhnodrop.com/privacy',
  'https://potuzhnodrop.com/api/state', 'https://potuzhnodrop.com/anything', 'https://localhost/',
  'http://potuzhnodrop.com/', 'https://potuzhnodrop.argeha3.workers.dev/']) assert.equal(isWebAdPage(request(url)), false);
assert.equal(isWebAdPage(request('https://potuzhnodrop.com/'), { WEB_ADS_ENABLED: 'false' }), false);
assert.equal(isWebAdPage(request('https://potuzhnodrop.com/', { method: 'POST' })), false);
for (const ua of ['', 'Mozilla/5.0 Chrome/75.0.0.0', 'Firefox/90.0', 'Version/14.1 Safari/605.1.15',
  'Android Mobile Chrome/140.0.0.0', 'iPhone Version/18.0 Safari/605.1.15']) {
  assert.equal(isWebAdPage(new Request('https://potuzhnodrop.com/', { headers: { 'user-agent': ua } })), false, ua);
}
for (const ua of ['Firefox/140.0', 'Version/18.0 Safari/605.1.15']) {
  assert.equal(isWebAdPage(new Request('https://potuzhnodrop.com/', { headers: { 'user-agent': ua } })), true, ua);
}
const policies = [];
globalThis.HTMLRewriter = class {
  operations = [];
  on(selector, handler) { this.operations.push({ selector, handler }); return this; }
  transform(response) {
    const scripts = this.operations.find(item => item.selector === 'script');
    const attrs = new Map(); scripts.handler.element({ setAttribute: (key, value) => attrs.set(key, value) });
    const nonce = attrs.get('nonce');
    assert.match(nonce, /^[a-f0-9]{64}$/);
    assert.ok(response.headers.get('content-security-policy').includes(`'nonce-${nonce}'`));
    const htmlAttrs = new Map();
    this.operations.find(item => item.selector === 'html').handler.element({ setAttribute: (key, value) => htmlAttrs.set(key, value) });
    assert.equal(htmlAttrs.get('data-web-ads'), 'enabled');
    policies.push(response.headers.get('content-security-policy'));
    return response;
  }
};
const asset = () => new Response(html, { headers: { 'content-type': 'text/html', etag: 'cached', 'last-modified': 'old' } });
const first = enableWebAds(asset()), second = enableWebAds(asset());
assert.notEqual(policies[0], policies[1], 'Fresh random nonce per HTML response');
assert.equal(first.headers.get('cache-control'), 'private, no-store');
assert.equal(first.headers.get('etag'), null); assert.equal(first.headers.get('last-modified'), null);
for (const directive of ["object-src 'none'", "frame-ancestors 'none'", "form-action 'self'", "'strict-dynamic'", "script-src-attr 'unsafe-inline'"]) {
  assert.ok(webAdPolicy('nonce').includes(directive));
}
const redirect = new Response(null, { status: 307 }); assert.equal(enableWebAds(redirect), redirect);
assert.equal(second.status, 200);
const policy = read('_headers').match(/Content-Security-Policy: ([^\r\n]+)/)[1];
assert.ok(!policy.includes('unsafe-eval') && !policy.includes('strict-dynamic'), 'Global/admin policy remains unchanged');
assert.match(html, /\.web-ad-rail\{position:absolute;/);
assert.doesNotMatch(html, /\.web-ad-rail[^}]*position:(?:fixed|sticky)/);
assert.equal((html.match(/class="web-ad-rail web-ad-rail--/g) || []).length, 2);
assert.equal(read('ads.txt').trim(), 'google.com, pub-5100179483730394, DIRECT, f08c47fec0942fa0');
assert.match(read('scripts/build-assets.mjs'), /copyFile\(join\(projectRoot, 'ads.txt'\)/);
assert.ok(read('privacy.html').includes('Реклама Google і вибір згоди'));
console.log('Web ad regression tests passed: CMP-gated two-unit layout, native/phone/preview exclusion, no refresh/rewards, failure handling, revocation, scoped CSP nonces and ads.txt. No Google requests made.');
