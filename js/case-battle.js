/* Appended to app.js by build-assets; uses the existing save, language and
 * image systems. All gameplay authority and inventory settlement is remote. */
(() => {
  const KEY = 'potuzhno_case_battle_pending_v1', MAX = 50;
  let pending = null;
  try { pending = JSON.parse(localStorage.getItem(KEY) || 'null'); } catch {}
  const state = { catalog: [], basket: [], rooms: [], room: null, busy: false, polling: false, timer: null, signature: '', catalogSignature: '', clockOffset: 0, pending,
    request: 0, initialized: false, error: '', identityKey: '', lobby: true };
  const el = id => document.getElementById(id);
  const esc = value => escapeHtml(String(value ?? ''));
  const t = value => window.PotuzhnoI18n?.translate(value) || value;
  const credits = value => formatCredits(Number(value) || 0);
  const active = () => Boolean(state.pending || gameState?.caseBattleTicket);
  function identity() {
    if (hasSteamIdentity()) return { identity: 'steam' };
    if (isCloudProfile(account?.cloud)) return { identity: 'cloud', accountId: account.cloud.id, recoveryCode: account.cloud.recoveryCode };
    return {};
  }
  function revision() { return hasSteamIdentity() ? Number(account?.steamAccount?.revision || 0) : Number(account?.cloud?.revision || 0); }
  function savePending(value) {
    state.pending = value;
    if (value) localStorage.setItem(KEY, JSON.stringify(value)); else localStorage.removeItem(KEY);
  }
  function ensureHold() {
    if (!active()) return;
    if (!pendingWager) {
      const wagerId = beginPendingWager({ balance: 0 });
      if (state.pending) savePending({ ...state.pending, wagerId });
      else savePending({ ...gameState.caseBattleTicket, wagerId, confirmed: true });
    }
    showActiveBanner();
  }
  function releaseHold() {
    if (state.pending?.wagerId) completePendingWager(state.pending.wagerId);
    savePending(null);
    showActiveBanner();
  }
  function showActiveBanner() {
    let banner = el('cbActiveBanner');
    if (!banner) {
      banner = document.createElement('div'); banner.id = 'cbActiveBanner'; banner.className = 'cb-active-banner hidden';
      banner.innerHTML = '<span>Твій Case Battle активний. Інші ігрові дії призупинено.</span><button type="button">Повернутися до бою</button>';
      banner.querySelector('button').addEventListener('click', () => showPage('casebattle'));
      document.querySelector('main')?.prepend(banner);
    }
    banner.classList.toggle('hidden', !active() || currentPage === 'casebattle');
  }
  function adopt(profile) {
    if (!profile) return;
    applyPortableSave(profile.payload, { skipCloudAutoSync: true, skipSteamAutoSync: true });
    if (profile.accountType === 'steam') setSteamAccountMeta(String(currentUser?.steamId || account?.steamId), profile);
    else if (account?.cloud) { account.cloud.revision = profile.revision; account.cloud.updatedAt = profile.updatedAt; }
    cloudAutoSyncDirty = false; steamAccountAutoSyncDirty = false;
    saveState({ skipCloudAutoSync: true, skipSteamAutoSync: true });
  }
  async function api(action, extra = {}) {
    const ticket = state.pending || gameState?.caseBattleTicket;
    return requestJson('/api/case-battle', { method: 'POST', credentials: 'same-origin', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...identity(), action, ticketId: ticket?.ticketId || '', roomId: ticket?.roomId || state.room?.id || '', revision: revision(), ...extra }) }, 15000);
  }
  function accept(data, { leaving = false } = {}) {
    state.clockOffset = Number(data.serverNow || Date.now()) - Date.now();
    if (data.profile) adopt(data.profile);
    if (data.rooms) state.rooms = data.rooms;
    if (data.room) state.room = data.room;
    if (data.lock) {
      savePending({ ...state.pending, ...data.lock, confirmed: true });
      ensureHold(); state.lobby = false;
    } else if ((leaving || ['cancelled', 'rejected'].includes(data.operationStatus) || data.room?.status === 'settled' || data.room?.status === 'cancelled') && active()) {
      if (gameState) gameState.caseBattleTicket = null;
      releaseHold();
      if (leaving || data.room?.status === 'cancelled') { state.room = null; state.lobby = true; }
      saveState({ skipCloudAutoSync: true, skipSteamAutoSync: true });
    }
    state.error = '';
    render();
  }
  async function refresh() {
    if (state.polling || state.busy || document.hidden || (currentPage !== 'casebattle' && !active())) return;
    state.polling = true;
    const request = state.request;
    try {
      const data = await api('list');
      if (request === state.request && !state.busy) accept(data);
    } catch (e) { state.error = e.message || 'З’єднання втрачено. Перевіряємо участь на сервері…'; status(); }
    finally { state.polling = false; }
  }
  async function loadCatalog() {
    try { const data = await api('catalog'); state.catalog = data.cases || []; renderCatalog(); renderBasket(); }
    catch (e) { el('cbCatalog').innerHTML = `<p>${esc(e.message)} <button type="button" data-cb-action="reload-catalog">Спробувати ще</button></p>`; }
  }
  const basketCost = () => roundPc(state.basket.reduce((sum, id) => sum + Number(state.catalog.find(c => c.id === id)?.cost || 0), 0));
  function status() {
    const node = el('cbStatus'); if (!node) return;
    node.textContent = state.error || (state.busy ? 'Підтверджуємо дію на сервері…' : state.pending && !state.pending.confirmed ? 'Перевіряємо участь на сервері. Не закривай перевірку до підтвердження.' : '');
    node.classList.toggle('is-error', Boolean(state.error));
    const recovery = el('cbRecovery');
    if (recovery) {
      recovery.classList.toggle('hidden', !active() || Boolean(state.room && !state.lobby));
      recovery.innerHTML = active() ? `<p>Твоя участь залишається на сервері.</p>${state.room ? '<button type="button" class="cb-primary" data-cb-action="resume">Повернутися до бою</button>' : ''}<button type="button" class="cb-secondary" data-cb-action="leave" ${state.busy ? 'disabled' : ''}>Перевірити вихід і повернення внеску</button>` : '';
    }
  }
  function renderCatalog() {
    const root = el('cbCatalog'); if (!root) return;
    const counts = id => state.basket.filter(value => value === id).length;
    const sig = JSON.stringify([state.catalog, state.basket, state.busy, active()]);
    if (sig === state.catalogSignature) return; state.catalogSignature = sig;
    root.innerHTML = state.catalog.length ? state.catalog.map(c => `<article class="cb-case-card"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><h3 data-i18n-ignore>${esc(c.name)}</h3><strong>${credits(c.cost)}</strong><div class="cb-quantity"><button type="button" data-cb-action="remove-case" data-case="${esc(c.id)}" aria-label="${esc(t('Прибрати кейс'))} ${esc(c.name)}" ${!counts(c.id) || active() || state.busy ? 'disabled' : ''}>−</button><span data-i18n-ignore>${counts(c.id)}</span><button type="button" data-cb-action="add-case" data-case="${esc(c.id)}" aria-label="${esc(t('Додати кейс'))} ${esc(c.name)}" ${state.basket.length >= MAX || active() || state.busy ? 'disabled' : ''}>+</button></div><button type="button" class="cb-text-button" data-cb-action="odds" data-case="${esc(c.id)}">Склад і шанси</button></article>`).join('') : '<p>Кейси зараз недоступні. Спробуй оновити пізніше.</p>';
  }
  function renderBasket() {
    const root = el('cbBasket'); if (!root) return;
    root.innerHTML = state.basket.length ? state.basket.map((id, i) => { const c = state.catalog.find(c => c.id === id); return `<div class="cb-basket-row"><span>${i + 1}</span><img src="${esc(c?.image)}" alt=""><b data-i18n-ignore>${esc(c?.name || id)}</b><strong>${credits(c?.cost)}</strong><button type="button" data-cb-action="remove-index" data-index="${i}" aria-label="${esc(t('Прибрати раунд'))} ${i + 1}" ${state.busy || active() ? 'disabled' : ''}>×</button></div>`; }).join('') : '<p>Додай перший кейс ліворуч.</p>';
    el('cbQuote').textContent = credits(basketCost());
    el('cbMobileBasket').textContent = `${t('Кошик кейсів')} · ${state.basket.length} · ${credits(basketCost())} ↓`;
    el('cbBasketCount').textContent = `${state.basket.length} / ${MAX} · ${t('Це порядок раундів бою')}`;
    el('cbCreate').disabled = !state.basket.length || active() || state.busy;
    el('cbCapacity').disabled = active() || state.busy;
  }
  function roomStrip(room) {
    const counts = new Map(); room.cases.forEach(c => counts.set(c.id, (counts.get(c.id) || 0) + 1));
    return [...counts].map(([id, n]) => { const c = room.cases.find(c => c.id === id); return `<span class="cb-room-case" title="${esc(c.name)}"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><b data-i18n-ignore>×${n}</b></span>`; }).join('');
  }
  function renderRooms() {
    const root = el('cbRooms'); if (!root) return;
    root.innerHTML = state.rooms.length ? state.rooms.map(room => `<article class="cb-room-card"><div class="cb-room-head"><b data-i18n-ignore>${esc(room.players[0]?.name || 'Case Battle')}</b><span data-i18n-ignore>${room.players.length}/${room.capacity}</span></div><div class="cb-room-cases">${roomStrip(room)}</div><div class="cb-room-meta"><span>${room.cases.length} · ${t('кейсів')}</span><strong>${credits(room.cost)}</strong></div><button type="button" data-cb-action="view-room" data-room="${esc(room.id)}" class="cb-secondary">${room.canJoin ? 'Переглянути кімнату' : 'Дивитися бій'}</button></article>`).join('') : '<p class="cb-empty">Відкритих кімнат поки немає. Збери набір і створи першу.</p>';
  }
  function renderArena() {
    const room = state.room, root = el('cbArenaContent'); if (!root) return;
    root.dataset.roomId = room?.id || '';
    el('cbArena').classList.toggle('hidden', !room || state.lobby);
    el('cbLobby').classList.toggle('hidden', Boolean(room && !state.lobby));
    if (!room || state.lobby) return;
    const mine = room.players.find(p => p.isMine), winner = room.players.find(p => p.seatId === room.winnerSeatId);
    const heading = room.status === 'settled' ? winner?.isMine ? 'ТВОЯ ПЕРЕМОГА' : 'БІЙ ЗАВЕРШЕНО' : room.status === 'open' ? 'ЗБИРАЄМО ГРАВЦІВ' : room.status === 'countdown' ? 'УСІ НА МІСЦІ' : 'ВІДКРИВАЄМО КЕЙСИ';
    const subtitle = room.status === 'settled' ? `${t('Переможець')}: ${winner?.name || '—'} · ${credits(room.players.reduce((sum, p) => sum + p.total, 0))}` : room.status === 'open' ? `${room.players.length}/${room.capacity} · ${t('Старт лише після заповнення')}` : `${Math.min(room.cases.length, room.revealed + 1)} / ${room.cases.length}`;
    root.innerHTML = `<div class="cb-arena-header"><div><p class="cb-eyebrow">${heading}</p><h2 data-i18n-ignore>${esc(subtitle)}</h2></div><div class="cb-arena-price"><small>Участь для кожного</small><strong>${credits(room.cost)}</strong></div></div><div class="cb-round-track">${room.cases.map((c, i) => `<span class="${i < room.revealed ? 'is-done' : i === room.revealed ? 'is-current' : ''}" title="${esc(c.name)}"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><b data-i18n-ignore>${i + 1}</b></span>`).join('')}</div><p id="cbCountdown" class="cb-countdown" aria-live="off"></p><div class="cb-players" style="--cb-players:${room.capacity}">${Array.from({ length: room.capacity }, (_, i) => {
      const p = room.players[i]; if (!p) return '<article class="cb-player is-empty"><i class="fa-solid fa-user-plus" aria-hidden="true"></i><p>Вільне місце</p></article>';
      const skin = p.drops.at(-1), won = p.seatId === room.winnerSeatId;
      return `<article class="cb-player ${p.isMine ? 'is-you' : ''} ${won ? 'is-winner' : ''}"><header><b data-i18n-ignore>${esc(p.name)}</b><span>${p.isMine ? t('Ти') : won ? t('Переможець') : ''}</span></header><div class="cb-drop ${skin ? 'has-drop' : ''}">${skin ? `<img src="${esc(getSkinImageSrc(skin))}" alt="${esc(skin.name)}" data-skin-name="${esc(skin.name)}" onerror="handleSkinImageError(this)"><span class="cb-wear" data-i18n-ignore>${esc(skin.wear.code)}</span><h3 data-i18n-ignore>${esc(skin.name)}</h3><strong>${credits(skin.price)}</strong>` : '<i class="fa-solid fa-box-open" aria-hidden="true"></i><p>Чекаємо відкриття</p>'}</div><div class="cb-player-total"><span>Сума дропів</span><b>${credits(p.total)}</b></div><ol class="cb-drop-list">${p.drops.map((s, j) => `<li><span data-i18n-ignore>${j + 1}. ${esc(s.name)} · ${esc(s.wear.code)}</span><b>${credits(s.price)}</b></li>`).join('')}</ol></article>`;
    }).join('')}</div>${room.status === 'settled' ? `<div class="cb-result-note">${winner?.isMine ? t('Усі скіни бою вже додано до твого інвентарю.') : mine ? t('Переможець отримує всі дропи. Внесок списано один раз.') : t('Переможець отримує всі дропи.')}${room.tieSeatIds?.length > 1 ? `<p>${t('Однакова сума: жереб проведено лише між лідерами.')}</p>` : ''}</div>` : ''}<div class="cb-arena-actions">${active() ? `<button type="button" class="cb-secondary" data-cb-action="leave" ${state.busy || ['running', 'countdown'].includes(room.status) ? 'disabled' : ''}>Вийти й повернути внесок</button>` : room.canJoin && !mine ? `<button type="button" class="cb-primary" data-cb-action="join" ${state.busy ? 'disabled' : ''}>${t('Приєднатися за')} ${credits(room.cost)}</button>` : '<button type="button" class="cb-primary" data-cb-action="lobby">Зібрати новий бій</button>'}<button type="button" class="cb-secondary" data-cb-action="share">Посилання на кімнату</button></div><details class="cb-proof"><summary>Серверна перевірка результату</summary><p>SHA-256 seed до старту</p><code>${esc(room.seedHash)}</code>${room.seed ? `<p>Seed після завершення</p><code>${esc(room.seed)}</code><p>HMAC-SHA256: roomId:seatId:round:skin / wear. Жереб: roomId:tie. Перші 32 біти / 2³².</p>` : '<p>Seed буде розкрито після останнього раунду.</p>'}<code>${esc(room.id)}</code></details>`;
    updateCountdown();
  }
  function updateCountdown() {
    const room = state.room, node = el('cbCountdown'); if (!node || !room) return;
    const now = Date.now() + state.clockOffset;
    node.textContent = room.status === 'countdown' ? `${t('Старт через')} ${Math.max(0, Math.ceil((room.startAt - now) / 1000))} ${t('с')}`
      : room.status === 'open' ? `${t('До закриття кімнати')} ${Math.max(0, Math.ceil((room.expiresAt - now) / 60000))} ${t('хв')}` : room.status === 'running' ? t('Наступний дроп підтверджує сервер…') : '';
  }
  function renderHistory() {
    const root = el('cbHistory'); if (!root) return;
    const history = gameState?.caseBattleHistory || [];
    root.innerHTML = history.length ? history.map(h => `<div class="cb-history-row"><span>${h.win ? t('Перемога') : t('Завершено')} · ${h.rounds} ${t('кейсів')}</span><span>${t('Внесок')}: ${credits(h.cost)}</span><strong>${h.win ? `${t('Отримано')}: ${credits(h.total)}` : `${t('Переможець')}: <span data-i18n-ignore>${esc(h.winner)}</span>`}</strong></div>`).join('') : '<p class="cb-muted">Тут з’являться твої завершені Case Battle.</p>';
  }
  function render() {
    status(); showActiveBanner();
    if (currentPage !== 'casebattle') return;
    const sig = JSON.stringify([state.rooms, state.room, state.lobby, active(), state.busy, state.pending?.confirmed, gameState?.caseBattleHistory]);
    if (sig === state.signature) return; state.signature = sig;
    renderRooms(); renderArena(); renderCatalog(); renderBasket(); renderHistory();
  }
  async function prepare() {
    if (pendingWager || isRolling || isCaseOpening || isFreeCaseOpening || battleInProgress || royaleInProgress || royaleLiveTicket || battleListing) throw new Error('Спочатку дочекайся завершення поточного раунду.');
    const start = Date.now();
    while (steamAccountAutoSyncInFlight || cloudAutoSyncInFlight || steamAccountRemoteRefreshInFlight || progressManualSaveInFlight) {
      if (Date.now() - start > 8000) throw new Error('Дочекайся завершення збереження прогресу.');
      await new Promise(resolve => setTimeout(resolve, 100));
    }
    if (cloudAutoSyncTimer) clearTimeout(cloudAutoSyncTimer);
    if (steamAccountAutoSyncTimer) clearTimeout(steamAccountAutoSyncTimer);
    if (hasSteamIdentity()) {
      if (steamAccountBootstrapPromise) await steamAccountBootstrapPromise;
      if (!hasReadySteamAccount() || !await saveSteamAccount({ silent: true })) throw new Error('Не вдалося зберегти Steam-прогрес. Спробуй ще.');
    } else if (isCloudProfile(account?.cloud)) {
      if (!await saveCloudProfile({ silent: true })) throw new Error('Не вдалося зберегти хмарний прогрес. Спробуй ще.');
    } else if (!await createCloudProfile({ silent: true })) throw new Error('Не вдалося створити серверне збереження.');
    cloudAutoSyncDirty = false; steamAccountAutoSyncDirty = false;
  }
  async function enter(action) {
    if (state.busy || active()) return;
    const expectedCost = action === 'create' ? basketCost() : state.room?.cost;
    if (!expectedCost || currentUser.balance < expectedCost) return showToast('Недостатньо монет для участі.', 'warn');
    state.busy = true; state.request++; render();
    try {
      await prepare();
      const ticket = { ticketId: makeUuid(), roomId: action === 'join' ? state.room.id : '', confirmed: false };
      savePending(ticket); ensureHold();
      const data = await api(action, { cases: [...state.basket], capacity: Number(el('cbCapacity').value), expectedCost });
      accept(data); state.lobby = false;
      el('cbArena')?.scrollIntoView({ block: 'start', behavior: 'instant' });
      showToast('Участь підтверджено сервером.', 'success');
    } catch (e) {
      if (['case_battle_rejected', 'case_battle_requote'].includes(e.code)) { releaseHold(); if (gameState) gameState.caseBattleTicket = null; }
      state.error = e.message || 'Перевіряємо участь на сервері…';
      if (e.code === 'case_battle_requote') void loadCatalog();
    } finally { state.busy = false; render(); }
  }
  async function leave() {
    if (state.busy || !active()) return;
    state.busy = true; state.request++; render();
    try { const data = await api('leave'); accept(data, { leaving: data.left === true });
      if (data.left) showToast('Внесок повернуто на баланс.', 'success');
      else if (data.room?.status !== 'settled') showToast('Усі місця зайняті. Внесок зафіксовано — чекай результату.', 'info'); }
    catch (e) { state.error = e.message || 'Не вдалося підтвердити вихід. Спробуй ще.'; }
    finally { state.busy = false; render(); }
  }
  async function odds(id) {
    if (state.busy) return;
    try {
      const data = await api('case', { caseId: id });
      const root = el('cbOddsContent');
      if (!root) return;
      root.innerHTML = `<h2 class="text-2xl font-bold" data-i18n-ignore>${esc(data.case.name)}</h2><p>${t('Ціна кейса')}: ${credits(data.case.cost)}</p><div class="cb-odds">${data.items.map(s => `<article><img src="${esc(s.img)}" alt="${esc(s.name)}" loading="lazy" data-skin-name="${esc(s.name)}" onerror="handleSkinImageError(this)"><b data-i18n-ignore>${esc(s.name)}</b><span data-i18n-ignore>${s.chance.toFixed(3)}%</span><small data-i18n-ignore>${s.variants.map(v => `${v.code}: ${credits(v.price)} (${(v.probability * 100).toFixed(1)}%)`).join(' · ')}</small></article>`).join('')}</div>`;
      openModal('cbOddsModal');
    } catch (e) { showToast(e.message, 'warn'); }
  }
  async function handle(event) {
    const button = event.target.closest('[data-cb-action]'); if (!button || button.disabled) return;
    const action = button.dataset.cbAction;
    if (action === 'create' || action === 'join') return enter(action);
    if (action === 'leave') return leave();
    if (action === 'refresh') return refresh();
    if (action === 'reload-catalog') return loadCatalog();
    if (action === 'odds') return odds(button.dataset.case);
    if (action === 'basket') return document.querySelector('.cb-basket-panel')?.scrollIntoView({ block: 'start', behavior: 'instant' });
    if (action === 'resume') { state.lobby = false; render(); return; }
    if (action === 'lobby') { state.lobby = true; if (!active()) state.room = null; const url = new URL(location.href); url.searchParams.delete('casebattle'); history.replaceState(null, '', url); render(); return; }
    if (action === 'view-room') { state.room = state.rooms.find(r => r.id === button.dataset.room); state.lobby = false; state.request++; render(); return; }
    if (action === 'share') {
      const url = new URL(location.href); url.searchParams.set('casebattle', state.room.id); url.hash = 'casebattle';
      try { await navigator.clipboard.writeText(url.href); showToast('Посилання скопійовано.', 'success'); } catch { showToast(url.href, 'info'); }
      return;
    }
    if (state.busy || active()) return;
    if (action === 'add-case' && state.basket.length < MAX && state.catalog.some(c => c.id === button.dataset.case)) state.basket.push(button.dataset.case);
    if (action === 'remove-case') { const i = state.basket.lastIndexOf(button.dataset.case); if (i >= 0) state.basket.splice(i, 1); }
    if (action === 'remove-index') state.basket.splice(Number(button.dataset.index), 1);
    if (action === 'clear') state.basket = [];
    renderCatalog(); renderBasket();
  }
  function start() {
    if (state.initialized) return;
    state.initialized = true;
    document.querySelector('[data-page="casebattle"]')?.addEventListener('click', event => void handle(event));
    document.addEventListener('click', event => {
      if (!active() && !state.busy) return;
      const target = event.target.closest('button, [onclick], input, select, a'); if (!target) return;
      const page = target.closest('[data-page]'), modal = target.closest('.modal-backdrop');
      if (page && page.dataset.page !== 'casebattle' && !target.closest('#cbActiveBanner') || modal && !['cbOddsModal', 'appUpdatesModal'].includes(modal.id) && !target.matches('[onclick^="closeModal"]')) {
        event.preventDefault(); event.stopImmediatePropagation(); showToast('Спочатку заверши Case Battle або вийди з кімнати.', 'info');
      }
    }, true);
    document.addEventListener('visibilitychange', () => { if (!document.hidden) void refresh(); });
    window.addEventListener('potuzhno:languagechange', () => { state.signature = ''; state.catalogSignature = ''; render(); renderBasket(); });
    window.addEventListener('hashchange', showActiveBanner);
    state.timer = setInterval(() => { if (!document.hidden) { if (currentPage === 'casebattle') updateCountdown(); void refresh(); } }, 2000);
  }
  function onProfile() { start(); if (gameState?.caseBattleTicket && !state.pending) ensureHold(); showActiveBanner(); render(); }
  async function open() {
    start(); ensureHold(); state.signature = ''; render();
    if (!state.catalog.length) void loadCatalog();
    const linked = new URLSearchParams(location.search).get('casebattle');
    if (!active() && /^[a-f0-9-]{36}$/i.test(String(linked || '')) && state.room?.id !== linked) {
      try { const data = await api('status', { roomId: linked }); if (!data.room) throw new Error('Кімната вже закрита або не знайдена.'); state.lobby = false; accept(data); }
      catch (e) { state.room = null; state.lobby = true; state.error = e.message; }
    }
    await refresh();
  }
  window.PotuzhnoCaseBattle = { open, onProfile, isActive: active, ownsWager: wager => Boolean(state.pending?.wagerId === wager.id) };
  window.addEventListener('DOMContentLoaded', onProfile);
})();
