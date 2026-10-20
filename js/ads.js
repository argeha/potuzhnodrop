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
  const gameReady = () => {
    try { return localStorage.getItem('potuzhno_v5_notice') === 'accepted'; }
    catch { return false; }
  };

  function renderSlots() {
    if (!consentKnown || failed || !viewport.matches || document.hidden || !gameReady()) return;
    root.classList.add('web-ads-enabled');
    for (const id of ['webAdLeft', 'webAdRight']) {
      if (initialized.has(id)) continue;
      const rail = document.getElementById(id);
      const content = document.getElementById(`${id}Content`);
      if (!rail || !content) continue;
      rail.hidden = false;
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
          observer.disconnect();
        }
      });
      observer.observe(unit, { attributes: true, attributeFilter: ['data-ad-status'] });
      try { (window.adsbygoogle = window.adsbygoogle || []).push({}); }
      catch {
        rail.hidden = true;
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
    if (scriptStarted || failed || document.hidden || (!privacyRequested && (!viewport.matches || !gameReady()))) return;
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
      for (const id of ['webAdLeft', 'webAdRight', 'adPrivacyButton']) {
        const element = document.getElementById(id);
        if (element) element.hidden = true;
      }
      // No retry loop or dependency on advertising for the game to work.
    };
    document.head.appendChild(script);
  }

  function update() { start(); renderSlots(); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', update, { once: true });
  else update();
  viewport.addEventListener('change', update);
  document.addEventListener('visibilitychange', update);
  window.addEventListener('potuzhno:simulator-ready', update);
  // No hash/navigation listener, interval, refresh or automatic reward credit.
})();
