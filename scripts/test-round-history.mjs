import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

// Only disposable VM fixtures: never load the player's save or transact online.
const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
const extract = (from, to) => {
  const start = source.indexOf(from), end = source.indexOf(to, start);
  assert.ok(start >= 0 && end > start, from);
  return source.slice(start, end);
};
const noop = () => {};
{
  const ids = ['winChanceText', 'multiplierText', 'upgradeSessionChance', 'upgradeActionBtn'];
  const readouts = Object.fromEntries(ids.map(id => [id, {}]));
  const frames = [];
  const state = vm.createContext({
    UPGRADE_RETURN_RATE: 0.90, CHANCE_MIN: 0.5, CHANCE_MAX: 80, MULTI_INPUT_MIN: 2,
    getInputVal: () => state.input, getTargetVal: () => 67.5,
    input: 45, selectedInputMode: 'skin', multiInputSkins: [], isRolling: false,
    document: { getElementById: id => readouts[id] || null },
    renderSmartSuggestions: noop, renderCanvas: chance => frames.push(chance)
  });
  vm.runInContext(extract('function calcChance(', '/* ───── Upgrader 2.0 helper:'), state);
  assert.equal(state.calcChance(1, 1000), 0.5);
  assert.equal(state.calcChance(60, 65), 80);
  state.recalculateUpgrade();
  assert.equal(readouts.winChanceText.textContent, '60.00 %');
  assert.match(readouts.upgradeSessionChance.textContent, /^60\.00%/);
  const shownChance = frames.at(-1);
  assert.ok(Math.abs(shownChance - 60) < 1e-10);
  state.input = 0;
  state.recalculateUpgrade({ keepRoll: true });
  assert.equal(readouts.winChanceText.textContent, '—');
  assert.equal(readouts.multiplierText.textContent, 'x0.00');
  assert.deepEqual(frames, [shownChance], 'Updating the next chance preserves the settled Fill frame');
  state.input = 45;
  state.selectedInputMode = 'multi';
  state.multiInputSkins = [{}];
  state.recalculateUpgrade();
  assert.equal(readouts.upgradeActionBtn.disabled, true);
  assert.equal(readouts.winChanceText.textContent, '—');
  assert.doesNotMatch(readouts.upgradeSessionChance.textContent, /%/);
  assert.equal(frames.at(-1), 0, 'An incomplete multi-skin stake has no playable chance');
}
const nodes = new Map();
const element = id => {
  if (!id) return null;
  if (!nodes.has(id)) nodes.set(id, { innerHTML: '', textContent: '', dataset: {}, checked: id === 'upgraderFastToggle',
    classList: { add: noop, remove: noop }, querySelector: () => null });
  return nodes.get(id);
};
const ctx = vm.createContext({
  Date, Math, ROUND_HISTORY_LIMIT: 60, SELL_RATE: .9,
  document: { getElementById: element, querySelector: () => null },
  cleanText: (value, max = 140) => String(value || '').trim().slice(0, max),
  escapeHtml: value => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;'),
  formatCredits: value => `${Number(value).toFixed(2)} PC`,
  roundPc: value => Math.round((Number(value) + Number.EPSILON) * 100) / 100,
  getWear: item => item.wear,
  gameState: { rounds: [], stats: { rounds: 0, wins: 0, currentStreak: 0, bestStreak: 0, bestValue: 0 }, daily: {}, weekly: {}, allTime: {} },
  ensureDailyState: noop, ensureWeeklyState: noop, addXp: noop, updateAllTimeOnRound: noop,
  categorizeWeapon: () => 'other', XP_PER_ROUND: 1, XP_WIN_BONUS: 1,
  checkAchievements: noop, saveState: noop, renderGameHub: noop, syncCommunity: noop,
});
vm.runInContext(extract("let roundHistoryMode = 'all';", 'function renderStatsPage('), ctx);
vm.runInContext(extract('function recordRound(', 'function applyTheme('), ctx);
const target = { name: 'AWP | Atheris', price: 30, wear: { code: 'BS' }, phase: '' };
ctx.recordRound({ win: true, target, chance: 30, mode: 'under', inputValue: 10, bonus: 0,
  history: { inputKind: 'balance', inputItems: [], outputItems: [ctx.historySkinSnapshot(target)], balanceDelta: -10 } });
assert.equal(ctx.gameState.stats.rounds, 1);
assert.equal(ctx.gameState.rounds[0].balanceDelta, -10, 'An inventory prize is NOT a PC balance deposit');
let markup = ctx.roundHistoryRowMarkup(ctx.gameState.rounds[0]);
assert.ok(markup.includes('−10.00 PC') && markup.includes('BS') && markup.includes('30.00%'));
assert.ok(!markup.includes('+30.00 PC'));
const legacy = { win: false, mode: 'multi', at: Date.now(), inputValue: 5, targetValue: 12, targetName: '<img src=x onerror=alert(1)>' };
markup = ctx.roundHistoryRowMarkup(legacy);
assert.ok(markup.includes('Не збережено') && markup.includes('&lt;img'));
assert.ok(!markup.includes('>0.00 PC<'), 'Do not invent a balance delta for an old record');
assert.ok(markup.includes('Вартість цілі'));
ctx.appendRoundHistory(legacy);
ctx.appendRoundHistory({ win: true, mode: 'case', targetName: 'Case ×2', targetValue: 10, inputValue: 2, balanceDelta: -2, outputItems: [ctx.historySkinSnapshot(target)] });
ctx.appendRoundHistory({ win: true, mode: 'contract', targetValue: 12, inputValue: 10, balanceDelta: 0 });
ctx.appendRoundHistory({ win: false, mode: 'battle', targetValue: 15, inputValue: 10, balanceDelta: 0 });
ctx.appendRoundHistory({ win: true, mode: 'royale', targetValue: 80, inputValue: 20, balanceDelta: 0 });
assert.equal(ctx.gameState.stats.rounds, 1, 'Adding receipts must not inflate upgrader statistics or rewards');
ctx.setRoundHistoryFilter('mode', 'upgrade');
assert.equal(ctx.getFilteredRoundHistory().length, 2, 'Recognize legacy over/under/multi modes');
ctx.setRoundHistoryFilter('outcome', 'loss');
assert.equal(ctx.getFilteredRoundHistory().length, 1);
ctx.setRoundHistoryFilter('mode', 'case');
assert.equal(ctx.getFilteredRoundHistory().length, 0);
assert.ok(element('profileRoundHistory').innerHTML.includes('записів немає'));
ctx.setRoundHistoryFilter('mode', 'invalid'); ctx.setRoundHistoryFilter('outcome', 'invalid');
assert.equal(ctx.getFilteredRoundHistory().length, 6);
assert.ok(element('statsRecentRounds').innerHTML.includes('Показати ще 5'));
ctx.showMoreRoundHistory();
assert.ok(!element('statsRecentRounds').innerHTML.includes('Показати ще 5'));
assert.equal(element('profileRoundHistory').innerHTML, element('statsRecentRounds').innerHTML);
for (let i = 0; i < 100; i++) ctx.appendRoundHistory({ mode: 'case', win: true, targetName: `Fixture ${i}` });
assert.equal(ctx.gameState.rounds.length, 60);
assert.equal(ctx.gameState.rounds[0].targetName, 'Fixture 99');

// Exercise the actual fast AND animated upgrader settlement, not a copied formula.
const animationFrames = [];
const dialFrames = [];
const keptRolls = [];
const resultTimers = [];
const durations = { classic: 3200, wheel: 3200, fill: 3400 };
let systemReducedMotion = false;
Object.assign(ctx, {
  currentUser: { balance: 100 }, userInventory: [], selectedInputMode: 'balance', balanceStake: 10,
  selectedInputSkin: null, selectedTargetSkin: target, multiInputSkins: [], MULTI_INPUT_MIN: 2,
  isRolling: false, pendingWager: null, isCaseOpening: false, isFreeCaseOpening: false, rollMode: 'over',
  getInputVal: () => 10, getTargetVal: () => 30, getWinBonus: () => 0,
  calcChance: () => 30, beginPendingWager: () => 'test', completePendingWager: () => true,
  updateBalanceUI: noop, renderInventoryGrid: noop, renderProfileInventory: noop, updateAvatarBadge: noop,
  renderMultiSlots: noop, renderCanvas: (...args) => dialFrames.push(args),
  recalculateUpgrade: ({ keepRoll } = {}) => keptRolls.push(keepRoll),
  soundWin: noop, soundLose: noop,
  addActivityEvent: noop, showResultModal: (win, skin, bonus, context) => { ctx.resultContext = context; }, beep: noop, showToast: noop,
  makeDemoItem: skin => ({ ...skin, id: 'won-test', wear: { code: 'BS' } }),
  performance: { now: () => 0 }, setInterval: () => 1, clearInterval: noop,
  setTimeout: (callback, delay) => resultTimers.push({ callback, delay }),
  window: { matchMedia: () => ({ get matches() { return systemReducedMotion; } }) },
  navigator: { hardwareConcurrency: 2 },
  requestAnimationFrame: callback => animationFrames.push(callback),
});
vm.runInContext(extract('let lightweightMotionQuery;', 'function getPerformanceMode()')
  + extract('function prefersReducedUpgradeMotion()', 'function setUpgradeAnimationMode(')
  + extract('function executeUpgrade()', '/* ===== ПУЛИ ТА ШАНСИ КЕЙСІВ'), ctx);
function revealScheduledResult(expectedDelay) {
  assert.equal(resultTimers.length, 1);
  const { callback, delay } = resultTimers.shift();
  assert.equal(delay, expectedDelay);
  callback();
}
ctx.gameState.performanceMode = 'full';
for (const [mode, duration] of Object.entries(durations)) {
  ctx.upgradeAnimationMode = mode;
  for (const fast of [true, false]) {
    for (const win of [true, false]) {
      element('upgraderFastToggle').checked = fast;
      const roll = win ? .25 : .99;
      const stopAngle = (mode === 'fill' ? 1 - roll : roll) * Math.PI * 2;
      ctx.Math = Object.create(Math); ctx.Math.random = () => roll;
      ctx.currentUser.balance = 100; ctx.userInventory = []; ctx.isRolling = false;
      const previousRounds = ctx.gameState.stats.rounds;
      ctx.executeUpgrade();
      if (!fast) {
        assert.equal(element('upgradeAnimationModes').disabled, true);
        if (mode === 'fill') assert.deepEqual(dialFrames.at(-1), [30], 'A new fill starts at zero progress');
        animationFrames.shift()(800);
        assert.equal(ctx.gameState.stats.rounds, previousRounds);
        const [, angle] = dialFrames.at(-1);
        if (mode === 'fill') assert.ok(angle > 0 && angle < stopAngle, 'Fill moves toward its stop during either pace');
        else {
          const oldCurve = (1 - (1 - 800 / 3200) ** 3) * (5 + roll) * Math.PI * 2;
          assert.ok(Math.abs(angle - oldCurve) < 1e-10, `${mode} matches the original five-turn easing`);
        }
        animationFrames.shift()(duration);
      }
      if (mode === 'fill' && !fast) {
        assert.equal(element('upgradeAnimationModes').disabled, true, 'Fill keeps the controls locked while the result is on the ring');
        assert.equal(element('rollStatusText').dataset.fillResult, win ? 'win' : 'loss');
        assert.equal(element('rollStatusText').textContent, win ? 'ВИГРАШ!' : 'НЕВДАЧА');
        ctx.executeUpgrade();
        assert.equal(ctx.gameState.stats.rounds, previousRounds + 1, 'A second click cannot start a round during the hold');
      }
      revealScheduledResult(fast ? 80 : mode === 'fill' ? 550 : 220);
      assert.equal(animationFrames.length, 0);
      assert.equal(element('upgradeAnimationModes').disabled, false);
      assert.equal(ctx.gameState.stats.rounds, previousRounds + 1);
      const finalAngle = stopAngle + (mode !== 'fill' && !fast ? 10 * Math.PI : 0);
      assert.deepEqual(dialFrames.at(-1), [30, finalAngle, win ? 'win' : 'loss']);
      if (mode === 'fill') assert.equal(finalAngle >= .7 * Math.PI * 2, win, 'Only a win reaches the last 30% of the ring');
      assert.equal(keptRolls.at(-1), mode === 'fill', 'Both spinning modes reset the dial before the next roll');
      const round = ctx.gameState.rounds[0];
      assert.equal(round.win, win); assert.equal(round.inputKind, 'balance');
      assert.equal(round.balanceDelta, -10); assert.equal(ctx.currentUser.balance, 90);
      assert.equal(ctx.resultContext.balanceDelta, -10, 'The result uses the same frozen receipt as history');
      assert.equal(round.outputItems[0].wear, 'BS');
      assert.equal(ctx.userInventory.length, win ? 1 : 0);
    }
  }
}
element('upgraderFastToggle').checked = false;
ctx.upgradeAnimationMode = 'fill';
function sampleFillPace(paceChoice) {
  const draws = [.25, paceChoice];
  ctx.Math.random = () => draws.shift();
  ctx.executeUpgrade();
  const samples = [400, 800, 1200, 1600].map(time => {
    animationFrames.shift()(time);
    return dialFrames.at(-1)[1];
  });
  animationFrames.shift()(durations.fill);
  const [, stop, outcome] = dialFrames.at(-1);
  assert.equal(stop, .75 * Math.PI * 2);
  assert.equal(outcome, 'win', 'Pace selection leaves the roll unchanged');
  revealScheduledResult(550);
  return samples;
}
const slowStart = sampleFillPace(.2);
const fastStart = sampleFillPace(.8);
assert.ok(slowStart[3] - slowStart[2] > slowStart[1] - slowStart[0], 'Slow start speeds up');
assert.ok(fastStart[3] - fastStart[2] < fastStart[1] - fastStart[0], 'Fast start slows down');
assert.ok(fastStart[1] > slowStart[1], 'The same roll has two distinct pacing profiles');
ctx.Math.random = () => .99;

for (const performanceMode of ['auto', 'lite']) {
  ctx.gameState.performanceMode = performanceMode;
  assert.equal(ctx.prefersLightweightMotion(), true);
  for (const [mode, duration] of Object.entries(durations)) {
    ctx.upgradeAnimationMode = mode;
    const previousRounds = ctx.gameState.stats.rounds;
    ctx.executeUpgrade();
    animationFrames.shift()(duration - 1);
    assert.equal(ctx.gameState.stats.rounds, previousRounds, `${mode} must still be animating in ${performanceMode}`);
    animationFrames.shift()(duration);
    assert.equal(ctx.gameState.stats.rounds, previousRounds + 1);
    revealScheduledResult(mode === 'fill' ? 550 : 220);
  }
}
systemReducedMotion = true;
ctx.gameState.performanceMode = 'full';
ctx.currentUser.balance = 100;
ctx.window.PotuzhnoAccessibility = { reduceMotion: () => false };
for (const [mode, duration] of Object.entries(durations)) {
  ctx.upgradeAnimationMode = mode;
  const previousRounds = ctx.gameState.stats.rounds;
  ctx.executeUpgrade();
  assert.equal(element('upgradeAnimationModes').disabled, true, 'System reduced motion must not skip the animation');
  animationFrames.shift()(duration - 1);
  assert.equal(ctx.gameState.stats.rounds, previousRounds);
  const [, angle] = dialFrames.at(-1);
  if (mode === 'fill') assert.ok(angle > 0 && angle < Math.PI * 2, 'Fill avoids extra revolutions');
  else assert.ok(angle > 10 * Math.PI, 'Both spinning modes keep the original travel with the system preference');
  animationFrames.shift()(duration);
  assert.equal(ctx.gameState.stats.rounds, previousRounds + 1);
  revealScheduledResult(mode === 'fill' ? 550 : 220);
}
systemReducedMotion = false;
ctx.window.PotuzhnoAccessibility = { reduceMotion: () => true };
ctx.executeUpgrade();
revealScheduledResult(80);
assert.equal(animationFrames.length, 0, 'The accessibility setting skips the roll animation');
assert.equal(element('upgradeAnimationModes').disabled, false);
console.log('Round history passed: one settlement, exact PC deltas and full timing in Full, Auto, Lite and system reduced motion.');

// A separate, read-only visual fixture. No app.js, localStorage, player data,
// game API, sale buttons or wagering are loaded on this preview origin.
if (process.argv.includes('--preview')) {
  const { createServer } = await import('node:http');
  const demoSkin = { name: 'AWP | Atheris', wear: 'BS', phase: '' };
  const demos = [
    { win: true, mode: 'over', targetName: 'AWP | Atheris', targetValue: 30, inputValue: 10, chance: 30, balanceDelta: -10, inputKind: 'balance', outputItems: [demoSkin] },
    { win: false, mode: 'multi', targetName: 'AK-47 | Crossfade', targetValue: 42.5, inputValue: 12, chance: 25.41, balanceDelta: 0, inputItems: [demoSkin], outputItems: [{ name: 'AK-47 | Crossfade', wear: 'MW' }] },
    { win: true, mode: 'case', targetName: 'Farm Rush · ×2', targetValue: 13, inputValue: 8, balanceDelta: -8, outputItems: [demoSkin, { name: 'FAMAS | Half Sleeve', wear: 'FN' }] },
    { win: true, mode: 'battle', targetName: 'AWP | Atheris vs Бот', targetValue: 20, inputValue: 10, chance: 50, balanceDelta: 0, inputItems: [demoSkin], outputItems: [demoSkin] },
    { win: true, mode: 'contract', targetName: '★ Bayonet | Doppler', targetValue: 60, inputValue: 50, balanceDelta: 0, outputItems: [{ name: '★ Bayonet | Doppler', wear: 'FN', phase: 'Phase 2' }] },
  ];
  const css = readFileSync(new URL('../css/style.css', import.meta.url), 'utf8');
  const rows = demos.map((round, i) => ctx.roundHistoryRowMarkup({ ...round, at: Date.now() - i * 60_000 })).join('');
  const page = `<!doctype html><html lang="uk"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Історія · демонстраційні дані</title><style>${css}</style><body class="pd-rebrand" style="margin:0;padding:24px;background:#070b12;color:#eef2f7;font-family:Arial,sans-serif"><main style="max-width:760px;margin:auto"><h1 style="font-size:24px">Історія раундів</h1><p style="color:#aab8ca;font-size:12px">Демонстраційні дані · жодних змін у твоєму акаунті</p><div style="display:grid;gap:10px;margin-top:20px">${rows}</div></main></body></html>`;
  createServer((request, response) => {
    if (request.url !== '/') { response.writeHead(404); response.end(); return; }
    response.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' });
    response.end(page);
  }).listen(8788, '127.0.0.1', () => console.log('Read-only history visual fixture: http://127.0.0.1:8788/'));
}
