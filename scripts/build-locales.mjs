import { mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import assert from 'node:assert/strict';
import { messages } from '../locales/messages.mjs';

const codes = ['uk', 'en', 'pl', 'es', 'de'];
const catalogs = Object.fromEntries(codes.map(code => [code, Object.create(null)]));
for (const row of messages) {
  assert.equal(row.length, 5, `Five languages required: ${row[0]}`);
  const source = row[0];
  assert.equal(source, source.replace(/\s+/g, ' ').trim(), `Canonical whitespace: ${source}`);
  assert.ok(!Object.hasOwn(catalogs.uk, source), `Duplicate message: ${source}`);
  const placeholders = value => [...value.matchAll(/\{\d+\}/g)].map(match => match[0]).sort();
  for (const [index, code] of codes.entries()) {
    assert.equal(typeof row[index], 'string', source);
    assert.ok(row[index].trim(), `Empty ${code}: ${source}`);
    assert.deepEqual(placeholders(row[index]), placeholders(source), `Keep variables in ${code}: ${source}`);
    catalogs[code][source] = row[index];
  }
}
const output = fileURLToPath(new URL('../js/locales/', import.meta.url));
await mkdir(output, { recursive: true });
for (const code of codes) await writeFile(new URL(`../js/locales/${code}.json`, import.meta.url), JSON.stringify(catalogs[code], null, 2) + '\n');
console.log(`Built ${messages.length} UI messages in ${codes.join(', ')}.`);
