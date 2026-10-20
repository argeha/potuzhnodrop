// Partner attribution is separate from the existing friend-referral economy.
// Only the authenticated Worker/Admin dispatchers can call these internal APIs.
const DAY = 86400000, UUID = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i;
export const partnerCode = value => /^[A-Z][A-Z0-9_-]{2,23}$/.test(String(value || '').toUpperCase()) ? String(value).toUpperCase() : '';
const accountId = value => /^\d{17}$/.test(value) || UUID.test(value);
const day = now => new Date(now).toISOString().slice(0, 10);
const pc = value => Math.round(Number(value) * 100) / 100;
export const validPartnerReward = value => typeof value === 'number' && Number.isFinite(value) && value >= .01 && value <= 10000000 && Math.abs(value * 100 - Math.round(value * 100)) < .000001;
const kindOf = c => c?.kind === 'promo' ? 'promo' : 'partner';
const claimKey = (c, id) => kindOf(c) === 'promo' ? `partner:promo-claim:${c.code}:${id}` : `partner:claim:${id}`;
const safeName = value => String(value || '').replace(/[\u0000-\u001f]/g, '').trim().slice(0, 60);
const hash = async value => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)))].map(v => v.toString(16).padStart(2, '0')).join('');
export class PartnerError extends Error {
  constructor(code, status = 400) { super(code); this.code = code; this.status = status; }
}
function requireValue(condition, code, status = 400) { if (!condition) throw new PartnerError(code, status); }
function available(c, now) { return c?.enabled && (!c.expiresAt || c.expiresAt > now) && c.reserved < c.limit; }
function eligible(meta, c, now) { return meta.accountType === 'steam' && (kindOf(c) === 'promo' || (meta.createdAt >= c.createdAt && now - meta.createdAt <= 7 * DAY)); }
// Caps and deadlines are administrative controls, not public offer copy.
function publicCampaign(c) { return { kind: kindOf(c), code: c.code, name: c.name, reward: c.reward, enabled: c.enabled, available: available(c, Date.now()) }; }
const blank = () => ({ visits: 0, browsers: Array(64).fill(0), accounts: 0, activations: 0, issued: 0, level3: 0 });
// Fixed-memory HyperLogLog: approximate browsers, never represented as people.
function sketchAdd(registers, digest) {
  const index = parseInt(digest.slice(0, 2), 16) & 63;
  const bits = parseInt(digest.slice(2, 10), 16) >>> 0;
  registers[index] = Math.max(registers[index], Math.min(33, Math.clz32(bits) + 1));
}
export function partnerBrowserEstimate(registers) {
  const zeros = registers.filter(v => !v).length;
  const raw = .709 * 64 * 64 / registers.reduce((sum, v) => sum + 2 ** -v, 0);
  return Math.round(raw <= 160 && zeros ? 64 * Math.log(64 / zeros) : raw);
}

export async function partnerAccount(storage, body, helpers) {
  requireValue(accountId(String(body.accountId || '')) && ['steam', 'cloud'].includes(body.accountType), 'partner_auth', 403);
  const key = body.accountType === 'steam' ? 'steam-account' : `profile:${body.accountId}`;
  return storage.transaction(async tx => {
    const entry = await tx.get(key);
    requireValue(entry && helpers.isPayload(entry.payload) && (body.accountType === 'steam' ? entry.steamId === body.accountId : helpers.equalHash(entry.recoveryHash, body.recoveryHash)), 'partner_auth', 403);
    requireValue(!entry.payload.moderation?.blocked, 'partner_blocked', 423);
    const profile = () => ({ payload: entry.payload, revision: entry.revision, updatedAt: entry.updatedAt, accountType: body.accountType });
    const xp = Math.max(0, Number(entry.payload.gameState?.xp) || 0);
    const meta = { accountType: body.accountType, createdAt: entry.createdAt, level: Math.floor(xp / helpers.levelXp) + 1, prestige: Number(entry.payload.gameState?.prestige) || 0, tracked: !!await tx.get('partner:tracked') };
    if (body.action === 'track') { await tx.put('partner:tracked', true); return meta; }
    if (body.action === 'read') return meta;
    requireValue(body.action === 'credit' && body.accountType === 'steam' && partnerCode(body.code) && UUID.test(body.claimId), 'partner_request');
    requireValue(!body.kind || ['promo', 'partner'].includes(body.kind), 'partner_request');
    const receiptKey = body.kind === 'promo' ? `partner:promo:${body.code}` : 'partner:welcome:v1';
    const receipt = await tx.get(receiptKey);
    if (receipt) {
      requireValue(receipt.claimId === body.claimId && receipt.code === body.code, 'partner_used', 409);
      return { credited: false, reward: receipt.reward, profile: profile() };
    }
    requireValue(!body.paid, 'partner_used', 409);
    requireValue(!entry.caseBattleLock && !entry.payload.gameState?.royaleLiveTicket, 'partner_round_active', 409);
    requireValue(Number.isSafeInteger(body.revision) && body.revision === Number(entry.revision), 'partner_revision', 409);
    requireValue(validPartnerReward(body.reward), 'partner_request');
    requireValue(Math.round(Number(entry.payload.balance) * 100) + Math.round(body.reward * 100) <= 1000000000, 'partner_balance', 409);
    entry.payload.balance = pc(Number(entry.payload.balance) + body.reward);
    entry.revision = Number(entry.revision) + 1; entry.updatedAt = Date.now();
    requireValue(helpers.isPayload(entry.payload), 'partner_profile_size', 413);
    await tx.put(key, entry);
    await tx.put(receiptKey, { claimId: body.claimId, code: body.code, reward: body.reward, at: entry.updatedAt });
    if (body.kind !== 'promo') await tx.put('partner:tracked', true);
    return { credited: true, reward: body.reward, profile: profile() };
  });
}

export class PartnerService {
  constructor(storage, wallet, now = () => Date.now()) { this.storage = storage; this.wallet = wallet; this.now = now; }
  async scheduleCleanup() { if (!await this.storage.getAlarm()) await this.storage.setAlarm(this.now() + DAY); }
  async campaigns() { return await this.storage.get('partner:campaigns') || []; }
  async metric(tx, code, update, at = this.now()) {
    const key = `partner:day:${code}:${day(at)}`;
    const value = await tx.get(key) || blank(); update(value); await tx.put(key, value);
    const expiresAt = Date.parse(`${day(at)}T00:00:00Z`) + 91 * DAY;
    await tx.put(`partner:expiry:${expiresAt}:${key}`, { key, expiresAt });
  }
  async cleanup() {
    const entries = await this.storage.list({ prefix: 'partner:expiry:', end: `partner:expiry:${this.now()}:~`, limit: 500 });
    for (const [index, item] of entries) if (item.expiresAt <= this.now()) {
      const current = await this.storage.get(item.key);
      if (!current?.expiresAt || current.expiresAt <= this.now()) await this.storage.delete(item.key);
      await this.storage.delete(index);
    }
    await this.storage.setAlarm(this.now() + (entries.size === 500 ? 60000 : DAY));
  }
  async admin(body) {
    await this.scheduleCleanup();
    if (body.action === 'list') {
      const campaigns = await this.campaigns();
      return { campaigns: await Promise.all(campaigns.map(async c => ({ ...c, stats: await this.report(c.code, body.days) }))) };
    }
    requireValue(body.action === 'save', 'partner_request');
    const code = partnerCode(body.code), name = safeName(body.name), ownerId = String(body.ownerId || ''), kind = body.kind || 'partner';
    requireValue(['partner', 'promo'].includes(kind) && code && name && (accountId(ownerId) || (kind === 'promo' && !ownerId)), 'partner_fields');
    requireValue(validPartnerReward(body.reward) && Number.isInteger(body.limit) && body.limit >= 1 && body.limit <= 100000, 'partner_fields');
    requireValue(typeof body.enabled === 'boolean' && Number.isSafeInteger(body.expiresAt) && body.expiresAt >= 0 && (!body.expiresAt || body.expiresAt > this.now()), 'partner_fields');
    // Account existence is checked by the admin dispatcher before this method.
    const campaign = await this.storage.transaction(async tx => {
      const list = await tx.get('partner:campaigns') || [], old = list.find(c => c.code === code);
      requireValue(old ? Number(body.expectedUpdatedAt) === old.updatedAt : !body.expectedUpdatedAt, 'partner_edit_conflict', 409);
      requireValue(old || list.length < 100, 'partner_campaign_limit', 409);
      requireValue(!old || old.ownerId === ownerId, 'partner_owner_immutable', 409);
      requireValue(!old || kindOf(old) === kind, 'partner_kind_immutable', 409);
      requireValue(!old || body.limit >= old.reserved, 'partner_limit_reserved', 409);
      const next = { kind, code, name, ownerId, reward: pc(body.reward), limit: body.limit, expiresAt: body.expiresAt, enabled: body.enabled,
        createdAt: old?.createdAt || this.now(), updatedAt: Math.max(this.now(), (old?.updatedAt || 0) + 1), reserved: old?.reserved || 0, auditId: body.auditId };
      await tx.put('partner:campaigns', old ? list.map(c => c.code === code ? next : c) : [...list, next]);
      return next;
    });
    return { campaign };
  }
  async report(code, requestedDays) {
    const days = [1, 7, 30].includes(Number(requestedDays)) ? Number(requestedDays) : 30;
    const result = blank();
    const start = Date.parse(`${day(this.now())}T00:00:00Z`) - (days - 1) * DAY;
    for (let i = 0; i < days; i++) {
      const item = await this.storage.get(`partner:day:${code}:${day(start + i * DAY)}`);
      if (!item) continue;
      for (const key of ['visits', 'accounts', 'activations', 'issued', 'level3']) result[key] += Number(item[key]) || 0;
      result.browsers = result.browsers.map((v, j) => Math.max(v, item.browsers[j] || 0));
    }
    return { visits: result.visits, uniqueBrowsers: Math.min(result.visits, partnerBrowserEstimate(result.browsers)), accounts: result.accounts,
      activations: result.activations, issued: pc(result.issued), level3: result.level3, days, from: start, to: this.now(), timezone: 'UTC', approximate: true };
  }
  async visit(body) {
    const code = partnerCode(body.code);
    requireValue(code && UUID.test(String(body.browserId || '')), 'partner_request');
    const campaigns = await this.campaigns(), campaign = campaigns.find(c => c.code === code);
    requireValue(available(campaign, this.now()), 'partner_unavailable', 404);
    if (kindOf(campaign) === 'promo') return { campaign: publicCampaign(campaign), expiresAt: Math.min(campaign.expiresAt || this.now() + 30 * DAY, this.now() + 30 * DAY) };
    const digest = await hash(body.browserId), key = `partner:visit:${digest}`;
    const visit = await this.storage.transaction(async tx => {
      let current = await tx.get(key);
      if (!current || current.expiresAt <= this.now()) current = { code, token: crypto.randomUUID(), createdAt: this.now(), expiresAt: this.now() + 30 * DAY, lastVisit: 0 };
      // One first-touch source per browser for 30 days; refresh spam does not count.
      if (!current.lastVisit || this.now() - current.lastVisit >= 30 * 60000) {
        await this.metric(tx, current.code, v => { v.visits++; sketchAdd(v.browsers, digest); });
        current.lastVisit = this.now();
      }
      await tx.put(key, current);
      await tx.put(`partner:expiry:${current.expiresAt}:${key}`, { key, expiresAt: current.expiresAt });
      return current;
    });
    await this.scheduleCleanup();
    return { token: visit.token, browserId: body.browserId, campaign: publicCampaign(campaigns.find(c => c.code === visit.code)), expiresAt: visit.expiresAt };
  }
  async attach(identity, meta, body) {
    if (identity.accountType !== 'steam') return null;
    let source = await this.storage.get(`partner:source:${identity.accountId}`);
    if (source || !body.token || !UUID.test(String(body.browserId || ''))) return source || null;
    const visit = await this.storage.get(`partner:visit:${await hash(body.browserId)}`);
    if (!visit || visit.token !== body.token || visit.expiresAt <= this.now()) return null;
    const campaign = (await this.campaigns()).find(c => c.code === visit.code);
    // A referral click cannot turn an established account into a new recruit.
    if (!campaign || kindOf(campaign) !== 'partner' || !eligible(meta, campaign, this.now()) || meta.createdAt < visit.createdAt - 300000 || campaign.ownerId === identity.accountId) return null;
    return this.storage.transaction(async tx => {
      const key = `partner:source:${identity.accountId}`, existing = await tx.get(key);
      if (existing) return existing;
      const value = { code: campaign.code, at: this.now(), level3: false };
      await tx.put(key, value); await this.metric(tx, campaign.code, v => v.accounts++); return value;
    });
  }
  async progress(identity, meta) {
    if (identity.accountType !== 'steam' || !(meta.level >= 3 || meta.prestige > 0)) return;
    await this.storage.transaction(async tx => {
      const key = `partner:source:${identity.accountId}`, source = await tx.get(key);
      if (!source || source.level3) return;
      source.level3 = true; await tx.put(key, source);
      await this.metric(tx, source.code, v => v.level3++);
    });
  }
  async run(body, identity) {
    await this.scheduleCleanup();
    if (body.action === 'visit') return this.visit(body);
    requireValue(identity, 'partner_auth', 401);
    // progressMeta is accepted only on the internal route from a successful save.
    const meta = body.action === 'progress' ? body.progressMeta : await this.wallet(identity, { action: 'read' });
    requireValue(meta && Number.isFinite(meta.level), 'partner_request');
    const source = await this.attach(identity, meta, body);
    if (source && !meta.tracked && body.action !== 'progress') await this.wallet(identity, { action: 'track' });
    await this.progress(identity, meta);
    if (body.action === 'progress') return { ok: true };
    if (body.action === 'status') {
      const campaigns = await this.campaigns(), source = await this.storage.get(`partner:source:${identity.accountId}`);
      const selected = campaigns.find(c => c.code === partnerCode(body.code));
      const receipt = await this.storage.get(selected ? claimKey(selected, identity.accountId) : `partner:claim:${identity.accountId}`);
      return { campaigns: await Promise.all(campaigns.filter(c => c.ownerId === identity.accountId).map(async c => ({ ...publicCampaign(c), stats: await this.report(c.code, body.days) }))),
        code: selected?.code || partnerCode(body.code), source: source?.code || '', claimed: !!selected && receipt?.status === 'paid', pending: !!selected && receipt?.status === 'pending',
        campaign: selected ? { ...publicCampaign(selected), reward: receipt?.code === selected.code ? receipt.reward : selected.reward } : null, eligible: !!selected && eligible(meta, selected, this.now()) && (kindOf(selected) === 'promo' || selected.ownerId !== identity.accountId) };
    }
    requireValue(body.action === 'claim' && identity.accountType === 'steam', 'partner_steam_required', 403);
    const code = partnerCode(body.code); requireValue(code, 'partner_request');
    const claim = await this.storage.transaction(async tx => {
      const list = await tx.get('partner:campaigns') || [], campaign = list.find(c => c.code === code);
      const kind = kindOf(campaign), key = claimKey({ kind, code }, identity.accountId), old = await tx.get(key);
      if (old) { requireValue(old.code === code, 'partner_used', 409); return { ...old, kind }; }
      requireValue(available(campaign, this.now()), 'partner_unavailable', 409);
      requireValue(eligible(meta, campaign, this.now()), 'partner_new_only', 409);
      if (kind === 'partner') {
        requireValue(campaign.ownerId !== identity.accountId, 'partner_self', 409);
        const sourceKey = `partner:source:${identity.accountId}`, source = await tx.get(sourceKey);
        requireValue(!source || source.code === code, 'partner_source_locked', 409);
        if (!source) {
          await tx.put(sourceKey, { code, at: this.now(), level3: false });
          await this.metric(tx, code, v => v.accounts++);
        }
      }
      const next = { kind, claimId: crypto.randomUUID(), code, reward: campaign.reward, status: 'pending', at: this.now() };
      // Reservations count toward the cap. Never release on a network timeout:
      // the wallet may already have credited; the same receipt recovers safely.
      campaign.reserved++; await tx.put('partner:campaigns', list); await tx.put(key, next); return next;
    });
    const credit = await this.wallet(identity, { action: 'credit', kind: claim.kind, code, claimId: claim.claimId, reward: claim.reward, revision: body.revision, paid: claim.status === 'paid' });
    await this.storage.transaction(async tx => {
      const key = claimKey(claim, identity.accountId), current = await tx.get(key);
      if (current.status === 'paid') return;
      current.status = 'paid'; current.paidAt = this.now(); await tx.put(key, current);
      await this.metric(tx, code, v => { v.activations++; v.issued = pc(v.issued + claim.reward); });
    });
    await this.progress(identity, meta);
    return { ...credit, claimed: true, code, kind: claim.kind };
  }
}
