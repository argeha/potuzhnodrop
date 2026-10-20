import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { createPartnerFixture } from './test-partners.mjs';
const source = readFileSync(new URL('../js/app.js', import.meta.url), 'utf8');
const start = source.indexOf('async function refreshSteamAccountFromServer('), end = source.indexOf('async function saveSteamAccount(', start);
assert.ok(start > 0 && end > start);
function fixture() {
  let resolve, adopted = 0, saved = 0;
  const ctx = vm.createContext({
    currentUser: { steamId: '76561198000000001' }, account: { steamAccount: { revision: 1 } },
    steamAccountAutoSyncVersion: 3, steamAccountAutoSyncDirty: false, steamAccountAutoSyncInFlight: false,
    steamAccountRemoteRefreshInFlight: false, steamAccountAutoSyncLastError: '',
    isInventoryMutationBusy: () => ctx.busy, busy: false, isCaseOpening: false, isFreeCaseOpening: false, midnightRiftRun: null,
    hasReadySteamAccount: () => true,
    requestSteamAccount: () => new Promise(r => { resolve = r; }),
    normalizeSteamProfile: () => ({}), fallbackSteamProfile: () => ({}), applySteamIdentity() {},
    applyPortableSave: () => adopted++, setSteamAccountMeta: () => {},
    saveState: () => saved++, renderCloudSyncUI() {}, syncCommunity() {}, showToast() {}, Date
  });
  vm.runInContext(source.slice(start, end), ctx);
  return { ctx, respond: () => resolve({ revision: 2, payload: { balance: 10, inventory: [] } }), get adopted() { return adopted; }, get saved() { return saved; } };
}
const idle = fixture(), loaded = idle.ctx.refreshSteamAccountFromServer(); idle.respond();
assert.equal(await loaded, true); assert.equal(idle.adopted, 1); assert.equal(idle.saved, 1);
for (const change of ['dirty', 'saved-new-action', 'identity', 'wager', 'case', 'rift']) {
  const f = fixture(), pending = f.ctx.refreshSteamAccountFromServer();
  if (change === 'dirty') f.ctx.steamAccountAutoSyncDirty = true;
  if (change === 'saved-new-action') f.ctx.steamAccountAutoSyncVersion++;
  if (change === 'identity') f.ctx.currentUser.steamId = '76561198000000002';
  if (change === 'wager') f.ctx.busy = true;
  if (change === 'case') f.ctx.isCaseOpening = true;
  if (change === 'rift') f.ctx.midnightRiftRun = { active: true };
  f.respond(); assert.equal(await pending, false, change);
  assert.equal(f.adopted, 0, 'A delayed remote response cannot overwrite newer local progress');
  assert.equal(f.saved, 0); assert.equal(f.ctx.steamAccountRemoteRefreshInFlight, false);
}

// Actual Worker + disposable storage: website/Android race on one revision.
// A stale tab must get a conflict; a reload sees the single accepted write.
const f = createPartnerFixture(), player = await f.player('Save race QA');
const before = await f.request('/api/steam/account', null, player.cookie);
assert.equal(before.status, 200);
const writes = await Promise.all([111, 222].map(balance => f.request('/api/steam/account', {
  action: 'save', revision: before.revision, payload: { ...before.payload, balance }
}, player.cookie)));
assert.deepEqual(writes.map(v => v.status).sort(), [200, 409]);
const accepted = writes.find(v => v.status === 200);
const reload = await f.request('/api/steam/account', null, player.cookie);
assert.equal(reload.revision, before.revision + 1);
assert.equal(reload.payload.balance, accepted.payload?.balance ?? (writes[0].status === 200 ? 111 : 222));
assert.equal((await f.request('/api/steam/account', { action: 'save', revision: before.revision, payload: { ...before.payload, balance: 999 } }, player.cookie)).status, 409);
assert.equal((await f.request('/api/steam/account', null, player.cookie)).payload.balance, reload.payload.balance);
console.log('Save races passed: delayed pull/new local edit, completed autosave, identity change, active rounds, concurrent revision CAS, retry conflict and fresh reload.');
