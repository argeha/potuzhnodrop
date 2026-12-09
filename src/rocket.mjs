const ROCKET_FLIGHT = Object.freeze({ rate: 0.14, acceleration: 0.004 })
const FLIGHT_CAP = 5000
const OPEN_MS = 10_000
const RESULT_MS = 4_500
const MAX_PLAYERS = 64
const START_BALANCE = 100_000
const ROUND_KEY = 'rocket:round'
const HISTORY_KEY = 'rocket:history'
const walletKeyFor = key => `rocket:wallet:${key}`
const operationKey = key => `rocket:operation:${key}`
const PROFILE_RECEIPT = 'rocket:account-receipt'

export async function rocketAccountBalance(storage, key, verify, body, maxBalance) {
  return storage.transaction(async tx => {
    const entry = await tx.get(key)
    if (!verify(entry)) return { error: 'auth' }
    const revision = Number(entry.revision) || 1
    const balance = Math.max(0, Math.min(maxBalance, Math.round((Number(entry.payload.balance) || 0) * 100)))
    const state = { balance, revision, updatedAt: entry.updatedAt }
    if (!body.operation) return state
    const op = body.operation
    const receipt = await tx.get(PROFILE_RECEIPT)
    const same = receipt?.id === op.id
    const currentProfile = () => ({ ...state, profile: entry.payload })
    if (same && (op.kind === 'charge' || receipt.status !== 'held')) {
      return { ...currentProfile(), error: '', payout: receipt.payout || 0 }
    }
    if (op.kind === 'charge') {
      if (receipt?.number >= op.number || revision !== op.revision) return { ...currentProfile(), error: 'sync' }
      if (entry.caseBattleLock) return { ...state, error: 'busy' }
      if (op.stake > balance) return { ...state, error: 'balance' }
    } else if (!same || receipt.status !== 'held') {
      return { ...state, error: 'stale' }
    }
    const credit = op.kind === 'refund' ? receipt.stake : op.payout || 0
    const payout = Math.min(credit, maxBalance - balance)
    const nextBalance = op.kind === 'charge' ? balance - op.stake : balance + payout
    const updatedAt = Date.now()
    entry.payload = { ...entry.payload, balance: nextBalance / 100 }
    entry.revision = revision + 1
    entry.updatedAt = updatedAt
    await tx.put(key, entry)
    await tx.put(PROFILE_RECEIPT, { id: op.id, number: op.number, stake: op.stake,
      status: op.kind === 'charge' ? 'held' : op.kind, payout: op.kind === 'cash' ? payout : 0 })
    return { balance: nextBalance, revision: entry.revision, updatedAt, profile: entry.payload, payout, error: '' }
  })
}

export async function eraseRocketAccount(storage, key, clock = Date.now) {
  await storage.transaction(async tx => {
    await tx.delete(walletKeyFor(key))
    await tx.delete(operationKey(key))
    const round = await tx.get(ROUND_KEY)
    if (!round) return
    round.players = round.players.filter(player => player.accountKey !== key)
    // A request authenticated just before account deletion can still reach this round.
    if (clock() < round.crashAt) round.removedAccounts = [...new Set([...(round.removedAccounts || []), key])]
    await tx.put(ROUND_KEY, round)
  })
}

function crashPoint() {
  const [number] = crypto.getRandomValues(new Uint32Array(1))
  return Math.max(100, Math.min(FLIGHT_CAP, Math.floor(97 / (1 - number / 2 ** 32))))
}

function crashAfter(crash) {
  const { rate, acceleration } = ROCKET_FLIGHT
  const log = Math.log(crash / 100)
  return Math.ceil(2000 * log / (rate + Math.sqrt(rate ** 2 + 4 * acceleration * log)))
}

function phaseOf(round, now) {
  if (now < round.startAt) return 'open'
  return now < round.crashAt ? 'flying' : 'ended'
}

function currentMultiplier(round, now, phase) {
  if (phase === 'ended') return round.crash
  if (phase === 'open') return 100
  const seconds = (now - round.startAt) / 1000
  const { rate, acceleration } = ROCKET_FLIGHT
  return Math.min(round.crash - 1, Math.floor(100 * Math.exp(rate * seconds + acceleration * seconds ** 2)))
}

function publicPlayer(player, phase) {
  return { id: player.id, name: player.name, stake: player.stake, payout: player.payout,
    multiplier: player.multiplier, status: player.payout != null ? 'cashed' : phase === 'ended' ? 'lost' : 'joined' }
}

function newRound(number, now, crash, mainWallet, orbitOffsetMs) {
  const startAt = now + OPEN_MS
  const crashAt = startAt + crashAfter(crash)
  return { id: crypto.randomUUID(), number, startAt, crashAt, nextAt: crashAt + RESULT_MS, crash, players: [], mainWallet, orbitOffsetMs }
}

// The public snapshot contains the start time and the current multiplier. The
// crash point and the next start time are private until the flight has ended.
export async function runRocket(storage, body, identity, { clock = Date.now, draw = crashPoint, wallet, receivedAt } = {}) {
  const prepared = await storage.transaction(async tx => {
    const now = clock()
    const cashAt = Number.isSafeInteger(receivedAt) && receivedAt > 0 ? Math.min(now, receivedAt) : now
    let round = await tx.get(ROUND_KEY)
    let history = await tx.get(HISTORY_KEY) || []
    let changed = false
    if (!round || now >= round.nextAt) {
      if (round) {
        history = [{ number: round.number, multiplier: round.crash, players: round.players.length }, ...history].slice(0, 8)
        await tx.put(HISTORY_KEY, history)
      }
      const orbitOffsetMs = round ? (round.orbitOffsetMs ?? 0) + round.crashAt - round.startAt : 0
      round = newRound((round?.number || 0) + 1, now, draw(), Boolean(wallet), orbitOffsetMs)
      changed = true
    }

    const phase = phaseOf(round, now)
    const multiplier = currentMultiplier(round, now, phase)
    const account = round.removedAccounts?.includes(identity?.key) ? null : identity
    const walletKey = account && walletKeyFor(account.key)
    let balance = account ? wallet ? account.balance : (await tx.get(walletKey) ?? START_BALANCE) : null
    let mine = account && round.players.find(player => player.accountKey === account.key)
    let revision = account?.revision
    if (round.mainWallet && mine?.walletRevision > revision) {
      balance = mine.walletBalance
      revision = mine.walletRevision
    }
    const pendingKey = account && operationKey(account.key)
    let pending = wallet && pendingKey ? await tx.get(pendingKey) : null
    let error = ''
    if (body.action !== 'status' && !pending) {
      if (!account) error = 'auth'
      else if (body.roundId !== round.id) error = 'stale'
      else if (body.action === 'join' && !mine) {
        if (phase !== 'open' || (wallet && !round.mainWallet)) error = 'closed'
        else if (round.players.length >= MAX_PLAYERS) error = 'full'
        else if (!Number.isSafeInteger(body.stake) || body.stake < 100 || body.stake % 100 !== 0) error = 'stake'
        else if (body.stake > balance) error = 'balance'
        else {
          mine = { id: crypto.randomUUID(), accountKey: account.key, name: account.name, stake: body.stake,
            multiplier: null, payout: null }
          round.players.push(mine)
          if (round.mainWallet) {
            mine.funding = true
            pending = { id: mine.id, kind: 'charge', roundId: round.id, number: round.number, stake: mine.stake, revision: body.revision }
            await tx.put(pendingKey, pending)
          } else {
            balance -= mine.stake
            await tx.put(walletKey, balance)
          }
          changed = true
        }
      } else if (body.action === 'cash' && mine?.payout == null) {
        const cashPhase = phaseOf(round, cashAt)
        if (!mine) error = 'missing'
        else if (cashPhase !== 'flying') error = cashPhase === 'ended' ? 'ended' : 'not_started'
        else {
          const cashMultiplier = currentMultiplier(round, cashAt, cashPhase)
          const earned = BigInt(mine.stake) * BigInt(cashMultiplier) / 100n
          if (round.mainWallet) {
            pending = { id: mine.id, kind: 'cash', roundId: round.id, number: round.number, stake: mine.stake,
              multiplier: cashMultiplier, payout: Number(earned > BigInt(Number.MAX_SAFE_INTEGER) ? BigInt(Number.MAX_SAFE_INTEGER) : earned) }
            await tx.put(pendingKey, pending)
          } else {
            const oldBalance = wallet ? (await tx.get(walletKey) ?? START_BALANCE) : balance
            const room = BigInt(Number.MAX_SAFE_INTEGER - oldBalance)
            mine.multiplier = cashMultiplier
            mine.payout = Number(earned > room ? room : earned)
            await tx.put(walletKey, oldBalance + mine.payout)
            if (!wallet) balance = oldBalance + mine.payout
            changed = true
          }
        }
      }
    }

    if (changed) await tx.put(ROUND_KEY, round)
    return { pending, serverNow: now, error, balance, revision, accepting: !wallet || round.mainWallet === true,
      mine: mine && !mine.funding ? publicPlayer(mine, phase) : null, history,
      rules: { ...ROCKET_FLIGHT, capacity: MAX_PLAYERS }, round: {
        id: round.id, number: round.number, phase, startAt: round.startAt, multiplier, orbitOffsetMs: round.orbitOffsetMs ?? 0,
        ...(phase === 'ended' ? { endedAt: round.crashAt, nextAt: round.nextAt } : {}),
        players: round.players.filter(player => !player.funding).map(player => publicPlayer(player, phase))
      } }
  })
  const { pending, ...status } = prepared
  if (!pending) return status

  const result = await wallet(identity, pending)
  await storage.transaction(async tx => {
    const key = operationKey(identity.key)
    const current = await tx.get(key)
    if (current?.id !== pending.id || current.kind !== pending.kind) return
    const round = await tx.get(ROUND_KEY)
    const player = round?.id === pending.roundId && round.players.find(p => p.id === pending.id)
    if (player && !result.error) {
      player.walletRevision = result.revision
      player.walletBalance = result.balance
    }
    if (pending.kind === 'charge') {
      if (!result.error && (!player || clock() >= round.crashAt)) {
        if (player) {
          round.players = round.players.filter(p => p.id !== pending.id)
          await tx.put(ROUND_KEY, round)
        }
        await tx.put(key, { ...pending, kind: 'refund' })
        return
      }
      if (player) {
        if (result.error) round.players = round.players.filter(p => p.id !== pending.id)
        else delete player.funding
        await tx.put(ROUND_KEY, round)
      }
    } else if (pending.kind === 'cash' && player && !result.error) {
      player.multiplier = pending.multiplier
      player.payout = result.payout
      await tx.put(ROUND_KEY, round)
    }
    await tx.delete(key)
  })
  const latest = await runRocket(storage, { action: 'status' }, { ...identity, balance: result.balance ?? identity.balance,
    revision: result.revision ?? identity.revision }, { clock, draw, wallet })
  const profile = latest.profile || (result.profile && { payload: result.profile, revision: result.revision, updatedAt: result.updatedAt })
  return { ...latest, error: result.error || latest.error, profile }
}
