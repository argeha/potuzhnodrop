import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import worker, { PotuzhnoState } from '../src/worker.mjs';
import { CB_MAX_CASES, CB_COUNTDOWN_MS, CB_ROUND_MS, caseBattleRoll, cbHash, drawCaseBattle, buildCaseBattleCatalog } from '../src/case-battle.mjs';

class MemoryStorage {
  values = new Map(); queue = Promise.resolve(); failKey = '';
  async get(key) { return structuredClone(this.values.get(key)); }
  async put(key, value) { if (this.failKey && key.includes(this.failKey)) { this.failKey = ''; throw new Error('Injected interrupted write'); } this.values.set(key, structuredClone(value)); }
  async delete(key) { return this.values.delete(key); }
  async transaction(fn) {
    const task = this.queue.then(async () => {
      const copy = new Map(structuredClone([...this.values]));
      const result = await fn({ get: async key => structuredClone(copy.get(key)), put: async (key, value) => copy.set(key, structuredClone(value)), delete: async key => copy.delete(key) });
      this.values = copy; return result;
    }); this.queue = task.catch(() => {}); return task;
  }
}
export const catalogFixture = Array.from({ length: 140 }, (_, i) => ({ id: `cb-skin-${i}`, name: `${i % 2 ? 'AK-47' : 'AWP'} | Fixture ${i}`,
  weapon: { name: i % 2 ? 'AK-47' : 'AWP' }, category: { name: 'Rifles' }, rarity: { name: ['Consumer Grade', 'Industrial Grade', 'Mil-Spec Grade', 'Restricted', 'Classified', 'Covert'][i % 6], color: '#b24cff' },
  image: 'https://community.akamai.steamstatic.com/economy/image/fixture', wears: i % 9 ? ['Factory New', 'Minimal Wear', 'Field-Tested', 'Well-Worn', 'Battle-Scarred'] : ['Minimal Wear', 'Field-Tested'] }));
export function createCaseBattleFixture(skins = catalogFixture) {
  const objects = new Map(), storages = new Map();
  const env = {
    POTUZHNO_RATE_LIMIT: { idFromName: name => name, get: () => ({ fetch: async () => Response.json({ allowed: true }) }) },
    POTUZHNO_ADMIN: { idFromName: name => name, get: () => ({ fetch: async () => Response.json({ config: { features: {}, hiddenCaseIds: [], economy: { casePriceMultiplier: 1 } } }) }) },
    POTUZHNO_STATE: { idFromName: name => name, get(name) {
      if (name === 'catalog') return { fetch: async () => Response.json(skins) };
      if (!objects.has(name)) { if (!storages.has(name)) storages.set(name, new MemoryStorage()); objects.set(name, new PotuzhnoState({ storage: storages.get(name) }, env)); }
      return { fetch: request => objects.get(name).fetch(request) };
    } },
  };
  async function post(path, body, cookie = '') {
    const response = await worker.fetch(new Request(`https://fixture.invalid${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(cookie ? { Cookie: cookie } : {}) }, body: JSON.stringify(body) }), env);
    return { ...(await response.json()), httpStatus: response.status };
  }
  const cb = (player, action, extra = {}) => post('/api/case-battle', { ...player, action, ...extra });
  async function player(name, compact = false, balance = 100000) {
    const identity = { identity: 'cloud', accountId: randomUUID(), recoveryCode: `${randomUUID()}${randomUUID()}`, ticketId: randomUUID() };
    const created = await post('/api/profile/sync', { ...identity, action: 'create', payload: { balance, inventory: [], ...(compact ? { inventoryEncoding: 'compact-v1' } : {}), gameState: { economyVersion: 'balanced-v2', pricingVersion: 'stable-catalog-v1' }, account: { nick: name } } });
    assert.equal(created.httpStatus, 200); return identity;
  }
  return { env, objects, storages, post, cb, player };
}

async function tests() {
  const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
  const section = (from, to) => { const a = source.indexOf(from), b = source.indexOf(to, a); assert.ok(a >= 0 && b > a); return source.slice(a, b); };
  const normalized = catalogFixture.map(s => ({ ...s, weapon: s.weapon.name, category: s.category.name, rarity: s.rarity.name, img: s.image }));
  const context = vm.createContext({ Math, Date, CS2_SKINS: normalized, _casePoolCache: new Map(),
    CASE_TARGET_RETURN_RATE: .88, CASE_MAX_RETURN_RATE: .90, CASE_MIN_LOSS_PRICE_RATIO: .84, getRuntimeEconomy: () => ({ casePriceMultiplier: 1 }),
    getRuntimeCaseConfig: () => null, isUsableSkin: () => true, getSkinKey: s => s.id,
    clampNumber: (v, min, max, fallback) => Number.isFinite(Number(v)) ? Math.max(min, Math.min(max, Number(v))) : fallback });
  for (const [from, to] of [['const WEAR_TIERS = [', 'let CS2_SKINS = ['], ['function findWearTier(', 'let currentUser ='],
    ['function verifiedMarketPriceForWear(', 'function marketQuoteMeta('], ['function skinNameIncludes(', '// Legacy case labels'],
    ['function resolveCaseConfig(', 'function getCaseWishlistMatches('], ['const _dropChanceCache =', 'function formatCaseChance(']]) vm.runInContext(section(from, to), context);
  for (const c of buildCaseBattleCatalog(catalogFixture, context.stableCatalogPrice)) {
    assert.equal(c.cost, context.getCaseCost(c.id), `Normal case and Battle share price: ${c.id}`);
    const pool = context.getCaseSkinPool(c.id);
    assert.deepEqual(c.pool.map(s => s.id), Array.from(pool, s => s.id));
    c.pool.forEach((s, i) => assert.ok(Math.abs(c.weights[i] * 100 - context.getItemDropChance(pool[i], c.id)) < 1e-10, 'Same published drop odds'));
  }
  const fixed = { id: 'fixed-proof-room', seed: 'deterministic-regression-seed', cases: ['one', 'one'], pools: { one: { pool: [{ id: 'skin', name: 'Same item', variants: [{ code: 'FT', name: 'Field-Tested', price: 20, probability: 1 }] }], weights: [1] } },
    players: [{ seatId: 'a' }, { seatId: 'b' }, { seatId: 'c' }] };
  await drawCaseBattle(fixed, 1000); assert.equal(fixed.tieSeatIds.length, 3, 'Tie draw contains every tied leader');
  assert.equal(fixed.winnerSeatId, ['a', 'b', 'c'][Math.floor(await caseBattleRoll(fixed.seed, `${fixed.id}:tie`) * 3)]);
  let now = 1792420000000; const realNow = Date.now; Date.now = () => now;
  try {
    for (const capacity of [2, 3, 4]) {
      const f = createCaseBattleFixture(), players = await Promise.all(Array.from({ length: capacity }, (_, i) => f.player(`P${i}`, i % 2 === 0)));
      const catalog = await f.cb(null, 'catalog');
      const c = catalog.cases.find(c => c.id === 'farm_rush'), d = catalog.cases.find(c => c.id === 'awp_king');
      const cases = [c.id, c.id, d.id], expectedCost = Math.round((2 * c.cost + d.cost) * 100) / 100;
      let room = (await f.cb(players[0], 'create', { capacity, cases, expectedCost, price: .01, winnerSeatId: 'forged' })).room;
      assert.equal(room.cost, expectedCost, 'Basket cost sums each repeated case, never a client price');
      assert.equal(room.players.length, 1); assert.equal(room.status, 'open'); assert.equal(room.seed, ''); assert.equal(room.winnerSeatId, '');
      for (let i = 1; i < capacity; i++) {
        room = (await f.cb(players[i], 'join', { roomId: room.id, expectedCost })).room;
        assert.equal(room.status, i === capacity - 1 ? 'countdown' : 'open');
      }
      assert.equal(room.players.length, capacity); assert.ok(room.players.every(p => p.drops.length === 0));
      const id = room.id;
      const charged = await f.cb(players[0], 'status', { roomId: id });
      assert.equal(charged.profile.payload.balance, 100000 - expectedCost);
      const blocked = await f.post('/api/profile/sync', { ...players[0], action: 'save', revision: charged.profile.revision, payload: { ...charged.profile.payload, balance: 999999 } });
      assert.equal(blocked.code, 'case_battle_active');
      const leave = await f.cb(players[0], 'leave', { roomId: id }); assert.equal(leave.room.status, 'countdown', 'Cannot refund after the last seat commits'); assert.equal(leave.left, false);
      now += CB_COUNTDOWN_MS + CB_ROUND_MS;
      const one = (await f.cb(players[0], 'status', { roomId: id })).room;
      assert.equal(one.revealed, 1); assert.ok(one.players.every(p => p.drops.length === 1)); assert.equal(one.seed, '');
      now += 2 * CB_ROUND_MS;
      const result = await f.cb(players[0], 'status', { roomId: id }); room = result.room;
      assert.equal(room.status, 'settled'); assert.equal(room.revealed, 3); assert.equal(await cbHash(room.seed), room.seedHash);
      const max = Math.max(...room.players.map(p => Math.round(p.total * 100)));
      assert.equal(Math.round(room.players.find(p => p.seatId === room.winnerSeatId).total * 100), max);
      const winners = room.players.filter(p => Math.round(p.total * 100) === max);
      assert.equal(winners[Math.floor(await caseBattleRoll(room.seed, `${id}:tie`) * winners.length)].seatId, room.winnerSeatId);
      for (const p of players) {
        const view = await f.cb(p, 'status', { roomId: id }); const account = view.profile.payload;
        const win = view.room.players.find(p => p.isMine).seatId === room.winnerSeatId;
        assert.equal(account.inventory.length, win ? capacity * 3 : 0);
        assert.equal(account.balance, 100000 - expectedCost); assert.equal(view.lock, null);
        assert.equal(account.gameState.caseBattleHistory.length, 1);
        assert.equal(view.room.winnerSeatId, room.winnerSeatId);
        await f.cb(p, 'create', { capacity, cases, expectedCost });
        const retry = await f.cb(p, 'status', { roomId: id }); assert.equal(retry.profile.payload.inventory.length, account.inventory.length, 'Retry neither charges again nor reissues skins');
      }
      assert.ok(room.players.flatMap(p => p.drops).every(s => ['FN', 'MW', 'FT', 'WW', 'BS'].includes(s.wear.code)), 'Only supported exterior codes');
      const serialized = JSON.stringify(result); assert.ok(!serialized.includes('recoveryHash') && !serialized.includes('recoveryCode') && !serialized.includes('accountId'));
    }
    const f = createCaseBattleFixture(), host = await f.player('Host'), guests = await Promise.all(Array.from({ length: 6 }, (_, i) => f.player(`Race ${i}`)));
    const c = (await f.cb(null, 'catalog')).cases.find(c => c.id === 'farm_rush');
    let created = await f.cb(host, 'create', { capacity: 3, cases: [c.id], expectedCost: c.cost });
    const attempts = await Promise.all(guests.map(g => f.cb(g, 'join', { roomId: created.room.id, expectedCost: c.cost })));
    assert.equal(attempts.filter(v => v.httpStatus === 200).length, 2, 'Concurrent last-seat entries cannot overfill');
    assert.equal((await f.cb({ ...host, ticketId: randomUUID() }, 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost })).httpStatus, 409);
    assert.equal((await f.cb({ ...host, recoveryCode: `${randomUUID()}${randomUUID()}` }, 'status')).httpStatus, 403);
    assert.equal((await f.cb({ identity: 'steam', accountId: host.accountId }, 'status')).httpStatus, 401, 'Forged Steam identity is not accepted');
    const g = createCaseBattleFixture(), owner = await g.player('Leave');
    created = await g.cb(owner, 'create', { capacity: 4, cases: [c.id, c.id], expectedCost: 2 * c.cost });
    const refund = await g.cb(owner, 'leave'); assert.equal(refund.profile.payload.balance, 100000); assert.equal(refund.lock, null); assert.equal(refund.left, true);
    const twice = await g.cb(owner, 'leave'); assert.equal(twice.profile.payload.balance, 100000);
    assert.equal((await g.cb(owner, 'create', { capacity: 4, cases: [c.id], expectedCost: c.cost })).httpStatus, 409, 'Delayed create cannot revive cancelled operation');
    const cancelledBefore = await g.player('Cancel before'); await g.cb(cancelledBefore, 'leave');
    assert.equal((await g.cb(cancelledBefore, 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost })).httpStatus, 409);
    const expiry = await g.player('Expire'); created = await g.cb(expiry, 'create', { capacity: 3, cases: [c.id], expectedCost: c.cost });
    now += 12 * 60000 + 1;
    const expired = await g.cb(expiry, 'status'); assert.equal(expired.lock, null); assert.equal(expired.profile.payload.balance, 100000);
    for (const config of [{ capacity: 5, cases: [c.id] }, { capacity: 2, cases: [] }, { capacity: 2, cases: Array(CB_MAX_CASES + 1).fill(c.id) }, { capacity: 2, cases: ['fake'] }])
      assert.notEqual((await g.cb(await g.player('Invalid'), 'create', { ...config, expectedCost: .01 })).httpStatus, 200);
    const poor = await g.player('Poor', false, .01); assert.equal((await g.cb(poor, 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost })).httpStatus, 409);
    const quote = await g.player('Requote'); assert.equal((await g.cb(quote, 'create', { capacity: 2, cases: [c.id], expectedCost: .01 })).code, 'case_battle_requote');
    const longHost = await g.player('50 cases'), longGuest = await g.player('50 cases guest');
    const long = await g.cb(longHost, 'create', { capacity: 2, cases: Array(CB_MAX_CASES).fill(c.id), expectedCost: Math.round(CB_MAX_CASES * c.cost * 100) / 100 });
    assert.equal(long.room.cases.length, 50);
    await g.cb(longGuest, 'join', { roomId: long.room.id, expectedCost: long.room.cost });
    now += CB_COUNTDOWN_MS + CB_MAX_CASES * CB_ROUND_MS;
    const longResult = await g.cb(longHost, 'status'); assert.equal(longResult.room.revealed, 50); assert.ok(longResult.room.players.every(p => p.drops.length === 50));
    // Website and Android sessions resolve to the same authenticated account.
    const mobile = createCaseBattleFixture(), steamId = '76561198000000001';
    const stub = name => mobile.env.POTUZHNO_STATE.get(name);
    await stub(`steam-account:${steamId}`).fetch(new Request('https://internal/__internal/steam-account', { method: 'POST', body: JSON.stringify({ action: 'create', steamId, payload: { balance: 100000, inventory: [], gameState: {}, account: { nick: 'Steam QA' } } }) }));
    const tokens = ['a'.repeat(64), 'b'.repeat(64)];
    for (const token of tokens) await stub(`mobile:${token}`).fetch(new Request('https://internal/__internal/mobile-session', { method: 'POST', body: JSON.stringify({ steamId, createdAt: now - 100, expiresAt: now + 100000 }) }));
    async function mobileCb(token, action, extra = {}) {
      const response = await worker.fetch(new Request('https://fixture.invalid/api/case-battle', { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer m1_${token}`, Origin: 'https://localhost' },
        body: JSON.stringify({ identity: 'steam', ticketId: extra.ticketId || randomUUID(), action, ...extra }) }), mobile.env);
      return { ...(await response.json()), httpStatus: response.status };
    }
    const shared = await mobileCb(tokens[0], 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost });
    assert.equal(shared.httpStatus, 200);
    const secondDevice = await mobileCb(tokens[1], 'status'); assert.equal(secondDevice.lock.roomId, shared.room.id); assert.equal(secondDevice.profile.payload.balance, 100000 - c.cost);
    assert.equal((await mobileCb(tokens[1], 'join', { roomId: shared.room.id, expectedCost: c.cost })).httpStatus, 409, 'A second session cannot occupy a second seat for one Steam identity');

    // Restart between wallet debit and seat publication. The retained operation
    // is replayed safely, not refunded speculatively or charged a second time.
    const interrupted = await g.player('Interrupted'); const global = g.storages.get('global');
    const originalPut = global.put.bind(global); let breakOnce = true;
    global.put = async (key, value) => { if (breakOnce && key.startsWith('case-battle:room:') && value.players?.length) { breakOnce = false; throw new Error('Injected process interruption'); } return originalPut(key, value); };
    const oldError = console.error; console.error = () => {};
    let lost; try { lost = await g.cb(interrupted, 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost }); } finally { console.error = oldError; }
    assert.equal(lost.httpStatus, 503); g.objects.delete('global');
    const repaired = await g.cb(interrupted, 'status'); assert.equal(repaired.room.players.length, 1); assert.equal(repaired.profile.payload.balance, 100000 - c.cost);
    assert.equal((await g.cb(interrupted, 'leave')).profile.payload.balance, 100000);

    // Crash after publishing a full room, before acknowledging the operation.
    const last = await g.player('Last'), first = await g.player('First');
    const open = await g.cb(first, 'create', { capacity: 2, cases: [c.id], expectedCost: c.cost });
    const store = g.storages.get('global'), put = store.put.bind(store); let failReceipt = true;
    store.put = async (key, value) => { if (failReceipt && key.endsWith(`:${last.ticketId}`) && value.status === 'joined') { failReceipt = false; throw new Error('Lost acknowledgement'); } return put(key, value); };
    console.error = () => {}; try { await g.cb(last, 'join', { roomId: open.room.id, expectedCost: c.cost }); } finally { console.error = oldError; }
    g.objects.delete('global');
    const accepted = await g.cb(last, 'join', { roomId: open.room.id, expectedCost: c.cost });
    assert.equal(accepted.room.status, 'countdown'); assert.ok(accepted.lock); assert.equal(accepted.profile.payload.balance, 100000 - c.cost);
  } finally { Date.now = realNow; }
  console.log('Case Battle passed: summed/repeated cases, 2/3/4 seats, full-only start, authoritative debits/drops, hidden future results, weighted wear, ties, same-account protection, atomic last seat, refunds/expiry, CAS locks, compact rewards and crash/retry recovery.');
}
if (process.argv[1] && new URL(import.meta.url).pathname.toLowerCase().endsWith(process.argv[1].replaceAll('\\', '/').toLowerCase())) await tests();
