import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('../js/case-battle.js', import.meta.url), 'utf8');
const css = readFileSync(new URL('../css/style.css', import.meta.url), 'utf8');
function section(from, to) {
  const start = source.indexOf(from), end = source.indexOf(to, start);
  assert.ok(start >= 0 && end > start, from);
  return source.slice(start, end);
}
const context = vm.createContext({});
vm.runInContext(section('  function presentationPlan(', '  function cancelPresentation('), context);
const room = { id: 'room-a', cases: Array.from({ length: 50 }, () => ({})), revealed: 0 };
const view = { roomId: room.id, shown: 0, target: 0, phase: 'idle' };
const plan = (r = room, v = view, animate = true) => context.presentationPlan(r, v, animate);
assert.equal(plan(room, { ...view, roomId: '' }).kind, 'mount');
assert.equal(plan().kind, 'hold', 'Polling cannot restart an unchanged reel');
assert.equal(plan({ ...room, revealed: 1 }).kind, 'land');
assert.equal(plan({ ...room, revealed: 1 }, { ...view, phase: 'landing', target: 1 }).kind, 'hold', 'Repeated server responses cannot restart a landing');
assert.equal(plan({ ...room, revealed: 2 }, { ...view, shown: 1, phase: 'result' }).kind, 'hold', 'Let the current result breathe before starting the next case');
assert.equal(plan({ ...room, revealed: 1 }, view, false).kind, 'catchup', 'Hidden-tab recovery skips obsolete effects');
assert.equal(plan({ ...room, revealed: 30 }).kind, 'catchup', 'Do not queue thirty stale animations after reconnect');
assert.equal(plan({ ...room, revealed: 50, status: 'settled' }, { ...view, roomId: 'other' }).revealed, 50);
assert.equal(plan({ ...room, revealed: 1 }, { ...view, shown: 3 }).revealed, 3, 'A stale response cannot rewind the presentation');
assert.equal(plan({ ...room, revealed: 900 }, { ...view, roomId: 'other' }).revealed, 50);

// The actual queue pruning function: stable scroll container, logical viewport
// anchor and no scrollbar reset on ordinary polling. No browser or API calls.
function queue(scrollLeft, count = 50) {
  const row = { children: [] }, track = { scrollLeft };
  row.children = Array.from({ length: count }, (_, i) => ({
    dataset: { cbRound: String(i) }, getBoundingClientRect: () => ({ width: 84 }),
    remove() { row.children.splice(row.children.indexOf(this), 1); }
  }));
  return { row, track };
}
let current = queue(736);
const queueContext = vm.createContext({ el: id => id === 'cbRoundTrack' ? current.track : current.row, reducedMotion: () => true });
vm.runInContext(section('  function pruneRoundTrack(', '  function mountArena('), queueContext);
queueContext.pruneRoundTrack(1, false);
assert.equal(current.track.scrollLeft, 644, 'Keep the same future case under the user viewport when a prior case disappears');
assert.equal(current.row.children[0].dataset.cbRound, '1');
queueContext.pruneRoundTrack(1, false);
assert.equal(current.track.scrollLeft, 644, 'Unchanged polls preserve the exact scrollbar position');
queueContext.pruneRoundTrack(4, false);
assert.equal(current.track.scrollLeft, 368);
assert.equal(current.row.children.length, 46);
current = queue(0, 5);
queueContext.pruneRoundTrack(1, false);
assert.equal(current.track.scrollLeft, 0, 'Next case takes the active position');
queueContext.pruneRoundTrack(5, false);
assert.equal(current.row.children.length, 0, 'Every completed case leaves the queue, including the final one');

const landing = section('  function landReels(', '  function pruneRoundTrack(');
assert.ok(landing.includes('player.drops[index]'), 'A reel can only stop on a revealed server drop');
assert.ok(!/Math\.random|caseBattleRoll|winnerSeatId|completePendingWager|saveState/.test(landing), 'Animation cannot roll, choose winners or settle inventory');
assert.ok(landing.includes('reducedMotion()'), 'Native transform effects respect low-power and reduced-motion modes');
assert.ok(landing.indexOf('if (reducedMotion())') < landing.indexOf("if (!node.querySelector('.cb-reel-belt'))"), 'Reduced-motion landing does not build a hidden full reel');
assert.ok(section('  function reelMarkup(', '  function resultMarkup(').includes('if (reducedMotion()) return'), 'Old phones do not render dozens of invisible filler cards');
const arena = section('  function renderArena()', '  function updateCountdown()');
assert.ok(!arena.includes('root.innerHTML'), 'Polling updates persistent arena nodes, not the whole arena DOM');
assert.ok(arena.includes("root.dataset.roomId !== room.id"), 'Mount the arena only for a different room');
assert.ok(arena.includes('p.drops.slice(0, motion.shown)'), 'Totals and history wait for the presented confirmed result');
assert.ok(arena.includes('list.scrollTop = scroll'), 'Player drop-history scroll is retained');
assert.ok(source.includes('state.basketSignature === signature'), 'Polling cannot rebuild an unchanged basket');
assert.ok(source.includes("setInterval(() => { if (inView() && !state.lobby) updateCountdown(); }, 500)"), 'The fast presentation clock must not poll the API');
assert.ok(css.includes('animation-play-state:paused'), 'Hidden arena reels can pause');
assert.ok(css.includes('body.performance-lite .cb-opening-case{display:none}'));
assert.ok(css.includes('@media(prefers-reduced-motion:reduce){.cb-reel-belt.is-rolling'));
console.log('Case Battle presentation passed: server-only stops, stable queue/scroll/basket, per-seat reels, reconnect catch-up, delayed totals, no API cadence increase and reduced-motion safety.');
