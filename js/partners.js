/* Appended to the main bundle. No polling, local coin minting or admin access. */
(() => {
  const el = id => document.getElementById(id), esc = value => escapeHtml(String(value ?? ''));
  const t = value => window.PotuzhnoI18n?.translate(value) || value;
  const KEY = 'potuzhno_partner_source_v1', BROWSER = 'potuzhno_partner_browser_v1', PENDING = 'potuzhno_partner_claim_v1';
  let source = null, busy = false, loading = false, previewTimer = null, autoFilledCode = '', lastAt = 0, lastAttempt = 0, owner = '', data = null, generation = 0, initialized = false;
  try { source = JSON.parse(localStorage.getItem(KEY) || 'null'); } catch {}
  const messages = {
    partner_auth: 'Увійди через Steam, щоб отримати бонус.', partner_steam_required: 'Увійди через Steam, щоб отримати бонус.',
    partner_request: 'Перевір код і повтори спробу.', partner_unavailable: 'Код недоступний: пауза, строк або ліміт.',
    partner_used: 'Партнерський бонус уже отримано цим акаунтом.', partner_new_only: 'Код доступний лише новим Steam-профілям гри протягом 7 днів після створення.',
    partner_self: 'Власний партнерський код не можна активувати.', partner_source_locked: 'До твого акаунта вже прив’язаний інший партнер.',
    partner_revision: 'Прогрес змінився. Онови збереження перед повторною спробою.', partner_round_active: 'Спочатку заверши поточний раунд.',
    partner_blocked: 'Профіль заблоковано.', partner_balance: 'Досягнуто ліміту балансу.', partner_profile_size: 'Збереження завелике.'
  };
  const identity = () => hasSteamIdentity() ? { identity: 'steam' } : isCloudProfile(account?.cloud) ? { identity: 'cloud', accountId: account.cloud.id, recoveryCode: account.cloud.recoveryCode } : {};
  const identityKey = () => hasSteamIdentity() ? String(currentUser?.steamId || account?.steamId || '') : String(account?.cloud?.id || '');
  const inputCode = () => (el('partnerCodeInput')?.value || '').trim().toUpperCase();
  const claimed = () => Boolean(data?.claimed && inputCode() && data.code === inputCode());
  function renderClaimButton() {
    el('partnerClaim').disabled = busy || loading || claimed();
    el('partnerClaim').textContent = t(busy ? 'Підтверджуємо…' : claimed() ? 'Бонус отримано' : 'Отримати бонус');
  }
  function note(value, error = false) { el('partnerStatus').textContent = t(value); el('partnerStatus').classList.toggle('is-error', error); }
  async function api(action, extra = {}) {
    return requestJson('/api/partners', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...identity(), action, browserId: source?.browserId, token: source?.token, code: inputCode(), days: Number(el('partnerDays')?.value || 30), ...extra }) }, 15000);
  }
  function render() {
    el('partnerDashboard').classList.toggle('hidden', !data?.campaigns?.length);
    renderClaimButton();
    const c = data?.campaign?.code === inputCode() ? data.campaign : null;
    el('partnerOffer').textContent = c ? `+${formatCredits(c.reward)} · ${t(c.kind === 'promo' ? 'Для всіх гравців' : 'Лише для нових Steam-профілів гри до 7 днів')}` : '';
    el('partnerCampaigns').innerHTML = (data?.campaigns || []).map(c => {
      const link = `https://potuzhnodrop.com/?ref=${encodeURIComponent(c.code.toLowerCase())}`;
      return `<article class="partner-campaign"><div class="partner-heading"><strong data-i18n-ignore>${esc(c.name)}</strong><span class="partner-badge">${esc(t(c.enabled ? 'Активний' : 'На паузі'))}</span></div><div class="partner-links"><label>${esc(t('Посилання'))}<input readonly value="${esc(link)}" data-i18n-ignore aria-label="${esc(t('Посилання'))}"></label><button type="button" data-partner-copy="${esc(link)}">${esc(t('Копіювати посилання'))}</button><label>${esc(t('Код партнера'))}<input readonly value="${esc(c.code)}" data-i18n-ignore aria-label="${esc(t('Код партнера'))}"></label><button type="button" data-partner-copy="${esc(c.code)}">${esc(t('Копіювати код'))}</button></div><div class="partner-metrics">${(c.kind === 'promo' ? [['Активації коду', c.stats.activations], ['Видано PC', c.stats.issued]] : [
        ['Переходи', c.stats.visits], ['Браузери ≈', c.stats.uniqueBrowsers], ['Нові акаунти', c.stats.accounts], ['Активації коду', c.stats.activations], ['Видано PC', c.stats.issued], ['Досягли LVL 3', c.stats.level3]
      ]).map(([label, n]) => `<div><span>${esc(t(label))}</span><strong data-i18n-ignore>${esc(Number(n).toLocaleString())}</strong></div>`).join('')}</div><p class="partner-note" data-i18n-ignore>+${esc(formatCredits(c.reward))}</p></article>`;
    }).join('');
  }
  async function refresh(force = false) {
    if (!initialized || busy || loading || !identityKey() || (!force && (currentPage !== 'profile' || getProfileTab() !== 'bonuses' || Date.now() - lastAttempt < 30000))) return;
    if (hasSteamIdentity() && !hasReadySteamAccount()) return;
    lastAttempt = Date.now();
    loading = true; const request = generation, key = identityKey(), code = el('partnerCodeInput').value;
    renderClaimButton();
    el('partnerRefresh').disabled = true;
    el('partnerDays').disabled = true;
    try {
      const result = await api('status');
      if (generation !== request || identityKey() !== key || code !== el('partnerCodeInput').value) return;
      data = result;
      if (autoFilledCode === inputCode() && result.campaigns?.length) {
        el('partnerCodeInput').value = ''; autoFilledCode = ''; data = { ...result, code: '', campaign: null, claimed: false, pending: false };
      }
      lastAt = Date.now(); render();
      note(data.pending ? 'Нарахування очікує підтвердження. Повтори отримання з тим самим кодом.' : data.claimed ? 'Цей код уже активовано цим акаунтом.' : '');
    } catch (e) { if (generation === request) note(messages[e.code] || 'Не вдалося завантажити дані. Спробуй ще.', true); }
    finally { loading = false; renderClaimButton(); el('partnerRefresh').disabled = false; el('partnerDays').disabled = false; if (generation === request && code !== el('partnerCodeInput').value) void refresh(true); else onProfile(); }
  }
  async function claim(event) {
    event.preventDefault(); if (busy || loading) return;
    if (!hasSteamIdentity()) return note(messages.partner_auth, true);
    if (!el('partnerCodeForm').reportValidity()) return;
    const key = identityKey(), code = el('partnerCodeInput').value.trim().toUpperCase();
    if (pendingWager || isRolling || isCaseOpening || isFreeCaseOpening || battleInProgress || royaleInProgress || royaleLiveTicket || battleListing) return note('Спочатку заверши поточний раунд.', true);
    busy = true; render(); let hold = '';
    try {
      let pending = null; try { pending = JSON.parse(localStorage.getItem(PENDING) || 'null'); } catch {}
      const start = Date.now();
      while (steamAccountAutoSyncInFlight || cloudAutoSyncInFlight || steamAccountRemoteRefreshInFlight || progressManualSaveInFlight) {
        if (Date.now() - start > 8000) throw new Error('save');
        await new Promise(resolve => setTimeout(resolve, 100));
      }
      if (steamAccountBootstrapPromise) await steamAccountBootstrapPromise;
      if (!hasReadySteamAccount()) throw new Error('save');
      if (steamAccountAutoSyncTimer) clearTimeout(steamAccountAutoSyncTimer);
      if (pending?.accountId !== key || pending?.code !== code) {
        if (!await saveSteamAccount({ silent: true })) throw new Error('save');
      }
      if (pendingWager || isRolling || isCaseOpening || isFreeCaseOpening || battleInProgress || royaleInProgress || royaleLiveTicket || battleListing || identityKey() !== key) throw Object.assign(new Error('round'), { code: 'partner_round_active' });
      hold = beginPendingWager({ balance: 0 });
      localStorage.setItem(PENDING, JSON.stringify({ accountId: key, code }));
      const result = await api('claim', { code, revision: Number(account.steamAccount.revision) });
      if (identityKey() !== key) return;
      applyPortableSave(result.profile.payload, { skipCloudAutoSync: true, skipSteamAutoSync: true });
      setSteamAccountMeta(key, result.profile);
      steamAccountAutoSyncDirty = false; cloudAutoSyncDirty = false;
      saveState({ skipCloudAutoSync: true, skipSteamAutoSync: true });
      localStorage.removeItem(PENDING); data = { ...data, code, claimed: true };
      note('Бонус зараховано. Баланс збережено на сервері.');
    } catch (e) {
      note(messages[e.code] || 'Не вдалося підтвердити нарахування. Повтори отримання з тим самим кодом.', true);
      // A receipt can already exist after an interrupted response. Load before
      // releasing the hold so a subsequent local save cannot overwrite credit.
      if (hold && identityKey() === key) await loadSteamAccount({ silent: true }).catch(() => {});
    } finally { if (hold) completePendingWager(hold); busy = false; render(); }
  }
  async function capture() {
    const ref = new URLSearchParams(location.search).get('ref');
    if (!/^[a-z][a-z0-9_-]{2,23}$/i.test(String(ref || ''))) return; // numeric friend IDs are intentionally untouched
    try {
      let browser = null; try { browser = JSON.parse(localStorage.getItem(BROWSER) || 'null'); } catch {}
      if (!browser?.id || browser.expiresAt <= Date.now()) { browser = { id: makeUuid(), expiresAt: Date.now() + 30 * 86400000 }; localStorage.setItem(BROWSER, JSON.stringify(browser)); }
      const browserId = browser.id;
      const result = await api('visit', { code: ref, browserId });
      if (result.campaign.kind !== 'promo') { source = result; localStorage.setItem(KEY, JSON.stringify(source)); }
      el('partnerCodeInput').value = ref.toUpperCase();
      autoFilledCode = result.campaign.kind === 'promo' ? '' : inputCode();
      if (identityKey()) void refresh(true);
    } catch { note('Код недоступний: пауза, строк або ліміт.', true); }
  }
  function onProfile() {
    if (!initialized) return;
    const key = identityKey();
    if (owner !== key) { owner = key; generation++; data = null; lastAt = 0; lastAttempt = 0; render(); if (!key) note('Увійди через Steam, щоб отримати бонус.'); }
    if (source && key && !data && Date.now() - lastAttempt > 10000) void refresh(true);
    void refresh();
  }
  function open() { closeModal('topupModal'); showPage('profile'); setProfileTab('bonuses'); el('partnerCodeInput').focus({ preventScroll: true }); }
  function start() {
    if (initialized) return; initialized = true;
    if (source?.expiresAt <= Date.now()) { source = null; localStorage.removeItem(KEY); }
    el('partnerCodeForm').addEventListener('submit', claim);
    el('partnerCodeInput').addEventListener('input', () => { autoFilledCode = ''; clearTimeout(previewTimer); renderClaimButton(); if (data?.campaign?.code !== inputCode()) el('partnerOffer').textContent = ''; note(''); previewTimer = setTimeout(() => refresh(true), 450); });
    el('partnerRefresh').addEventListener('click', () => refresh(true)); el('partnerDays').addEventListener('change', () => refresh(true));
    el('partnerCampaigns').addEventListener('click', async event => {
      const button = event.target.closest('[data-partner-copy]'); if (!button) return;
      try { await navigator.clipboard.writeText(button.dataset.partnerCopy); note('Скопійовано.'); }
      catch { note('Виділи й скопіюй посилання або код вручну.', true); }
    });
    const button = document.createElement('button'); button.type = 'button'; button.className = 'partner-topup'; button.textContent = t('Активувати промокод'); button.addEventListener('click', open);
    el('topupModal')?.querySelector('.space-y-2')?.append(button);
    note('Увійди через Steam, щоб отримати бонус.'); void capture().then(onProfile); onProfile();
  }
  window.PotuzhnoPartners = { onProfile, refresh, open };
  window.addEventListener('DOMContentLoaded', start);
  window.addEventListener('potuzhno:languagechange', () => { if (initialized) render(); });
})();
