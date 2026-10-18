import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import worker, { PotuzhnoState } from '../src/worker.mjs';

// Disposable, transaction-serialized storage. No production game requests.
class MemoryStorage {
  values = new Map(); queue = Promise.resolve();
  async get(key) { return structuredClone(this.values.get(key)); }
  async put(key, value) { this.values.set(key, structuredClone(value)); }
  async transaction(fn) {
    const work = this.queue.then(async () => {
      const copy = new Map(structuredClone([...this.values]));
      const result = await fn({ get: async key => structuredClone(copy.get(key)), put: async (key, value) => copy.set(key, structuredClone(value)) });
      this.values = copy; return result;
    });
    this.queue = work.catch(() => {}); return work;
  }
}
const skin = { name: 'AWP | Test', img: 'https://community.akamai.steamstatic.com/economy/image/fixture', price: 25, wear: { code: 'MW' } };
const player = name => ({ name, deviceId: randomUUID(), ticketId: randomUUID(), stakes: [skin] });
function fixture() {
  const objects = new Map();
  const env = {
    POTUZHNO_RATE_LIMIT: { idFromName: name => name, get: () => ({ fetch: async () => Response.json({ allowed: true }) }) },
    POTUZHNO_STATE: { idFromName: name => name, get(name) {
      if (!objects.has(name)) objects.set(name, new PotuzhnoState({ storage: new MemoryStorage() }, env));
      return { fetch: req => objects.get(name).fetch(req) };
    } }
  };
  return { objects, async post(action, who, extra = {}) {
    const response = await worker.fetch(new Request('https://fixture.invalid/api/royale', {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ action, ...who, ...extra })
    }), env);
    return { status: response.status, ...await response.json() };
  } };
}
const realNow = Date.now;
let clock = Date.parse('2026-10-18T18:00:00Z');
Date.now = () => clock;
try {
  for (const capacity of [2, 3, 5, 8]) {
    const game = fixture(), players = Array.from({ length: capacity }, (_, index) => player(`Player ${index + 1}`));
    const created = await game.post('room-create', players[0], { capacity });
    assert.equal(created.status, 'open'); assert.equal(created.maxPlayers, capacity);
    const roomId = created.id;
    const duplicate = await game.post('room-create', players[0], { capacity });
    assert.equal(duplicate.id, roomId); assert.equal(duplicate.participants.length, 1);
    for (let index = 1; index < capacity; index++) {
      const round = await game.post('room-join', players[index], { roomId });
      assert.equal(round.participants.length, index + 1);
      assert.equal(round.status, index + 1 === capacity ? 'countdown' : 'open');
      assert.equal(round.winnerTicketId, '', 'Never reveal the winner before countdown ends');
      if (index + 1 < capacity) assert.equal(round.startAt, 0, 'Two seats do not start a 3/5/8-person room');
    }
    const late = await game.post('room-join', player('Late'), { roomId });
    assert.equal(late.status, 409); assert.equal(late.code, 'royale_not_joined');
    const cancel = await game.post('room-leave', players[0], { roomId });
    assert.equal(cancel.status, 'countdown', 'A full locked roster cannot be changed');
    clock += 4999;
    const before = await game.post('room-status', players[0], { roomId });
    assert.equal(before.status, 'countdown'); assert.equal(before.startInMs, 1);
    clock++;
    const results = await Promise.all(players.map(who => game.post('room-status', who, { roomId })));
    assert.ok(results.every(round => round.status === 'settled' && round.participants.length === capacity));
    assert.equal(new Set(results.map(round => round.winnerTicketId)).size, 1, 'Every participant gets one authoritative winner');
    assert.ok(players.some(who => who.ticketId === results[0].winnerTicketId));
    assert.ok(results.every(round => round.maxPlayers === capacity && round.isRoom));
    const next = await game.post('room-create', player('Next host'), { capacity: 3 });
    assert.notEqual(next.id, roomId);
    const old = await game.post('rooms', players[0]);
    assert.equal(old.round.id, roomId); assert.equal(old.round.winnerTicketId, results[0].winnerTicketId);
    assert.equal(old.round.isSettlementReceipt, true);
    assert.equal((await game.post('room-create', players[0], { capacity })).id, roomId, 'Delayed retry returns receipt, never creates a duplicate room');
    assert.deepEqual([...game.objects.keys()], ['global'], 'All users share the same server-owned room list');
  }
  const game = fixture(), host = player('Host'), guest = player('Guest');
  const created = await game.post('room-create', host, { capacity: 3 });
  const roomId = created.id;
  const contenders = await Promise.all(Array.from({ length: 6 }, (_, i) => game.post('room-join', player(`Race ${i}`), { roomId })));
  assert.equal(contenders.filter(result => result.status === 200 || result.status === 'open' || result.status === 'countdown').length, 2);
  const full = await game.post('room-status', host, { roomId });
  assert.equal(full.participants.length, 3, 'Concurrent joins cannot overfill the last seat');
  const multi = await game.post('room-create', { ...host, ticketId: randomUUID() }, { capacity: 5 });
  assert.equal(multi.status, 409, 'One device cannot occupy multiple active rooms');
  for (const capacity of [1, 9, 3.5, null, 'bad']) assert.equal((await game.post('room-create', player('Invalid'), { capacity })).status, 400);

  const waiting = fixture();
  const first = await waiting.post('room-create', host, { capacity: 5 });
  await waiting.post('room-join', guest, { roomId: first.id });
  assert.equal((await waiting.post('room-leave', host)).status, 'left');
  const transferred = await waiting.post('room-status', guest);
  assert.equal(transferred.participants.length, 1); assert.equal(transferred.hostTicketId, guest.ticketId);
  assert.equal((await waiting.post('room-join', host, { roomId: first.id })).status, 409, 'Acknowledged cancellation closes that exact ticket');
  assert.equal((await waiting.post('room-leave', guest)).status, 'left');
  assert.equal((await waiting.post('rooms', host)).rooms.length, 0, 'Empty rooms disappear');
  const timeout = player('Lost response');
  assert.equal((await waiting.post('room-leave', timeout)).status, 'left');
  assert.equal((await waiting.post('room-create', timeout, { capacity: 3 })).status, 409, 'Delayed create cannot commit after a confirmed refund/cancel');
  const expiring = await waiting.post('room-create', player('Expiry'), { capacity: 3 });
  clock += 12 * 60000 + 1;
  assert.equal((await waiting.post('rooms', host)).rooms.length, 0, 'Unfilled rooms expire without spinning');
  assert.equal((await waiting.post('room-status', host, { roomId: expiring.id })).status, 'idle');

  const legacy = fixture(), oldA = player('Old A'), oldB = player('Old B');
  await legacy.post('join', oldA); await legacy.post('join', oldB);
  clock += 5000;
  const migrated = await legacy.post('rooms', oldA);
  assert.equal(migrated.round.status, 'settled'); assert.equal(migrated.round.participants.length, 2);
  assert.equal(migrated.round.isRoom, false, 'In-flight old-client banks still settle correctly');
} finally { Date.now = realNow; }

const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
const extract = (from, to) => { const start = source.indexOf(from), end = source.indexOf(to, start); assert.ok(start >= 0 && end > start, from); return source.slice(start, end); };
const nodes = new Map();
const node = id => { if (!nodes.has(id)) nodes.set(id, { value: '3', innerHTML: '', textContent: '', disabled: false, classList: { add() {}, remove() {}, toggle() {} }, setAttribute() {} }); return nodes.get(id); };
let requests = 0, refunds = 0, saves = 0, captured, resolveRequest;
const context = vm.createContext({
  document: { getElementById: node }, royaleMode: 'live', royaleLiveTicket: null, royaleLiveSubmitInFlight: false, royaleLiveRevision: 0,
  royaleSelectedRoomId: '', royaleLiveRound: null, royaleInProgress: false, royalePhase: 'collecting', ROYALE_LIVE_MAX_SKINS: 10,
  pendingWager: null, isCaseOpening: false, isFreeCaseOpening: false, royalePlayerSkins: [{ ...skin, id: 'local-1' }], userInventory: [{ ...skin, id: 'local-1' }],
  canUseInventoryItem: () => true, verifiedInventoryMarketPrice: value => value.price, makeUuid: randomUUID,
  beginPendingWager: () => 'wager', normalizeStoredItem: value => value, persistRoyaleLiveTicket() {}, saveState() { saves++; },
  renderInventoryGrid() {}, renderProfileInventory() {}, updateAvatarBadge() {}, renderRoyaleDeck() {}, showToast() {},
  startLiveRoyalePolling() {}, applyLiveRoyaleState() {}, refreshLiveRoyale() {},
  releaseLiveRoyaleReservation() { refunds++; context.royaleLiveTicket = null; },
  royaleLiveRequest: async (...args) => { requests++; captured = args; return new Promise(resolve => { resolveRequest = resolve; }); }
});
vm.runInContext(extract('async function joinLiveRoyale()', 'function startRoyale()'), context);
const firstJoin = context.joinLiveRoyale();
await context.joinLiveRoyale();
assert.equal(requests, 1, 'Double click cannot submit twice or cancel a pending join');
assert.equal(context.userInventory.length, 0); assert.equal(context.royaleLiveTicket.roomMode, true);
assert.equal(captured[0], 'room-create'); assert.equal(captured[3].capacity, 3);
resolveRequest({ status: 'open', participants: [{}], maxPlayers: 3 }); await firstJoin;
assert.equal(context.royaleLiveSubmitInFlight, false);
context.royaleLiveTicket = null; context.royalePlayerSkins = [{ ...skin, id: 'other' }]; context.userInventory = [...context.royalePlayerSkins];
context.royaleSelectedRoomId = randomUUID(); context.royaleLiveRequest = async () => { throw new Error('Timeout'); };
await context.joinLiveRoyale();
assert.equal(refunds, 0, 'Ambiguous network outcomes retain the reservation, not a speculative refund');
assert.equal(context.userInventory.length, 0);
context.royaleLiveTicket = null; context.userInventory = [...context.royalePlayerSkins];
context.royaleLiveRequest = async () => { throw Object.assign(new Error('Full'), { code: 'royale_not_joined' }); };
await context.joinLiveRoyale(); assert.equal(refunds, 1, 'Explicit server rejection can safely refund');
assert.ok(saves >= 3);
console.log('Royale rooms passed: 2/3/5/8 seats, exact-capacity start, atomic last-seat races, one active seat/device, leave/expiry, idempotent receipts, old-client recovery, double-click and ambiguous-network safety.');
