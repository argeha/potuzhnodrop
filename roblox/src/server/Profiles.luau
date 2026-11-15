--!strict
-- Player profiles in a DataStore with a session lock, so two servers never
-- write the same profile. In Studio without API access the game keeps
-- profiles in memory and says so in the output.
--
-- Rewards for a player who is no longer in this server (a Case Battle that
-- finished after they left) go to a separate pending store and are claimed
-- on their next load.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

-- bound: a reward (calendar, pass, collection) that can be sold but never staked.
export type Item = { id: string, skin: string, wear: string, source: string, caseId: string?, at: number, bound: boolean? }
export type BattleRecord = { id: string, at: number, win: boolean, cost: number, rounds: number, total: number, winner: string }
export type Profile = {
	v: number,
	balance: number,
	xp: number,
	inventory: { Item },
	nextItemId: number,
	freeCaseAt: number,
	battleHistory: { BattleRecord },
	royaleHistory: { BattleRecord },
	duelHistory: { BattleRecord },
	stats: {
		casesOpened: number,
		bestDrop: number,
		totalSold: number,
		totalWon: number,
		rounds: number,
		wins: number,
		currentStreak: number,
		bestStreak: number,
		bestValue: number,
		contracts: number,
		battles: number,
		battleWins: number,
		royale: number,
		royaleWins: number,
		duels: number,
		duelWins: number,
	},
	-- Progression systems (tasks, achievements, pass, events) keep their own
	-- state here; each module owns one key and fills its defaults.
	progress: { [string]: any },
}
-- kind is "battle" (default), "royale" or "duel": it picks the history list and stats.
export type PendingReward = {
	kind: string?,
	id: string,
	items: { { skin: string, wear: string } },
	xp: number,
	record: BattleRecord,
}

local STORE_NAME = "PotuzhnoDropProfiles_v1"
local PENDING_STORE_NAME = "PotuzhnoDropPending_v1"
local LOCK_TIMEOUT = 15 * 60
local AUTOSAVE_INTERVAL = 60
local BATTLE_HISTORY_LIMIT = 20

local Profiles = {}

local loaded: { [Player]: Profile } = {}
local dirty: { [Player]: boolean } = {}
local memoryOnly = false
local store: DataStore? = nil
local pendingStore: DataStore? = nil
local memoryPending: { [number]: { PendingReward } } = {}

local ok, result = pcall(function()
	return { main = DataStoreService:GetDataStore(STORE_NAME), pending = DataStoreService:GetDataStore(PENDING_STORE_NAME) }
end)
if ok then
	store = result.main
	pendingStore = result.pending
else
	memoryOnly = true
	warn("[PotuzhnoDrop] DataStore unavailable, profiles stay in memory:", result)
end

local function defaultProfile(): Profile
	return {
		v = 1,
		balance = Config.DEMO_STARTING_BALANCE,
		xp = 0,
		inventory = {},
		nextItemId = 1,
		freeCaseAt = 0,
		battleHistory = {},
		royaleHistory = {},
		duelHistory = {},
		stats = {
			casesOpened = 0,
			bestDrop = 0,
			totalSold = 0,
			totalWon = 0,
			rounds = 0,
			wins = 0,
			currentStreak = 0,
			bestStreak = 0,
			bestValue = 0,
			contracts = 0,
			battles = 0,
			battleWins = 0,
			royale = 0,
			royaleWins = 0,
			duels = 0,
			duelWins = 0,
		},
		progress = {},
	}
end

local function copyPlain(value: any, depth: number): any
	if type(value) ~= "table" then
		return if type(value) == "number" and value ~= value then 0 else value
	end
	if depth > 6 then
		return {}
	end
	local out = {}
	for key, child in value do
		if type(key) == "string" or type(key) == "number" then
			out[key] = copyPlain(child, depth + 1)
		end
	end
	return out
end

local function sanitize(raw: any): Profile
	local profile = defaultProfile()
	if type(raw) ~= "table" then
		return profile
	end
	if type(raw.balance) == "number" and raw.balance == raw.balance then
		profile.balance = math.clamp(raw.balance, 0, Config.MAX_STORED_BALANCE)
	end
	if type(raw.xp) == "number" and raw.xp == raw.xp then
		profile.xp = math.max(0, math.floor(raw.xp))
	end
	if type(raw.nextItemId) == "number" then
		profile.nextItemId = math.max(1, math.floor(raw.nextItemId))
	end
	if type(raw.freeCaseAt) == "number" then
		profile.freeCaseAt = raw.freeCaseAt
	end
	if type(raw.stats) == "table" then
		for statKey in profile.stats do
			if type(raw.stats[statKey]) == "number" then
				profile.stats[statKey] = raw.stats[statKey]
			end
		end
	end
	for _, field in { "battleHistory", "royaleHistory", "duelHistory" } do
		local list = raw[field]
		if type(list) ~= "table" then
			continue
		end
		local target = (profile :: any)[field]
		for _, record in list do
			if type(record) == "table" and type(record.id) == "string" then
				table.insert(target, record)
			end
			if #target >= BATTLE_HISTORY_LIMIT then
				break
			end
		end
	end
	if type(raw.progress) == "table" then
		-- Each progression module validates its own slice when it reads it.
		profile.progress = copyPlain(raw.progress, 0)
	end
	if type(raw.inventory) == "table" then
		for _, item in raw.inventory do
			if type(item) == "table" and type(item.id) == "string" and type(item.skin) == "string" then
				table.insert(profile.inventory, {
					id = item.id,
					skin = item.skin,
					wear = type(item.wear) == "string" and item.wear or "FT",
					source = type(item.source) == "string" and item.source or "case",
					caseId = type(item.caseId) == "string" and item.caseId or nil,
					at = type(item.at) == "number" and item.at or 0,
					bound = item.bound == true or nil,
				})
			end
			if #profile.inventory >= Config.MAX_INVENTORY then
				break
			end
		end
	end
	return profile
end

local function key(userId: number): string
	return `player_{userId}`
end

function Profiles.load(player: Player): Profile?
	if memoryOnly or not store then
		local profile = defaultProfile()
		loaded[player] = profile
		return profile
	end
	local data: any = nil
	local locked = false
	local success, err = false, nil
	for attempt = 1, 4 do
		locked = false
		success, err = pcall(function()
			(store :: DataStore):UpdateAsync(key(player.UserId), function(current)
				current = type(current) == "table" and current or {}
				local lock = current.lock
				if type(lock) == "table" and lock.job ~= game.JobId and os.time() - (lock.at or 0) < LOCK_TIMEOUT then
					-- Another server still owns this profile; take it over
					-- only after that server releases it or the lock expires.
					locked = true
					return nil
				end
				current.lock = { job = game.JobId, at = os.time() }
				data = current.profile
				return current
			end)
		end)
		if success and not locked then
			break
		end
		if attempt < 4 then
			task.wait(4)
		end
		if not player.Parent then
			return nil
		end
	end
	if success and locked then
		warn("[PotuzhnoDrop] Profile is still open on another server:", player.UserId)
		return nil
	end
	if not success then
		warn("[PotuzhnoDrop] Profile load failed:", err)
		if RunService:IsStudio() then
			memoryOnly = true
			warn("[PotuzhnoDrop] Enable Game Settings → Security → Studio Access to API Services to test saves.")
			local profile = defaultProfile()
			loaded[player] = profile
			return profile
		end
		return nil
	end
	local profile = sanitize(data)
	loaded[player] = profile
	return profile
end

function Profiles.get(player: Player): Profile?
	return loaded[player]
end

function Profiles.markDirty(player: Player)
	dirty[player] = true
end

function Profiles.save(player: Player, release: boolean?): boolean
	local profile = loaded[player]
	if not profile or memoryOnly or not store then
		return true
	end
	if not dirty[player] and not release then
		return true
	end
	dirty[player] = nil
	local success, err = pcall(function()
		(store :: DataStore):UpdateAsync(key(player.UserId), function(current)
			current = type(current) == "table" and current or {}
			local lock = current.lock
			if type(lock) == "table" and lock.job ~= game.JobId then
				return nil
			end
			current.profile = profile
			current.lock = if release then nil else { job = game.JobId, at = os.time() }
			return current
		end)
	end)
	if not success then
		dirty[player] = true
		warn("[PotuzhnoDrop] Profile save failed:", err)
	end
	return success
end

function Profiles.release(player: Player)
	Profiles.save(player, true)
	loaded[player] = nil
	dirty[player] = nil
end

local function historyOf(profile: Profile, kind: string?): { BattleRecord }
	return if kind == "royale" then profile.royaleHistory
		elseif kind == "duel" then profile.duelHistory
		else profile.battleHistory
end

-- kind: "battle" (default), "royale" or "duel".
function Profiles.addRecord(profile: Profile, kind: string?, record: BattleRecord)
	local history = historyOf(profile, kind)
	for index, existing in history do
		if existing.id == record.id then
			table.remove(history, index)
			break
		end
	end
	table.insert(history, 1, record)
	while #history > BATTLE_HISTORY_LIMIT do
		table.remove(history)
	end
end

function Profiles.hasRecord(profile: Profile, kind: string?, id: string): boolean
	for _, record in historyOf(profile, kind) do
		if record.id == id then
			return true
		end
	end
	return false
end

-- Pending rewards ---------------------------------------------------------

local function retry(callback: () -> ()): boolean
	for attempt = 1, 5 do
		if pcall(callback) then
			return true
		end
		task.wait(attempt * 2)
	end
	return false
end

function Profiles.queuePending(userId: number, reward: PendingReward)
	if memoryOnly or not pendingStore then
		memoryPending[userId] = memoryPending[userId] or {}
		table.insert(memoryPending[userId], reward)
		return
	end
	local saved = retry(function()
		(pendingStore :: DataStore):UpdateAsync(key(userId), function(current)
			current = type(current) == "table" and current or {}
			for _, existing in current do
				if type(existing) == "table" and existing.id == reward.id then
					return current
				end
			end
			table.insert(current, reward)
			return current
		end)
	end)
	if not saved then
		warn("[PotuzhnoDrop] Could not queue a pending reward:", userId, reward.id)
	end
end

function Profiles.readPending(userId: number): { PendingReward }
	if memoryOnly or not pendingStore then
		return table.clone(memoryPending[userId] or {})
	end
	local list = {}
	retry(function()
		local value = (pendingStore :: DataStore):GetAsync(key(userId))
		list = if type(value) == "table" then value else {}
	end)
	return list
end

-- Called only after the profile holding these rewards has been saved.
function Profiles.clearPending(userId: number, ids: { string })
	if #ids == 0 then
		return
	end
	if memoryOnly or not pendingStore then
		local kept = {}
		for _, reward in memoryPending[userId] or {} do
			if not table.find(ids, reward.id) then
				table.insert(kept, reward)
			end
		end
		memoryPending[userId] = kept
		return
	end
	retry(function()
		(pendingStore :: DataStore):UpdateAsync(key(userId), function(current)
			local kept = {}
			for _, reward in (if type(current) == "table" then current else {}) do
				if type(reward) == "table" and not table.find(ids, reward.id) then
					table.insert(kept, reward)
				end
			end
			return kept
		end)
	end)
end

-- Lifecycle ----------------------------------------------------------------

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_INTERVAL)
		for player in loaded do
			task.spawn(Profiles.save, player)
		end
	end
end)

-- Saves and releases every loaded profile; used on server shutdown.
function Profiles.shutdown()
	local pending = 0
	for player in loaded do
		pending += 1
		task.spawn(function()
			Profiles.save(player, true)
			pending -= 1
		end)
	end
	local deadline = os.clock() + 25
	while pending > 0 and os.clock() < deadline do
		task.wait(0.2)
	end
end

return Profiles
