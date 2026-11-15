// Builds roblox/build/PotuzhnoDrop.rbxlx from roblox/src without Rojo, using
// the same layout rules as roblox/default.project.json:
//   folder            -> Folder (or ModuleScript when it has init.luau)
//   *.server.luau     -> Script
//   *.client.luau     -> LocalScript
//   *.luau            -> ModuleScript
import { mkdir, readdir, readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SRC = path.join(ROOT, 'roblox', 'src');
const OUT = path.join(ROOT, 'roblox', 'build', 'PotuzhnoDrop.rbxlx');

let referent = 0;
const nextRef = () => `RBX${(++referent).toString(16).toUpperCase().padStart(8, '0')}`;
const escapeXml = value => String(value).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
// CDATA cannot contain "]]>"; split it across two sections.
const cdata = value => `<![CDATA[${String(value).replace(/]]>/g, ']]]]><![CDATA[>')}]]>`;

function item(className, name, children = [], extra = '') {
  return `<Item class="${className}" referent="${nextRef()}"><Properties><string name="Name">${escapeXml(name)}</string>${extra}</Properties>${children.join('')}</Item>`;
}

function scriptClass(file) {
  if (file.endsWith('.server.luau')) return ['Script', file.slice(0, -'.server.luau'.length)];
  if (file.endsWith('.client.luau')) return ['LocalScript', file.slice(0, -'.client.luau'.length)];
  if (file.endsWith('.luau')) return ['ModuleScript', file.slice(0, -'.luau'.length)];
  return null;
}

async function buildDirectory(dir, name) {
  const entries = (await readdir(dir, { withFileTypes: true })).sort((a, b) => a.name.localeCompare(b.name));
  const children = [];
  let initSource = null;
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      children.push(await buildDirectory(full, entry.name));
    } else if (entry.name === 'init.luau') {
      initSource = await readFile(full, 'utf8');
    } else {
      const kind = scriptClass(entry.name);
      if (!kind) continue;
      const source = await readFile(full, 'utf8');
      children.push(item(kind[0], kind[1], [], `<ProtectedString name="Source">${cdata(source)}</ProtectedString>`));
    }
  }
  if (initSource !== null) {
    return item('ModuleScript', name, children, `<ProtectedString name="Source">${cdata(initSource)}</ProtectedString>`);
  }
  return item('Folder', name, children);
}

const shared = await buildDirectory(path.join(SRC, 'shared'), 'Shared');
const server = await buildDirectory(path.join(SRC, 'server'), 'Server');
const client = await buildDirectory(path.join(SRC, 'client'), 'Client');

const xml = [
  '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
  item('ReplicatedStorage', 'ReplicatedStorage', [shared]),
  item('ServerScriptService', 'ServerScriptService', [server]),
  item('StarterPlayer', 'StarterPlayer', [item('StarterPlayerScripts', 'StarterPlayerScripts', [client])]),
  // The game is interface-only, like the web version: no avatar to spawn.
  item('Players', 'Players', [], '<bool name="CharacterAutoLoads">false</bool>'),
  '</roblox>'
].join('\n');

await mkdir(path.dirname(OUT), { recursive: true });
await writeFile(OUT, xml);
console.log(`Roblox place: ${path.relative(ROOT, OUT)} (${(xml.length / 1024).toFixed(0)} KB)`);
