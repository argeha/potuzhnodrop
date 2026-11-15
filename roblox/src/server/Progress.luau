--!strict
-- Server side of progression: counters for today, this week and all time,
-- XP (with the +10% per prestige bonus, mirrored into the season pass),
-- automatic achievements and every "claim" button. State lives in
-- profile.progress and is filled with defaults on access.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)
local Profiles = require(script.Parent.Profiles)

type Profile = Profiles.Profile

export type Deps = {
	grant: (Profile, Catalog.Skin, string, string, boolean?) -> any,
	notify: (Player, string, string?) -> (),
}

local Progress = {}

-- Set by Main: VIP / ×2 XP / friends / group bonus for a loaded profile.
Progress.xpMultiplier = nil :: ((Profile) -> number)?

local deps: Deps

function Progress.init(dependencies: Deps)
	deps = dependencies
end

local function dailyDefaults()
	return {
		date = "", rolls = 0, wins = 0, cases = 0, pistolWins = 0, rifleWins = 0, sniperWins = 0, smgWins = 0,
		heavyWins = 0, sells = 0, sellValue = 0, battles = 0, battleWins = 0, contracts = 0, creditInputs = 0,
		multiInputs = 0, targetValue = 0, bestWinValue = 0, bestStreak = 0, catalogViews = 0, inventoryViews = 0,
		oddsViews = 0, taskIds = {}, taskTier = "", claimed = {},
	}
end

local function weeklyDefaults()
	return { week = "", rolls = 0, wins = 0, cases = 0, battles = 0, contracts = 0, sells = 0, bestWinValue = 0, bestStreak = 0, claimed = {} }
end

local function defaults()
	return {
		daily = dailyDefaults(),
		weekly = weeklyDefaults(),
		allTime = {
			rounds = 0, wins = 0, cases = 0, battles = 0, battleWins = 0, contracts = 0, sells = 0, sellValue = 0,
			freeCases = 0, biggestWin = 0, legendaryDrops = 0, multiInputs = 0, creditInputs = 0, royaleWins = 0,
		},
		achievements = {},
		calendar = { current = 0, best = 0, lastDay = "" },
		levelClaims = {},
		prestige = 0,
		collections = {},
		caseTrophies = {},
		pass = { season = Defs.PASS.season, xp = 0, premium = false, claimedFree = {}, claimedPremium = {} },
		powerRun = { lastClaimDate = "", streak = 0, totalClaims = 0 },
		tickets = 0,
		style = "standard",
		rounds = {},
	}
end

local ROUND_HISTORY_LIMIT = 60

-- Round history (ROUND_HISTORY_LIMIT newest): mode is "upgrade", "case",
-- "contract", "battle", "duel" or "royale".
function Progress.recordRound(profile: Profile, entry: { [string]: any })
	local state = Progress.state(profile)
	entry.at = os.time()
	table.insert(state.rounds, 1, entry)
	while #state.rounds > ROUND_HISTORY_LIMIT do
		table.remove(state.rounds)
	end
end

-- Fills missing keys (and wrong types) from defaults, recursively for
-- records; arrays and maps that exist are kept as stored.
local function fill(target: any, template: any)
	for key, value in template do
		local current = target[key]
		if type(current) ~= type(value) then
			target[key] = if type(value) == "table" then table.clone(value) else value
		elseif type(value) == "table" and next(value) ~= nil and #value == 0 then
			fill(current, value)
		end
	end
end

Progress.fill = fill

function Progress.state(profile: Profile): any
	local state = profile.progress
	fill(state, defaults())
	local today = Defs.dayKey()
	if state.daily.date ~= today then
		state.daily = dailyDefaults()
		state.daily.date = today
	end
	local week = Defs.weekKey()
	if state.weekly.week ~= week then
		state.weekly = weeklyDefaults()
		state.weekly.week = week
	end
	if state.pass.season ~= Defs.PASS.season then
		state.pass = { season = Defs.PASS.season, xp = 0, premium = false, claimedFree = {}, claimedPremium = {} }
	end
	return state
end

-- XP ----------------------------------------------------------------------------

function Progress.addXp(profile: Profile, amount: number): number
	local state = Progress.state(profile)
	local boost = if Progress.xpMultiplier then Progress.xpMultiplier(profile) else 1
	local gained = math.max(0, math.round(amount * (1 + state.prestige * 0.10) * boost))
	profile.xp += gained
	state.pass.xp = math.min(Defs.PASS.tiers * Defs.PASS.tierXp, state.pass.xp + gained)
	return gained
end

-- Achievements ---------------------------------------------------------------

function Progress.checkAchievements(player: Player?, profile: Profile)
	local state = Progress.state(profile)
	local view = {
		stats = profile.stats :: any,
		allTime = state.allTime,
		prestige = state.prestige,
		balance = profile.balance,
		inventoryCount = #profile.inventory,
		collections = state.collections,
	}
	for _, achievement in Defs.ACHIEVEMENTS do
		if not state.achievements[achievement.id] and achievement.met(view) then
			state.achievements[achievement.id] = os.time()
			local reward = Defs.economyReward(achievement.reward)
			profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + reward))
			Progress.addXp(profile, Defs.XP_ACHIEVEMENT)
			if player then
				deps.notify(player, `Досягнення «{achievement.title}»: +{Economy.formatPc(reward)}`, "success")
			end
		end
	end
end

-- Events -------------------------------------------------------------------------

local function bump(bucket: any, key: string, amount: number)
	bucket[key] = (bucket[key] or 0) + amount
end

-- name: "round" (upgrade), "case", "sell", "contract", "battle", "view".
function Progress.event(player: Player?, profile: Profile, name: string, data: any?)
	local state = Progress.state(profile)
	local daily, weekly, allTime = state.daily, state.weekly, state.allTime
	data = data or {}
	if name == "round" then
		bump(daily, "rolls", 1)
		bump(weekly, "rolls", 1)
		bump(allTime, "rounds", 1)
		if data.mode == "balance" then
			bump(daily, "creditInputs", 1)
			bump(allTime, "creditInputs", 1)
		elseif data.mode == "multi" then
			bump(daily, "multiInputs", 1)
			bump(allTime, "multiInputs", 1)
		end
		if data.win then
			local value = data.value or 0
			bump(daily, "wins", 1)
			bump(weekly, "wins", 1)
			bump(allTime, "wins", 1)
			daily.bestStreak = math.max(daily.bestStreak, profile.stats.currentStreak)
			weekly.bestStreak = math.max(weekly.bestStreak, profile.stats.currentStreak)
			daily.bestWinValue = math.max(daily.bestWinValue, value)
			weekly.bestWinValue = math.max(weekly.bestWinValue, value)
			bump(daily, "targetValue", value)
			allTime.biggestWin = math.max(allTime.biggestWin, value)
			local category = Defs.categorize(data.name or "")
			local field = ({ pistol = "pistolWins", rifle = "rifleWins", sniper = "sniperWins", smg = "smgWins", heavy = "heavyWins" })[category]
			if field then
				bump(daily, field, 1)
			end
		end
	elseif name == "case" then
		local count = data.count or 1
		bump(daily, "cases", count)
		bump(weekly, "cases", count)
		bump(allTime, "cases", count)
		if data.free then
			bump(allTime, "freeCases", 1)
		end
		for _, price in data.prices or {} do
			if price >= 50000 then
				bump(allTime, "legendaryDrops", 1)
			end
		end
	elseif name == "sell" then
		bump(daily, "sells", data.count or 1)
		bump(weekly, "sells", data.count or 1)
		bump(allTime, "sells", data.count or 1)
		bump(daily, "sellValue", data.value or 0)
		bump(allTime, "sellValue", data.value or 0)
	elseif name == "contract" then
		bump(daily, "contracts", 1)
		bump(weekly, "contracts", 1)
		bump(allTime, "contracts", 1)
	elseif name == "battle" then
		bump(daily, "battles", 1)
		bump(weekly, "battles", 1)
		bump(allTime, "battles", 1)
		if data.win then
			bump(daily, "battleWins", 1)
			bump(allTime, "battleWins", 1)
			if data.royale then
				bump(allTime, "royaleWins", 1)
			end
		end
	elseif name == "view" then
		local field = data.field
		if field == "catalogViews" or field == "inventoryViews" or field == "oddsViews" then
			daily[field] = 1
		end
	end
	Progress.checkAchievements(player, profile)
end

-- Daily and weekly tasks -------------------------------------------------------------

local function dailyTaskIds(profile: Profile, state: any): { string }
	local daily = state.daily
	if #daily.taskIds == Defs.DAILY_TASK_COUNT then
		return daily.taskIds
	end
	local regular = Defs.regularDailyTasks(daily.date)
	local earned = #daily.claimed > 0
	for _, id in regular do
		local entry = Defs.taskById[id]
		if (daily[entry.field] or 0) >= entry.goal then
			earned = true
		end
	end
	local totalActions = state.allTime.rounds + state.allTime.cases
	local starter = totalActions < 25 and Economy.level(profile.xp) < 5 and not earned
	daily.taskTier = if starter then "starter" else "regular"
	daily.taskIds = if starter then table.clone(Defs.STARTER_TASKS) else regular
	return daily.taskIds
end

function Progress.claimTask(player: Player, profile: Profile, id: any, weekly: boolean)
	local state = Progress.state(profile)
	local bucket = if weekly then state.weekly else state.daily
	local ids = if weekly then Defs.weeklyTasks(state.weekly.week) else dailyTaskIds(profile, state)
	if type(id) ~= "string" or not table.find(ids, id) then
		return { ok = false, error = "Завдання недоступне." }
	end
	local entry = Defs.taskById[id]
	if table.find(bucket.claimed, id) then
		return { ok = false, error = "Нагороду вже отримано." }
	end
	if (bucket[entry.field] or 0) < entry.goal then
		return { ok = false, error = "Завдання ще не виконано." }
	end
	table.insert(bucket.claimed, id)
	local reward = Defs.taskReward(entry)
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + reward))
	Progress.addXp(profile, if weekly then Defs.XP_WEEKLY_TASK else Defs.XP_DAILY_TASK)
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `{if weekly then "Тижнева місія" else "Завдання виконано"}: +{Economy.formatPc(reward)}` }
end

-- Calendar, power run, level reward, prestige --------------------------------------

function Progress.claimCalendar(player: Player, profile: Profile)
	local state = Progress.state(profile)
	local calendar = state.calendar
	local today = Defs.dayKey()
	if calendar.lastDay == today then
		return { ok = false, error = "Нагороду календаря на сьогодні вже отримано." }
	end
	calendar.current = if calendar.lastDay == Defs.dayKey(-1) then calendar.current + 1 else 1
	calendar.best = math.max(calendar.best, calendar.current)
	calendar.lastDay = today
	local cycleDay = (calendar.current - 1) % #Defs.CALENDAR_REWARDS + 1
	local reward = Defs.CALENDAR_REWARDS[cycleDay]
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + reward))
	local collectible = ""
	if cycleDay == #Defs.CALENDAR_REWARDS then
		local skin = Defs.skinByName(Defs.calendarCollectible(calendar.current))
		if skin then
			deps.grant(profile, skin, Economy.preferredWear(skin), "calendar", true)
			collectible = `{skin.name} + `
		end
	end
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `{collectible}+{Economy.formatPc(reward)} · серія {calendar.current} дн. · день {cycleDay}/7` }
end

function Progress.claimPowerRun(player: Player, profile: Profile)
	local state = Progress.state(profile)
	local run = state.powerRun
	local today = Defs.dayKey()
	if run.lastClaimDate == today then
		return { ok = false, error = "Нагороду Power Run на сьогодні вже забрано." }
	end
	local nextDay = if run.lastClaimDate == Defs.dayKey(-1) and run.streak < #Defs.POWER_RUN then run.streak + 1 else 1
	local reward = Defs.POWER_RUN[nextDay]
	run.lastClaimDate = today
	run.streak = nextDay
	run.totalClaims += 1
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + reward.credits))
	Progress.addXp(profile, reward.xp)
	if reward.tickets then
		state.tickets = math.min(999, state.tickets + reward.tickets)
	end
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `Power Run: +{Economy.formatPc(reward.credits)}{if reward.tickets then " · квиток" else ""} і +{reward.xp} XP додано.` }
end

function Progress.claimLevelReward(player: Player, profile: Profile)
	local state = Progress.state(profile)
	local level = Economy.level(profile.xp)
	if level < 2 then
		return { ok = false, error = "Досягни нового рівня, щоб отримати бонус" }
	end
	local key = tostring(state.prestige)
	if (state.levelClaims[key] or 0) >= level then
		return { ok = false, error = "Уже отримано" }
	end
	state.levelClaims[key] = level
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + Defs.LEVEL_COIN_REWARD))
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `+{Economy.formatPc(Defs.LEVEL_COIN_REWARD)} за LVL {level}` }
end

function Progress.prestige(player: Player, profile: Profile)
	local state = Progress.state(profile)
	if Economy.level(profile.xp) < Defs.PRESTIGE_LEVEL then
		return { ok = false, error = `Потрібен LVL {Defs.PRESTIGE_LEVEL}+` }
	end
	state.prestige += 1
	profile.xp = 0
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `Престиж P{state.prestige}! +10% XP назавжди.` }
end

-- Collections ------------------------------------------------------------------------

local function ownedNames(profile: Profile): { [string]: boolean }
	local names = {}
	for _, item in profile.inventory do
		local skin = Catalog.byId[item.skin]
		if skin then
			names[skin.name] = true
		end
	end
	return names
end

function Progress.claimCollection(player: Player, profile: Profile, id: any)
	local state = Progress.state(profile)
	local collection = nil
	for _, entry in Defs.COLLECTIONS do
		if entry.id == id then
			collection = entry
		end
	end
	if not collection then
		return { ok = false, error = "Невідома колекція." }
	end
	if state.collections[collection.id] then
		return { ok = false, error = "Нагороду вже отримано" }
	end
	local owned = ownedNames(profile)
	for _, name in collection.items do
		if not owned[name] then
			return { ok = false, error = "Спочатку заверши колекцію" }
		end
	end
	state.collections[collection.id] = true
	local skin = Catalog.byId[collection.skin.id]
	deps.grant(profile, skin, "FT", "collection", true)
	local coins = Defs.economyReward(collection.coins, 5)
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + coins))
	Progress.addXp(profile, Defs.XP_COLLECTION)
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `{collection.skin.name} + {Economy.formatPc(coins)}`, skin = collection.skin.id, coins = coins }
end

function Progress.claimCaseTrophy(player: Player, profile: Profile, caseId: any)
	local state = Progress.state(profile)
	if type(caseId) ~= "string" then
		return { ok = false, error = "Невідомий кейс." }
	end
	local entries = Defs.caseCollectionEntries(caseId)
	if #entries < Defs.CASE_COLLECTION_SIZE then
		return { ok = false, error = "Невідомий кейс." }
	end
	if state.caseTrophies[caseId] then
		return { ok = false, error = "Трофей цієї колекції вже отримано." }
	end
	local owned = {}
	for _, item in profile.inventory do
		owned[item.skin] = true
	end
	for _, skin in entries do
		if not owned[skin.id] then
			return { ok = false, error = "Спершу зберіть усі 5 предметів паспорта." }
		end
	end
	state.caseTrophies[caseId] = os.time()
	Progress.addXp(profile, Defs.XP_CASE_COLLECTION)
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `Колекцію завершено: трофей і +{Defs.XP_CASE_COLLECTION} XP.` }
end

-- Season pass --------------------------------------------------------------------------

function Progress.buyPass(player: Player, profile: Profile)
	local state = Progress.state(profile)
	if state.pass.premium then
		return { ok = false, error = "Potuzhno Pass уже активний." }
	end
	if profile.balance + 1e-9 < Defs.PASS.price then
		return { ok = false, error = `Потрібно {Economy.formatPc(Defs.PASS.price)} для Potuzhno Pass.` }
	end
	profile.balance = Economy.roundPc(profile.balance - Defs.PASS.price)
	state.pass.premium = true
	return { ok = true, message = "Potuzhno Pass активовано. Преміум-нагороди відкриті!" }
end

function Progress.claimPass(player: Player, profile: Profile, lane: any, tier: any)
	local state = Progress.state(profile)
	local pass = state.pass
	local entry = type(tier) == "number" and Defs.PASS_REWARDS[tier]
	if not entry or (lane ~= "free" and lane ~= "premium") then
		return { ok = false, error = "Невідома нагорода." }
	end
	if lane == "premium" and not pass.premium then
		return { ok = false, error = "Спершу відкрий Potuzhno Pass." }
	end
	local claimed = if lane == "free" then pass.claimedFree else pass.claimedPremium
	if tier > Defs.passUnlocked(pass.xp) or table.find(claimed, tier) then
		return { ok = false, error = "Нагорода ще недоступна." }
	end
	local reward = entry[lane]
	local title
	if reward.kind == "skin" then
		local skin = Defs.skinByName(reward.skin :: string)
		if not skin then
			return { ok = false, error = "Предмет нагороди недоступний." }
		end
		deps.grant(profile, skin, Economy.preferredWear(skin), "pass", true)
		title = skin.name
	elseif reward.kind == "ticket" then
		state.tickets = math.min(999, state.tickets + reward.amount)
		title = "Потужний квиток"
	else
		profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + reward.amount))
		title = `+{Economy.formatPc(reward.amount)}`
	end
	table.insert(claimed, tier)
	Progress.checkAchievements(player, profile)
	return { ok = true, message = `Нагорода рівня {tier}: {title}` }
end

-- Tickets and style ------------------------------------------------------------------

function Progress.tickets(profile: Profile): number
	return Progress.state(profile).tickets
end

function Progress.spendTickets(profile: Profile, count: number): boolean
	local state = Progress.state(profile)
	if state.tickets < count then
		return false
	end
	state.tickets -= count
	return true
end

function Progress.setStyle(profile: Profile, id: any)
	local state = Progress.state(profile)
	local count = 0
	for _ in state.achievements do
		count += 1
	end
	local completed = 0
	for _, done in state.collections do
		if done then
			completed += 1
		end
	end
	local view = { level = Economy.level(profile.xp), cases = state.allTime.cases, achievements = count, collections = completed }
	for _, style in Defs.PROFILE_STYLES do
		if style.id == id then
			if not style.unlock(view) then
				return { ok = false, error = `Стиль відкривається: {style.note}` }
			end
			state.style = style.id
			return { ok = true, message = `Стиль «{style.title}» встановлено.` }
		end
	end
	return { ok = false, error = "Невідомий стиль." }
end

-- Snapshot for the client, with today's task selection resolved.
function Progress.public(profile: Profile)
	local state = Progress.state(profile)
	return {
		daily = state.daily,
		dailyTaskIds = dailyTaskIds(profile, state),
		weekly = state.weekly,
		weeklyTaskIds = Defs.weeklyTasks(state.weekly.week),
		daysToMonday = Defs.daysUntilMonday(),
		today = Defs.dayKey(),
		yesterday = Defs.dayKey(-1),
		allTime = state.allTime,
		achievements = state.achievements,
		calendar = state.calendar,
		levelClaim = state.levelClaims[tostring(state.prestige)] or 0,
		prestige = state.prestige,
		collections = state.collections,
		caseTrophies = state.caseTrophies,
		pass = state.pass,
		powerRun = state.powerRun,
		tickets = state.tickets,
		style = state.style,
		rounds = state.rounds,
		ack = state.ack == true,
		lang = if type(state.lang) == "string" then state.lang else "",
	}
end

return Progress
