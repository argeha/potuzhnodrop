import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

// Disposable inventory only. Never reads a browser save or calls game APIs.
const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const extract = (from, to) => {
  const start = source.indexOf(from), end = source.indexOf(to, start);
  assert.ok(start >= 0 && end > start, `Missing production section: ${from}`);
  return source.slice(start, end);
};
const constants = extract('const CONTRACT_RETURN_MIN', 'const DAILY_CALENDAR_REWARDS');
const contract = extract('let contractPickerLimit', '/* ===== LIVE SKIN STRIP');
const noop = () => {};
const elements = new Map();
const element = id => {
  if (!elements.has(id)) elements.set(id, {
    value: '', textContent: '', innerHTML: '', disabled: false,
    classList: { add: noop, remove: noop, toggle: noop }, setAttribute: noop,
    querySelectorAll: () => [],
  });
  return elements.get(id);
};
const slots = Array.from({ length: 5 }, (_, id) => element(`slot-${id}`));
let random = 0;
const ctx = vm.createContext({
  Math: Object.assign(Object.create(Math), { random: () => random }),
  document: { getElementById: element, querySelectorAll: () => slots },
  CS2_SKINS: [], userInventory: [], contractItems: [], contractActiveSlot: 0,
  getCatalogWearVariants: skin => skin.variants || [skin], getSkinKey: skin => skin.id,
  getWear: skin => skin.wear || { code: 'FT' }, getSkinImageSrc: () => '/assets/brand/potuzhno-mark.svg',
  escapeHtml: value => String(value), roundPc: value => Math.round(value * 100) / 100,
  verifiedInventoryMarketPrice: item => Number(item?.price) || 0,
  formatCreditValue: String, formatCredits: value => `${value} PC`,
  canUseInventoryItem: item => ctx.userInventory.some(owned => owned.id === item.id && !owned.inventoryProtected && !owned.accountBound),
  isInventoryMutationBusy: () => ctx.busy, busy: false, isCaseOpening: false, isFreeCaseOpening: false,
  currentUser: { balance: 99 }, gameState: { stats: {}, daily: {}, weekly: {} },
  selectedInputSkin: null, multiInputSkins: [], XP_CONTRACT: 20,
  showToast: message => { ctx.message = message; }, openModal: noop, closeModal: noop,
  makeDemoItem: skin => ({ ...skin, id: `new-${++ctx.outputs}` }), outputs: 0,
  historySkinSnapshot: item => ({ ...item }), appendRoundHistory: record => { ctx.history = record; },
  ensureDailyState: noop, ensureWeeklyState: noop, updateAllTimeOnContract: noop,
  addXp: noop, checkAchievements: noop, saveState: noop, renderInventoryGrid: noop,
  renderProfileInventory: noop, updateAvatarBadge: noop, renderGameHub: noop,
  renderMultiSlots: noop, recalculateUpgrade: noop, requestInventoryMarketPrice: noop,
  addActivityEvent: noop, soundWin: noop, displayCaseDropResult: noop,
  setTimeout, clearTimeout,
});
vm.runInContext(constants + contract, ctx);
const variant = (id, price, code = 'FT') => ({ id, name: `QA ${id}`, price, wear: { code } });
const catalog = [variant('below', 54), variant('min', 55), variant('low', 75), variant('low-max', 95),
  variant('gap', 100), variant('profit-min', 105), variant('profit', 140), variant('max', 180), variant('above', 181),
  variant('profit', 140), variant('profit', 150, 'FN')];
ctx.CS2_SKINS = catalog;
const pools = ctx.getContractResultPools(100);
assert.deepEqual(Array.from(pools.lower, item => item.price), [55, 75, 95]);
assert.deepEqual(Array.from(pools.higher, item => item.price), [105, 140, 180, 150]);
assert.equal(ctx.pickContractResult(pools, .299999, 0).price, 105);
assert.equal(ctx.pickContractResult(pools, .30, 0).price, 55);
let higherCount = 0;
for (let index = 0; index < 10_000; index++) {
  const result = ctx.pickContractResult(pools, index / 10_000, .999999);
  if (result.price > 100) higherCount++;
}
assert.equal(higherCount, 3000, 'Displayed 30/70 split matches the actual branch boundaries');
assert.equal(ctx.pickContractResult({ lower: pools.lower, higher: [] }), null);
assert.equal(ctx.pickContractResult({ lower: [], higher: pools.higher }), null);

// The bundled catalogue uses the real wear and fixed-price functions too,
// not legacy price fields or a synthetic multiplier applied to an output.
const real = vm.createContext({
  Math, MAX_STORED_ITEM_VALUE: 1_000_000,
  cleanText: (value, length = 160) => String(value || '').trim().slice(0, length),
  cleanColor: value => value || '#b0c3d9', cleanImageUrl: value => String(value || ''),
  clampNumber: (value, min, max, fallback) => Number.isFinite(Number(value)) ? Math.min(max, Math.max(min, Number(value))) : fallback,
  normalizeSkinName: value => String(value || '').toLowerCase(),
  getSkinKey: skin => String(skin.id),
});
vm.runInContext(extract('const WEAR_TIERS = [', 'const MAX_STORED_ITEM_VALUE =')
  + extract('function findWearTier(', 'let currentUser =')
  + extract('function verifiedMarketPriceForWear(', 'function marketQuoteMeta(')
  + constants + extract('function getContractResultPools(', 'function pickContractSlot('), real);
for (const total of [100, 200]) {
  const actual = real.getContractResultPools(total);
  assert.ok(actual.lower.length && actual.higher.length, `Bundled catalogue offers both outcomes for ${total} PC`);
  const higher = real.pickContractResult(actual, 0, .5);
  assert.ok(higher.price > total);
  assert.equal(higher.price, real.verifiedMarketPriceForWear(higher), 'Output keeps its actual fixed catalogue/wear price');
}
const sparse = real.getContractResultPools(500);
assert.equal(real.pickContractResult(sparse), null, 'Sparse boot catalogue must never quietly promise an unavailable branch');
assert.ok(source.includes("if (id === 'contract') void prepareContractPage();"));
let finishCatalog, catalogCalls = 0;
ctx.completeSkinCatalogReady = false; ctx.currentPage = 'contract';
ctx.loadCompleteSkinCatalog = () => { catalogCalls++; return new Promise(resolve => { finishCatalog = resolve; }); };
const loading = ctx.prepareContractPage();
await ctx.prepareContractPage(); assert.equal(catalogCalls, 1, 'Coalesce duplicate catalogue preparation');
finishCatalog(); await loading;
ctx.completeSkinCatalogReady = true; await ctx.prepareContractPage(); assert.equal(catalogCalls, 1);

function reset() {
  ctx.userInventory = Array.from({ length: 5 }, (_, id) => variant(`owned-${id}`, 20));
  ctx.contractItems = [...ctx.userInventory];
  ctx.CS2_SKINS = catalog; ctx.outputs = 0; ctx.busy = false;
  ctx.gameState = { stats: {}, daily: {}, weekly: {} };
}
reset(); ctx.renderContractSlots();
assert.equal(element('contractExecuteBtn').disabled, false);
assert.equal(element('contractProgress').textContent, 'Обрано 5 із 5');
const spare = variant('not-selected', 999);
ctx.userInventory.push(spare);
await ctx.executeContract();
assert.equal(ctx.outputs, 1); assert.equal(ctx.userInventory.length, 2);
assert.equal(ctx.userInventory.includes(spare), true);
assert.ok(ctx.history.targetValue > ctx.history.inputValue, 'A settled contract can produce a skin worth more than all 5 inputs');
assert.equal(ctx.history.inputValue, 100); assert.equal(ctx.currentUser.balance, 99);
assert.equal(element('contractExecuteBtn').disabled, true);
assert.equal(ctx.contractItems.filter(Boolean).length, 0);

reset(); random = .999999;
await Promise.all([ctx.executeContract(), ctx.executeContract()]);
assert.equal(ctx.outputs, 1, 'Double activation consumes one set of inputs only');
assert.ok(ctx.history.targetValue < ctx.history.inputValue);
for (const restriction of ['protected', 'bound', 'duplicate', 'missing', 'unpriced', 'busy', 'no-higher', 'no-lower']) {
  reset();
  if (restriction === 'protected') ctx.userInventory[0].inventoryProtected = true;
  if (restriction === 'bound') ctx.userInventory[0].accountBound = true;
  if (restriction === 'duplicate') ctx.contractItems.fill(ctx.userInventory[0]);
  if (restriction === 'missing') ctx.userInventory.shift();
  if (restriction === 'unpriced') ctx.userInventory[0].price = 0;
  if (restriction === 'busy') ctx.busy = true;
  if (restriction === 'no-higher') ctx.CS2_SKINS = catalog.filter(skin => skin.price < 100);
  if (restriction === 'no-lower') ctx.CS2_SKINS = catalog.filter(skin => skin.price > 100);
  const before = JSON.stringify(ctx.userInventory);
  await ctx.executeContract();
  assert.equal(ctx.outputs, 0, restriction);
  assert.equal(JSON.stringify(ctx.userInventory), before, restriction);
  assert.equal(ctx.currentUser.balance, 99, restriction);
}
ctx.renderContractSlots();
assert.equal(element('contractExecuteBtn').disabled, true, 'Missing branch is explained before the exchange');

reset();
ctx.contractItems = [null, null, null, null, null];
ctx.userInventory = Array.from({ length: 10_000 }, (_, id) => variant(`item-${id}`, 20));
ctx.renderContractPicker();
assert.equal((element('contractPickGrid').innerHTML.match(/data-contract-pick=/g) || []).length, 48);
assert.equal((element('contractPickGrid').innerHTML.match(/loading="lazy"/g) || []).length, 48);
ctx.showMoreContractItems();
assert.equal((element('contractPickGrid').innerHTML.match(/data-contract-pick=/g) || []).length, 96);
element('contractPickSearch').value = 'item-9999'; ctx.renderContractPicker();
assert.equal((element('contractPickGrid').innerHTML.match(/data-contract-pick=/g) || []).length, 1);
assert.ok(element('contractPickGrid').innerHTML.includes('item-9999'));
for (const id of ['contractProgress', 'contractHint', 'contractExecuteBtn', 'contractPickSearch', 'contractPickMore']) assert.ok(html.includes(`id="${id}"`));
assert.equal((html.match(/<button type="button" class="contract-slot"/g) || []).length, 5);
assert.ok(html.includes('30%') && html.includes('70%'));

// Repeated hidden-page updates are coalesced; opening reads the latest data.
const page = { dataset: { page: 'tasks' }, classList: { contains: () => hidden } };
const root = { closest: () => page };
let hidden = true, rendered = 0, latest = 1, observed;
const visual = vm.createContext({});
vm.runInContext(extract('const deferredPageRenders =', 'function showPage('), visual);
function render() {
  if (visual.deferHiddenPageRender(root, render)) return;
  rendered++; observed = latest;
}
for (let index = 0; index < 100; index++) render();
assert.equal(rendered, 0);
latest = 99; hidden = false; visual.flushDeferredPageRenders('tasks');
assert.equal(rendered, 1); assert.equal(observed, 99);
visual.flushDeferredPageRenders('tasks'); assert.equal(rendered, 1);
hidden = true; render(); hidden = false; render(); visual.flushDeferredPageRenders('tasks');
assert.equal(rendered, 2, 'An explicit visible render clears a queued duplicate');
for (const [from, to] of [['function renderLeaderboard()', 'function renderCommunityFeed('],
  ['function renderPulseCircuit()', 'function getMidnightRiftCommunity('],
  ['function renderMidnightRift()', 'function positionMidnightRiftTarget('],
  ['function renderSeasonalEvent()', 'function claimHalloweenReward(']]) {
  assert.ok(extract(from, to).includes('deferHiddenPageRender('));
}
let copies = 0, phase = 1, enabled = true;
const shell = vm.createContext({
  isRuntimeFeatureEnabled: () => enabled,
  getActiveSeason: () => ({ kind: 'halloween', status: { active: true, date: '2026-10-18', preview: false } }),
  getPulseCircuitCommunity: () => ({ phase }), getIcewireReactorCommunity: () => ({ phase }),
  runtimeContent: { revision: 0 }, applyHalloweenSeasonCopy: () => copies++,
  document: { body: { dataset: {}, classList: { toggle: noop, remove: noop } }, getElementById: () => null },
});
vm.runInContext(extract("let seasonalShellKey = '';", 'async function enableHalloweenAdminPreview('), shell);
for (let index = 0; index < 100; index++) shell.renderHalloweenSeasonShell();
assert.equal(copies, 1, 'Unchanged seasonal headings/navigation are not rebuilt on every sync');
phase = 2; shell.renderHalloweenSeasonShell(); assert.equal(copies, 2);
shell.runtimeContent.revision++; shell.renderHalloweenSeasonShell(); assert.equal(copies, 3);
enabled = false; shell.renderHalloweenSeasonShell(); assert.equal(copies, 4);
console.log('Contracts/UX passed: actual 30/70 branches, higher-value settlement, all 5 distinct inputs, locked/stale/busy safety, no silent losing fallback, 48-card searchable picker, hidden-page coalescing and unchanged seasonal-shell reuse.');
