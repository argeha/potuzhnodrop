import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
const worker = readFileSync(new URL('../src/worker.mjs', import.meta.url), 'utf8');
const extract = (text, from, to) => {
  const start = text.indexOf(from), end = text.indexOf(to, start);
  assert.ok(start >= 0 && end > start, from);
  return text.slice(start, end);
};
const noop = () => {};
function fixture({ unguarded = false } = {}) {
  let now = 1000, nextTimer = 0, saved = 0, xp = 0, renders = 0;
  const timers = new Map(), elements = new Map(), pulses = [], toasts = [];
  const state = { riftDate: '2026-10-20', riftRuns: 0, riftBest: 0, pumpkinCoins: 25,
    pumpkins: 0, claimed: [], dailySources: { case: 0, battle: 0, arena: 0 }, cosmetics: { titles: [] } };
  const element = () => ({ textContent: '', style: {}, classList: { add: noop, remove: noop },
    addEventListener(type, fn) { this[type] = fn; }, querySelector: () => null, querySelectorAll: () => [] });
  const makeStage = () => {
    const stage = { ...element(), clientWidth: 280, clientHeight: 210 };
    Object.defineProperty(stage, 'innerHTML', { set(html) {
      if (html.includes('midnightRiftTarget')) {
        elements.set('midnightRiftTarget', { ...element(), parentElement: stage, offsetWidth: 66, offsetHeight: 66 });
        elements.set('riftScore', element()); elements.set('riftTime', element());
      }
    } });
    return stage;
  };
  elements.set('midnightRiftGame', makeStage());
  const root = { ...element(), querySelector: selector => selector === '#pulseCircuit' ? { insertAdjacentHTML: noop } : null };
  Object.defineProperty(root, 'innerHTML', { set() {
    renders++; elements.delete('midnightRiftTarget'); elements.set('midnightRiftGame', makeStage());
  } });
  elements.set('halloweenEvent', root);
  const ctx = vm.createContext({
    Date: class extends Date { static now() { return now; } }, Math,
    document: { getElementById: id => elements.get(id) || null },
    window: { setInterval(fn) { const id = ++nextTimer; timers.set(id, fn); return id; },
      setTimeout(fn) { const id = ++nextTimer; timers.set(id, fn); return id; },
      clearInterval: id => timers.delete(id), clearTimeout: id => timers.delete(id) },
    requestAnimationFrame: fn => fn(), MIDNIGHT_RIFT_RUN_MS: 15000, MIDNIGHT_RIFT_MAX_RUNS: 3,
    gameState: {}, currentUser: { balance: 500 },
    getHalloweenEventStatus: () => ({ active: true, scheduledActive: true, date: '2026-10-20' }),
    getHalloweenEventState: () => state, clampNumber: (v, min, max, fallback) => Number.isFinite(Number(v)) ? Math.max(min, Math.min(max, Number(v))) : fallback,
    communitySnapshot: { rift: { maxHealth: 2500, health: 1744, hits: 9, recent: [] } },
    deferHiddenPageRender: () => false, cleanText: v => String(v || ''), escapeHtml: v => String(v),
    HALLOWEEN_EVENT: { dailyCaps: { case: 2, battle: 1, arena: 1 } }, HALLOWEEN_REWARDS: [],
    HALLOWEEN_COIN_REWARDS: {}, HALLOWEEN_TREAT_COST: 3, halloweenShopExpanded: false, halloweenTreatExpanded: false,
    renderPulseCircuit: noop, renderProfileCosmeticsSummary: noop, updateBalanceUI: noop,
    saveState: () => saved++, addXp: amount => { xp += amount; }, activateSeasonalCosmetic: noop,
    makeUuid: () => 'fixture-rift-pulse', syncCommunity: (...args) => pulses.push(args[2]), soundWin: noop,
    showToast: text => toasts.push(text)
  });
  let parent = extract(source, 'function renderHalloweenEvent()', 'function getIcewireReactorCommunity()');
  if (unguarded) parent = parent.replace('if (!root || midnightRiftRun?.active) return;', 'if (!root) return;');
  vm.runInContext('let midnightRiftRun = null;\n' + parent + extract(source, 'function getMidnightRiftCommunity()', 'function goToNightfallDistrict('), ctx);
  const tap = () => elements.get('midnightRiftTarget')?.click({ preventDefault: noop, stopPropagation: noop });
  return { ctx, state, elements, timers, pulses, toasts, tap, now: ms => { now = ms; },
    tick() { for (const [id, fn] of [...timers]) if (timers.has(id)) fn(); },
    get saved() { return saved; }, get xp() { return xp; }, get renders() { return renders; } };
}

// Reproduce the original failure: a community response renders the parent,
// detaching the live target while its timer continues invisibly.
const broken = fixture({ unguarded: true });
broken.ctx.startMidnightRift(); broken.tap(); broken.now(5000); broken.ctx.renderHalloweenEvent();
assert.equal(broken.elements.has('midnightRiftTarget'), false, 'Original parent-render bug reproduced');
assert.equal(broken.saved, 0, 'The vanished original game was still running');

const live = fixture(); live.ctx.startMidnightRift();
const target = live.elements.get('midnightRiftTarget');
for (let i = 0; i < 30; i++) {
  live.now(1000 + i * 400); live.tap();
  live.ctx.renderMidnightRift(); live.ctx.renderHalloweenEvent();
  assert.equal(live.elements.get('midnightRiftTarget'), target, 'Poll/re-render must preserve the target and score');
}
assert.equal(live.saved, 0); assert.equal(live.renders, 0);
assert.equal(live.elements.get('riftScore').textContent, '30');
live.ctx.startMidnightRift(); assert.equal(live.elements.get('midnightRiftTarget'), target, 'No second overlapping run');
live.now(15999); live.tap(); assert.equal(live.saved, 0, 'A round lasts the full fifteen seconds');
live.now(16000); live.tap(); live.tick();
assert.equal(live.saved, 1); assert.equal(live.state.riftRuns, 1); assert.equal(live.state.riftBest, 31);
assert.equal(live.state.pumpkinCoins, 32); assert.equal(live.xp, 105);
assert.equal(live.ctx.currentUser.balance, 500, 'Rift damage never debits PC');
assert.equal(live.pulses.length, 1); assert.equal(live.pulses[0].damage, 90);
assert.equal(live.timers.size, 0); assert.equal(live.renders, 1, 'Latest parent state renders once after completion');
assert.ok(live.toasts[0].includes('−90 спільної сили') && live.toasts[0].includes('+7'));

// Timer and timeout racing must not double-award. Daily cap is unchanged.
for (let i = 0; i < 2; i++) { live.ctx.startMidnightRift(); live.now(32000 + i * 16000); live.tick(); }
assert.equal(live.saved, 3); assert.equal(live.state.riftRuns, 3);
assert.equal(live.state.pumpkinCoins, 34); assert.equal(live.ctx.currentUser.balance, 500);
live.ctx.startMidnightRift(); assert.equal(live.timers.size, 0); assert.equal(live.saved, 3);

// Target geometry stays below HUD and within narrow/full-width stages.
for (const width of [230, 280, 650]) {
  const node = { style: {}, offsetWidth: 66, offsetHeight: 66, parentElement: { clientWidth: width, clientHeight: 210 } };
  for (let i = 0; i < 1000; i++) {
    live.ctx.positionMidnightRiftTarget(node);
    const x = parseFloat(node.style.left), y = parseFloat(node.style.top);
    assert.ok(x - 33 >= 10 && x + 33 <= width - 10);
    assert.ok(y - 33 >= 42 && y + 33 <= 200);
  }
}

// Actual server damage logic: bounded at 90, health never negative, retries
// ignored, three attempts maximum. It only mutates shared Rift data, not wallets.
const server = vm.createContext({ cleanText: v => String(v || ''), COMMUNITY_RIFT_DAILY_LIMIT: 3, COMMUNITY_RIFT_RECENT_LIMIT: 8,
  boundedInteger: (v, min, max, fallback = 0) => Number.isFinite(Number(v)) ? Math.max(min, Math.min(max, Math.floor(Number(v)))) : fallback });
vm.runInContext(extract(worker, 'function applyCommunityRiftPulse(', 'function normalizeCommunityPlayer('), server);
const rift = { health: 2500, daily: {}, recent: [], hits: 0 }, player = { name: 'Fixture' };
assert.equal(server.applyCommunityRiftPulse(rift, 'fixture', player, { id: '1', damage: 999 }, 100), true);
assert.equal(rift.health, 2410); assert.equal(rift.recent[0].damage, 90);
assert.equal(server.applyCommunityRiftPulse(rift, 'fixture', player, { id: '1', damage: 90 }, 100), false);
server.applyCommunityRiftPulse(rift, 'fixture', player, { id: '2', damage: 90 }, 100);
server.applyCommunityRiftPulse(rift, 'fixture', player, { id: '3', damage: 90 }, 100);
assert.equal(server.applyCommunityRiftPulse(rift, 'fixture', player, { id: '4', damage: 90 }, 100), false);
assert.equal(rift.health, 2230); assert.equal(rift.hits, 3);
rift.health = 10;
server.applyCommunityRiftPulse(rift, 'other', player, { id: '5', damage: 90 }, 100);
assert.equal(rift.health, 0);
assert.equal(server.applyCommunityRiftPulse(rift, 'other', player, { id: '6', damage: 90 }, 100), false);
assert.ok(source.includes('15 секунд на спробу. Удари зменшують силу Розлому, а не твій баланс.'));
console.log('Midnight Rift passed: original closure reproduced, active parent/poll protection, full 15s deadline, one-time reward, three-attempt cap, unchanged PC, bounded damage and accessible target geometry.');
