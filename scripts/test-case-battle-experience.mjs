import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('../js/case-battle.js', import.meta.url), 'utf8');
const section = (from, to) => {
  const start = source.indexOf(from), end = source.indexOf(to, start);
  assert.ok(start >= 0 && end > start, from);
  return source.slice(start, end);
};
const plain = value => JSON.parse(JSON.stringify(value));
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const nodes = new Map([['cbOddsContent', { innerHTML: '' }]]);
let modalOpens = 0, writes = 0;
const makeItem = () => ({ dataset: {}, set innerHTML(value) { this.markup = value; writes++; }, get innerHTML() { return this.markup; }, remove() { this.parent.children.splice(this.parent.children.indexOf(this), 1); } });
const ctx = vm.createContext({
  MAX: 50, state: { finalLimit: 6, room: null }, motion: { shown: 0 },
  credits: v => `${Number(v).toFixed(2)} PC`, t: s => s, esc,
  cleanColor: c => /^#[a-f\d]{6}$/i.test(c || '') ? c : '#b0c3d9',
  getItemRarity: s => ({ color: s?.rarityColor || '#eb4b4b', name: s?.rarity || 'Covert' }),
  getSkinImageSrc: s => s.img, active: () => false, el: id => nodes.get(id), openModal: () => { modalOpens++; },
  document: { documentElement: { lang: 'uk' }, createElement: makeItem }
});
for (const [from, to] of [
  ['  function battleView(', '  function copyLineup('],
  ['  function copyLineup(', '  function lootCard('],
  ['  function lootCard(', '  function animateScore('],
  ['  function renderLootHistory(', '  function renderScores('],
  ['  function finaleMarkup(', '  function inspectDrop('],
  ['  function inspectDrop(', '  function presentationPlan(']
]) vm.runInContext(section(from, to), ctx);

const drop = (id, price) => ({ id, name: `AWP | ${id}`, price, img: '/test.png', wear: { code: 'MW' }, rarity: 'Covert', rarityColor: '#eb4b4b' });
const room = { id: 'test', capacity: 3, cases: [{ id: 'a' }, { id: 'a' }, { id: 'b' }], status: 'running',
  winnerSeatId: '', tieSeatIds: [], players: [
    { seatId: 'p1', name: 'One', isMine: true, total: 99999, drops: [drop('one-1', .1), drop('one-2', .2), drop('one-future', 9000)] },
    { seatId: 'p2', name: 'Two', total: 0, drops: [drop('two-1', .3), drop('two-2', 0), drop('two-future', 9000)] },
    { seatId: 'p3', name: 'Three', total: 88888, drops: [drop('three-1', .01), drop('three-2', .01), drop('three-future', 9000)] }
  ] };
const before = JSON.stringify(room);
let view = ctx.battleView(room, 0);
assert.equal(view.total, 0); assert.equal(view.leaders, 0); assert.equal(view.best, null);
view = ctx.battleView(room, 1);
assert.deepEqual(plain(view.rows.map(p => p.total)), [.1, .3, .01], 'Ignore wire totals and unopened future drops');
assert.equal(view.total, .41); assert.equal(view.best.skin.id, 'two-1');
assert.equal(view.rows[1].leader, true); assert.equal(view.rows[0].leader, false);
view = ctx.battleView(room, 2);
assert.deepEqual(plain(view.rows.map(p => p.total)), [.3, .3, .02], 'Sum exact cents, not floating point approximations');
assert.equal(view.leaders, 2); assert.deepEqual(plain(view.rows.map(p => p.rank)), [1, 1, 3]);
assert.equal(view.loot.length, 6); assert.ok(view.loot.every(v => !v.skin.id.includes('future')));
assert.equal(ctx.battleView(room, -1).loot.length, 0);
assert.equal(ctx.battleView(room, 999).loot.length, 9);
assert.equal(JSON.stringify(room), before, 'Score rendering cannot mutate server state');

const copied = ctx.copyLineup(room, [{ id: 'a', cost: 20 }, { id: 'b', cost: 40 }]);
assert.deepEqual(plain(copied), { basket: ['a', 'a', 'b'], capacity: 3 }, 'Repeat retains order, multiplicity and seats, not the old price');
assert.equal(ctx.copyLineup(room, [{ id: 'a' }]), null, 'Unavailable cases cannot silently alter the basket');
assert.equal(ctx.copyLineup({ ...room, cases: [] }, []), null);
assert.equal(ctx.copyLineup({ ...room, cases: Array(51).fill({ id: 'a' }) }, [{ id: 'a' }]), null);

// Final UI trusts the server tie winner, never the first ranked participant.
const final = { ...room, status: 'settled', winnerSeatId: 'p2', tieSeatIds: ['p1', 'p2'] };
view = ctx.battleView(final, 2);
let html = ctx.finaleMarkup(final, view);
assert.ok(html.indexOf('>Two</h2>') > 0);
assert.ok(html.includes('Однакова сума: жереб проведено лише між лідерами.'));
assert.ok(!html.includes('9000.00 PC'));
assert.ok(html.includes('0.62 PC'), 'The prize is all drops, not a PC balance change');
assert.ok(html.includes('Предмети отримує переможець. Нижче — всі дропи цього бою.'));

const bigRoom = { ...final, capacity: 4, cases: Array(50).fill({ id: 'a' }), players: Array.from({ length: 4 }, (_, seat) => ({
  seatId: `p${seat}`, name: `Player ${seat}`, drops: Array.from({ length: 50 }, (_, index) => drop(`${seat}-${index}`, index + 1))
})), winnerSeatId: 'p2' };
const all = ctx.battleView(bigRoom, 50);
assert.equal(all.loot.length, 200);
assert.equal((ctx.finaleMarkup(bigRoom, all).match(/data-cb-action="inspect-drop"/g) || []).length, 7, 'Render six prize cards plus the best-drop card initially');
ctx.state.finalLimit = 200;
assert.equal((ctx.finaleMarkup(bigRoom, all).match(/data-cb-action="inspect-drop"/g) || []).length, 201, 'All 200 confirmed drops remain accessible');

const list = { children: [], append(item) { item.parent = this; this.children.push(item); }, get lastElementChild() { return this.children.at(-1); } };
ctx.renderLootHistory(list, room.players[0].drops.slice(0, 1), 'p1');
const first = list.children[0], writeCount = writes;
ctx.renderLootHistory(list, room.players[0].drops.slice(0, 1), 'p1');
assert.equal(writes, writeCount, 'Unchanged polls cannot replace focused history buttons');
ctx.renderLootHistory(list, room.players[0].drops.slice(0, 2), 'p1');
assert.equal(list.children[0], first, 'Appending a round retains existing cards');
assert.equal(list.children.length, 2);
ctx.document.documentElement.lang = 'de'; ctx.renderLootHistory(list, room.players[0].drops.slice(0, 2), 'p1');
assert.equal(list.children[0], first, 'Language changes retain card containers');

ctx.state.room = room; ctx.motion.shown = 1;
ctx.inspectDrop('p1', 1); ctx.inspectDrop('p1', -1); ctx.inspectDrop('missing', 0);
assert.equal(modalOpens, 0, 'Unpresented and invalid drops cannot be inspected');
ctx.inspectDrop('p1', 0); assert.equal(modalOpens, 1);
html = nodes.get('cbOddsContent').innerHTML;
assert.ok(html.includes('one-1')); assert.ok(!html.includes('one-future')); assert.ok(!/data-detail-sell|data-profile-sell/.test(html), 'Inspection cannot sell or transfer a public drop');
const malicious = { ...drop('x', 5), name: '<img src=x onerror="alert(1)">', rarityColor: 'red;position:fixed' };
html = ctx.lootCard({ skin: malicious, seatId: '" onfocus="bad', index: 0 });
assert.ok(!html.includes('style="--cb-rarity:red;')); assert.ok(html.includes('&lt;img')); assert.ok(!html.includes('data-seat="" onfocus='));

const repeat = section("    if (action === 'repeat'", "    if (action === 'rooms')");
assert.ok(!/enter\(|api\(|saveState|releaseHold|beginPendingWager/.test(repeat), 'Repeat only prepares a basket; the Create button is the separate confirmation');
assert.ok(source.indexOf('if (state.busy || active()) return;', source.indexOf('async function handle')) < source.indexOf("if (action === 'repeat'"));
assert.ok(section('  function renderArena()', '  function updateCountdown()').includes("settled ? finaleMarkup(room, view) : ''"), 'Final winner appears only after the final presented result');
console.log('Case Battle experience passed: revealed-only cent-exact scores/shared leads, server tie winner, safe repeat basket, retained loot cards, read-only inspection, bounded/all 200 rewards and escaped public text.');
