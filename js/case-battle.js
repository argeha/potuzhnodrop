/* Appended to app.js by build-assets; uses the existing save, language and
 * image systems. All gameplay authority and inventory settlement is remote. */
(() => {
  const KEY = 'potuzhno_case_battle_pending_v1', MAX = 50;
  let pending = null;
  try { pending = JSON.parse(localStorage.getItem(KEY) || 'null'); } catch {}
  const state = { catalog: [], basket: [], rooms: [], room: null, busy: false, polling: false, timer: null, signature: '', catalogSignature: '', clockOffset: 0, pending,
    request: 0, initialized: false, error: '', identityKey: '', lobby: true, basketSignature: '', finalLimit: 6 };
  const motion = { roomId: '', shown: 0, target: 0, phase: 'idle', timer: null, resume: false, skipTrack: false };
  const roundAudio = { key: '', tickAt: 0 };
  const MOTION_KEY = 'potuzhno_case_battle_motion_v1';
  let motionChoice = 'auto';
  try { const saved = localStorage.getItem(MOTION_KEY); if (['on', 'off'].includes(saved)) motionChoice = saved; } catch {}
  const previewPools = new Map();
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
    if (data.room && (data.room.id !== state.room?.id || Number(data.room.revealed) >= Number(state.room?.revealed || 0) || data.room.status === 'cancelled')) state.room = data.room;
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
    root.innerHTML = state.catalog.length ? state.catalog.map(c => `<article class="cb-case-card${c.mixed ? ' is-mixed' : ''}"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><h3 data-i18n-ignore>${esc(c.name)}</h3><p class="cb-case-kinds">${(c.kinds || []).map(kind => ({ weapons: 'Зброя', knives: 'Ножі', gloves: 'Рукавиці' })[kind]).filter(Boolean).map(label => esc(t(label))).join(' · ')}</p><strong>${credits(c.cost)}</strong><div class="cb-quantity"><button type="button" data-cb-action="remove-case" data-case="${esc(c.id)}" aria-label="${esc(t('Прибрати кейс'))} ${esc(c.name)}" ${!counts(c.id) || active() || state.busy ? 'disabled' : ''}>−</button><span data-i18n-ignore>${counts(c.id)}</span><button type="button" data-cb-action="add-case" data-case="${esc(c.id)}" aria-label="${esc(t('Додати кейс'))} ${esc(c.name)}" ${state.basket.length >= MAX || active() || state.busy ? 'disabled' : ''}>+</button></div><button type="button" class="cb-text-button" data-cb-action="odds" data-case="${esc(c.id)}">Склад і шанси</button></article>`).join('') : '<p>Кейси зараз недоступні. Спробуй оновити пізніше.</p>';
  }
  function renderBasket() {
    const signature = JSON.stringify([state.basket, state.catalog, active(), state.busy, document.documentElement.lang]);
    if (state.basketSignature === signature) return;
    state.basketSignature = signature;
    const scrollTop = el('cbBasket')?.scrollTop || 0;
    const root = el('cbBasket'); if (!root) return;
    root.innerHTML = state.basket.length ? state.basket.map((id, i) => { const c = state.catalog.find(c => c.id === id); return `<div class="cb-basket-row"><span>${i + 1}</span><img src="${esc(c?.image)}" alt=""><b data-i18n-ignore>${esc(c?.name || id)}</b><strong>${credits(c?.cost)}</strong><button type="button" data-cb-action="remove-index" data-index="${i}" aria-label="${esc(t('Прибрати раунд'))} ${i + 1}" ${state.busy || active() ? 'disabled' : ''}>×</button></div>`; }).join('') : '<p>Додай перший кейс ліворуч.</p>';
    el('cbQuote').textContent = credits(basketCost());
    el('cbMobileBasket').textContent = `${t('Кошик кейсів')} · ${state.basket.length} · ${credits(basketCost())} ↓`;
    el('cbBasketCount').textContent = `${state.basket.length} / ${MAX} · ${t('Це порядок раундів бою')}`;
    el('cbCreate').disabled = !state.basket.length || active() || state.busy;
    el('cbCapacity').disabled = active() || state.busy;
    el('cbBasket').scrollTop = scrollTop;
  }
  function roomStrip(room) {
    const counts = new Map(); room.cases.forEach(c => counts.set(c.id, (counts.get(c.id) || 0) + 1));
    return [...counts].map(([id, n]) => { const c = room.cases.find(c => c.id === id); return `<span class="cb-room-case" title="${esc(c.name)}"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><b data-i18n-ignore>×${n}</b></span>`; }).join('');
  }
  function renderRooms() {
    const root = el('cbRooms'); if (!root) return;
    const scrolls = new Map([...root.querySelectorAll('[data-room-card]')].map(node => [node.dataset.roomCard, node.querySelector('.cb-room-cases').scrollLeft]));
    setMarkup(root, state.rooms.length ? state.rooms.map(room => `<article class="cb-room-card" data-room-card="${esc(room.id)}"><div class="cb-room-head"><b data-i18n-ignore>${esc(room.players[0]?.name || 'Case Battle')}</b><span class="cb-room-state ${room.canJoin ? 'is-open' : ''}">${t(room.canJoin ? 'Очікуємо гравців' : room.status === 'countdown' ? 'Стартуємо' : room.status === 'settled' ? 'Завершено' : 'Бій триває')}</span></div><div class="cb-room-cases">${roomStrip(room)}</div><div class="cb-room-slots" aria-label="${esc(t('Гравців у кімнаті'))}: ${room.players.length}/${room.capacity}">${Array.from({ length: room.capacity }, (_, seat) => `<i class="${room.players[seat] ? 'is-filled' : ''}" title="${esc(room.players[seat]?.name || t('Вільне місце'))}" aria-hidden="true" data-i18n-ignore>${room.players[seat] ? esc(initials(room.players[seat].name)) : '+'}</i>`).join('')}<span data-i18n-ignore>${room.players.length} / ${room.capacity}</span><small data-i18n-ignore>${t('Раунди')}: ${room.cases.length}</small></div><div class="cb-room-meta"><span>${t('Участь для кожного')}</span><strong>${credits(room.cost)}</strong></div><button type="button" data-cb-action="view-room" data-room="${esc(room.id)}" class="cb-secondary">${t(room.canJoin ? 'Переглянути кімнату' : 'Дивитися бій')}</button></article>`).join('') : '<p class="cb-empty">Відкритих кімнат поки немає. Збери набір і створи першу.</p>');
    root.querySelectorAll('[data-room-card]').forEach(node => { node.querySelector('.cb-room-cases').scrollLeft = scrolls.get(node.dataset.roomCard) || 0; });
  }
  // Full is an explicit choice, not an automatic hint. Auto still respects
  // system reduced motion/weak devices, with an in-arena opt-in either way.
  // Missing Web Animations only skips landing effects, not the CSS reel.
  function resolveReelMotion(choice, performance, lightweight) {
    if (choice === 'on') return true;
    if (choice === 'off') return false;
    return performance === 'full' || !lightweight;
  }
  const reducedMotion = () => !resolveReelMotion(motionChoice, getPerformanceMode(), prefersLightweightMotion());
  const canAnimate = () => !reducedMotion() && typeof Element.prototype.animate === 'function';
  const roundDuration = room => Math.max(1000, (room.finishAt - room.startAt) / room.cases.length || 4000);
  const clock = () => Date.now() + state.clockOffset;
  const inView = () => currentPage === 'casebattle' && !document.hidden;
  const seatColors = ['#79ced8', '#b7a0ee', '#e9b786', '#89c5a7'];
  const initials = name => Array.from(String(name || '?').trim()).slice(0, 2).join('').toUpperCase();
  // Presentation data is derived only from already presented SERVER drops.
  // A lead (including shared leads) never chooses or predicts the winner.
  function battleView(room, shown) {
    const limit = Math.min(room.cases.length, Math.max(0, Number(shown) || 0));
    const rows = room.players.map((p, seat) => {
      const drops = p.drops.slice(0, limit);
      const cents = drops.reduce((sum, s) => sum + Math.round(Number(s.price) * 100), 0);
      return { ...p, seat, drops, cents, total: cents / 100, last: drops.at(-1) || null };
    });
    const max = Math.max(0, ...rows.map(p => p.cents));
    rows.forEach(p => { p.leader = limit > 0 && p.cents === max; p.rank = 1 + rows.filter(v => v.cents > p.cents).length; });
    const loot = rows.flatMap(p => p.drops.map((skin, index) => ({ skin, index, seatId: p.seatId, name: p.name })));
    const best = loot.reduce((top, item) => !top || item.skin.price > top.skin.price ? item : top, null);
    return { rows, loot, best, max, total: rows.reduce((sum, p) => sum + p.cents, 0) / 100, leaders: rows.filter(p => p.leader).length };
  }
  function copyLineup(room, catalog) {
    if (!room || !room.cases.length || room.cases.length > MAX || room.cases.some(c => !catalog.some(v => v.id === c.id))) return null;
    return { basket: room.cases.map(c => c.id), capacity: room.capacity };
  }
  function lootCard(item, featured = false) {
    const s = item.skin, rarity = getItemRarity(s);
    return `<button type="button" class="cb-loot-card${featured ? ' is-featured' : ''}" style="--cb-rarity:${esc(cleanColor(rarity.color))}" data-cb-action="inspect-drop" data-seat="${esc(item.seatId)}" data-drop="${item.index}" aria-label="${esc(t('Роздивитися скін'))}: ${esc(s.name)} · ${esc(s.wear.code)} · ${credits(s.price)}"><span class="cb-loot-meta"><small data-i18n-ignore>#${item.index + 1}</small><small data-i18n-ignore>${esc(s.wear.code)}</small></span><img src="${esc(getSkinImageSrc(s))}" alt="" loading="lazy" decoding="async" data-skin-name="${esc(s.name)}" onerror="handleSkinImageError(this)"><b data-i18n-ignore>${esc(s.name)}</b><strong>${credits(s.price)}</strong></button>`;
  }
  function animateScore(node, amount) {
    const old = node.dataset.cents;
    node.dataset.cents = String(Math.round(amount * 100)); node.textContent = credits(amount);
    if (old !== undefined && old !== node.dataset.cents && canAnimate() && !prefersLightweightMotion() && inView()) {
      (node.getAnimations?.() || []).forEach(a => a.cancel());
      node.animate([{ opacity: .45, transform: 'translateY(4px)' }, { opacity: 1, transform: 'translateY(0)' }], { duration: 260, easing: 'ease-out' });
    }
  }
  function renderLootHistory(list, drops, seatId) {
    drops.forEach((skin, index) => {
      let item = list.children[index];
      if (!item) { item = document.createElement('li'); list.append(item); }
      const key = `${skin.id}:${document.documentElement.lang}`;
      if (item.dataset.lootKey !== key) {
        item.dataset.lootKey = key;
        item.innerHTML = lootCard({ skin, seatId, index });
      }
    });
    while (list.children.length > drops.length) list.lastElementChild.remove();
  }
  function renderScores(room, view, settled) {
    const root = el('cbScoreboard');
    for (let seat = 0; seat < room.capacity; seat++) {
      const p = view.rows[seat]; let card = root.children[seat];
      if (!card) { card = document.createElement('article'); root.append(card); }
      if (!p) { card.className = 'cb-score is-empty'; setMarkup(card, `<span>${t('Вільне місце')}</span><b>—</b>`); continue; }
      if (card.dataset.seat !== p.seatId) {
        card.dataset.seat = p.seatId;
        card._cbMarkup = null;
        card.innerHTML = '<div class="cb-score-identity"><i class="cb-avatar" aria-hidden="true"></i><b data-i18n-ignore></b><span class="cb-lead-badge"></span></div><div class="cb-score-value"><strong></strong><small></small></div><div class="cb-score-track" aria-hidden="true"><i></i></div>';
      }
      const won = settled && p.seatId === room.winnerSeatId;
      card.className = `cb-score${p.isMine ? ' is-you' : ''}${p.leader && !settled ? ' is-leading' : ''}${won ? ' is-winner' : ''}`;
      card.style.setProperty('--cb-seat-color', seatColors[seat]);
      card.querySelector('.cb-avatar').textContent = initials(p.name);
      card.querySelector('.cb-score-identity>b').textContent = p.name;
      card.querySelector('.cb-lead-badge').textContent = won ? t('Переможець') : p.leader && !settled ? t(view.leaders > 1 ? 'Спільний лідер' : 'Лідер') : p.isMine ? t('Ти') : '';
      animateScore(card.querySelector('strong'), p.total);
      card.querySelector('.cb-score-value>small').textContent = p.last ? `+${credits(p.last.price)} · ${t('раунд')} ${p.drops.length}` : t('Чекаємо відкриття');
      card.querySelector('.cb-score-track>i').style.transform = `scaleX(${view.max ? p.cents / view.max : 0})`;
    }
  }
  function finaleMarkup(room, view) {
    const winner = view.rows.find(p => p.seatId === room.winnerSeatId);
    if (!winner) return '';
    const ranked = [...view.rows].sort((a, b) => b.cents - a.cents || Number(b.seatId === winner.seatId) - Number(a.seatId === winner.seatId) || a.seat - b.seat);
    return `<section class="cb-finale"><header><div class="cb-finale-trophy" aria-hidden="true"><i class="fa-solid fa-trophy"></i></div><div><p class="cb-eyebrow">${t('ПІДСУМОК БОЮ')}</p><h2 data-i18n-ignore>${esc(winner.name)}</h2><p>${t(winner.isMine ? 'ТВОЯ ПЕРЕМОГА' : 'Переможець отримує всі дропи.')}</p></div><div class="cb-finale-prize"><small>${t('Вартість усіх дропів')}</small><strong>${credits(view.total)}</strong><span data-i18n-ignore>${view.loot.length} · ${t('скінів')}</span></div></header><div class="cb-finale-overview"><ol class="cb-final-table">${ranked.map(p => `<li class="${p.seatId === winner.seatId ? 'is-winner' : ''}"><span class="cb-final-place" data-i18n-ignore>${p.rank}</span><b data-i18n-ignore>${esc(p.name)}${p.isMine ? ` <small>· ${t('Ти')}</small>` : ''}</b><strong>${credits(p.total)}</strong></li>`).join('')}</ol>${view.best ? `<div class="cb-best-drop"><p class="cb-eyebrow">${t('НАЙЦІННІШИЙ ДРОП')}</p>${lootCard(view.best, true)}<small data-i18n-ignore>${esc(view.best.name)} · ${t('раунд')} ${view.best.index + 1}</small></div>` : ''}</div>${room.tieSeatIds?.length > 1 ? `<p class="cb-finale-note">${t('Однакова сума: жереб проведено лише між лідерами.')}</p>` : ''}<p class="cb-finale-note">${t(winner.isMine && !active() ? 'Усі скіни бою вже додано до твого інвентарю.' : 'Предмети отримує переможець. Нижче — всі дропи цього бою.')}</p><div class="cb-finale-loot-heading"><h3>${t('УСІ ДРОПИ БОЮ')}</h3><span data-i18n-ignore>${Math.min(state.finalLimit, view.loot.length)} / ${view.loot.length}</span></div><div class="cb-finale-loot">${view.loot.slice(0, state.finalLimit).map(item => lootCard(item)).join('')}</div>${view.loot.length > state.finalLimit ? `<button type="button" class="cb-secondary cb-more-loot" data-cb-action="more-loot">${t('Показати ще')}</button>` : ''}</section>`;
  }
  function inspectDrop(seatId, index) {
    const p = state.room?.players.find(v => v.seatId === seatId);
    if (!p || !Number.isInteger(index) || index < 0 || index >= motion.shown) return;
    const s = p.drops[index]; if (!s) return;
    const rarity = getItemRarity(s);
    el('cbOddsContent').innerHTML = `<div class="cb-drop-inspect" style="--cb-rarity:${esc(cleanColor(rarity.color))}"><p class="cb-eyebrow">${t('ДРОП CASE BATTLE')}</p><img src="${esc(getSkinImageSrc(s))}" alt="${esc(s.name)}" data-skin-name="${esc(s.name)}" onerror="handleSkinImageError(this)"><h2 data-i18n-ignore>${esc(s.name)}</h2><p data-i18n-ignore>${esc(s.wear.code)} · ${esc(t(rarity.name))}${s.phase ? ` · ${esc(s.phase)}` : ''}</p><strong>${credits(s.price)}</strong><small data-i18n-ignore>${esc(p.name)} · ${t('раунд')} ${index + 1}</small><p>${t('Перегляд нічого не продає й не змінює результат бою.')}</p></div>`;
    openModal('cbOddsModal');
  }
  function presentationPlan(room, view, animate) {
    const revealed = Math.min(room.cases.length, Math.max(0, Number(room.revealed) || 0));
    if (view.roomId !== room.id) return { kind: 'mount', revealed };
    if (revealed < view.shown) return { kind: 'hold', revealed: view.shown };
    if (!animate || revealed - view.shown > 1) return { kind: 'catchup', revealed };
    if (['landing', 'result'].includes(view.phase)) return { kind: 'hold', revealed };
    return { kind: revealed > view.shown ? 'land' : 'hold', revealed };
  }
  function cancelPresentation() {
    clearTimeout(motion.timer); motion.timer = null;
    el('cbArenaContent')?.querySelectorAll('.cb-reel-belt').forEach(belt => (belt.getAnimations?.() || []).forEach(a => a.cancel()));
  }
  function syncPresentation(room) {
    const plan = presentationPlan(room, motion, inView() && !motion.resume);
    if (plan.kind === 'mount' || plan.kind === 'catchup') {
      cancelPresentation();
      Object.assign(motion, { roomId: room.id, shown: plan.revealed, target: plan.revealed, phase: 'idle', resume: false, skipTrack: true });
    } else if (plan.kind === 'land') {
      motion.phase = 'landing'; motion.target = plan.revealed;
      landReels(room, plan.revealed - 1);
      const roomId = room.id;
      motion.timer = setTimeout(() => {
        if (state.room?.id !== roomId) return;
        motion.shown = motion.target; motion.phase = 'result';
        if (inView()) beep(780, .07, 'triangle');
        renderArena();
        motion.timer = setTimeout(() => {
          if (state.room?.id !== roomId) return;
          motion.phase = 'idle'; renderArena();
        }, reducedMotion() ? 200 : 650);
      }, canAnimate() ? 950 : 120);
    }
  }
  function poolFor(caseId) {
    if (!caseId) return [];
    let entry = previewPools.get(caseId);
    if (!entry) {
      entry = { items: [] }; previewPools.set(caseId, entry);
      // Only public case contents are used as decorative passing cards. No
      // future player drop or client-side winner is ever generated here.
      entry.promise = api('case', { caseId }).then(data => {
        entry.items = (data.items || []).slice(0, 180);
        if (inView() && motion.phase !== 'landing') renderArena();
      }).catch(() => {});
    }
    return entry.items;
  }
  function reelCard(skin, caseInfo, result = false) {
    return `<div class="cb-reel-cell${result ? ' is-target' : ''}" aria-hidden="true"><img src="${esc(skin ? getSkinImageSrc(skin) : caseInfo.image)}" alt="" decoding="async" ${skin ? `data-skin-name="${esc(skin.name)}" onerror="handleSkinImageError(this)"` : ''}><b data-i18n-ignore>${esc(skin?.name || caseInfo.name)}</b></div>`;
  }
  function reelMarkup(room, seat, index) {
    const c = room.cases[index];
    if (reducedMotion()) return `<img class="cb-wait-case" src="${esc(c.image)}" alt="${esc(c.name)}"><p>${t('Відкриваємо кейс')}</p>`;
    const count = prefersLightweightMotion() ? 6 : 8;
    const pool = poolFor(c.id), items = Array.from({ length: count }, (_, n) => pool[(n * 7 + seat * 3 + index * 5) % (pool.length || 1)]);
    return `<div class="cb-reel-viewport" aria-hidden="true"><div class="cb-reel-marker"></div><div class="cb-reel-belt is-rolling" style="--cb-reel-travel:calc(-${count} * var(--cb-reel-cell))">${[...items, ...items].map(s => reelCard(s, c)).join('')}</div></div><div class="cb-opening-case" aria-hidden="true"><img src="${esc(c.image)}" alt=""><i></i></div><div class="cb-reel-caption"><span>${t('Відкриваємо кейс')}</span><b data-i18n-ignore>${esc(c.name)}</b><small>${t('Результат підтверджує сервер')}</small></div>`;
  }
  function resultMarkup(skin) {
    const rarity = getItemRarity(skin);
    return `<img src="${esc(getSkinImageSrc(skin))}" alt="${esc(skin.name)}" data-skin-name="${esc(skin.name)}" onerror="handleSkinImageError(this)"><span class="cb-wear" data-i18n-ignore>${esc(skin.wear.code)}</span><h3 data-i18n-ignore>${esc(skin.name)}</h3><strong>${credits(skin.price)}</strong><small class="cb-drop-rarity">${esc(t(rarity.name))}</small>`;
  }
  function playerNode(seatId) { return [...(el('cbPlayers')?.children || [])].find(node => node.dataset.cbSeat === seatId); }
  function landReels(room, index) {
    room.players.forEach((player, seat) => {
      const node = playerNode(player.seatId)?.querySelector('.cb-drop'), skin = player.drops[index];
      if (!node || !skin) return;
      if (reducedMotion()) { node.innerHTML = resultMarkup(skin); node.className = 'cb-drop has-drop'; node.dataset.visualKey = `result:${skin.id}`; return; }
      if (!node.querySelector('.cb-reel-belt')) node.innerHTML = reelMarkup(room, seat, index);
      node.className = 'cb-drop is-landing';
      const belt = node.querySelector('.cb-reel-belt'), viewport = node.querySelector('.cb-reel-viewport');
      const from = getComputedStyle(belt).transform;
      belt.classList.remove('is-rolling');
      const targetIndex = belt.children.length / 2 + 2;
      const target = belt.children[targetIndex]; target.outerHTML = reelCard(skin, room.cases[index], true);
      const cellWidth = belt.firstElementChild.getBoundingClientRect().width;
      const to = `translate3d(${viewport.clientWidth / 2 - (targetIndex + .5) * cellWidth}px,0,0)`;
      belt.style.transform = to;
      if (canAnimate()) belt.animate([{ transform: from === 'none' ? 'translate3d(0,0,0)' : from }, { transform: to }], { duration: 900, easing: 'cubic-bezier(.12,.76,.18,1)', fill: 'forwards' });
      node.querySelector('.cb-reel-caption>span').textContent = t('Результат підтверджено');
    });
  }
  function pruneRoundTrack(done, animate) {
    const track = el('cbRoundTrack'), row = el('cbRoundTrackInner'); if (!track || !row) return;
    const removed = [...row.children].filter(node => Number(node.dataset.cbRound) < done);
    if (!removed.length) return;
    const scroll = track.scrollLeft, first = removed[0], step = first.getBoundingClientRect().width + 8;
    if (animate && scroll < 4 && canAnimate()) {
      const rect = first.getBoundingClientRect(), bounds = track.getBoundingClientRect();
      const ghost = first.cloneNode(true); ghost.removeAttribute('data-cb-round'); ghost.classList.add('cb-case-exit');
      ghost.style.left = `${rect.left - bounds.left}px`; el('cbTrackGhosts').append(ghost);
      ghost.animate([{ transform: 'translateX(0)', opacity: 1 }, { transform: 'translateX(100px) scale(.85)', opacity: 0 }], { duration: 380, easing: 'ease-in', fill: 'forwards' }).onfinish = () => ghost.remove();
      row.animate([{ transform: `translateX(${step}px)` }, { transform: 'translateX(0)' }], { duration: 420, easing: 'cubic-bezier(.2,.8,.2,1)' });
    }
    removed.forEach(node => node.remove());
    // Preserve the same future cases under the user's scrollbar. The queue
    // never scrolls back to its active item unless the user explicitly asks.
    track.scrollLeft = Math.max(0, scroll - removed.length * step);
  }
  function mountArena(room) {
    const root = el('cbArenaContent');
    root.innerHTML = `<div class="cb-arena-header"><div><p id="cbArenaHeading" class="cb-eyebrow"></p><h2 id="cbArenaSubtitle" data-i18n-ignore></h2></div><div class="cb-arena-price"><small>Участь для кожного</small><strong>${credits(room.cost)}</strong></div></div><div class="cb-current-case"><img id="cbCurrentImage" alt=""><div><small id="cbCurrentLabel"></small><h3 id="cbCurrentName" data-i18n-ignore></h3><span id="cbCurrentRound" data-i18n-ignore></span></div><div class="cb-case-progress"><i id="cbCaseProgress"></i></div></div><div class="cb-queue-head"><span>Стрічка кейсів</span><button type="button" data-cb-action="current-case">До поточного кейса <i class="fa-solid fa-arrow-left" aria-hidden="true"></i></button></div><div class="cb-track-shell"><div id="cbRoundTrack" class="cb-round-track" tabindex="0" role="region" aria-label="Стрічка кейсів"><div id="cbRoundTrackInner" class="cb-round-track-inner">${room.cases.map((c, i) => `<span class="cb-queue-case" data-cb-round="${i}" title="${esc(c.name)}"><img src="${esc(c.image)}" alt="${esc(c.name)}" loading="lazy"><b data-i18n-ignore>${i + 1}</b></span>`).join('')}</div></div><div id="cbTrackGhosts" class="cb-track-ghosts" aria-hidden="true"></div></div><p id="cbCountdown" class="cb-countdown" aria-live="off"></p><div id="cbPlayers" class="cb-players" style="--cb-players:${room.capacity}"></div><div id="cbArenaResult" aria-live="polite"></div><div id="cbArenaActions" class="cb-arena-actions"></div><details class="cb-proof"><summary>Серверна перевірка результату</summary><p>SHA-256 seed до старту</p><code>${esc(room.seedHash)}</code><div id="cbProofSeed"></div><code>${esc(room.id)}</code></details>`;
    root.dataset.roomId = room.id;
    state.finalLimit = 6;
    const scores = document.createElement('section'); scores.className = 'cb-score-section';
    scores.innerHTML = `<h3 class="cb-eyebrow">${t('РАХУНОК БОЮ')}</h3><div id="cbScoreboard" class="cb-score-grid" style="--cb-players:${room.capacity}"></div>`;
    el('cbPlayers').before(scores);
    el('cbPlayers').before(el('cbArenaResult'));
    const invite = document.createElement('div'); invite.id = 'cbArenaInvitation';
    root.querySelector('.cb-arena-header').after(invite);
  }
  function setMarkup(node, markup) { if (node && node._cbMarkup !== markup) { node.innerHTML = markup; node._cbMarkup = markup; } }
  function renderArena() {
    const room = state.room, root = el('cbArenaContent'); if (!root) return;
    el('cbArena').classList.toggle('hidden', !room || state.lobby);
    el('cbLobby').classList.toggle('hidden', Boolean(room && !state.lobby));
    if (!room || state.lobby) { cancelPresentation(); motion.roomId = ''; return; }
    if (root.dataset.roomId !== room.id || !el('cbRoundTrack')) mountArena(room);
    const rolling = !reducedMotion(), compact = prefersLightweightMotion();
    root.dataset.reelMotion = rolling ? 'on' : 'off';
    let motionControl = el('cbMotionControl');
    if (!motionControl) {
      motionControl = document.createElement('div'); motionControl.id = 'cbMotionControl'; motionControl.className = 'cb-motion-control';
      motionControl.innerHTML = '<p id="cbMotionStatus"></p><button id="cbMotionToggle" type="button" data-cb-action="toggle-motion" aria-describedby="cbMotionStatus"><i aria-hidden="true"></i><span></span></button>';
      root.querySelector('.cb-current-case').after(motionControl);
    }
    el('cbMotionStatus').textContent = t(!rolling ? 'Прокрутку вимкнено. Можна увімкнути кнопкою праворуч.' : compact ? 'Полегшена прокрутка: менше карток, без зайвих ефектів.' : 'Прокрутку скінів увімкнено.');
    el('cbMotionToggle').setAttribute('aria-pressed', String(rolling));
    el('cbMotionToggle').querySelector('span').textContent = t('Прокрутка скінів');
    syncPresentation(room);
    const holdingResult = motion.phase === 'result', landing = motion.phase === 'landing';
    const done = Math.max(0, motion.shown - (holdingResult ? 1 : 0)), index = Math.min(room.cases.length - 1, done);
    const complete = done >= room.cases.length, settled = complete && room.status === 'settled';
    const view = battleView(room, motion.shown);
    const running = !complete && ['running', 'countdown'].includes(room.status) && clock() >= room.startAt;
    root.dataset.roundRolling = String(running && !holdingResult);
    const mine = room.players.find(p => p.isMine), winner = room.players.find(p => p.seatId === room.winnerSeatId), c = room.cases[index];
    setMarkup(el('cbArenaInvitation'), room.status === 'open' ? `<div class="cb-invite"><div><b>${t('Запроси друзів до бою')}</b><span data-i18n-ignore>${room.players.length} / ${room.capacity} · ${t('Старт лише після заповнення')}</span></div><button type="button" class="cb-primary" data-cb-action="share">${t('Запросити друга')}</button></div>` : '');
    el('cbArenaHeading').textContent = settled ? t(winner?.isMine ? 'ТВОЯ ПЕРЕМОГА' : 'БІЙ ЗАВЕРШЕНО') : t(room.status === 'open' ? 'ЗБИРАЄМО ГРАВЦІВ' : running ? 'ВІДКРИВАЄМО КЕЙСИ' : 'УСІ НА МІСЦІ');
    el('cbArenaSubtitle').textContent = settled ? `${t('Переможець')}: ${winner?.name || '—'} · ${credits(room.players.reduce((sum, p) => sum + p.total, 0))}` : room.status === 'open' ? `${room.players.length}/${room.capacity} · ${t('Старт лише після заповнення')}` : `${Math.min(room.cases.length, index + 1)} / ${room.cases.length}`;
    el('cbCurrentLabel').textContent = t(complete ? 'Усі кейси відкрито' : holdingResult ? 'Результат підтверджено' : running ? 'Зараз відкриваємо' : 'Перший кейс');
    el('cbCurrentName').textContent = c.name;
    el('cbCurrentRound').textContent = `${Math.min(room.cases.length, index + 1)} / ${room.cases.length}`;
    if (el('cbCurrentImage').getAttribute('src') !== c.image) el('cbCurrentImage').src = c.image;
    el('cbCurrentImage').alt = c.name;
    pruneRoundTrack(done, inView() && !motion.skipTrack); motion.skipTrack = false;
    root.querySelector('[data-cb-action="current-case"]').disabled = complete;
    el('cbRoundTrackInner').querySelectorAll('[data-cb-round]').forEach(node => { const current = Number(node.dataset.cbRound) === index; node.classList.toggle('is-current', current); if (current) node.setAttribute('aria-current', 'step'); else node.removeAttribute('aria-current'); });
    root.dataset.motionPaused = String(!inView());
    if (!reducedMotion()) room.cases.slice(index, index + 2).forEach(info => poolFor(info.id));
    const players = el('cbPlayers');
    for (let seat = 0; seat < room.capacity; seat++) {
      const p = room.players[seat]; let node = players.children[seat];
      if (!node) { node = document.createElement('article'); players.append(node); }
      if (!p) { node.className = 'cb-player is-empty'; setMarkup(node, '<i class="fa-solid fa-user-plus" aria-hidden="true"></i><p>Вільне місце</p>'); continue; }
      if (node.dataset.cbSeat !== p.seatId) { node.dataset.cbSeat = p.seatId; node._cbMarkup = null; node.innerHTML = '<header><i class="cb-avatar" aria-hidden="true"></i><b data-i18n-ignore></b><span></span></header><div class="cb-drop"></div><div class="cb-player-total"><span>Сума дропів</span><b></b></div><ol class="cb-drop-list cb-loot-grid"></ol>'; }
      const won = settled && p.seatId === room.winnerSeatId;
      node.className = `cb-player${p.isMine ? ' is-you' : ''}${won ? ' is-winner' : ''}`;
      node.style.setProperty('--cb-seat-color', seatColors[seat]);
      node.querySelector('header>.cb-avatar').textContent = initials(p.name);
      node.querySelector('header>b').textContent = p.name;
      node.querySelector('header>span').textContent = p.isMine ? t('Ти') : won ? t('Переможець') : '';
      const drops = p.drops.slice(0, motion.shown), skin = drops.at(-1), drop = node.querySelector('.cb-drop');
      drop.style.setProperty('--cb-rarity', cleanColor(getItemRarity(skin).color));
      node.classList.toggle('has-rare-drop', Boolean(skin && ['covert', 'contraband', 'extraordinary'].includes(getItemRarity(skin).tier)));
      if (!landing) {
        const spinning = running && !holdingResult, pool = previewPools.get(c.id)?.items.length ? 'ready' : 'waiting';
        const key = spinning ? `roll:${index}:${pool}:${rolling}:${compact}` : skin ? `result:${skin.id}` : `wait:${index}`;
        if (drop.dataset.visualKey !== key) {
          (drop.getAnimations?.() || []).forEach(a => a.cancel());
          drop.dataset.visualKey = key; drop.className = `cb-drop${spinning ? ' is-spinning' : skin ? ' has-drop' : ''}`;
          drop.innerHTML = spinning ? reelMarkup(room, seat, index) : skin ? resultMarkup(skin) : `<img class="cb-wait-case" src="${esc(c.image)}" alt="${esc(c.name)}"><p>Чекаємо відкриття</p>`;
        }
      }
      animateScore(node.querySelector('.cb-player-total>b'), view.rows[seat].total);
      const list = node.querySelector('.cb-drop-list'), scroll = list.scrollTop;
      renderLootHistory(list, drops, p.seatId);
      list.scrollTop = scroll;
    }
    renderScores(room, view, settled);
    setMarkup(el('cbArenaResult'), settled ? finaleMarkup(room, view) : '');
    setMarkup(el('cbArenaActions'), `${active() && room.status === 'open' && mine ? `<button type="button" class="cb-primary" data-cb-action="bots" ${state.busy ? 'disabled' : ''}><i class="fa-solid fa-robot" aria-hidden="true"></i> ${t('Грати з ботами зараз')}</button>` : ''}${active() ? `<button type="button" class="cb-secondary" data-cb-action="leave" ${state.busy || ['running', 'countdown'].includes(room.status) ? 'disabled' : ''}>Вийти й повернути внесок</button>` : settled ? `<button type="button" class="cb-primary" data-cb-action="repeat">${t('Повторити набір')}</button><button type="button" class="cb-secondary" data-cb-action="edit-lineup">${t('Змінити кейси')}</button><button type="button" class="cb-secondary" data-cb-action="rooms">${t('До кімнат')}</button>` : room.canJoin && !mine ? `<button type="button" class="cb-primary" data-cb-action="join" ${state.busy ? 'disabled' : ''}>${t('Приєднатися за')} ${credits(room.cost)}</button>` : '<button type="button" class="cb-primary" data-cb-action="lobby">Зібрати новий бій</button>'}<button type="button" class="cb-secondary" data-cb-action="share">Посилання на кімнату</button>`);
    el('cbArenaActions').classList.toggle('is-final', settled);
    if (settled && el('cbArenaResult').nextElementSibling !== el('cbArenaActions')) el('cbArenaResult').after(el('cbArenaActions'));
    setMarkup(el('cbProofSeed'), settled ? `<p>Seed після завершення</p><code>${esc(room.seed)}</code><p>HMAC-SHA256: roomId:seatId:round:skin / wear. Жереб: roomId:tie. Перші 32 біти / 2³².</p>` : '<p>Seed буде розкрито після останнього раунду.</p>');
    updateCountdown();
  }
  function updateCountdown() {
    const room = state.room, node = el('cbCountdown'); if (!node || !room) return;
    const now = Date.now() + state.clockOffset;
    node.textContent = room.status === 'countdown' ? `${t('Старт через')} ${Math.max(0, Math.ceil((room.startAt - now) / 1000))} ${t('с')}`
      : room.status === 'open' ? `${t('До закриття кімнати')} ${Math.max(0, Math.ceil((room.expiresAt - now) / 60000))} ${t('хв')}` : room.status === 'running' ? t('Наступний дроп підтверджує сервер…') : '';
    const progress = el('cbCaseProgress');
    if (progress) progress.style.transform = `scaleX(${room.status === 'settled' || ['landing', 'result'].includes(motion.phase) ? 1 : room.startAt ? Math.max(0, Math.min(1, (now - room.startAt - motion.shown * roundDuration(room)) / roundDuration(room))) : 0})`;
    // Only begin the cosmetic opening at the already published start time.
    // A local clock can never advance revealed drops, sums, winner or payout.
    if (inView() && !state.lobby && room.status === 'countdown' && now >= room.startAt && el('cbArenaContent')?.dataset.roundRolling !== 'true') renderArena();
    // One quiet shared cue, not one sound per player. Reuse the existing
    // presentation clock and sound preference; never create an API/timer loop.
    const audible = soundEnabled && inView() && !state.lobby && !reducedMotion() && motion.phase === 'idle' && ['running', 'countdown'].includes(room.status) && now >= room.startAt && motion.shown < room.cases.length;
    if (audible) {
      const key = `${room.id}:${motion.shown}`;
      if (roundAudio.key !== key) { roundAudio.key = key; roundAudio.tickAt = now; beep(620, .045, 'triangle'); }
      else if (now - roundAudio.tickAt >= 480) { roundAudio.tickAt = now; beep(380, .015, 'triangle'); }
    } else roundAudio.key = '';
  }
  function renderHistory() {
    const root = el('cbHistory'); if (!root) return;
    const history = gameState?.caseBattleHistory || [];
    root.innerHTML = history.length ? history.map(h => `<div class="cb-history-row"><span>${h.win ? t('Перемога') : t('Завершено')} · ${h.rounds} ${t('кейсів')}</span>${Number(h.xp) > 0 ? `<span class="cb-earned-xp" data-i18n-ignore>+${Math.round(Number(h.xp))} XP</span>` : ''}<span>${t('Внесок')}: ${credits(h.cost)}</span><strong>${h.win ? `${t('Отримано')}: ${credits(h.total)}` : `${t('Переможець')}: <span data-i18n-ignore>${esc(h.winner)}</span>`}</strong></div>`).join('') : '<p class="cb-muted">Тут з’являться твої завершені Case Battle.</p>';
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
  // Fill the remaining seats of the player's own open room with bots and start now.
  async function fillWithBots() {
    if (state.busy || !active() || state.room?.status !== 'open') return;
    state.busy = true; state.request++; render();
    try {
      const data = await api('bots');
      accept(data);
      showToast('Боти зайняли вільні місця. Бій стартує!', 'success');
    } catch (e) { state.error = e.message || 'Не вдалося додати ботів. Спробуй ще.'; }
    finally { state.busy = false; render(); }
  }
  async function odds(id) {
    if (state.busy) return;
    try {
      const data = await api('case', { caseId: id, roomId: '' });
      const root = el('cbOddsContent');
      if (!root) return;
      root.innerHTML = `<h2 class="text-2xl font-bold" data-i18n-ignore>${esc(data.case.name)}</h2><p>${t('Ціна кейса')}: ${credits(data.case.cost)}</p><div class="cb-odds">${data.items.map(s => `<article><img src="${esc(s.img)}" alt="${esc(s.name)}" loading="lazy" data-skin-name="${esc(s.name)}" onerror="handleSkinImageError(this)"><b data-i18n-ignore>${esc(s.name)}</b><span data-i18n-ignore>${s.chance.toFixed(3)}%</span><small data-i18n-ignore>${s.variants.map(v => `${v.code}: ${credits(v.price)} (${(v.probability * 100).toFixed(1)}%)`).join(' · ')}</small></article>`).join('')}</div>`;
      openModal('cbOddsModal');
    } catch (e) { showToast(e.message, 'warn'); }
  }
  async function handle(event) {
    const button = event.target.closest('[data-cb-action]'); if (!button || button.disabled) return;
    const action = button.dataset.cbAction;
    if (action === 'inspect-drop') return inspectDrop(button.dataset.seat, Number(button.dataset.drop));
    if (action === 'more-loot') { state.finalLimit = Math.min(200, state.finalLimit + 24); renderArena(); return; }
    if (action === 'create' || action === 'join') return enter(action);
    if (action === 'leave') return leave();
    if (action === 'bots') return fillWithBots();
    if (action === 'refresh') return refresh();
    if (action === 'toggle-motion') {
      motionChoice = reducedMotion() ? 'on' : 'off';
      try { localStorage.setItem(MOTION_KEY, motionChoice); } catch {}
      cancelPresentation(); motion.resume = true; renderArena(); return;
    }
    if (action === 'current-case') { const track = el('cbRoundTrack'); if (track) track.scrollLeft = 0; return; }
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
    if (action === 'repeat' || action === 'edit-lineup') {
      const previous = state.room;
      if (!state.catalog.length) await loadCatalog();
      const copied = copyLineup(previous, state.catalog);
      if (!copied) return showToast('Деякі кейси вже недоступні. Обери новий набір.', 'warn');
      state.basket = copied.basket; el('cbCapacity').value = String(copied.capacity);
      state.room = null; state.lobby = true; state.signature = '';
      const url = new URL(location.href); url.searchParams.delete('casebattle'); history.replaceState(null, '', url);
      render();
      showToast('Набір перенесено в кошик. Перевір ціну й підтвердь створення.', 'info');
      (action === 'repeat' ? el('cbCreate') : el('cbCatalog')).scrollIntoView({ block: 'center', behavior: 'instant' });
      return;
    }
    if (action === 'rooms') {
      state.room = null; state.lobby = true; state.signature = '';
      const url = new URL(location.href); url.searchParams.delete('casebattle'); history.replaceState(null, '', url);
      render(); el('cbRooms').scrollIntoView({ block: 'center', behavior: 'instant' }); return;
    }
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
    document.addEventListener('visibilitychange', () => {
      el('cbArenaContent')?.setAttribute('data-motion-paused', String(document.hidden));
      if (document.hidden) { cancelPresentation(); motion.resume = true; }
      else void refresh();
    });
    window.addEventListener('potuzhno:languagechange', () => { state.signature = ''; state.catalogSignature = ''; render(); renderBasket(); });
    window.addEventListener('hashchange', showActiveBanner);
    state.timer = setInterval(() => { if (!document.hidden) { if (currentPage === 'casebattle') updateCountdown(); void refresh(); } }, 2000);
    // Presentation clock only; the API polling cadence remains two seconds.
    setInterval(() => { if (inView() && !state.lobby) updateCountdown(); }, 500);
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
