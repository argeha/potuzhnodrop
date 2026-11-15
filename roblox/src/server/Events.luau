--!strict
-- Target Arena, the Signal campaign, ICEWIRE and profile cosmetics.
-- Arena scores are counted here from individual hits on a target sequence
-- the server drew, never taken from the client.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Defs = require(Shared.ProgressDefs)
local EventDefs = require(Shared.EventDefs)
local Economy = require(Shared.Economy)
local Profiles = require(script.Parent.Profiles)
local Progress = require(script.Parent.Progress)

type Profile = Profiles.Profile

local Events = {}

local rng = Random.new()

local function defaults()
	return {
		arena = { rounds = 0, bestScore = 0, totalSpent = 0, totalPayout = 0, dailyDate = "", dailyRounds = 0 },
		signal = { claimed = {} },
		winter = { shards = 0, dailyDate = "", dailySources = { case = 0, battle = 0, arena = 0 }, routeDate = "", routeRuns = 0, bestRoute = 0 },
		cosmetics = { titles = {}, frames = {}, activeTitle = "", activeFrame = "" },
		showcase = {},
	}
end

local function state(profile: Profile): any
	local progress = Progress.state(profile)
	Progress.fill(progress, defaults())
	return progress
end

local function grantCosmetic(progress: any, id: string): boolean
	local cosmetic = EventDefs.COSMETICS[id]
	if not cosmetic then
		return false
	end
	local list = if cosmetic.kind == "title" then progress.cosmetics.titles else progress.cosmetics.frames
	if table.find(list, id) then
		return false
	end
	table.insert(list, id)
	if cosmetic.kind == "title" then
		progress.cosmetics.activeTitle = id
	else
		progress.cosmetics.activeFrame = id
	end
	return true
end

-- For the shop and community bonuses: true when newly granted.
function Events.grantCosmetic(profile: Profile, id: string): boolean
	return grantCosmetic(state(profile), id)
end

-- ICEWIRE ---------------------------------------------------------------------------

-- Frost Shards from cases, a duel win and a 13+ arena score, capped per day.
function Events.awardWinter(profile: Profile, source: string, amount: number?): number
	local status = EventDefs.status(EventDefs.WINTER)
	local cap = EventDefs.WINTER.dailyCaps[source]
	if not status.active or not cap then
		return 0
	end
	local progress = state(profile)
	local winter = progress.winter
	if winter.dailyDate ~= status.date then
		winter.dailyDate = status.date
		winter.dailySources = { case = 0, battle = 0, arena = 0 }
	end
	local granted = math.min(math.max(0, math.floor(amount or 1)), cap - (winter.dailySources[source] or 0))
	if granted <= 0 then
		return 0
	end
	winter.dailySources[source] = (winter.dailySources[source] or 0) + granted
	winter.shards = math.min(999, winter.shards + granted)
	if winter.shards >= 13 then
		grantCosmetic(progress, "icewire_survivor_2026")
	end
	return granted
end

-- Shared reactor charge across all servers, one key per Kyiv day.
local reactorStore: DataStore? = nil
pcall(function()
	reactorStore = DataStoreService:GetDataStore("PotuzhnoDropReactor_v1")
end)
local reactorCache = { date = "", charge = 0, recent = {}, at = 0 }

function Events.reactor()
	local date = EventDefs.kyivDate()
	if reactorCache.date ~= date then
		reactorCache = { date = date, charge = 0, recent = {}, at = 0 }
	end
	if reactorStore and os.clock() - reactorCache.at > 20 then
		reactorCache.at = os.clock()
		local ok, value = pcall(function()
			return (reactorStore :: DataStore):GetAsync(date)
		end)
		if ok and type(value) == "table" then
			reactorCache.charge = tonumber(value.charge) or 0
			reactorCache.recent = if type(value.recent) == "table" then value.recent else {}
		end
	end
	local max = EventDefs.WINTER.reactorMax
	return { charge = math.min(max, reactorCache.charge), max = max, recent = reactorCache.recent, complete = reactorCache.charge >= max }
end

local function chargeReactor(name: string, energy: number)
	local date = EventDefs.kyivDate()
	reactorCache.charge += energy
	table.insert(reactorCache.recent, 1, { name = name, energy = energy })
	while #reactorCache.recent > 5 do
		table.remove(reactorCache.recent)
	end
	if not reactorStore then
		return
	end
	task.spawn(function()
		pcall(function()
			(reactorStore :: DataStore):UpdateAsync(date, function(current)
				current = if type(current) == "table" then current else { charge = 0, recent = {} }
				current.charge = (tonumber(current.charge) or 0) + energy
				current.recent = if type(current.recent) == "table" then current.recent else {}
				table.insert(current.recent, 1, { name = name, energy = energy })
				while #current.recent > 5 do
					table.remove(current.recent)
				end
				return current
			end)
		end)
	end)
end

-- Route minigame: the server draws the sequence and replays the presses.
local routes: { [Player]: { id: string, sequence: { number }, startedAt: number } } = {}

function Events.routeStart(player: Player, profile: Profile)
	local status = EventDefs.status(EventDefs.WINTER)
	if not status.active then
		return { ok = false, error = "ICEWIRE зараз не активний." }
	end
	local progress = state(profile)
	local winter = progress.winter
	local runs = if winter.routeDate == status.date then winter.routeRuns else 0
	if runs >= EventDefs.WINTER.routeRuns then
		return { ok = false, error = "Маршрути на сьогодні завершено." }
	end
	if Events.reactor().complete then
		return { ok = false, error = "Ядро заряджено до завтра." }
	end
	local sequence = {}
	for index = 1, 40 do
		sequence[index] = rng:NextInteger(1, 4)
	end
	local id = HttpService:GenerateGUID(false)
	routes[player] = { id = id, sequence = sequence, startedAt = os.clock() }
	return { ok = true, routeId = id, sequence = sequence, seconds = EventDefs.WINTER.routeSeconds }
end

-- Presses are node numbers 1–4 in order. Rounds grow by one step each time
-- a route is completed; a wrong press costs a point and the round goes on.
local function scoreRoute(sequence: { number }, presses: { any }): number
	local score, length, position = 0, 1, 0
	for _, press in presses do
		if type(press) ~= "number" then
			continue
		end
		if press == sequence[position + 1] then
			position += 1
			if position >= length then
				score += length
				length += 1
				position = 0
				if length > #sequence then
					break
				end
			end
		else
			score = math.max(0, score - 1)
		end
	end
	return math.min(99, score)
end

function Events.routeFinish(player: Player, profile: Profile, payload: any)
	local route = routes[player]
	if not route or type(payload) ~= "table" or payload.routeId ~= route.id or type(payload.presses) ~= "table" then
		return { ok = false, error = "Маршрут не знайдено." }
	end
	routes[player] = nil
	if #payload.presses > 400 then
		return { ok = false, error = "Некоректний маршрут." }
	end
	local status = EventDefs.status(EventDefs.WINTER)
	local progress = state(profile)
	local winter = progress.winter
	if winter.routeDate ~= status.date then
		winter.routeDate = status.date
		winter.routeRuns = 0
	end
	local score = scoreRoute(route.sequence, payload.presses)
	local energy = math.clamp(16 + score * 5, 16, 90)
	winter.routeRuns = math.min(EventDefs.WINTER.routeRuns, winter.routeRuns + 1)
	winter.bestRoute = math.max(winter.bestRoute, score)
	winter.shards = math.min(999, winter.shards + math.clamp(score // 3 + 1, 1, 7))
	if score >= 12 then
		grantCosmetic(progress, "aurora_conductor_2026")
	end
	if winter.shards >= 13 then
		grantCosmetic(progress, "icewire_survivor_2026")
	end
	if winter.shards >= 24 then
		grantCosmetic(progress, "aurora_frame_2026")
	end
	local xp = Progress.addXp(profile, 18 + score * 3)
	chargeReactor(player.DisplayName, energy)
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `Маршрут: {score} сигналів · +{energy} енергії реактору · +{xp} XP`, score = score }
end

-- Target Arena ------------------------------------------------------------------------

type Session = {
	id: string,
	stake: number,
	practice: boolean,
	startedAt: number,
	endsAt: number,
	maxEndsAt: number,
	targets: { EventDefs.ArenaTarget },
	cursor: number,
	score: number,
	hits: number,
	streak: number,
	maxStreak: number,
	lastHitAt: number,
}

local sessions: { [Player]: Session } = {}

function Events.arenaStart(player: Player, profile: Profile, payload: any)
	if sessions[player] then
		return { ok = false, error = "Спроба вже триває." }
	end
	local practice = type(payload) == "table" and payload.practice == true
	local stake = if practice then 0 else (type(payload) == "table" and tonumber(payload.stake) or 0)
	if not practice and not table.find(EventDefs.ARENA.stakes, stake) then
		return { ok = false, error = "Невідомий внесок." }
	end
	local progress = state(profile)
	local arena = progress.arena
	local today = Defs.dayKey()
	if arena.dailyDate ~= today then
		arena.dailyDate = today
		arena.dailyRounds = 0
	end
	if not practice then
		if arena.dailyRounds >= EventDefs.ARENA.dailyLimit then
			return { ok = false, error = `Ліміт {EventDefs.ARENA.dailyLimit} спроб на сьогодні вичерпано.` }
		end
		if profile.balance + 1e-9 < stake then
			return { ok = false, error = `Для Елітного тиру потрібно {Economy.formatPc(stake)}.` }
		end
		profile.balance = Economy.roundPc(profile.balance - stake)
		arena.dailyRounds += 1
		Profiles.markDirty(player)
	end
	local now = os.clock()
	local session: Session = {
		id = HttpService:GenerateGUID(false),
		stake = stake,
		practice = practice,
		startedAt = now,
		endsAt = now + EventDefs.ARENA.duration,
		maxEndsAt = now + EventDefs.ARENA.duration + EventDefs.ARENA.maxBonus,
		targets = EventDefs.arenaTargets(rng),
		cursor = 1,
		score = 0,
		hits = 0,
		streak = 0,
		maxStreak = 0,
		lastHitAt = 0,
	}
	sessions[player] = session
	return { ok = true, sessionId = session.id, targets = session.targets, stake = stake, practice = practice }
end

-- Fired for each hit; returns the new running totals.
function Events.arenaHit(player: Player, sessionId: any, index: any)
	local session = sessions[player]
	local now = os.clock()
	if not session or session.id ~= sessionId or type(index) ~= "number" or index % 1 ~= 0 then
		return nil
	end
	if now > session.endsAt or index < session.cursor or index > #session.targets then
		return nil
	end
	if now - session.lastHitAt < EventDefs.ARENA.minHitGap then
		return nil
	end
	session.lastHitAt = now
	session.cursor = index + 1
	local target = session.targets[index]
	if target.kind == "decoy" then
		session.streak = 0
	else
		session.hits += 1
		session.streak += 1
		session.maxStreak = math.max(session.maxStreak, session.streak)
		session.score += target.points
		session.endsAt = math.min(session.maxEndsAt, session.endsAt + target.bonus)
	end
	return { score = session.score, hits = session.hits, streak = session.streak, remaining = session.endsAt - now }
end

local function settleArena(player: Player, profile: Profile, session: Session)
	sessions[player] = nil
	local tier = EventDefs.arenaPayout(session.score)
	if session.practice then
		return { ok = true, practice = true, score = session.score, tier = tier.label, payout = 0, stake = 0, message = `Тренування завершено · очки: {session.score}. Баланс і прогрес не змінювалися.` }
	end
	local payout = Economy.roundPc(session.stake * tier.multiplier)
	local progress = state(profile)
	local arena = progress.arena
	arena.rounds += 1
	arena.bestScore = math.max(arena.bestScore, session.score)
	arena.totalSpent += session.stake
	arena.totalPayout = Economy.roundPc(arena.totalPayout + payout)
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + payout))
	local shards = if session.score >= 13 then Events.awardWinter(profile, "arena") else 0
	Progress.checkAchievements(player, profile)
	Profiles.markDirty(player)
	local net = payout - session.stake
	local netLabel = if net > 0 then `прибуток +{Economy.formatPc(net)}` elseif net < 0 then `втрачено {Economy.formatPc(-net)}` else "повернення внеску"
	return {
		ok = true,
		score = session.score,
		tier = tier.label,
		payout = payout,
		stake = session.stake,
		message = `Тир · очки: {session.score} · {tier.label} · {netLabel}` .. (if shards > 0 then ` · +{shards} Frost Shard` else ""),
	}
end

function Events.arenaFinish(player: Player, profile: Profile, payload: any)
	local session = sessions[player]
	if not session or type(payload) ~= "table" or payload.sessionId ~= session.id then
		return { ok = false, error = "Спробу не знайдено." }
	end
	-- Finishing early only forfeits time; the score is what the server counted.
	return settleArena(player, profile, session)
end

-- Pays out sessions whose client never reported the end (left, lag).
task.spawn(function()
	while true do
		task.wait(1)
		for player, session in table.clone(sessions) do
			if os.clock() > session.maxEndsAt + 10 then
				local profile = Profiles.get(player)
				if profile then
					settleArena(player, profile, session)
				else
					sessions[player] = nil
				end
			end
		end
	end
end)

function Events.playerRemoving(player: Player)
	local session = sessions[player]
	local profile = Profiles.get(player)
	if session and profile then
		settleArena(player, profile, session)
	end
	sessions[player] = nil
	routes[player] = nil
end

-- Signal campaign, showcase, cosmetics -------------------------------------------------

local function signalInput(profile: Profile, progress: any): EventDefs.SignalInput
	local achievements, collections = 0, 0
	for _ in progress.achievements do
		achievements += 1
	end
	for _, done in progress.collections do
		if done then
			collections += 1
		end
	end
	local owned = {}
	for _, item in profile.inventory do
		owned[item.id] = true
	end
	local showcase = 0
	for _, id in progress.showcase do
		if owned[id] then
			showcase += 1
		end
	end
	return {
		rounds = progress.allTime.rounds,
		cases = progress.allTime.cases,
		inventory = #profile.inventory,
		achievements = achievements,
		showcase = showcase,
		level = Economy.level(profile.xp),
		collections = collections,
	}
end

function Events.claimSignal(player: Player, profile: Profile, step: any)
	local progress = state(profile)
	local reward = nil
	for _, entry in EventDefs.SIGNAL_REWARDS do
		if entry.step == step then
			reward = entry
		end
	end
	if not reward then
		return { ok = false, error = "Невідома нагорода." }
	end
	if EventDefs.signalCompleted(signalInput(profile, progress)) < reward.step then
		return { ok = false, error = "Спочатку активуй потрібні вузли маршруту." }
	end
	if table.find(progress.signal.claimed, reward.step) then
		return { ok = false, error = "Ця нагорода вже у твоїй легенді." }
	end
	table.insert(progress.signal.claimed, reward.step)
	if reward.cosmetic then
		grantCosmetic(progress, reward.cosmetic)
	end
	return { ok = true, message = `Сезон «Сигнал»: «{reward.title}» додано до профілю.` }
end

function Events.setShowcase(profile: Profile, ids: any)
	if type(ids) ~= "table" or #ids > EventDefs.SHOWCASE_SIZE then
		return { ok = false, error = `Обери до {EventDefs.SHOWCASE_SIZE} предметів.` }
	end
	local owned = {}
	for _, item in profile.inventory do
		owned[item.id] = true
	end
	local list = {}
	for _, id in ids do
		if type(id) == "string" and owned[id] and not table.find(list, id) then
			table.insert(list, id)
		end
	end
	state(profile).showcase = list
	return { ok = true, message = "Вітрину оновлено." }
end

function Events.setCosmetic(profile: Profile, id: any)
	local progress = state(profile)
	local cosmetic = type(id) == "string" and EventDefs.COSMETICS[id]
	if not cosmetic then
		return { ok = false, error = "Невідома косметика." }
	end
	local owned = if cosmetic.kind == "title" then progress.cosmetics.titles else progress.cosmetics.frames
	if not table.find(owned, id) then
		return { ok = false, error = "Цю косметику ще не відкрито." }
	end
	local key = if cosmetic.kind == "title" then "activeTitle" else "activeFrame"
	progress.cosmetics[key] = if progress.cosmetics[key] == id then "" else id
	return { ok = true, message = if progress.cosmetics[key] == "" then "Косметику вимкнено в профілі." else "Косметику активовано в профілі." }
end

-- Snapshot for the client.
function Events.public(profile: Profile)
	local progress = state(profile)
	local input = signalInput(profile, progress)
	local nodes = {}
	for index, node in EventDefs.SIGNAL_NODES do
		nodes[index] = node.done(input)
	end
	local winterStatus = EventDefs.status(EventDefs.WINTER)
	return {
		arena = progress.arena,
		arenaToday = Defs.dayKey(),
		signal = { claimed = progress.signal.claimed, nodes = nodes },
		winter = progress.winter,
		winterStatus = winterStatus,
		halloweenStatus = EventDefs.status(EventDefs.HALLOWEEN),
		reactor = if winterStatus.active then Events.reactor() else nil,
		cosmetics = progress.cosmetics,
		showcase = progress.showcase,
	}
end

return Events
