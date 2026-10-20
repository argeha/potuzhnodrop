import assert from 'node:assert/strict';
import { randomBytes, randomUUID, createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import worker, { PotuzhnoState, PotuzhnoAdmin } from '../src/worker.mjs';
import { PartnerService, partnerBrowserEstimate, validPartnerReward } from '../src/partners.mjs';

export class PartnerMemoryStorage {
  values = new Map(); queue = Promise.resolve(); alarm = 0;
  async get(k) { return structuredClone(this.values.get(k)); }
  async put(k, v) { this.values.set(k, structuredClone(v)); }
  async delete(k) { return this.values.delete(k); }
  async setAlarm(at) { this.alarm = at; }
  async getAlarm() { return this.alarm || null; }
  async list({ prefix = '', end = '\uffff', limit = 1000 } = {}) { return new Map([...this.values].filter(([k]) => k.startsWith(prefix) && k < end).sort(([a], [b]) => a.localeCompare(b)).slice(0, limit).map(([k, v]) => [k, structuredClone(v)])); }
  async transaction(fn) {
    const task = this.queue.then(async () => {
      const copy = new Map(structuredClone([...this.values]));
      const result = await fn({ get: async k => structuredClone(copy.get(k)), put: async (k, v) => copy.set(k, structuredClone(v)), delete: async k => copy.delete(k) });
      this.values = copy; return result;
    }); this.queue = task.catch(() => {}); return task;
  }
}
export function createPartnerFixture() {
  const objects = new Map(), storages = new Map(), adminStorage = new PartnerMemoryStorage();
  const env = {
    ADMIN_OWNER_PASSWORD: 'fixture-only-owner-password-not-a-production-secret',
    POTUZHNO_RATE_LIMIT: { idFromName: n => n, get: () => ({ fetch: async () => Response.json({ allowed: true }) }) },
    POTUZHNO_STATE: { idFromName: n => n, get(n) {
      if (!objects.has(n)) { storages.set(n, new PartnerMemoryStorage()); objects.set(n, new PotuzhnoState({ storage: storages.get(n) }, env)); }
      return { fetch: req => objects.get(n).fetch(req) };
    } },
    POTUZHNO_ADMIN: { idFromName: n => n, get: () => ({ fetch: req => admin.fetch(req) }) },
  };
  const admin = new PotuzhnoAdmin({ storage: adminStorage }, env);
  const internal = async (name, path, body) => {
    const response = await env.POTUZHNO_STATE.get(name).fetch(new Request(`https://internal${path}`, { method: 'POST', body: JSON.stringify(body) }));
    return { ...await response.json(), status: response.status };
  };
  const request = async (path, body, cookie = '', extraHeaders = {}) => {
    const response = await worker.fetch(new Request(`https://fixture.invalid${path}`, { method: body ? 'POST' : 'GET', headers: { Cookie: cookie, 'Content-Type': 'application/json', ...extraHeaders }, ...(body ? { body: JSON.stringify(body) } : {}) }), env);
    return { ...await response.json(), status: response.status, cookie: response.headers.get('Set-Cookie')?.split(';')[0] || '' };
  };
  let sequence = 1;
  async function player(name = 'Fixture', type = 'steam', createdAt = Date.now()) {
    const id = type === 'steam' ? String(76561198000000000n + BigInt(sequence++)) : randomUUID();
    const profileName = type === 'steam' ? `steam-account:${id}` : `profile:${id}`;
    env.POTUZHNO_STATE.get(profileName);
    const recoveryCode = randomBytes(32).toString('hex');
    const payload = { balance: 100, inventory: [], account: { nick: name }, gameState: { xp: 0, prestige: 0, referrals: { totalPartners: 3 } } };
    await storages.get(profileName).put(type === 'steam' ? 'steam-account' : `profile:${id}`, { steamId: id, payload, revision: 1, createdAt, updatedAt: Date.now(), recoveryHash: createHash('sha256').update(recoveryCode).digest('hex') });
    const token = randomBytes(32).toString('hex');
    await internal(`steam:${token}`, '/__internal/steam-session', { steamId: id, createdAt: Date.now(), expiresAt: Date.now() + 7 * 86400000 });
    const identity = type === 'steam' ? { identity: 'steam' } : { identity: 'cloud', accountId: id, recoveryCode };
    return { id, identity, cookie: `potuzhno_steam_session=v2_${token}`, storage: storages.get(profileName), key: type === 'steam' ? 'steam-account' : `profile:${id}` };
  }
  return { env, storages, objects, adminStorage, internal, request, player };
}

async function tests() {
  const realNow = Date.now; let now = Date.UTC(2026, 9, 20, 10); Date.now = () => now;
  try {
    const f = createPartnerFixture(), owner = await f.player('Sabina'), second = await f.player('Other');
    const login = await f.request('/api/admin/login', { password: f.env.ADMIN_OWNER_PASSWORD }); assert.equal(login.status, 200);
    const admin = login.cookie;
    const save = (code, extra = {}) => f.request('/api/admin/partners', { action: 'save', name: code, code, ownerId: owner.id, reward: 50, limit: 100, expiresAt: 0, enabled: true, ...extra }, admin);
    assert.equal((await f.request('/api/admin/partners')).status, 401);
    for (const role of ['support', 'moderator', 'admin']) {
      const state = await f.adminStorage.get('admin:state'), token = randomBytes(32).toString('hex'), email = `${role}@fixture.invalid`;
      state.members[email] = { name: role, role, status: 'active', createdAt: now, updatedAt: now };
      state.sessions[createHash('sha256').update(token).digest('hex')] = { subject: email, expiresAt: now + 60000, createdAt: now };
      await f.adminStorage.put('admin:state', state);
      assert.equal((await f.request('/api/admin/partners', null, `potuzhno_admin_session=${token}`)).status, 403, `${role} cannot read private campaign admin data`);
      assert.equal((await f.request('/api/admin/partners', { action: 'save' }, `potuzhno_admin_session=${token}`)).status, 403);
    }
    assert.equal((await save('SABINA', { ownerId: '76561199999999999' })).status, 404);
    assert.equal((await save('SABINA')).status, 200);
    assert.equal((await save('SABINA')).code, 'partner_edit_conflict');
    assert.equal((await save('OTHER', { ownerId: second.id })).status, 200);
    assert.equal((await save('LAST', { limit: 1 })).status, 200);
    const p = (player, action, extra = {}) => f.request('/api/partners', { ...player?.identity, action, ...extra }, player?.cookie || '');
    const visit = await p(null, 'visit', { code: 'sabina', browserId: randomUUID() }); assert.equal(visit.status, 200);
    assert.equal((await p(null, 'status', { admin: true, verifiedIdentity: { accountId: owner.id, accountType: 'steam' } })).status, 401);
    assert.equal((await p(null, 'claim', { identity: 'steam', accountId: owner.id, code: 'SABINA' })).status, 401);
    assert.equal((await p(null, 'visit', { code: 'SABINA', browserId: visit.browserId })).token, visit.token);
    assert.equal((await p(null, 'visit', { code: 'OTHER', browserId: visit.browserId })).campaign.code, 'SABINA');
    now += 1000;
    const recruit = await f.player('Recruit'), stranger = await f.player('Unrelated'), cloud = await f.player('Cloud partner', 'cloud');
    const status = await p(recruit, 'status', { ...visit, code: 'SABINA' }); assert.equal(status.source, 'SABINA'); assert.equal(status.eligible, true); assert.equal(status.campaigns.length, 0);
    const emptyStatus = await p(recruit, 'status'); assert.equal(emptyStatus.campaign, null, 'Historical attribution is not an offer in an empty field'); assert.equal(emptyStatus.code, '');
    for (const key of ['remaining', 'limit', 'expiresAt']) assert.ok(!Object.hasOwn(status.campaign, key), 'Public offers do not expose administrative caps/deadlines');
    assert.equal((await p(recruit, 'claim', { code: 'OTHER', revision: 1 })).code, 'partner_source_locked');
    assert.equal((await p(cloud, 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_steam_required');
    const cloudCampaign = await save('CLOUD', { ownerId: cloud.id }); assert.equal(cloudCampaign.status, 200);
    assert.equal((await p(cloud, 'status')).campaigns[0].code, 'CLOUD');
    assert.equal((await p(stranger, 'status', { ownerId: owner.id, accountId: owner.id })).campaigns.length, 0, 'Client cannot read another owner');
    const owned = await p(owner, 'status', { days: 30 }); assert.equal(owned.campaigns.length, 2);
    assert.equal(owned.campaigns[0].stats.visits, 1); assert.equal(owned.campaigns[0].stats.uniqueBrowsers, 1);
    assert.equal(owned.campaigns[0].stats.accounts, 1); assert.ok(!JSON.stringify(owned).includes(recruit.id));
    const awards = await Promise.all([p(recruit, 'claim', { code: 'SABINA', revision: 1 }), p(recruit, 'claim', { code: 'SABINA', revision: 1 })]);
    assert.ok(awards.every(r => r.status === 200)); assert.equal((await recruit.storage.get(recruit.key)).payload.balance, 150);
    assert.equal((await recruit.storage.get(recruit.key)).payload.gameState.referrals.totalPartners, 3, 'Friend referral state preserved');
    assert.equal((await p(recruit, 'claim', { code: 'OTHER', revision: 2 })).code, 'partner_used');
    const otherDeviceToken = randomBytes(32).toString('hex');
    await f.internal(`steam:${otherDeviceToken}`, '/__internal/steam-session', { steamId: recruit.id, createdAt: now, expiresAt: now + 86400000 });
    assert.equal((await p({ ...recruit, cookie: `potuzhno_steam_session=v2_${otherDeviceToken}` }, 'claim', { code: 'SABINA', revision: 1 })).status, 200);
    assert.equal((await recruit.storage.get(recruit.key)).payload.balance, 150, 'Second authenticated device cannot claim twice');
    assert.equal((await p(owner, 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_self');
    assert.equal((await p(await f.player('Old', 'steam', now - 9 * 86400000), 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_new_only');
    const limitPlayers = await Promise.all([f.player(), f.player()]);
    const limited = await Promise.all(limitPlayers.map(v => p(v, 'claim', { code: 'LAST', revision: 1 })));
    assert.equal(limited.filter(r => r.status === 200).length, 1); assert.equal(limited.filter(r => r.code === 'partner_unavailable').length, 1);
    const locked = await f.player(); let entry = await locked.storage.get(locked.key); entry.caseBattleLock = { ticketId: randomUUID() }; await locked.storage.put(locked.key, entry);
    assert.equal((await p(locked, 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_round_active');
    entry.caseBattleLock = null; entry.revision = 2; await locked.storage.put(locked.key, entry);
    assert.equal((await p(locked, 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_revision');
    // Interrupt AFTER the profile receipt is durable but BEFORE hub acknowledgement.
    const hub = f.objects.get('partner-program').partnerServiceInstance(), wallet = hub.wallet; let interrupted = false;
    hub.wallet = async (identity, operation) => { const result = await wallet(identity, operation); if (operation.action === 'credit' && identity.accountId === locked.id && !interrupted) { interrupted = true; throw new Error('fixture-response-lost'); } return result; };
    const oldConsole = console.error; console.error = () => {};
    try { assert.equal((await p(locked, 'claim', { code: 'SABINA', revision: 2 })).status, 503); } finally { console.error = oldConsole; }
    assert.equal((await locked.storage.get(locked.key)).payload.balance, 150);
    assert.equal((await p(locked, 'claim', { code: 'SABINA', revision: 2 })).status, 200); assert.equal((await locked.storage.get(locked.key)).payload.balance, 150);
    const freshEntry = await recruit.storage.get(recruit.key); freshEntry.payload.gameState.xp = 2400;
    const saved = await f.internal(`steam-account:${recruit.id}`, '/__internal/steam-account', { action: 'save', steamId: recruit.id, revision: freshEntry.revision, payload: freshEntry.payload }); assert.equal(saved.status, 200);
    await p(recruit, 'status'); await p(recruit, 'status');
    const stats = (await p(owner, 'status')).campaigns.find(c => c.code === 'SABINA').stats;
    assert.equal(stats.activations, 2); assert.equal(stats.issued, 100); assert.equal(stats.level3, 1);
    const listed = (await f.request('/api/admin/partners', null, admin)).campaigns, sabina = listed.find(c => c.code === 'SABINA');
    assert.equal((await save('SABINA', { expectedUpdatedAt: sabina.updatedAt, ownerId: second.id })).code, 'partner_owner_immutable');
    assert.equal((await save('SABINA', { expectedUpdatedAt: sabina.updatedAt, enabled: false })).status, 200);
    assert.equal((await p(await f.player(), 'claim', { code: 'SABINA', revision: 1 })).code, 'partner_unavailable');
    assert.equal((await p(recruit, 'claim', { code: 'SABINA', revision: saved.revision })).status, 200, 'Existing receipt recovers even after pause');
    // Deleting/recreating a profile cannot recreate an already paid welcome bonus.
    await recruit.storage.delete('partner:welcome:v1'); freshEntry.payload.balance = 0; await recruit.storage.put(recruit.key, freshEntry);
    assert.equal((await p(recruit, 'claim', { code: 'SABINA', revision: freshEntry.revision })).code, 'partner_used');
    assert.equal((await recruit.storage.get(recruit.key)).payload.balance, 0);
    assert.equal((await p(null, 'visit', { code: 'SABINA', browserId: randomUUID() })).code, 'partner_unavailable');
    assert.equal((await f.request('/api/partners', { action: 'visit' }, '', { Origin: 'https://evil.invalid' })).status, 403);
    const audit = await f.request('/api/admin/audit', null, admin); assert.ok(audit.audit.some(e => e.action === 'game_partner_save'));
    // General promo codes: old viewers qualify, each code has its own receipt.
    const promoSave = (code, extra = {}) => save(code, { kind: 'promo', ownerId: '', reward: 2500.50, limit: 2, ...extra });
    assert.equal((await promoSave('VIEWERS')).status, 200);
    assert.equal((await promoSave('TINY', { reward: .01, limit: 20 })).status, 200);
    assert.ok(validPartnerReward(2500.50)); assert.ok(validPartnerReward(10000000));
    for (const value of [0, -1, Infinity, NaN, 2500.001, 10000000.01, '2500']) {
      assert.equal(validPartnerReward(value), false);
      assert.equal((await promoSave('INVALID', { reward: value })).status, 400);
    }
    const oldViewer = await f.player('Old viewer', 'steam', now - 90 * 86400000);
    const promoVisit = await p(null, 'visit', { code: 'VIEWERS', browserId: visit.browserId });
    assert.equal(promoVisit.campaign.kind, 'promo'); assert.equal(promoVisit.token, undefined, 'A promo link never replaces first-touch attribution');
    const publicPromo = await p(oldViewer, 'status', { code: 'VIEWERS' }); assert.equal(publicPromo.eligible, true);
    const promoAward = await p(oldViewer, 'claim', { code: 'VIEWERS', revision: 1, kind: 'partner', reward: 999999 });
    assert.equal(promoAward.status, 200); assert.equal(promoAward.reward, 2500.50); assert.equal(promoAward.profile.payload.balance, 2600.50);
    const promoReplay = await p(oldViewer, 'claim', { code: 'VIEWERS', revision: 1 }); assert.equal(promoReplay.profile.payload.balance, 2600.50);
    const tinyAward = await p(oldViewer, 'claim', { code: 'TINY', revision: promoAward.profile.revision });
    assert.equal(tinyAward.status, 200); assert.equal(tinyAward.profile.payload.balance, 2600.51);
    assert.equal(await oldViewer.storage.get('partner:welcome:v1'), undefined, 'A general promo does not consume the welcome bonus');
    assert.equal(await f.storages.get('partner-program').get(`partner:source:${oldViewer.id}`), undefined, 'General promos do not alter partner attribution');
    const sourceBefore = await f.storages.get('partner-program').get(`partner:source:${locked.id}`);
    const withWelcome = await p(locked, 'claim', { code: 'TINY', revision: (await locked.storage.get(locked.key)).revision });
    assert.equal(withWelcome.status, 200); assert.deepEqual(await f.storages.get('partner-program').get(`partner:source:${locked.id}`), sourceBefore);
    const lastPromoViewers = await Promise.all([f.player('Viewer A'), f.player('Viewer B')]);
    const promoRace = await Promise.all(lastPromoViewers.map(v => p(v, 'claim', { code: 'VIEWERS', revision: 1 })));
    assert.equal(promoRace.filter(r => r.status === 200).length, 1, 'Promo cap is atomic across accounts');
    assert.equal(promoRace.filter(r => r.code === 'partner_unavailable').length, 1);
    const promos = (await f.request('/api/admin/partners', null, admin)).campaigns;
    const viewers = promos.find(c => c.code === 'VIEWERS'); assert.equal(viewers.stats.activations, 2); assert.equal(viewers.stats.issued, 5001);
    assert.equal((await promoSave('VIEWERS', { expectedUpdatedAt: viewers.updatedAt, kind: 'partner', ownerId: owner.id })).code, 'partner_owner_immutable');
    assert.equal((await promoSave('VIEWERS', { expectedUpdatedAt: viewers.updatedAt, enabled: false, reward: 9999.99 })).status, 200);
    assert.equal((await p(oldViewer, 'claim', { code: 'VIEWERS', revision: tinyAward.profile.revision })).profile.payload.balance, 2600.51, 'Paid promo retries remain idempotent after edit/pause');
    assert.equal((await promoSave('RETRY', { limit: 1 })).status, 200);
    const retryViewer = await f.player('Old retry viewer', 'steam', now - 60 * 86400000);
    let promoInterrupted = false;
    hub.wallet = async (identity, operation) => { const result = await wallet(identity, operation); if (operation.action === 'credit' && identity.accountId === retryViewer.id && !promoInterrupted) { promoInterrupted = true; throw new Error('fixture-promo-response-lost'); } return result; };
    console.error = () => {};
    try { assert.equal((await p(retryViewer, 'claim', { code: 'RETRY', revision: 1 })).status, 503); } finally { console.error = oldConsole; }
    const retryCampaign = (await f.request('/api/admin/partners', null, admin)).campaigns.find(c => c.code === 'RETRY');
    assert.equal((await promoSave('RETRY', { expectedUpdatedAt: retryCampaign.updatedAt, limit: 1, enabled: false, reward: 9000 })).status, 200);
    const retryCredit = await p(retryViewer, 'claim', { code: 'RETRY', revision: 1 });
    assert.equal(retryCredit.status, 200); assert.equal(retryCredit.reward, 2500.50); assert.equal(retryCredit.profile.payload.balance, 2600.50, 'Interrupted promo uses pinned reward without paying twice');
    assert.equal((await save('EXPIRE', { expiresAt: now + 1000 })).status, 200);
    const expiringPlayer = await f.player(); now += 2000;
    assert.equal((await p(expiringPlayer, 'claim', { code: 'EXPIRE', revision: 1 })).code, 'partner_unavailable');
    assert.equal((await p(expiringPlayer, 'status', { identity: 'cloud', accountId: cloud.id, recoveryCode: randomBytes(32).toString('hex') })).code, 'partner_auth');
    now += 86400000;
    assert.equal((await p(owner, 'status', { days: 1 })).campaigns.find(c => c.code === 'SABINA').stats.activations, 0);
    assert.equal((await p(owner, 'status', { days: 7 })).campaigns.find(c => c.code === 'SABINA').stats.activations, 2);
    // Sketches merge across days rather than adding daily unique estimates.
    const browserStorage = new PartnerMemoryStorage(), service = new PartnerService(browserStorage, () => {}, () => now);
    await service.admin({ action: 'save', name: 'Estimate', code: 'TEST', ownerId: owner.id, reward: 50, limit: 10000, expiresAt: 0, enabled: true });
    const browsers = Array.from({ length: 600 }, () => randomUUID());
    const alarmAt = await browserStorage.getAlarm();
    for (const browserId of browsers) await service.visit({ code: 'TEST', browserId });
    now += 86400000; for (const browserId of browsers) await service.visit({ code: 'TEST', browserId });
    assert.equal(await browserStorage.getAlarm(), alarmAt, 'Traffic must not postpone retention cleanup');
    const estimate = await service.report('TEST', 7); assert.equal(estimate.visits, 1200); assert.ok(estimate.uniqueBrowsers > 350 && estimate.uniqueBrowsers < 900);
    assert.equal(partnerBrowserEstimate(Array(64).fill(0)), 0);
    now += 92 * 86400000; await service.cleanup(); await service.cleanup(); await service.cleanup();
    assert.equal((await service.report('TEST', 30)).visits, 0); assert.equal((await browserStorage.list({ prefix: 'partner:visit:' })).size, 0);
    const app = readFileSync(new URL('../js/partners.js', import.meta.url), 'utf8');
    const page = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
    const codeInput = page.match(/<input\b[^>]*id="partnerCodeInput"[^>]*>/)?.[0] || '';
    assert.ok(codeInput.includes('placeholder="Введи код"'), 'The empty field describes its purpose, not a particular creator');
    assert.ok(!codeInput.includes('data-i18n-ignore'), 'Translate the hint; the i18n engine never changes input values');
    assert.ok(!app.includes('c.remaining') && !app.includes('c.expiresAt') && !app.includes('c.limit'), 'Bonus UI hides caps and deadlines');
    assert.ok(!app.includes("code: el('partnerCodeInput')?.value || source?.campaign?.code"), 'Historical sources cannot become unsolicited offers');
    assert.ok(!app.includes('setInterval('), 'Partner panel never starts a polling loop');
    assert.ok(app.includes('source?.token')); assert.ok(app.includes('result.profile.payload')); assert.ok(!app.includes('currentUser.balance +='));
    // Exercise the actual controller, including the failed-refresh finally path:
    // an error must not recursively start a rapid retry loop.
    function clientFixture({ source = false, ready = true, page = 'profile', failure = true, response = null } = {}) {
      const elements = new Map(), events = new Map(), stored = new Map(); let calls = 0;
      if (source) stored.set('potuzhno_partner_source_v1', JSON.stringify({ token: randomUUID(), browserId: randomUUID(), campaign: { code: 'SABINA' }, expiresAt: Date.now() + 86400000 }));
      const element = id => {
        if (!elements.has(id)) elements.set(id, { value: id === 'partnerDays' ? '30' : '', classList: { toggle() {} }, addEventListener(name, fn) { this[name] = fn; }, querySelector() { return null; }, innerHTML: '', textContent: '', disabled: false });
        return elements.get(id);
      };
      const ctx = vm.createContext({ window: { addEventListener: (name, fn) => events.set(name, fn) }, document: { getElementById: element, createElement: () => element('created') },
        localStorage: { getItem: k => stored.get(k) || null, setItem: (k, v) => stored.set(k, v), removeItem: k => stored.delete(k) },
        location: { search: '' }, URLSearchParams, Date, console, setTimeout: () => 0, clearTimeout() {}, currentPage: page, currentUser: { steamId: '76561198000000001' }, account: {},
        getProfileTab: () => 'bonuses', hasSteamIdentity: () => true, hasReadySteamAccount: () => ready,
        escapeHtml: v => v.replaceAll('<', '&lt;').replaceAll('>', '&gt;'), formatCredits: String,
        requestJson: async () => { calls++; if (failure) throw Object.assign(new Error('offline'), { code: 'partner_unavailable' }); return response || { campaigns: [], claimed: false }; }
      });
      vm.runInContext(app, ctx); events.get('DOMContentLoaded')();
      return { ctx, elements, calls: () => calls, setReady: value => { ready = value; } };
    }
    const offlineClient = clientFixture();
    for (let i = 0; i < 3; i++) await new Promise(setImmediate);
    assert.equal(offlineClient.calls(), 1, 'Offline failure does not recursively poll');
    await offlineClient.ctx.window.PotuzhnoPartners.refresh(true); await new Promise(setImmediate);
    assert.equal(offlineClient.calls(), 2, 'Explicit retry remains available');
    const joiningClient = clientFixture({ source: true, ready: false, page: 'hub', failure: false }); await new Promise(setImmediate);
    assert.equal(joiningClient.calls(), 0, 'Attribution waits for Steam bootstrap');
    joiningClient.setReady(true); joiningClient.ctx.window.PotuzhnoPartners.onProfile(); await new Promise(setImmediate);
    assert.equal(joiningClient.calls(), 1, 'New account is attributed without needing to open the bonus panel');
    assert.equal(joiningClient.elements.get('partnerCodeInput').value, '', 'Do not prefill the input from an old referral visit');
    assert.equal(joiningClient.elements.get('partnerOffer').textContent, '', 'Empty input has no foreign offer');
    const redeemedClient = clientFixture({ failure: false, response: { campaigns: [], code: 'USED', claimed: true } }); await new Promise(setImmediate);
    const field = redeemedClient.elements.get('partnerCodeInput'); field.value = 'USED'; await redeemedClient.ctx.window.PotuzhnoPartners.refresh(true);
    assert.equal(redeemedClient.elements.get('partnerClaim').disabled, true);
    field.value = 'NEXT'; field.input(); assert.equal(redeemedClient.elements.get('partnerClaim').disabled, false, 'A used promo never disables another code');
    console.log('Partners passed: admin RBAC/account binding/audit, owner-only dashboard, first touch, Steam-only eligibility, global once-only CAS credit, concurrent caps, interruption recovery, pause/expiry safety, cross-device receipts, referral preservation, LVL3, UTC filters, approximate browsers and expiry cleanup.');
  } finally { Date.now = realNow; }
}
if (process.argv[1] && new URL(import.meta.url).pathname.toLowerCase().endsWith(process.argv[1].replaceAll('\\', '/').toLowerCase())) await tests();
