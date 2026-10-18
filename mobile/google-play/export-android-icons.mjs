import { createRequire } from 'node:module';
import { readFile, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Deterministic exports of the existing vector logo, not AI-generated branding.
// Sharp is an export-time tool only; pass its absolute package path if needed.
const require = createRequire(import.meta.url);
const sharp = require(process.argv[2] || 'sharp');
const here = dirname(fileURLToPath(import.meta.url));
const project = resolve(here, '../..');
const brand = await readFile(join(project, 'assets/brand/potuzhno-mark.svg'), 'utf8');
const path = brand.match(/<path\b[^>]*\bd="([^"]+)"/)?.[1];
if (!path) throw new Error('Missing original P mark');
const defs = `<defs>
  <linearGradient id="navy" x1="0%" y1="0%" x2="100%" y2="100%"><stop stop-color="#17365A"/><stop offset="1" stop-color="#0B1220"/></linearGradient>
  <linearGradient id="gold" gradientUnits="userSpaceOnUse" x1="10" y1="7" x2="59" y2="57"><stop stop-color="#FFE58A"/><stop offset="1" stop-color="#EDA815"/></linearGradient>
</defs>`;
const logo = (scale, cx, cy, fill = 'url(#gold)') =>
  `<g transform="translate(${cx - 34.5 * scale} ${cy - 32 * scale}) scale(${scale})"><path fill="${fill}" fill-rule="evenodd" d="${path}"/></g>`;
const svg = (size, body) => Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">${defs}${body}</svg>`);
const background = size => `<rect width="${size}" height="${size}" fill="url(#navy)"/>`;
const square = size => svg(size, background(size) + logo(size * .66 / 50, size / 2, size / 2));
const foreground = size => svg(size, logo(1.1 * size / 108, size / 2, size / 2));
const manifest = [];

for (const [density, size] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  const dir = join(project, `android/app/src/main/res/mipmap-${density}`);
  const icon = await sharp(square(size)).ensureAlpha().png().toBuffer();
  await writeFile(join(dir, 'ic_launcher.png'), icon);
  const circle = svg(size, `<circle cx="${size / 2}" cy="${size / 2}" r="${size / 2}" fill="white"/>`);
  await sharp(icon).composite([{ input: circle, blend: 'dest-in' }]).png().toFile(join(dir, 'ic_launcher_round.png'));
  const fgSize = Math.round(size * 108 / 48);
  await sharp(foreground(fgSize)).ensureAlpha().png().toFile(join(dir, 'ic_launcher_foreground.png'));
  manifest.push({ density, iconSize: size, foregroundSize: fgSize });
}
await sharp(square(512)).ensureAlpha().png().toFile(join(here, 'uk-UA/app-icon-512-v2.png'));

// Large static QA sheet: real foreground geometry under common Android masks.
const cells = [
  ['Кругла', '<circle cx="150" cy="150" r="108"/>', 'url(#navy)', 'url(#gold)'],
  ['Квадратна', '<rect x="42" y="42" width="216" height="216" rx="44"/>', 'url(#navy)', 'url(#gold)'],
  ['Тематична', '<circle cx="150" cy="150" r="108"/>', '#D4DDE8', '#243A54']
];
const previews = cells.map(([label, mask, bg, fill], index) => `<g transform="translate(${index * 300} 0)">
  <defs><clipPath id="mask${index}">${mask}</clipPath></defs>
  <g clip-path="url(#mask${index})"><rect width="300" height="300" fill="${bg}"/>
    ${logo(3.3, 150, 150, fill)}</g>
  <text x="150" y="306" text-anchor="middle" fill="#CBD5E1" font-family="Arial" font-size="18">${label}</text>
</g>`).join('');
const preview = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="900" height="336" viewBox="0 0 900 336">${defs}<rect width="900" height="336" fill="#080E18"/>${previews}</svg>`);
await sharp(preview).removeAlpha().png().toFile(join(here, 'uk-UA/android-icon-preview-v2.png'));
console.log(JSON.stringify({ storeIcon: 'app-icon-512-v2.png', densities: manifest }));
