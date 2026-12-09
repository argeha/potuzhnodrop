// Case Battle is an independent server-owned mode. No client prices, drops,
// winner, account ID for Steam, or claimed balance are accepted as authority.
const UUID = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
const WAIT_MS = 12 * 60_000;
export const CB_COUNTDOWN_MS = 5_000;
// Bots fill empty seats on request so nobody waits for an opponent. Their drops
// use the same seeded draw; a human winner receives them like any other loot,
// so the expected value equals opening the same cases alone.
export const CB_BOT_NAMES = Object.freeze(['Bot_Voxxa', 'Bot_Fennec', 'Bot_Raven']);
export const CB_ROUND_MS = 4_000;
export const CB_MAX_CASES = 50;
export const CB_XP_PER_CASE = 30;
const WEARS = [['FN', 'Factory New', 10], ['MW', 'Minimal Wear', 18], ['FT', 'Field-Tested', 47], ['WW', 'Well-Worn', 15], ['BS', 'Battle-Scarred', 10]];
const pc = n => Math.round((Number(n) + Number.EPSILON) * 100) / 100;
const field = value => String(typeof value === 'string' ? value : value?.name || '');
const text = value => String(value || '').replace(/[\u0000-\u001f]/g, '').slice(0, 160);
const weapon = s => !['Knives', 'Gloves'].includes(s.category);
const named = (...names) => s => names.some(name => s.name.toLowerCase().includes(name.toLowerCase()));
const definitions = [
  ['dragon_lair', "Dragon's Lair", s => weapon(s) && named('Dragon Lore', 'Fire Serpent', 'Printstream', 'Fade', 'Howl', 'Wild Lotus', 'Gungnir', 'Medusa')(s)],
  ['covert_ops', 'Covert Ops', s => weapon(s) && ['Covert', 'Contraband'].includes(s.rarity)],
  ['beast_mode', 'Beast Mode', s => weapon(s) && named('Hyper Beast', 'Asiimov', 'Neo-Noir', 'Mecha', 'Vaporwave', 'Temukau', 'Legion of Anubis')(s)],
  ['butterfly_fever', 'Butterfly Fever', s => s.category === 'Knives' && named('Butterfly Knife')(s)],
  ['karambit_rush', 'Karambit Rush', s => s.category === 'Knives' && named('Karambit')(s)],
  ['knife_club', 'Knife Club', s => s.category === 'Knives'],
  ['sport_gloves', 'Sport Edition', s => s.category === 'Gloves' && named('Sport Gloves')(s)],
  ['moto_special', 'Moto & Specialist', s => s.category === 'Gloves' && named('Moto Gloves', 'Specialist Gloves', 'Hand Wraps')(s)],
  ['awp_king', 'AWP King', s => weapon(s) && (s.weapon === 'AWP' || named('AWP |')(s))],
  ['ak47_master', 'AK-47 Master', s => weapon(s) && (s.weapon === 'AK-47' || named('AK-47 |')(s))],
  ['m4_storm', 'M4A4 / M4A1-S', s => weapon(s) && (['M4A4', 'M4A1-S'].includes(s.weapon) || named('M4A4 |', 'M4A1-S |')(s))],
  ['budget_covert', 'Budget Covert', s => weapon(s) && ['Mil-Spec Grade', 'Restricted', 'Classified'].includes(s.rarity)],
  ['lucky_strike', 'Lucky Strike', s => weapon(s) && ['Industrial Grade', 'Mil-Spec Grade', 'Restricted', 'Classified', 'Covert'].includes(s.rarity)],
  ['farm_rush', 'Farm Rush', s => weapon(s) && ['Consumer Grade', 'Industrial Grade', 'Mil-Spec Grade'].includes(s.rarity)],
  ['urban_mix', 'Urban Mix', s => weapon(s) && ['Mil-Spec Grade', 'Restricted', 'Classified'].includes(s.rarity)
    || s.category === 'Knives' && named('Navaja Knife', 'Shadow Daggers', 'Gut Knife')(s), 'budget_covert'],
  ['blade_signal', 'Blade Signal', s => weapon(s) && ['Classified', 'Covert'].includes(s.rarity) || s.category === 'Knives', 'knife_club'],
  ['glove_signal', 'Glove Signal', s => weapon(s) && ['Restricted', 'Classified', 'Covert'].includes(s.rarity) || s.category === 'Gloves', 'sport_gloves'],
  ['elite_mix', 'Elite Mix', s => weapon(s) && ['Covert', 'Contraband'].includes(s.rarity) || !weapon(s), 'covert_ops'],
];

// Preserve the normal catalogue's price calibration, then slightly improve
// Battle's value-band distribution at that price (all-wear expectation <=96%).
export function caseBattleWeights(pool, cost, improved = true) {
  const weights = improved ? [56, 25, 13, 4, 1.3, .7] : [58, 25, 12, 3.5, 1, .5], buckets = weights.map(() => []);
  pool.forEach((s, i) => {
    const r = s.price / cost;
    buckets[r <= .45 ? 0 : r <= .85 ? 1 : r <= 1.5 ? 2 : r <= 3 ? 3 : r <= 7 ? 4 : 5].push(i);
  });
  buckets.forEach((bucket, i) => {
    if (bucket.length) return;
    let target = buckets.findIndex((b, j) => j > i && b.length);
    if (target < 0) for (let j = i - 1; j >= 0; j--) if (buckets[j].length) { target = j; break; }
    if (target >= 0) { weights[target] += weights[i]; weights[i] = 0; }
  });
  const result = pool.map(() => 0), total = weights.reduce((a, b) => a + b, 0);
  buckets.forEach((bucket, i) => {
    const raw = bucket.map(j => 1 / Math.pow(Math.max(1, pool[j].price), .22));
    const sum = raw.reduce((a, b) => a + b, 0);
    bucket.forEach((j, k) => { result[j] = weights[i] / total * raw[k] / sum; });
  });
  if (!improved) return result;
  const baseline = caseBattleWeights(pool, cost, false);
  const before = baseline.reduce((sum, w, i) => sum + w * pool[i].price, 0);
  const after = result.reduce((sum, w, i) => sum + w * pool[i].price, 0);
  // Improve the existing price's distribution, rather than immediately raising
  // that price to cancel the improvement. Keep the all-wear expectation at or
  // below 96% where the existing admin price already allows that ceiling.
  const blend = after > before ? Math.max(0, Math.min(1, (.96 * cost - before) / (after - before))) : 0;
  return result.map((w, i) => baseline[i] + blend * (w - baseline[i]));
}

function samplePool(candidates, limit) {
  return candidates.length <= limit ? candidates
    : Array.from({ length: limit }, (_, i) => candidates[Math.round(i * (candidates.length - 1) / (limit - 1))]);
}

export function buildCaseBattleCatalog(raw, priceForWear, runtime = {}) {
  if (runtime.features?.cases === false || runtime.features?.battle === false) return [];
  const skins = raw.map(s => {
    const item = { id: text(s.id), name: text(s.name), weapon: field(s.weapon), category: field(s.category), rarity: field(s.rarity),
      rarityColor: s.rarity?.color || s.rarityColor || '#9ca3af', img: s.image || s.img, phase: text(s.phase), paintIndex: text(s.paintIndex || s.paint_index) };
    const declared = (s.wears || []).map(field);
    const allowed = WEARS.filter(([code, name]) => !declared.length || declared.includes(code) || declared.includes(name));
    if (!allowed.length || !item.id || !item.img || !item.name) return null;
    const weight = allowed.reduce((sum, w) => sum + w[2], 0);
    item.variants = allowed.map(([code, name, w]) => ({ code, name, probability: w / weight, price: priceForWear(item, code) }));
    item.price = item.variants.reduce((sum, v) => sum + v.probability * v.price, 0);
    item.samplePrice = priceForWear(item, allowed.find(w => w[0] === 'FT')?.[0] || allowed[0][0]);
    return item;
  }).filter(Boolean);
  return definitions.filter(([id]) => !(runtime.hiddenCaseIds || []).includes(id)).map(([id, name, filter, artwork]) => {
    const candidates = skins.filter(filter).sort((a, b) => a.name.localeCompare(b.name)).sort((a, b) => a.samplePrice - b.samplePrice);
    // Mixed cases reserve room for every included category instead of letting
    // one large weapon family crowd all knives or gloves out of the sample.
    const groups = artwork ? [candidates.filter(weapon), candidates.filter(s => s.category === 'Knives'), candidates.filter(s => s.category === 'Gloves')].filter(g => g.length) : [];
    if (artwork && groups.length < (id === 'elite_mix' ? 3 : 2)) return null;
    const sampled = groups.length ? groups.flatMap(group => samplePool(group, Math.floor(180 / groups.length))) : samplePool(candidates, 180);
    const pool = sampled
      .map(({ samplePrice, ...s }) => s).sort((a, b) => b.price - a.price);
    if (pool.length < 8) return null;
    const values = pool.map(s => s.price).sort((a, b) => a - b);
    const min = pc(values[0] / .84 + .01);
    const expected = cost => caseBattleWeights(pool, cost, false).reduce((sum, w, i) => sum + w * pool[i].price, 0);
    let cost = Math.max(.25, pc(values[Math.floor((values.length - 1) * .5)] * .7));
    for (let i = 0; i < 36; i++) {
      const target = Math.max(min, .25, pc(expected(cost) / .88));
      if (Math.abs(target - cost) < .01) { cost = target; break; }
      cost = pc(cost * .25 + target * .75);
    }
    cost = Math.max(cost, min);
    for (let i = 0; i < 16 && expected(cost) / cost > .90; i++) cost = Math.max(min, pc(Math.max(cost + .01, expected(cost) / .90)));
    cost = pc(cost * Math.max(.1, Math.min(10, Number(runtime.economy?.casePriceMultiplier) || 1)));
    return { id, name, cost, pool, weights: caseBattleWeights(pool, cost), mixed: Boolean(artwork),
      image: `/assets/cases/${(artwork || id).replaceAll('_', '-')}-v3.webp` };
  }).filter(Boolean);
}

const encoder = new TextEncoder();
const hex = buffer => [...new Uint8Array(buffer)].map(v => v.toString(16).padStart(2, '0')).join('');
export const cbHash = async value => hex(await crypto.subtle.digest('SHA-256', encoder.encode(value)));
export async function caseBattleRoll(seed, label) {
  const key = await crypto.subtle.importKey('raw', encoder.encode(seed), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(label)));
  return new DataView(bytes.buffer).getUint32(0) / 0x100000000;
}
function pick(values, weights, roll) {
  let r = roll;
  for (let i = 0; i < values.length; i++) { if (r < weights[i]) return values[i]; r -= weights[i]; }
  return values[values.length - 1];
}
export async function drawCaseBattle(room, now) {
  for (const player of room.players) {
    player.drops = [];
    for (let i = 0; i < room.cases.length; i++) {
      const c = room.pools[room.cases[i]], label = `${room.id}:${player.seatId}:${i}`;
      const s = pick(c.pool, c.weights, await caseBattleRoll(room.seed, `${label}:skin`));
      const wear = pick(s.variants, s.variants.map(v => v.probability), await caseBattleRoll(room.seed, `${label}:wear`));
      const { variants, price, ...skin } = s;
      player.drops.push({ ...skin, id: `cb-${room.id}-${player.seatId}-${i}`, sourceSkinId: skin.id, price: wear.price,
        basePrice: wear.price, marketPrice: wear.price, wear: { code: wear.code, name: wear.name }, virtual: true, exclusive: false, addedAt: now });
    }
    player.total = pc(player.drops.reduce((sum, s) => sum + s.price, 0));
  }
  const max = Math.max(...room.players.map(p => Math.round(p.total * 100)));
  const tied = room.players.filter(p => Math.round(p.total * 100) === max);
  room.tieSeatIds = tied.map(p => p.seatId);
  room.winnerSeatId = tied[Math.floor(await caseBattleRoll(room.seed, `${room.id}:tie`) * tied.length)].seatId;
  room.startAt = now + CB_COUNTDOWN_MS;
  room.finishAt = room.startAt + room.cases.length * CB_ROUND_MS;
  room.status = 'running';
}

function summary(c) { return { id: c.id, name: c.name, cost: c.cost, image: c.image, count: c.pool.length,
  mixed: Boolean(c.mixed), kinds: [...new Set(c.pool.map(s => weapon(s) ? 'weapons' : s.category === 'Knives' ? 'knives' : 'gloves'))] }; }
export function publicCaseBattle(room, accountId, now) {
  if (!room) return null;
  const settled = room.status === 'running' && now >= room.finishAt;
  const revealed = room.status !== 'running' ? 0 : Math.max(0, Math.min(room.cases.length, Math.floor((now - room.startAt) / CB_ROUND_MS)));
  return { id: room.id, capacity: room.capacity, cost: room.cost, createdAt: room.createdAt, expiresAt: room.createdAt + WAIT_MS,
    status: room.status === 'cancelled' ? 'cancelled' : settled ? 'settled' : room.status === 'running' && now < room.startAt ? 'countdown' : room.status,
    cases: room.cases.map(id => summary(room.pools[id])), revealed, startAt: room.startAt || 0, finishAt: room.finishAt || 0,
    seedHash: room.seedHash, seed: settled ? room.seed : '', winnerSeatId: settled ? room.winnerSeatId : '', tieSeatIds: settled ? room.tieSeatIds : [],
    canJoin: room.status === 'open' && room.players.length < room.capacity && now < room.createdAt + WAIT_MS,
    players: room.players.map(p => ({ seatId: p.seatId, name: p.name, isBot: Boolean(p.bot), isMine: Boolean(accountId) && !p.bot && p.accountId === accountId,
      drops: (p.drops || []).slice(0, revealed), total: pc((p.drops || []).slice(0, revealed).reduce((sum, s) => sum + s.price, 0)) })) };
}

export class CaseBattleError extends Error {
  constructor(message, status = 409, code = 'case_battle_rejected') { super(message); this.status = status; this.code = code; }
}

// Called only through an internal DO route, after the public orchestrator has
// authenticated Steam/Android or supplied a Cloud recovery proof. Profile CAS
// revisions and a server-owned lock prevent old clients overwriting a charge.
export async function caseBattleAccount(storage, body, helpers) {
  const key = body.accountType === 'steam' ? 'steam-account' : `profile:${body.accountId}`;
  return storage.transaction(async tx => {
    const entry = await tx.get(key);
    if (!entry || !helpers.isPayload(entry.payload) || (body.accountType === 'steam' ? entry.steamId !== body.accountId : !helpers.equalHash(entry.recoveryHash, body.recoveryHash)))
      throw new CaseBattleError('Підтвердь серверний профіль для Case Battle.', 403);
    const revision = Number(entry.revision) || 1;
    const response = () => ({ name: text(entry.payload.account?.nick || 'Гравець').slice(0, 24), lock: entry.caseBattleLock || null,
      profile: Number(body.revision) === Number(entry.revision) ? null : { payload: entry.payload, revision: entry.revision, updatedAt: entry.updatedAt, accountType: body.accountType } });
    if (body.action === 'read') return response();
    if (!UUID.test(String(body.ticketId || ''))) throw new CaseBattleError('Некоректний квиток Case Battle.', 400);
    const receiptKey = `case-battle:receipt:${body.ticketId}`;
    const receipt = await tx.get(receiptKey);
    if (body.action === 'charge') {
      if (receipt) {
        if (receipt.status !== 'held') throw new CaseBattleError('Цю участь уже завершено.');
        return response();
      }
      if (entry.caseBattleLock) throw new CaseBattleError('Спочатку заверши поточний Case Battle.');
      if (entry.payload.moderation?.blocked) throw new CaseBattleError('Профіль заблоковано.', 423);
      if (entry.payload.inventory.length + Number(body.maxRewards || 200) > 10000
          || encoder.encode(JSON.stringify(entry.payload)).byteLength + Number(body.rewardBytes || 400000) > 1650000)
        throw new CaseBattleError('Звільни місце в інвентарі перед боєм.');
      const cost = pc(body.cost);
      if (!Number.isFinite(cost) || cost <= 0 || cost > 10_000_000 || Math.round(entry.payload.balance * 100) < Math.round(cost * 100))
        throw new CaseBattleError('Недостатньо монет для участі.');
      entry.payload.balance = pc(entry.payload.balance - cost);
      entry.caseBattleLock = { ticketId: body.ticketId, roomId: body.roomId, cost, createdAt: Date.now() };
      entry.payload.gameState = { ...entry.payload.gameState, caseBattleTicket: entry.caseBattleLock };
      await tx.put(receiptKey, { ...entry.caseBattleLock, status: 'held' });
    } else if (body.action === 'refund' || body.action === 'settle') {
      if (!receipt || receipt.status !== 'held') return response();
      if (entry.caseBattleLock?.ticketId !== body.ticketId) throw new CaseBattleError('Не вдалося підтвердити внесок.', 503, 'case_battle_pending');
      if (body.action === 'refund') entry.payload.balance = pc(entry.payload.balance + receipt.cost);
      else {
        const rewards = body.rewards || [];
        for (const skin of rewards) entry.payload.inventory.push(entry.payload.inventoryEncoding === 'compact-v1'
          ? [0, skin.id, skin.sourceSkinId, skin.name, skin.rarity, skin.rarityColor, skin.img, skin.price, skin.wear.code, 1, 0, skin.addedAt, skin.price, '', 0, 0, skin.weapon, skin.category, 0, skin.phase, skin.paintIndex]
          : skin);
        const history = entry.payload.gameState.caseBattleHistory || [];
        const state = entry.payload.gameState;
        const rounds = Math.max(0, Math.min(CB_MAX_CASES, Math.floor(Number(body.rounds) || 0)));
        const prestige = Math.max(0, Math.min(99, Math.floor(Number(state.prestige) || 0)));
        const gained = Math.round(rounds * CB_XP_PER_CASE * (1 + prestige * .1));
        const previousXp = Math.max(0, Math.min(100_000_000, Math.round(Number(state.xp) || 0)));
        state.xp = Math.min(100_000_000, previousXp + gained);
        const pass = state.battlePass?.season === 'season-01' ? state.battlePass
          : { season: 'season-01', xp: 0, premium: false, claimedFree: [], claimedPremium: [] };
        state.battlePass = { ...pass, xp: Math.min(30 * 750, Math.max(0, Math.round(Number(pass.xp) || 0)) + gained) };
        entry.payload.gameState.caseBattleHistory = [{ id: body.roomId, at: Date.now(), win: rewards.length > 0, cost: receipt.cost,
          rounds: body.rounds, xp: state.xp - previousXp, total: pc(rewards.reduce((sum, s) => sum + s.price, 0)), winner: text(body.winner) }, ...history.filter(h => h.id !== body.roomId)].slice(0, 20);
      }
      entry.caseBattleLock = null;
      entry.payload.gameState.caseBattleTicket = null;
      await tx.put(receiptKey, { ...receipt, status: body.action, closedAt: Date.now() });
    } else throw new CaseBattleError('Невідома дія профілю.', 400);
    entry.revision = revision + 1;
    entry.updatedAt = Date.now();
    if (!helpers.isPayload(entry.payload)) throw new CaseBattleError('Інвентар профілю завеликий. Звільни місце.', 413, 'case_battle_pending');
    await tx.put(key, entry);
    return response();
  });
}

export class CaseBattleService {
  constructor(storage, options) { this.storage = storage; this.options = options; this.queue = Promise.resolve(); }
  run(body, identity) {
    const task = this.queue.then(() => this.action(body, identity));
    this.queue = task.catch(() => {});
    return task;
  }
  room(id) { return this.storage.get(`case-battle:room:${id}`); }
  async putRoom(room) {
    await this.storage.put(`case-battle:room:${room.id}`, room);
    // Lobby polling reads tiny previews, not every private 180-skin pool.
    await this.storage.put(`case-battle:preview:${room.id}`, { id: room.id, status: room.status, createdAt: room.createdAt,
      finishAt: room.finishAt || 0, paid: room.players.every(p => room.paid?.includes(p.seatId)), view: publicCaseBattle(room, '', Date.now()) });
  }
  async preview(id) {
    let value = await this.storage.get(`case-battle:preview:${id}`);
    if (!value) { const room = await this.room(id); if (room) { await this.putRoom(room); value = await this.storage.get(`case-battle:preview:${id}`); } }
    return value;
  }
  opKey(accountId, ticketId) { return `case-battle:op:${accountId}:${ticketId}`; }
  async wallet(identity, body) { return this.options.wallet(identity, body); }
  async index() { return await this.storage.get('case-battle:index') || []; }
  async maintain(room, now) {
    if (room.status === 'open' && now >= room.createdAt + WAIT_MS) { room.status = 'cancelled'; await this.putRoom(room); }
    if (room.status === 'cancelled' || (room.status === 'running' && now >= room.finishAt)) {
      room.paid ||= [];
      for (const p of room.players) if (!room.paid.includes(p.seatId)) {
        if (p.bot) { room.paid.push(p.seatId); await this.putRoom(room); continue; }
        await this.wallet(p, { action: room.status === 'cancelled' ? 'refund' : 'settle', ticketId: p.ticketId, roomId: room.id,
          rounds: room.cases.length, winner: room.players.find(v => v.seatId === room.winnerSeatId)?.name || '',
          rewards: room.status !== 'cancelled' && p.seatId === room.winnerSeatId ? room.players.flatMap(v => v.drops) : [] });
        room.paid.push(p.seatId); await this.putRoom(room);
      }
    }
    return room;
  }
  async action(body, identity) {
    const now = Date.now(), action = body.action;
    let left = false;
    if (action === 'catalog' || action === 'case') {
      // Existing rooms retain their original pool and published odds.
      const snapshotRoom = action === 'case' && UUID.test(String(body.roomId || '')) ? await this.room(body.roomId) : null;
      const snapshot = snapshotRoom?.pools && Object.hasOwn(snapshotRoom.pools, String(body.caseId || ''))
        ? snapshotRoom.pools[body.caseId] : null;
      const catalog = snapshot ? null : await this.options.catalog();
      if (action === 'catalog') return { cases: catalog.map(summary), serverNow: now };
      const c = snapshot || catalog.find(c => c.id === body.caseId);
      if (!c) throw new CaseBattleError('Кейс зараз недоступний.', 404);
      return { case: summary(c), items: c.pool.map((s, i) => ({ ...s, chance: c.weights[i] * 100 })) };
    }
    if (!['list', 'status', 'create', 'join', 'leave', 'bots'].includes(action)) throw new CaseBattleError('Невідома дія Case Battle.', 400);
    const index = await this.index(), rooms = [];
    for (const id of index) {
      let preview = await this.preview(id);
      if (preview && (preview.status === 'open' && now >= preview.createdAt + WAIT_MS || preview.status === 'cancelled' && !preview.paid || preview.status === 'running' && now >= preview.finishAt && !preview.paid)) {
        await this.maintain(await this.room(id), now); preview = await this.preview(id);
      }
      if (preview) rooms.push(preview);
    }
    let own = identity ? await this.wallet(identity, { action: 'read', revision: body.revision }) : null;
    const operation = identity && UUID.test(String(body.ticketId || '')) ? await this.storage.get(this.opKey(identity.accountId, body.ticketId)) : null;
    let selected = own?.lock?.roomId || operation?.roomId || body.roomId;
    let room = UUID.test(String(selected || '')) ? await this.room(selected) : null;
    if (room) await this.maintain(room, now);
    if (identity && ['list', 'status'].includes(action) && operation?.status === 'prepared')
      return this.action({ ...body, action: 'join', roomId: operation.roomId }, identity);
    if (action === 'create' || action === 'join') {
      if (!identity || !UUID.test(String(body.ticketId || ''))) throw new CaseBattleError('Потрібен серверний профіль.', 401);
      const opKey = this.opKey(identity.accountId, body.ticketId);
      let op = operation;
      if (op?.status === 'cancelled' || op?.status === 'rejected') throw new CaseBattleError('Цю участь уже скасовано.');
      if (op?.status === 'joined') room = await this.room(op.roomId);
      else {
        if (!op) {
          if (own.lock) throw new CaseBattleError('Спочатку заверши поточний Case Battle.');
          if (action === 'create') {
            if (!Number.isInteger(body.capacity) || body.capacity < 2 || body.capacity > 4 || !Array.isArray(body.cases) || !body.cases.length || body.cases.length > CB_MAX_CASES)
              throw new CaseBattleError('Обери 2–4 гравців і від 1 до 50 кейсів.', 400);
            const active = rooms.filter(r => r.status === 'open' || (r.status === 'running' && now < r.finishAt));
            if (active.length >= 60) throw new CaseBattleError('Усі кімнати зайняті. Приєднайся до наявної.');
            const catalog = await this.options.catalog(), pools = {};
            for (const id of body.cases) { const c = catalog.find(c => c.id === id); if (!c) throw new CaseBattleError('Один із кейсів зараз недоступний.'); pools[id] = c; }
            const seed = hex(crypto.getRandomValues(new Uint8Array(32)));
            room = { id: crypto.randomUUID(), createdAt: now, capacity: body.capacity, cases: body.cases, pools,
              cost: pc(body.cases.reduce((sum, id) => sum + pools[id].cost, 0)), players: [], status: 'open', seed, seedHash: await cbHash(seed) };
            if (encoder.encode(JSON.stringify(room)).byteLength > 1500000) throw new CaseBattleError('Набір завеликий. Зменш кількість різних кейсів.');
            room.maxRewards = body.capacity * body.cases.length;
            room.rewardBytes = room.maxRewards * (Math.max(...Object.values(pools).flatMap(c => c.pool.map(s => encoder.encode(JSON.stringify(s)).byteLength))) + 400);
            if (encoder.encode(JSON.stringify(room)).byteLength + room.rewardBytes > 1900000) throw new CaseBattleError('Набір завеликий. Зменш кількість різних кейсів.');
            if (Math.round(Number(body.expectedCost) * 100) !== Math.round(room.cost * 100)) throw new CaseBattleError('Ціна набору змінилася. Перевір кошик ще раз.', 409, 'case_battle_requote');
            await this.putRoom(room);
          } else {
            room = UUID.test(String(body.roomId || '')) ? await this.room(body.roomId) : null;
            if (!room || room.status !== 'open' || now >= room.createdAt + WAIT_MS || room.players.length >= room.capacity) throw new CaseBattleError('Кімната вже заповнена або закрита.');
            if (Math.round(Number(body.expectedCost) * 100) !== Math.round(room.cost * 100)) throw new CaseBattleError('Перевір актуальну ціну кімнати.', 409, 'case_battle_requote');
          }
          op = { status: 'prepared', roomId: room.id, ticketId: body.ticketId };
          await this.storage.put(opKey, op);
        } else room = await this.room(op.roomId);
        // A crash after publishing the seat but before its operation receipt
        // must not refund a player in an already running/full room.
        const accepted = room?.players.some(p => p.accountId === identity.accountId && p.ticketId === body.ticketId);
        if (accepted) {
          await this.storage.put(opKey, { ...op, status: 'joined' });
          const keep = await this.index();
          if (!keep.includes(room.id)) await this.storage.put('case-battle:index', [...keep, room.id]);
        } else {
        try { await this.wallet(identity, { action: 'charge', ticketId: body.ticketId, roomId: room.id, cost: room.cost, maxRewards: room.maxRewards, rewardBytes: room.rewardBytes }); }
        catch (e) { if (e.code === 'case_battle_rejected') { op.status = 'rejected'; await this.storage.put(opKey, op); } throw e; }
        if (!room || room.status !== 'open' || Date.now() >= room.createdAt + WAIT_MS || room.players.length >= room.capacity) {
          await this.wallet(identity, { action: 'refund', ticketId: body.ticketId });
          op.status = 'cancelled'; await this.storage.put(opKey, op);
          throw new CaseBattleError('Кімната закрилася. Внесок повернуто.');
        }
        if (!room.players.some(p => p.accountId === identity.accountId)) room.players.push({ accountId: identity.accountId, accountType: identity.accountType,
          recoveryHash: identity.recoveryHash, ticketId: body.ticketId, seatId: crypto.randomUUID(), name: own.name });
        if (room.players.length === room.capacity) await drawCaseBattle(room, Date.now());
        await this.putRoom(room);
        // Store the accepted room before the operation receipt. Retrying after
        // a process interruption discovers the held ticket and the same seat.
        await this.storage.put(opKey, { ...op, status: 'joined' });
        const keep = rooms.filter(r => r.status === 'open' || r.status === 'running' && now < r.finishAt).map(r => r.id);
        await this.storage.put('case-battle:index', [...new Set([...keep, room.id])]);
        }
      }
    }
    if (action === 'bots') {
      if (!identity) throw new CaseBattleError('Потрібен серверний профіль.', 401);
      const seated = room?.players.some(p => !p.bot && p.accountId === identity.accountId && p.ticketId === own?.lock?.ticketId);
      if (!room || !seated) throw new CaseBattleError('Спочатку створи кімнату або приєднайся до неї.');
      if (room.status !== 'open' || now >= room.createdAt + WAIT_MS || room.players.length >= room.capacity)
        throw new CaseBattleError('Кімната вже стартувала або закрилася.');
      const names = CB_BOT_NAMES.filter(name => !room.players.some(p => p.name === name));
      while (room.players.length < room.capacity) {
        const seatId = crypto.randomUUID();
        room.players.push({ bot: true, accountId: `bot:${seatId}`, accountType: 'bot', ticketId: '', seatId, name: names.shift() || `Bot_${room.players.length + 1}` });
      }
      room.withBots = true;
      await drawCaseBattle(room, Date.now());
      await this.putRoom(room);
    }
    if (action === 'leave') {
      if (!identity || !UUID.test(String(body.ticketId || ''))) throw new CaseBattleError('Потрібен серверний профіль.', 401);
      const ticket = own.lock?.ticketId || body.ticketId;
      const player = room?.players.find(p => p.accountId === identity.accountId && p.ticketId === ticket);
      if (room?.status === 'running' && player) { /* Already committed: cannot cancel. */ }
      else {
        await this.storage.put(this.opKey(identity.accountId, ticket), { status: 'cancelled', roomId: room?.id || body.roomId || '' });
        if (room && player) { room.players = room.players.filter(p => p !== player); if (!room.players.length) room.status = 'cancelled'; await this.putRoom(room); }
        await this.wallet(identity, { action: 'refund', ticketId: ticket });
        left = true;
        room = null;
      }
    }
    // Repair a charge whose HTTP response/process was interrupted before the
    // public seat was committed. Status is safe; it never assumes a refund.
    if (own?.lock && action !== 'leave' && !room?.players.some(p => p.accountId === identity.accountId)) {
      const pending = await this.storage.get(this.opKey(identity.accountId, own.lock.ticketId));
      if (pending?.status === 'cancelled' || room?.status === 'cancelled') await this.wallet(identity, { action: 'refund', ticketId: own.lock.ticketId });
      else if (pending?.status === 'prepared') return this.action({ ...body, action: 'join', roomId: room?.id, ticketId: own.lock.ticketId }, identity);
    }
    if (identity) own = await this.wallet(identity, { action: 'read', revision: body.revision });
    const fresh = [];
    for (const id of await this.index()) { const r = await this.preview(id); if (r && (r.status === 'open' || r.status === 'running' && now < r.finishAt)) fresh.push(r.view); }
    return { rooms: fresh, room: publicCaseBattle(room, identity?.accountId, Date.now()), lock: own?.lock || null, profile: own?.profile || null,
      operationStatus: operation?.status || '', left, serverNow: Date.now() };
  }
}
