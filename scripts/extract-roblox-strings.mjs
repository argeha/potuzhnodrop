// Collects every Cyrillic string literal from the Roblox Luau sources into
// roblox/locales/source.json: the keys the in-game translator looks up.
// Interpolated strings (`text {expr}`) become templates with {1}, {2}, ...
import fs from 'node:fs';
import path from 'node:path';

const root = 'roblox/src';
const files = [];
(function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name !== 'CatalogData') walk(full);
    } else if (entry.name.endsWith('.luau') && entry.name !== 'Locales.luau') files.push(full);
  }
})(root);

const cyr = /[Ѐ-ӿ]/;
const keys = new Map();

function add(text, file) {
  if (!cyr.test(text)) return;
  if (!keys.has(text)) keys.set(text, file.replace(/\\/g, '/'));
}

for (const file of files) {
  const src = fs.readFileSync(file, 'utf8');
  let i = 0;
  while (i < src.length) {
    const c = src[i];
    if (c === '-' && src[i + 1] === '-') {
      // Skip comments (line and block).
      if (src.startsWith('--[[', i)) { const end = src.indexOf(']]', i); i = end < 0 ? src.length : end + 2; continue; }
      const end = src.indexOf('\n', i); i = end < 0 ? src.length : end; continue;
    }
    if (c === '"' || c === "'") {
      let j = i + 1, out = '';
      while (j < src.length && src[j] !== c) {
        if (src[j] === '\\') { const n = src[j + 1]; out += n === 'n' ? '\n' : n; j += 2; continue; }
        out += src[j++];
      }
      add(out, file); i = j + 1; continue;
    }
    if (c === '`') {
      let j = i + 1, out = '', n = 0;
      while (j < src.length && src[j] !== '`') {
        if (src[j] === '\\') { const ch = src[j + 1]; out += ch === 'n' ? '\n' : ch; j += 2; continue; }
        if (src[j] === '{') {
          let depth = 1; j++; const start = j;
          while (j < src.length && depth > 0) { if (src[j] === '{') depth++; else if (src[j] === '}') depth--; j++; }
          // Literals inside the interpolated expression ({if n == 1 then "a" else "b"}).
          for (const m of src.slice(start, j - 1).matchAll(/"((?:[^"\\\n]|\\.)*)"/g)) add(m[1], file);
          out += `{${++n}}`; continue;
        }
        out += src[j++];
      }
      add(out, file); i = j + 1; continue;
    }
    if (c === '[' && (src[i + 1] === '[' || src[i + 1] === '=')) {
      const m = /^\[(=*)\[/.exec(src.slice(i));
      if (m) { const close = ']' + m[1] + ']'; const end = src.indexOf(close, i); add(src.slice(i + m[0].length, end), file); i = end + close.length; continue; }
    }
    i++;
  }
}

fs.mkdirSync('roblox/locales', { recursive: true });
const list = [...keys.entries()].map(([text, file]) => ({ text, file }));
fs.writeFileSync('roblox/locales/source.json', JSON.stringify(list, null, 1));
console.log(`${list.length} strings from ${files.length} files`);
