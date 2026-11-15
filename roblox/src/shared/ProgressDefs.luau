--!strict
-- Progression content ported from js/app.js: daily and weekly tasks, the
-- 7-day calendar, achievements, collections, level rewards, prestige and the
-- season pass. Shared so the client renders exactly what the server pays.
-- Days and weeks follow UTC on Roblox servers.

local Catalog = require(script.Parent.Catalog)
local Economy = require(script.Parent.Economy)

local roundPc = Economy.roundPc

local Defs = {}

Defs.XP_DAILY_TASK = 25
Defs.XP_WEEKLY_TASK = 50
Defs.XP_ACHIEVEMENT = 50
Defs.XP_COLLECTION = 130
Defs.XP_CASE_COLLECTION = 120
Defs.LEVEL_COIN_REWARD = 50
Defs.PRESTIGE_LEVEL = 30
Defs.DAILY_TASK_COUNT = 5
Defs.WEEKLY_TASK_COUNT = 3
Defs.CASE_COLLECTION_SIZE = 5
Defs.CASE_COLLECTION_RATIOS = { 0.9, 0.74, 0.58, 0.42, 0.22 }

-- economyReward(): task and achievement payouts are 0.4% of their legacy
-- amount, with a floor; task coins are then boosted ×5.
function Defs.economyReward(amount: number, minimum: number?): number
	return math.max(minimum or 0.20, roundPc(math.max(0, amount) * 0.004))
end

function Defs.taskCoinReward(amount: number, minimum: number?): number
	return roundPc(Defs.economyReward(amount, minimum) * 5)
end

export type Task = { id: string, title: string, goal: number, reward: number, field: string, starterOnly: boolean?, money: boolean? }

local function task(id: string, title: string, goal: number, reward: number, field: string, starterOnly: boolean?): Task
	return { id = id, title = title, goal = goal, reward = reward, field = field, starterOnly = starterOnly, money = goal >= 1000 }
end

Defs.TASK_POOL = {
	task("catalog_view", "Переглянь каталог кейсів", 1, 40, "catalogViews", true),
	task("inventory_view", "Відкрий свій інвентар", 1, 40, "inventoryViews", true),
	task("odds_view", "Перевір склад і шанси кейсу", 1, 40, "oddsViews", true),
	task("rolls_1", "Спробуй 1 апгрейд", 1, 60, "rolls", true),
	task("rolls_3", "Зроби 3 ролли", 3, 100, "rolls"),
	task("rolls_5", "Зроби 5 роллів", 5, 180, "rolls"),
	task("rolls_10", "Зроби 10 роллів", 10, 380, "rolls"),
	task("wins_1", "Переможи 1 раз", 1, 120, "wins"),
	task("wins_3", "Переможи 3 рази", 3, 320, "wins"),
	task("wins_5", "Переможи 5 разів", 5, 500, "wins"),
	task("cases_1", "Відкрий 1 кейс", 1, 130, "cases"),
	task("cases_3", "Відкрий 3 кейси", 3, 380, "cases"),
	task("cases_5", "Відкрий 5 кейсів", 5, 600, "cases"),
	task("pistol_1", "Виграй пістолет", 1, 200, "pistolWins"),
	task("rifle_1", "Виграй гвинтівку", 1, 220, "rifleWins"),
	task("sniper_1", "Виграй снайперську", 1, 250, "sniperWins"),
	task("smg_1", "Виграй ПП", 1, 200, "smgWins"),
	task("heavy_1", "Виграй важку зброю", 1, 200, "heavyWins"),
	task("sell_1", "Продай 1 предмет", 1, 110, "sells"),
	task("sell_3", "Продай 3 предмети", 3, 260, "sells"),
	task("sell_5", "Продай 5 предметів", 5, 420, "sells"),
	task("sellv_2000", "Продай на 2 000 PC", 2000, 260, "sellValue"),
	task("sellv_10000", "Продай на 10 000 PC", 10000, 580, "sellValue"),
	task("battle_1", "Зіграй 1 бій", 1, 150, "battles"),
	task("battle_win_1", "Переможи в бою", 1, 320, "battleWins"),
	task("battle_win_3", "Переможи в 3 боях", 3, 650, "battleWins"),
	task("contract_1", "Уклади 1 контракт", 1, 280, "contracts"),
	task("contract_3", "Уклади 3 контракти", 3, 680, "contracts"),
	task("credit_1", "Апгрейд кредитами", 1, 90, "creditInputs"),
	task("multi_1", "Мульти-апгрейд (2+)", 1, 150, "multiInputs"),
	task("multi_3", "Мульти-апгрейд 3 рази", 3, 360, "multiInputs"),
	task("bigwin_500", "Виграй предмет від 500 PC", 500, 180, "bestWinValue"),
	task("bigwin_2000", "Виграй предмет від 2 000 PC", 2000, 420, "bestWinValue"),
	task("bigwin_10000", "Виграй предмет від 10 000 PC", 10000, 950, "bestWinValue"),
	task("target_3000", "Сума виграшів 3 000 PC", 3000, 300, "targetValue"),
	task("target_20000", "Сума виграшів 20 000 PC", 20000, 850, "targetValue"),
	task("streak_3", "Серія з 3 перемог", 3, 470, "bestStreak"),
	task("streak_5", "Серія з 5 перемог", 5, 950, "bestStreak"),
}

Defs.WEEKLY_POOL = {
	task("w_rolls_20", "20 роллів за тиждень", 20, 800, "rolls"),
	task("w_wins_10", "10 перемог за тиждень", 10, 1200, "wins"),
	task("w_cases_10", "10 кейсів за тиждень", 10, 1500, "cases"),
	task("w_battles_5", "5 боїв за тиждень", 5, 900, "battles"),
	task("w_contracts_5", "5 контрактів за тиждень", 5, 1400, "contracts"),
	task("w_sells_10", "10 продажів за тиждень", 10, 700, "sells"),
	task("w_bigwin_5k", "Виграш на 5 000 PC за тиждень", 5000, 1000, "bestWinValue"),
	task("w_streak_5", "Серія з 5 перемог за тиждень", 5, 1300, "bestStreak"),
}

Defs.taskById = {} :: { [string]: Task }
for _, entry in Defs.TASK_POOL do
	Defs.taskById[entry.id] = entry
end
for _, entry in Defs.WEEKLY_POOL do
	Defs.taskById[entry.id] = entry
end

Defs.STARTER_TASKS = { "catalog_view", "inventory_view", "odds_view", "cases_1", "rolls_1" }

-- Days and weeks ------------------------------------------------------------

function Defs.dayKey(offsetDays: number?): string
	return os.date("!%Y-%m-%d", os.time() + (offsetDays or 0) * 86400) :: string
end

-- ISO-8601 week, e.g. "2026-W46".
function Defs.weekKey(): string
	local now = os.time()
	local weekday = tonumber(os.date("!%w", now)) :: number
	if weekday == 0 then
		weekday = 7
	end
	local thursday = now + (4 - weekday) * 86400
	local year = tonumber(os.date("!%Y", thursday)) :: number
	local yearDay = tonumber(os.date("!%j", thursday)) :: number
	return string.format("%d-W%02d", year, math.ceil(yearDay / 7))
end

function Defs.daysUntilMonday(): number
	local weekday = tonumber(os.date("!%w", os.time())) :: number
	return if weekday == 0 then 1 else 8 - weekday
end

-- seededRandom(): FNV-1a seed and an xorshift-multiply stream, as on the web.
local function imul(a: number, b: number): number
	local aLow, aHigh = a % 65536, a // 65536
	return (aLow * b + ((aHigh * b) % 65536) * 65536) % 4294967296
end

function Defs.seededRandom(seed: string): () -> number
	local h = 2166136261
	for index = 1, #seed do
		h = imul(bit32.bxor(h, string.byte(seed, index)), 16777619)
	end
	return function()
		h = imul(bit32.bxor(h, bit32.rshift(h, 15)), 2246822507)
		h = imul(bit32.bxor(h, bit32.rshift(h, 13)), 3266489909)
		h = bit32.bxor(h, bit32.rshift(h, 16))
		return h / 4294967296
	end
end

local function shuffled<T>(list: { T }, random: () -> number): { T }
	local pool = table.clone(list)
	for i = #pool - 1, 1, -1 do
		local j = math.floor(random() * (i + 1))
		pool[i + 1], pool[j + 1] = pool[j + 1], pool[i + 1]
	end
	return pool
end

function Defs.regularDailyTasks(date: string): { string }
	local regular = {}
	for _, entry in Defs.TASK_POOL do
		if not entry.starterOnly then
			table.insert(regular, entry)
		end
	end
	local ids = {}
	for index, entry in shuffled(regular, Defs.seededRandom(date .. "|potuzhno")) do
		if index > Defs.DAILY_TASK_COUNT then
			break
		end
		table.insert(ids, entry.id)
	end
	return ids
end

function Defs.weeklyTasks(week: string): { string }
	local ids = {}
	for index, entry in shuffled(Defs.WEEKLY_POOL, Defs.seededRandom(week .. "|potuzhno-w")) do
		if index > Defs.WEEKLY_TASK_COUNT then
			break
		end
		table.insert(ids, entry.id)
	end
	return ids
end

function Defs.taskReward(entry: Task): number
	if string.sub(entry.id, 1, 2) == "w_" then
		return Defs.taskCoinReward(entry.reward, 1)
	end
	return Defs.taskCoinReward(entry.reward)
end

-- Weapon class of a won item, for the pistol/rifle/... tasks.
function Defs.categorize(name: string): string
	local lower = string.lower(name)
	if string.find(name, "^★") then
		return "knife"
	end
	for _, word in { "knife", "bayonet", "karambit", "butterfly", "talon", "stiletto", "ursus", "skeleton", "nomad", "paracord", "falchion", "bowie", "navaja", "kukri", "daggers" } do
		if string.find(lower, word, 1, true) then
			return "knife"
		end
	end
	if string.find(lower, "glove", 1, true) or string.find(lower, "wraps", 1, true) then
		return "gloves"
	end
	local groups = {
		pistol = { "glock-18", "usp-s", "p2000", "p250", "five-seven", "tec-9", "cz75-auto", "dual berettas", "revolver", "desert eagle", "r8 revolver" },
		rifle = { "ak-47", "m4a1-s", "m4a4", "galil ar", "famas", "aug", "sg 553" },
		sniper = { "awp", "ssg 08", "g3sg1", "scar-20" },
		smg = { "mp9", "mac-10", "ump-45", "p90", "mp7", "mp5-sd" },
		heavy = { "nova", "xm1014", "mag-7", "sawed-off", "m249", "negev" },
	}
	for category, prefixes in groups do
		for _, prefix in prefixes do
			if string.sub(lower, 1, #prefix) == prefix then
				return category
			end
		end
	end
	return "other"
end

-- Calendar -------------------------------------------------------------------

Defs.CALENDAR_REWARDS = { 10, 11, 12.5, 14.5, 17, 20, 30 }
Defs.CALENDAR_COLLECTIBLES = { "Glock-18 | Water Elemental", "AWP | Atheris", "P250 | See Ya Later" }

function Defs.calendarCollectible(streak: number): string
	local cycle = math.max(1, math.floor((math.max(1, streak) - 1) / #Defs.CALENDAR_REWARDS))
	return Defs.CALENDAR_COLLECTIBLES[(cycle - 1) % #Defs.CALENDAR_COLLECTIBLES + 1]
end

-- Catalogue lookups by display name (collections, calendar, pass).
local byName: { [string]: Catalog.Skin } = {}
for _, skin in Catalog.skins do
	if not byName[skin.name] then
		byName[skin.name] = skin
	end
end
function Defs.skinByName(name: string): Catalog.Skin?
	return byName[name]
end

-- Achievements -----------------------------------------------------------------

export type AchievementState = {
	stats: { [string]: number },
	allTime: { [string]: number },
	prestige: number,
	balance: number,
	inventoryCount: number,
	collections: { [string]: any },
}
export type Achievement = { id: string, title: string, description: string, reward: number, met: (AchievementState) -> boolean }

local function atLeast(source: string, key: string, goal: number): (AchievementState) -> boolean
	return function(state)
		local bucket = (state :: any)[source]
		return (bucket[key] or 0) >= goal
	end
end

Defs.COLLECTIONS = {
	{
		id = "snipers",
		title = "Точний постріл",
		description = "Збери 5 різних AWP",
		items = { "AWP | Atheris", "AWP | Asiimov", "AWP | Neo-Noir", "AWP | Wildfire", "AWP | Dragon Lore" },
		coins = 6500,
		skin = { id = "excl-awp", name = "★ AWP | Paragon (Exclusive)", weapon = "AWP" },
	},
	{
		id = "rifles",
		title = "Основний склад",
		description = "Збери 5 гвинтівок",
		items = { "AK-47 | Redline", "AK-47 | Case Hardened", "M4A1-S | Printstream", "M4A4 | Howl", "AK-47 | Asiimov" },
		coins = 5000,
		skin = { id = "excl-ak", name = "★ AK-47 | Prime (Exclusive)", weapon = "AK-47" },
	},
	{
		id = "pistols",
		title = "Другий шанс",
		description = "Збери 5 пістолетів",
		items = { "Glock-18 | Water Elemental", "USP-S | Kill Confirmed", "Desert Eagle | Printstream", "Glock-18 | Fade", "P250 | See Ya Later" },
		coins = 2800,
		skin = { id = "excl-deagle", name = "★ Desert Eagle | Crown (Exclusive)", weapon = "Desert Eagle" },
	},
}

-- The exclusive collection rewards are not catalogue skins; register them so
-- inventories can hold and price them (they never enter case pools).
for _, collection in Defs.COLLECTIONS do
	local skin = collection.skin
	Catalog.byId[skin.id] = {
		id = skin.id,
		name = skin.name,
		weapon = skin.weapon,
		category = "",
		rarity = "Extraordinary",
		wears = { "FT" },
		phase = "",
		index = 0,
	}
end

Defs.ACHIEVEMENTS = {
	{ id = "first-roll", title = "Перший крок", description = "Зроби перший ролл", reward = 100, met = atLeast("stats", "rounds", 1) },
	{ id = "first-win", title = "Є контакт", description = "Здобудь першу перемогу", reward = 180, met = atLeast("stats", "wins", 1) },
	{ id = "streak-three", title = "На потужному ходу", description = "3 перемоги поспіль", reward = 350, met = atLeast("stats", "bestStreak", 3) },
	{ id = "high-value", title = "Велика ціль", description = "Виграй предмет від 10 000 PC", reward = 500, met = atLeast("stats", "bestValue", 10000) },
	{ id = "case-opener", title = "Кейсоман", description = "Відкрий 3 кейси", reward = 250, met = atLeast("stats", "casesOpened", 3) },
	{ id = "seller", title = "Торговець", description = "Продай 5 предметів", reward = 300, met = atLeast("allTime", "sells", 5) },
	{ id = "fighter", title = "Боєць", description = "Виграй 3 бої", reward = 400, met = atLeast("allTime", "battles", 3) },
	{ id = "contractor", title = "Контрактер", description = "Уклади 3 контракти", reward = 350, met = atLeast("stats", "contracts", 3) },
	{ id = "prestige-once", title = "Корона", description = "Зроби перший престиж", reward = 1000, met = function(state)
		return state.prestige >= 1
	end },
	{ id = "roll-100", title = "Роллер-легенда", description = "100 роллів за весь час", reward = 800, met = atLeast("allTime", "rounds", 100) },
	{ id = "roll-500", title = "Невтомний", description = "500 роллів за весь час", reward = 2500, met = atLeast("allTime", "rounds", 500) },
	{ id = "streak-7", title = "Нестримний", description = "7 перемог поспіль", reward = 900, met = atLeast("stats", "bestStreak", 7) },
	{ id = "rich-50k", title = "Багатій", description = "Баланс 50 000 PC", reward = 1500, met = function(state)
		return state.balance >= 50000
	end },
	{ id = "collector-10", title = "Колекціонер", description = "10 предметів в інвентарі", reward = 500, met = function(state)
		return state.inventoryCount >= 10
	end },
	{ id = "collector-25", title = "Скарбничка", description = "25 предметів в інвентарі", reward = 1200, met = function(state)
		return state.inventoryCount >= 25
	end },
	{ id = "case-10", title = "Кейсоманія", description = "10 кейсів за весь час", reward = 800, met = atLeast("allTime", "cases", 10) },
	{ id = "case-30", title = "Маніяк кейсів", description = "30 кейсів за весь час", reward = 2000, met = atLeast("allTime", "cases", 30) },
	{ id = "battle-10", title = "Чемпіон боїв", description = "10 перемог в боях", reward = 1000, met = atLeast("allTime", "battleWins", 10) },
	{ id = "contract-10", title = "Король контрактів", description = "10 контрактів", reward = 900, met = atLeast("allTime", "contracts", 10) },
	{ id = "seller-20", title = "Профі-продавець", description = "20 продажів", reward = 700, met = atLeast("allTime", "sells", 20) },
	{ id = "multi-10", title = "Майстер мульти", description = "10 мульти-апгрейдів", reward = 900, met = atLeast("allTime", "multiInputs", 10) },
	{ id = "credit-20", title = "Кредитний маг", description = "20 апгрейдів кредитами", reward = 800, met = atLeast("allTime", "creditInputs", 20) },
	{ id = "legendary", title = "Мисливець за легендами", description = "Отримай легендарний предмет з кейсу", reward = 2000, met = atLeast("allTime", "legendaryDrops", 1) },
	{ id = "prestige-3", title = "Трійна корона", description = "Престиж 3", reward = 3000, met = function(state)
		return state.prestige >= 3
	end },
	{ id = "free-case-7", title = "Щасливчик", description = "7 безкоштовних кейсів", reward = 600, met = atLeast("allTime", "freeCases", 7) },
	{ id = "all-collections", title = "Мега-колекціонер", description = "Завершити всі 3 колекції", reward = 5000, met = function(state)
		for _, collection in Defs.COLLECTIONS do
			if state.collections[collection.id] ~= true then
				return false
			end
		end
		return true
	end },
	{ id = "royale-1", title = "Король арени", description = "Переможи в Battle Royale", reward = 1500, met = atLeast("allTime", "royaleWins", 1) },
	{ id = "royale-5", title = "Безсмертний", description = "5 перемог у Royale", reward = 5000, met = atLeast("allTime", "royaleWins", 5) },
} :: { Achievement }

-- Case passport: five fixed entries spread through the case's price-sorted pool.
function Defs.caseCollectionEntries(caseId: string): { Catalog.Skin }
	local pool = Economy.casePool(caseId)
	if #pool < Defs.CASE_COLLECTION_SIZE then
		return {}
	end
	local entries, seen = {}, {}
	local function add(skin: Catalog.Skin?)
		if skin and not seen[skin.id] then
			seen[skin.id] = true
			table.insert(entries, skin)
		end
	end
	for _, ratio in Defs.CASE_COLLECTION_RATIOS do
		add(pool[math.floor((#pool - 1) * ratio + 0.5) + 1].skin)
	end
	for _, entry in pool do
		if #entries >= Defs.CASE_COLLECTION_SIZE then
			break
		end
		add(entry.skin)
	end
	return entries
end

-- Season pass --------------------------------------------------------------------

Defs.PASS = { season = "season-01", name = "СЕЗОН 01", title = "БОЙОВИЙ ПРОПУСК", tiers = 30, tierXp = 750, price = 100 }

local FREE_PC = { 90, 110, 130, 150, 170, 190, 210, 230, 260, 0, 290, 320, 350, 380, 410, 440, 470, 500, 540, 0, 580, 620, 660, 700, 750, 800, 860, 920, 1000, 0 }
local PREMIUM_PC = { 150, 180, 210, 240, 0, 300, 340, 380, 420, 0, 500, 550, 600, 650, 0, 750, 820, 890, 960, 0, 1050, 1150, 1250, 1350, 0, 1500, 1650, 1800, 2000, 0 }
local FREE_SKINS = { [10] = "Glock-18 | Water Elemental", [20] = "AK-47 | Redline", [30] = "AWP | Asiimov" }
local PREMIUM_SKINS = {
	[5] = "P250 | See Ya Later",
	[10] = "Desert Eagle | Printstream",
	[15] = "USP-S | Kill Confirmed",
	[20] = "M4A1-S | Printstream",
	[25] = "Glock-18 | Fade",
	[30] = "★ Butterfly Knife | Doppler",
}
local FREE_TICKETS = { [7] = true, [18] = true }
local PREMIUM_TICKETS = { [4] = true, [12] = true, [22] = true }

export type PassReward = { kind: string, amount: number, skin: string? }

local function passReward(skinName: string?, amount: number, ticket: boolean?): PassReward
	if skinName then
		return { kind = "skin", amount = 0, skin = skinName }
	elseif ticket then
		return { kind = "ticket", amount = 1 }
	end
	-- Legacy amounts were in cents of today's PC.
	return { kind = "pc", amount = roundPc(amount * 0.01) }
end

Defs.PASS_REWARDS = {} :: { { tier: number, free: PassReward, premium: PassReward } }
for tier = 1, Defs.PASS.tiers do
	Defs.PASS_REWARDS[tier] = {
		tier = tier,
		free = passReward(FREE_SKINS[tier], FREE_PC[tier], FREE_TICKETS[tier]),
		premium = passReward(PREMIUM_SKINS[tier], PREMIUM_PC[tier], PREMIUM_TICKETS[tier]),
	}
end

function Defs.passUnlocked(xp: number): number
	return math.min(Defs.PASS.tiers, math.floor(xp / Defs.PASS.tierXp))
end

-- Daily power run (hub check-in) ---------------------------------------------------

Defs.POWER_RUN = {
	{ credits = 2, xp = 35 },
	{ credits = 2.5, xp = 40 },
	{ credits = 3, xp = 45 },
	{ credits = 3.5, xp = 50 },
	{ credits = 4.5, xp = 55 },
	{ credits = 5.5, xp = 60 },
	{ credits = 9, xp = 75, tickets = 1 },
}

-- Profile styles ------------------------------------------------------------------

export type StyleState = { level: number, cases: number, achievements: number, collections: number }

Defs.PROFILE_STYLES = {
	{ id = "standard", title = "Стандарт", note = "Базове оформлення профілю", color = Color3.fromHex("#22d3ee"), unlock = function(_: StyleState)
		return true
	end },
	{ id = "void", title = "Void", note = "Досягни 5 рівня", color = Color3.fromHex("#a78bfa"), unlock = function(s: StyleState)
		return s.level >= 5
	end },
	{ id = "neon", title = "Neon", note = "Відкрий 10 кейсів", color = Color3.fromHex("#34d399"), unlock = function(s: StyleState)
		return s.cases >= 10
	end },
	{ id = "arcade", title = "Arcade", note = "Відкрий 3 досягнення", color = Color3.fromHex("#f472b6"), unlock = function(s: StyleState)
		return s.achievements >= 3
	end },
	{ id = "prism", title = "Prism", note = "Заверши одну колекцію", color = Color3.fromHex("#fbbf24"), unlock = function(s: StyleState)
		return s.collections >= 1
	end },
}

return Defs
