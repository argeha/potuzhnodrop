/* Website-only AdSense. Google CMP owns advertising choices; the simulator
 * notice is only a separate UX prerequisite, never advertising consent. */
(() => {
  'use strict';
  const sourceNonce = document.currentScript?.nonce || '';
  const root = document.documentElement;
  const native = window.PotuzhnoMobile?.isNative || window.Capacitor?.isNativePlatform?.()
    || /\bwv\b|WebView/i.test(navigator.userAgent || '');
  if (location.protocol !== 'https:' || location.hostname !== 'potuzhnodrop.com'
      || root.dataset.webAds !== 'enabled' || native || window.top !== window.self) return;

  const viewport = window.matchMedia('(min-width: 1680px) and (min-height: 800px) and (hover: hover) and (pointer: fine)');
  const privacyRequested = new URLSearchParams(location.search).get('adprivacy') === '1';
  let scriptStarted = false;
  let consentKnown = false;
  let failed = false;
  let privacyOpened = false;
  const initialized = new Set();
  const unavailable = new Set();
  const gameReady = () => {
    try { return localStorage.getItem('potuzhno_v5_notice') === 'accepted'; }
    catch { return false; }
  };

  function contentReady() {
    // Only populated catalogues, never personal/service screens, a running
    // battle, or controls behind an open dialog. No private game state read.
    if (document.querySelector('.modal-backdrop:not(.hidden), #riskNotice:not(.hidden)')) return false;
    const page = document.body?.dataset.page;
    if (page === 'case') return Boolean(document.querySelector('#casesCatalogGrid .case-catalog-card'));
    if (page === 'casebattle') {
      const lobby = document.getElementById('cbLobby');
      return Boolean(lobby && !lobby.classList.contains('hidden') && document.querySelector('#cbCatalog article'));
    }
    return false;
  }

  function hideSlots() {
    root.classList.remove('web-ads-enabled');
    for (const id of ['webAdLeft', 'webAdRight']) {
      const rail = document.getElementById(id);
      if (rail) rail.hidden = true;
    }
  }

  function renderSlots() {
    if (!consentKnown || failed || !viewport.matches || document.hidden || !gameReady() || !contentReady()) { hideSlots(); return; }
    root.classList.add('web-ads-enabled');
    for (const id of ['webAdLeft', 'webAdRight']) {
      const rail = document.getElementById(id);
      const content = document.getElementById(`${id}Content`);
      if (!rail || !content) continue;
      if (unavailable.has(id)) { rail.hidden = true; continue; }
      rail.hidden = false;
      // Restore an existing unit after navigation without requesting another ad.
      if (initialized.has(id)) continue;
      const unit = document.createElement('ins');
      unit.className = 'adsbygoogle side-ad-unit';
      unit.style.cssText = 'display:block;width:160px;height:600px';
      unit.setAttribute('data-ad-client', 'ca-pub-5100179483730394');
      unit.setAttribute('data-ad-slot', '5915118680');
      // Fixed dimensions are the documented responsive-unit modification.
      // Do not restore auto/full-width flags: these are desktop side rails.
      content.appendChild(unit);
      if (unit.getBoundingClientRect().width !== 160) {
        unit.remove();
        rail.hidden = true;
        continue;
      }
      initialized.add(id);
      const observer = new MutationObserver(() => {
        if (unit.getAttribute('data-ad-status') === 'unfilled') {
          rail.hidden = true;
          unavailable.add(id);
          observer.disconnect();
        }
      });
      observer.observe(unit, { attributes: true, attributeFilter: ['data-ad-status'] });
      try { (window.adsbygoogle = window.adsbygoogle || []).push({}); }
      catch {
        rail.hidden = true;
        unavailable.add(id);
        observer.disconnect();
      }
    }
  }

  function openPrivacy() {
    if (typeof window.googlefc?.showRevocationMessage !== 'function') return;
    // Google documents callbackQueue as the supported API invocation path.
    window.googlefc.callbackQueue.push(() => window.googlefc.showRevocationMessage());
  }

  function start() {
    if (scriptStarted || failed || document.hidden || (!privacyRequested && (!viewport.matches || !gameReady() || !contentReady()))) return;
    scriptStarted = true;
    const googlefc = window.googlefc = window.googlefc || {};
    googlefc.callbackQueue = googlefc.callbackQueue || [];
    googlefc.callbackQueue.push({ CONSENT_API_READY: () => {
      const button = document.getElementById('adPrivacyButton');
      if (button && typeof googlefc.showRevocationMessage === 'function') {
        button.hidden = false;
        button.addEventListener('click', openPrivacy);
      }
      if (privacyRequested && !privacyOpened) {
        privacyOpened = true;
        openPrivacy();
      }
    } });
    googlefc.callbackQueue.push({ CONSENT_DATA_READY: () => {
      // A decision is known, not necessarily "accepted". AdSense interprets
      // the real TCF/GPP signals, including refusal; we never fabricate consent.
      consentKnown = true;
      renderSlots();
    } });
    const script = document.createElement('script');
    script.async = true;
    script.crossOrigin = 'anonymous';
    if (sourceNonce) script.nonce = sourceNonce;
    script.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-5100179483730394';
    script.onerror = () => {
      failed = true;
      hideSlots();
      for (const id of ['webAdLeft', 'webAdRight', 'adPrivacyButton']) {
        const element = document.getElementById(id);
        if (element) element.hidden = true;
      }
      // No retry loop or dependency on advertising for the game to work.
    };
    document.head.appendChild(script);
  }

  function update() { start(); renderSlots(); }
  function watchContent() {
    // Observe only catalogue additions, lobby visibility and dialog visibility.
    // Avoid observing the live feed, wheel frames or the entire document tree.
    const observer = new MutationObserver(update);
    for (const id of ['cbLobby', 'cbCatalog', 'casesCatalogGrid']) {
      const element = document.getElementById(id);
      if (element) observer.observe(element, id === 'cbLobby'
        ? { attributes: true, attributeFilter: ['class'] } : { childList: true });
    }
    for (const dialog of document.querySelectorAll('.modal-backdrop, #riskNotice')) {
      observer.observe(dialog, { attributes: true, attributeFilter: ['class'] });
    }
    update();
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watchContent, { once: true });
  else watchContent();
  viewport.addEventListener('change', update);
  document.addEventListener('visibilitychange', update);
  window.addEventListener('potuzhno:simulator-ready', update);
  window.addEventListener('hashchange', update);
  window.addEventListener('potuzhno:modalchange', update);
  // No interval, ad refresh or automatic reward credit.
})();
