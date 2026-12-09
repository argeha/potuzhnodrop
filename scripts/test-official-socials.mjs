import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { messages } from '../locales/messages.mjs';
const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
const css = readFileSync(new URL('../css/style.css', import.meta.url), 'utf8');
for (const id of ['hubTelegramLink', 'menuTelegramLink', 'footerTelegramLink']) {
  const link = html.match(new RegExp(`<a\\b[^>]*id="${id}"[^>]*>[\\s\\S]*?<\\/a>`))?.[0];
  assert.ok(link, id);
  assert.ok(link.includes('href="https://t.me/potuzhnodropp"'), 'Only the official channel');
  assert.ok(link.includes('target="_blank"') && link.includes('rel="noopener noreferrer"'));
  assert.ok(link.includes('Офіційний Telegram') && link.includes('/assets/brand/telegram.svg'));
  assert.ok(!/onclick=|<script|<iframe/.test(link), 'Ordinary links need no remote widgets or scripts');
}
assert.ok(html.indexOf('id="hubTelegramLink"') > html.indexOf('id="hubPromos"'));
// The first hub screen belongs to the game; the channel closes the hub page.
assert.ok(html.indexOf('id="hubTelegramLink"') > html.indexOf('class="command-hub-mode-grid"'));
assert.ok(html.indexOf('id="hubTelegramLink"') < html.indexOf('data-page="upgrader"'), 'Channel stays on the hub');
assert.ok(html.indexOf('id="footerTelegramLink"') < html.indexOf('id="brandFooterText"'), 'Seasonal footer copy cannot erase the channel');
assert.ok(css.includes('.official-telegram-card:focus-visible'));
assert.ok(css.includes('@media(max-width:760px){.official-telegram-card{flex-wrap:wrap;'));
const icon = readFileSync(new URL('../assets/brand/telegram.svg', import.meta.url), 'utf8');
assert.ok(icon.includes('viewBox="0 0 24 24"'));
assert.ok(!/script|https?:|onload|foreignObject/.test(icon.replace('http://www.w3.org/2000/svg', '')), 'Local passive vector only');
for (const key of ['Офіційний Telegram', 'НАША СПІЛЬНОТА', 'До каналу', 'Ми в соцмережах', 'Відкриється в новій вкладці']) {
  const row = messages.find(row => row[0] === key);
  assert.equal(row?.length, 5, key);
}
console.log('Official socials passed: visible hub/menu/footer links, exact channel, safe new tab, local SVG, keyboard focus and five-language labels.');
