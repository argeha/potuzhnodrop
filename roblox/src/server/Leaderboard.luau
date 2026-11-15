--!strict
-- Global top players across all servers (the web "Сезонний топ"): an
-- OrderedDataStore ranked by prestige first, then XP. Scores are written at
-- most every two minutes per player and the top list is cached for a minute.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Profiles = require(script.Parent.Profiles)
local Progress = require(script.Parent.Progress)

type Profile = Profiles.Profile

local STORE_NAME = "PotuzhnoDropTop_v1"
local WRITE_INTERVAL = 120
local CACHE_SECONDS = 60
local TOP_SIZE = 20
-- Prestige outranks any reachable XP total.
local PRESTIGE_WEIGHT = 100_000_000

local Leaderboard = {}

local store: OrderedDataStore? = nil
local ok, result = pcall(function()
	return DataStoreService:GetOrderedDataStore(STORE_NAME)
end)
if ok then
	store = result
end

local lastWrite: { [Player]: number } = {}
local lastScore: { [Player]: number } = {}
local cache: { rows: { any }, at: number } = { rows = {}, at = 0 }
local names: { [number]: string } = {}

local function score(profile: Profile): number
	local state = Progress.state(profile)
	return state.prestige * PRESTIGE_WEIGHT + math.min(PRESTIGE_WEIGHT - 1, profile.xp)
end

function Leaderboard.update(player: Player, profile: Profile, force: boolean?)
	if not store then
		return
	end
	local value = score(profile)
	if value == lastScore[player] then
		return
	end
	if not force and os.clock() - (lastWrite[player] or 0) < WRITE_INTERVAL then
		return
	end
	lastWrite[player] = os.clock()
	lastScore[player] = value
	task.spawn(function()
		pcall(function()
			(store :: OrderedDataStore):SetAsync(tostring(player.UserId), value)
		end)
	end)
end

function Leaderboard.forget(player: Player)
	lastWrite[player] = nil
	lastScore[player] = nil
end

local function nameOf(userId: number): string
	if names[userId] then
		return names[userId]
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		names[userId] = player.DisplayName
		return player.DisplayName
	end
	local success, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if success then name else `Гравець {userId}`
	return names[userId]
end

function Leaderboard.top(): { any }
	if not store or os.clock() - cache.at < CACHE_SECONDS then
		return cache.rows
	end
	cache.at = os.clock()
	local success, pages = pcall(function()
		return (store :: OrderedDataStore):GetSortedAsync(false, TOP_SIZE)
	end)
	if not success then
		return cache.rows
	end
	local rows = {}
	for rank, entry in (pages :: DataStorePages):GetCurrentPage() do
		local userId = tonumber(entry.key) or 0
		local value = entry.value :: number
		local xp = value % PRESTIGE_WEIGHT
		table.insert(rows, {
			rank = rank,
			userId = userId,
			name = nameOf(userId),
			prestige = value // PRESTIGE_WEIGHT,
			xp = xp,
			level = math.floor(xp / 1200) + 1,
		})
	end
	cache.rows = rows
	return rows
end

return Leaderboard
