/* Shared, local-only UI localisation for the website and bundled Android app.
 * Translates presentation nodes only: no game saves, prices, names or API data.
 */
(() => {
  'use strict';
  const STORAGE_KEY = 'potuzhno_language_v1';
  const LANGUAGES = Object.freeze({ uk: 'Українська', en: 'English', pl: 'Polski', es: 'Español', de: 'Deutsch' });
  const normalize = text => String(text).replace(/\s+/g, ' ').trim();
  const hasUkrainian = text => /[А-Яа-яІіЇїЄєҐґ]/.test(text);
  const ignored = 'script,style,noscript,svg,canvas,code,pre,textarea,[data-i18n-ignore],.fc-consent-root,.fc-dialog-container,'
    + '[id$="Name"],[id$="Name2"],[id$="SkinName"],.skin-card-name,.inventory-skin-name,.community-player-name,'
    + '.public-profile-hero h3,.lb-row p.truncate,.inv-name,.sale-skin-name,.shop-finish';
  const attributes = ['title', 'aria-label', 'placeholder', 'alt'];
  const originals = new WeakMap();
  const originalAttributes = new WeakMap();
  const catalogs = new Map();
  const missing = new Set();
  let language = 'uk';
  let messages = Object.create(null);
  let folded = new Map();
  let patterns = [];
  let revision = 0;
  let observer = null;
  const initialTitle = document.title;
  let queued = false;
  const pending = new Set();
  const escapeRegex = text => text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const composedPatterns = new Set(['Наступний сигнал: {0}', 'Наступна точка: {0}', 'Не вдалося {0}.',
    'До кейсів: {0}', 'До бою: {0}', 'До вежі: {0}', 'Скидання через {0}', 'Оновлення через {0}',
    'Твоя наступна точка — «{0}». {1}', 'Фаза: {0}',
    'Твоя наступна точка — «{0}». Збирай вузли та залишай слід у своєму профілі.']);

  function matchCase(source, translated) {
    if (source === source.toLocaleUpperCase('uk')) return translated.toLocaleUpperCase(language);
    if (source[0] === source[0]?.toLocaleLowerCase('uk')) return translated[0]?.toLocaleLowerCase(language) + translated.slice(1);
    return translated;
  }

  function compile(catalog) {
    messages = Object.assign(Object.create(null), catalog);
    folded = new Map();
    patterns = [];
    for (const [source, target] of Object.entries(messages)) {
      if (typeof target !== 'string' || !target.trim()) continue;
      if (/\{\d+\}/.test(source)) {
        const keys = [];
        let cursor = 0;
        let expression = '^';
        for (const placeholder of source.matchAll(/\{(\d+)\}/g)) {
          expression += escapeRegex(source.slice(cursor, placeholder.index)) + '(.{0,512}?)';
          keys.push(placeholder[1]);
          cursor = placeholder.index + placeholder[0].length;
        }
        expression += escapeRegex(source.slice(cursor)) + '$';
        patterns.push({ source, target, keys, regex: new RegExp(expression, 'iu'),
          specificity: source.replace(/\{\d+\}/g, '').length });
      } else folded.set(source.toLocaleLowerCase('uk'), target);
    }
    patterns.sort((a, b) => b.specificity - a.specificity);
  }

  function translate(value, depth = 0) {
    const raw = String(value ?? '');
    if (language === 'uk' || !hasUkrainian(raw)) return raw;
    const source = normalize(raw);
    let result = messages[source];
    if (result === undefined) {
      const insensitive = folded.get(source.toLocaleLowerCase('uk'));
      if (insensitive !== undefined) result = matchCase(source, insensitive);
    }
    if (result === undefined) {
      for (const pattern of patterns) {
        const match = pattern.regex.exec(source);
        if (!match) continue;
        // Short count/unit patterns must not swallow untranslated UI sentences.
        if (pattern.source.startsWith('{0}') && pattern.specificity < 25 && match.slice(1).some(hasUkrainian)) continue;
        const args = Object.fromEntries(pattern.keys.map((key, index) => [key, match[index + 1]]));
        result = pattern.target.replace(/\{(\d+)\}/g, (_, key) =>
          depth < 3 && composedPatterns.has(pattern.source) ? translate(args[key] ?? '', depth + 1) : args[key] ?? '');
        break;
      }
    }
    if (result === undefined && depth < 3 && source.includes(' · ')) {
      const parts = source.split(' · ');
      const localized = parts.map(part => translate(part, depth + 1));
      if (localized.some((part, index) => part !== parts[index])) result = localized.join(' · ');
    }
    if (result === undefined && depth < 3) {
      const decorated = /^([·•:.\s]*)(.+?)([·•:.\s]*)$/u.exec(source);
      if (decorated && decorated[2] !== source) {
        const inner = translate(decorated[2], depth + 1);
        if (inner !== decorated[2]) result = decorated[1] + inner + decorated[3];
      }
    }
    if (result === undefined) {
      if (missing.size < 1500) missing.add(source);
      return raw;
    }
    // Preserve boundary whitespace around inline elements and icons.
    return raw.slice(0, raw.length - raw.trimStart().length) + result + raw.slice(raw.trimEnd().length);
  }

  function skip(element) {
    return !element || Boolean(element.closest?.(ignored));
  }

  function textNode(node) {
    if (!node || node.nodeType !== 3 || skip(node.parentElement)) return;
    const text = node.nodeValue || '';
    const saved = originals.get(node);
    // An observer echo must not turn our translated output into new source text.
    if (saved && text === saved.output && saved.language === language) return;
    const source = saved && text === saved.output ? saved.source : text;
    if (!hasUkrainian(source) && !saved) return;
    const output = translate(source);
    originals.set(node, { source, output, language });
    if (output !== text) node.nodeValue = output;
  }

  function elementAttributes(element) {
    if (skip(element) || !element.getAttribute) return;
    let saved = originalAttributes.get(element);
    if (!saved) { saved = new Map(); originalAttributes.set(element, saved); }
    for (const name of attributes) {
      const value = element.getAttribute(name);
      if (value === null) continue;
      const old = saved.get(name);
      if (old && value === old.output && old.language === language) continue;
      const source = old && value === old.output ? old.source : value;
      if (!hasUkrainian(source) && !old) continue;
      const output = translate(source);
      saved.set(name, { source, output, language });
      if (output !== value) element.setAttribute(name, output);
    }
  }

  function apply(root) {
    if (!root) return;
    if (root.nodeType === 3) { textNode(root); return; }
    if (root.nodeType !== 1 || skip(root)) return;
    elementAttributes(root);
    // One walk per added subtree, not a document-wide rescan per mutation.
    const walker = document.createTreeWalker(root, 5, {
      acceptNode(node) { return node.nodeType === 1 && skip(node) ? 2 : 1; }
    });
    let node;
    while ((node = walker.nextNode())) {
      if (node.nodeType === 3) textNode(node);
      else elementAttributes(node);
    }
  }

  function sourceText(node) {
    if (!node) return '';
    if (node.nodeType === 3) {
      const saved = originals.get(node);
      return saved && node.nodeValue === saved.output ? saved.source : node.nodeValue || '';
    }
    return [...(node.childNodes || [])].map(sourceText).join('');
  }

  function sourceHtml(element) {
    const clone = element.cloneNode(true);
    const restore = (original, copy) => {
      if (original.nodeType === 3) copy.nodeValue = sourceText(original);
      else {
        for (const [name, saved] of originalAttributes.get(original) || []) {
          if (original.getAttribute(name) === saved.output) copy.setAttribute(name, saved.source);
        }
        [...original.childNodes].forEach((child, index) => restore(child, copy.childNodes[index]));
      }
    };
    restore(element, clone);
    return clone.innerHTML;
  }

  function enqueue(node) {
    if (!node || !node.isConnected || (node.nodeType === 3 && !hasUkrainian(node.nodeValue || '') && !originals.has(node))) return;
    pending.add(node);
    if (queued) return;
    queued = true;
    queueMicrotask(() => {
      queued = false;
      const nodes = new Set(pending);
      pending.clear();
      for (const root of nodes) {
        if (!root.isConnected) continue;
        let covered = false;
        for (let parent = root.parentNode; parent; parent = parent.parentNode) {
          if (nodes.has(parent)) { covered = true; break; }
        }
        if (covered) continue;
        apply(root);
      }
    });
  }

  function syncControls() {
    document.querySelectorAll('[data-language-select]').forEach(select => { select.value = language; });
    document.documentElement.lang = language;
  }

  function languageControl() {
    const select = document.createElement('select');
    select.dataset.languageSelect = '';
    select.dataset.i18nIgnore = '';
    select.setAttribute('aria-label', 'Language / Мова');
    for (const [code, name] of Object.entries(LANGUAGES)) {
      const option = document.createElement('option');
      option.value = code;
      option.textContent = name;
      option.lang = code;
      select.appendChild(option);
    }
    select.value = language;
    select.addEventListener('change', () => { void setLanguage(select.value); });
    return select;
  }

  function installControls() {
    const settings = document.querySelector('#accountModal .settings-dialog-content');
    if (settings && !document.getElementById('languagePanel')) {
      const panel = document.createElement('section');
      panel.id = 'languagePanel';
      panel.className = 'language-panel';
      const label = document.createElement('label');
      label.htmlFor = 'languageSelect';
      label.textContent = 'Мова інтерфейсу';
      const select = languageControl();
      select.id = 'languageSelect';
      const description = document.createElement('p');
      description.textContent = 'Мова сайту й Android. Ігрові дані не змінюються.';
      const status = document.createElement('p');
      status.id = 'languageStatus';
      status.setAttribute('role', 'status');
      status.setAttribute('aria-live', 'polite');
      panel.append(label, select, description, status);
      settings.prepend(panel);
    }
    const risk = document.querySelector('#riskNotice .p-6');
    const standalone = !settings ? document.querySelector('main') : null;
    const target = risk || standalone;
    if (target && !target.querySelector('.language-quick')) {
      const label = document.createElement('label');
      label.className = 'language-quick';
      const caption = document.createElement('span');
      caption.textContent = 'Language';
      label.append(caption, languageControl());
      target.prepend(label);
    }
  }

  async function loadCatalog(code) {
    if (code === 'uk') return Object.create(null);
    if (!catalogs.has(code)) {
      const release = window.POTUZHNO_RELEASE || {};
      const token = release.buildId || document.currentScript?.src?.split('?')[1] || '7.9.0-contracts.3';
      const promise = fetch(`/js/locales/${code}.json?v=${encodeURIComponent(token)}`, { credentials: 'omit' })
        .then(response => { if (!response.ok) throw new Error('Language file unavailable'); return response.json(); })
        .then(data => {
          if (!data || typeof data !== 'object' || Array.isArray(data)
              || !Object.values(data).every(value => typeof value === 'string')) throw new Error('Invalid language file');
          return data;
        });
      catalogs.set(code, promise);
      promise.catch(() => catalogs.delete(code));
    }
    return catalogs.get(code);
  }

  async function setLanguage(code, { persist = true } = {}) {
    if (!Object.hasOwn(LANGUAGES, code)) return false;
    const request = ++revision;
    let catalog;
    try { catalog = await loadCatalog(code); }
    catch {
      if (request === revision) {
        syncControls();
        const status = document.getElementById('languageStatus');
        if (status) status.textContent = translate('Не вдалося завантажити мову. Спробуй ще раз.');
      }
      return false;
    }
    if (request !== revision) return false;
    const panel = document.querySelector('.settings-dialog-content');
    const scrollTop = panel?.scrollTop;
    const previous = language;
    language = code;
    missing.clear();
    compile(catalog);
    let stored = true;
    if (persist) { try { localStorage.setItem(STORAGE_KEY, code); } catch { stored = false; } }
    syncControls();
    if (language !== 'uk' || previous !== language) apply(document.body);
    if (!document.getElementById('accountModal')) document.title = translate(initialTitle);
    if (panel && Number.isFinite(scrollTop)) panel.scrollTop = scrollTop;
    const status = document.getElementById('languageStatus');
    if (status) {
      status.textContent = '';
      status.textContent = translate(stored ? 'Мову збережено на цьому пристрої.' : 'Мова діє в цьому сеансі: сховище пристрою недоступне.');
    }
    window.dispatchEvent(new CustomEvent('potuzhno:languagechange', { detail: { language } }));
    return true;
  }

  function start() {
    installControls();
    syncControls();
    if (language !== 'uk') apply(document.body);
    if (typeof MutationObserver === 'function' && document.body) {
      observer = new MutationObserver(records => {
        if (language === 'uk') return;
        for (const record of records) {
          if (record.type === 'attributes') enqueue(record.target);
          else if (record.type === 'characterData') {
            const saved = originals.get(record.target);
            if (!saved || record.target.nodeValue !== saved.output) enqueue(record.target);
          } else record.addedNodes.forEach(enqueue);
        }
      });
      observer.observe(document.body, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: attributes });
    }
  }

  let saved = 'uk';
  try { saved = localStorage.getItem(STORAGE_KEY) || 'uk'; } catch {}
  if (!Object.hasOwn(LANGUAGES, saved)) saved = 'uk';
  const ready = setLanguage(saved, { persist: false });
  window.PotuzhnoI18n = Object.freeze({
    languages: LANGUAGES, storageKey: STORAGE_KEY, translate, setLanguage, apply, sourceText, sourceHtml, ready,
    get language() { return language; },
    getMissingMessages: () => [...missing].sort()
  });
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start, { once: true });
  else start();
})();
