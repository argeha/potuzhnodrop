import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const css = readFileSync(new URL('../css/style.css', import.meta.url), 'utf8');
const runtime = readFileSync(new URL('../js/accessibility.js', import.meta.url), 'utf8');
function fixture(saved = null) {
  const storage = new Map(saved ? [['potuzhno_v79_motion', saved]] : []), classes = new Set(), handlers = {};
  let blocked = false, focus = '', modal = false;
  const buttons = ['system', 'reduce'].map(mode => ({ dataset: { motionPreference: mode }, attrs: {},
    setAttribute(k, v) { this.attrs[k] = v; }, addEventListener(k, fn) { this[k] = fn; } }));
  const menuClasses = new Set(), menu = { classList: { add: c => menuClasses.add(c), contains: c => menuClasses.has(c) } };
  const trigger = { attrs: {}, setAttribute(k, v) { this.attrs[k] = v; }, focus() { focus = 'menu'; } };
  const modes = { open: true, contains: () => false, querySelector: () => ({ focus() { focus = 'modes'; } }) };
  const window = { matchMedia: () => ({ matches: true }), addEventListener: (k, fn) => { handlers[k] = fn; }, dispatchEvent() {} };
  const ctx = vm.createContext({ window, Event, localStorage: { getItem: k => storage.get(k), setItem(k, v) { if (blocked) throw Error('storage'); storage.set(k, v); } },
    document: { body: { classList: { toggle: (c, on) => on ? classes.add(c) : classes.delete(c) } },
      getElementById: id => ({ desktopModes: modes, mobileMenu: menu, menuToggle: trigger }[id]),
      querySelectorAll: () => buttons, querySelector: () => modal ? {} : null,
      addEventListener: (k, fn) => { handlers[k] = fn; } } });
  vm.runInContext(runtime, ctx);
  return { window, buttons, classes, menuClasses, modes, storage, handlers, trigger, get focus() { return focus; }, block: () => { blocked = true; }, modal: () => { modal = true; } };
}
const f = fixture(); assert.equal(f.window.PotuzhnoAccessibility.reduceMotion(), false);
f.buttons[1].click(); assert.equal(f.classes.has('reduce-motion'), true); assert.equal(f.buttons[1].attrs['aria-pressed'], 'true');
assert.equal(f.storage.get('potuzhno_v79_motion'), 'reduce');
assert.equal(fixture('reduce').classes.has('reduce-motion'), true, 'Preference survives reload without touching cloud progress');
f.buttons[0].click(); assert.equal(f.classes.has('reduce-motion'), false);
f.block(); f.buttons[1].click(); assert.equal(f.classes.has('reduce-motion'), false, 'Failed persistence cannot pretend it saved');
f.handlers.keydown({ key: 'Escape' }); assert.equal(f.menuClasses.has('hidden'), true); assert.equal(f.focus, 'menu'); assert.equal(f.modes.open, false);
const modal = fixture(); modal.modal(); modal.handlers.keydown({ key: 'Escape' }); assert.equal(modal.modes.open, true, 'Escape in a modal stays owned by the existing modal focus trap');
for (const route of ['hub', 'upgrader', 'case', 'battle', 'casebattle', 'royale', 'rocket', 'contract', 'tasks', 'profile', 'stats', 'about']) assert.ok(html.includes(`data-nav="${route}"`), route);
assert.ok(html.includes('Дуелі 1v1') && html.includes('site-nav-group'));
assert.ok(css.includes('100dvh - 80px') && css.includes('overscroll-behavior:contain'));
assert.ok(css.includes('body.reduce-motion *') && css.includes('.motion-preference-panel button:focus-visible'));
assert.ok(!/currentUser|gameState|fetch\(|setInterval|adsbygoogle/.test(runtime), 'Presentation preferences never mutate economy or poll');
console.log('Accessibility passed: complete grouped routes, Escape/focus ownership, local reduced-motion persistence, safe storage failure and scrollable touch layouts.');
