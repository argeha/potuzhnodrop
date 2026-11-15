--!strict
-- Game constants ported from js/app.js. PC is a virtual game balance: it is
-- not money; it can be topped up with Robux (Shop) but never cashed out or exchanged.

local Config = {}

Config.CURRENCY = "PC"
Config.DEMO_STARTING_BALANCE = 12
Config.MAX_STORED_BALANCE = 10_000_000
Config.MAX_INVENTORY = 10_000

Config.CASE_TARGET_RETURN_RATE = 0.88
Config.CASE_MAX_RETURN_RATE = 0.90
Config.CASE_MIN_LOSS_PRICE_RATIO = 0.84
Config.CASE_POOL_SAMPLE = 180
Config.CASE_MAX_MULTIPLIER = 5
Config.SELL_RATE = 0.9
Config.FREE_CASE_COOLDOWN = 24 * 60 * 60

-- Upgrader: chance = input / target × 90%, clamped to 0.5–80%.
Config.UPGRADE_RETURN_RATE = 0.90
Config.CHANCE_MAX = 80
Config.CHANCE_MIN = 0.50
Config.MULTI_INPUT_MIN = 2
Config.MULTI_INPUT_MAX = 10

-- Contracts: 5 items → 30% a dearer item (1.05–1.80×), 70% a cheaper one
-- (0.55–0.95×). These are virtual item values, not sale amounts.
Config.CONTRACT_SIZE = 5
Config.CONTRACT_RETURN_MIN = 0.55
Config.CONTRACT_RETURN_MAX = 1.80
Config.CONTRACT_LOSS_MAX = 0.95
Config.CONTRACT_PROFIT_MIN = 1.05
Config.CONTRACT_PROFIT_CHANCE = 0.30

Config.PLAYER_LEVEL_XP = 1_200
Config.XP_PER_CASE = 30
Config.XP_PER_ROUND = 55
Config.XP_WIN_BONUS = 45
Config.XP_CONTRACT = 80
-- Duels: a 50/50 coin flip for two skins. A joining skin must be worth
-- 0.65–1.45× of the listed one; listings stay open for 10 minutes.
Config.XP_DUEL_WIN = 100
Config.XP_DUEL_LOSS = 25
Config.DUEL_MIN_RATIO = 0.65
Config.DUEL_MAX_RATIO = 1.45
Config.DUEL_COUNTDOWN = 5
Config.DUEL_LISTING_TTL = 10 * 60
Config.DUEL_BOT_NAMES = { "Bot_Bohdan", "Bot_Voxxa", "Bot_Fennec", "Bot_Raven", "Bot_M0rsik" }

Config.XP_ROYALE_WIN = 330
Config.XP_ROYALE_LOSS = 40

-- Royale: each player stakes 1–10 skins; the chance to take the whole bank
-- is their share of its value. Rooms hold 2–8 players.
Config.ROYALE_MAX_SKINS = 10
Config.ROYALE_MIN_PLAYERS = 2
Config.ROYALE_MAX_PLAYERS = 8
Config.ROYALE_COUNTDOWN = 5
Config.ROYALE_SPIN_SECONDS = 5.3
Config.ROYALE_WAIT = 12 * 60
Config.ROYALE_BOT_NAMES = { "Bot_Voxxa", "Bot_Fennec", "Bot_Raven" }
Config.ROYALE_COLORS = {
	Color3.fromHex("#f59e0b"),
	Color3.fromHex("#ef4444"),
	Color3.fromHex("#3b82f6"),
	Color3.fromHex("#a855f7"),
	Color3.fromHex("#10b981"),
	Color3.fromHex("#f472b6"),
	Color3.fromHex("#06b6d4"),
	Color3.fromHex("#a3e635"),
}

Config.WEAR_TIERS = {
	{ code = "FN", name = "Factory New", min = 0, max = 0.07 },
	{ code = "MW", name = "Minimal Wear", min = 0.07, max = 0.15 },
	{ code = "FT", name = "Field-Tested", min = 0.15, max = 0.38 },
	{ code = "WW", name = "Well-Worn", min = 0.38, max = 0.45 },
	{ code = "BS", name = "Battle-Scarred", min = 0.45, max = 1 },
}
-- Game probabilities, not official CS2 odds.
Config.WEAR_DROP_WEIGHTS = { FN = 10, MW = 18, FT = 47, WW = 15, BS = 10 }
Config.STABLE_WEAR_MULTIPLIERS = { FN = 1.18, MW = 1.09, FT = 1, WW = 0.87, BS = 0.76 }

Config.STABLE_RARITY_VALUES = {
	["Consumer Grade"] = 4,
	["Industrial Grade"] = 8,
	["Mil-Spec Grade"] = 16,
	Restricted = 35,
	Classified = 80,
	Covert = 180,
	Contraband = 2500,
	Extraordinary = 700,
}

Config.STABLE_ANCHOR_VALUES = {
	["AK-47 | Wild Lotus"] = 6500,
	["AWP | Gungnir"] = 7000,
	["AWP | Dragon Lore"] = 6000,
	["M4A4 | Howl"] = 4000,
	["AWP | Medusa"] = 2800,
	["AK-47 | Gold Arabesque"] = 1200,
	["AWP | Desert Hydra"] = 1000,
	["AK-47 | Fire Serpent"] = 950,
	["AK-47 | X-Ray"] = 900,
	["M4A1-S | Knight"] = 850,
	["AK-47 | Hydroponic"] = 650,
	["Glock-18 | Fade"] = 650,
	["M4A1-S | Blue Phosphor"] = 550,
	["Desert Eagle | Fennec Fox"] = 500,
	["M4A1-S | Printstream"] = 220,
	["AK-47 | Vulcan"] = 150,
	["USP-S | Kill Confirmed"] = 160,
	["Desert Eagle | Printstream"] = 120,
	["AWP | Asiimov"] = 75,
	["AK-47 | Neon Rider"] = 40,
	["AK-47 | Redline"] = 35,
	["Glock-18 | Water Elemental"] = 22,
	["AWP | Atheris"] = 12,
}

Config.RARITY_META = {
	["Consumer Grade"] = { name = "ШИРВЖИТОК", color = Color3.fromHex("#b0c3d9") },
	["Industrial Grade"] = { name = "ПРОМИСЛОВЕ", color = Color3.fromHex("#5e98d9") },
	["Mil-Spec Grade"] = { name = "АРМІЙСЬКЕ", color = Color3.fromHex("#4b69ff") },
	Restricted = { name = "ЗАБОРОНЕНЕ", color = Color3.fromHex("#8847ff") },
	Classified = { name = "ЗАСЕКРЕЧЕНЕ", color = Color3.fromHex("#d32ce6") },
	Covert = { name = "ТАЄМНЕ", color = Color3.fromHex("#eb4b4b") },
	Contraband = { name = "КОНТРАБАНДА", color = Color3.fromHex("#e4ae39") },
	Extraordinary = { name = "НАДЗВИЧАЙНЕ", color = Color3.fromHex("#e4ae39") },
}

Config.CASE_THEMES = {
	gray = { c1 = Color3.fromHex("#4b5563"), c2 = Color3.fromHex("#1f2937"), accent = Color3.fromHex("#9ca3af") },
	blue = { c1 = Color3.fromHex("#06b6d4"), c2 = Color3.fromHex("#0e3a4e"), accent = Color3.fromHex("#38bdf8") },
	purple = { c1 = Color3.fromHex("#8b5cf6"), c2 = Color3.fromHex("#3b0764"), accent = Color3.fromHex("#c4b5fd") },
	gold = { c1 = Color3.fromHex("#f59e0b"), c2 = Color3.fromHex("#78350f"), accent = Color3.fromHex("#fbbf24") },
	red = { c1 = Color3.fromHex("#ef4444"), c2 = Color3.fromHex("#7f1d1d"), accent = Color3.fromHex("#f87171") },
	pink = { c1 = Color3.fromHex("#ec4899"), c2 = Color3.fromHex("#831843"), accent = Color3.fromHex("#f472b6") },
	emerald = { c1 = Color3.fromHex("#10b981"), c2 = Color3.fromHex("#064e3b"), accent = Color3.fromHex("#6ee7b7") },
}

Config.CASE_CATEGORIES = {
	{ id = "all", label = "Усі" },
	{ id = "hot", label = "Гарячі" },
	{ id = "knives", label = "Ножі" },
	{ id = "gloves", label = "Рукавиці" },
	{ id = "weapons", label = "Зброя" },
	{ id = "budget", label = "Бюджетні" },
}

Config.PLAYER_RANKS = {
	{ min = 1, title = "Новачок" },
	{ min = 6, title = "Розвідник" },
	{ min = 15, title = "Оператор" },
	{ min = 30, title = "Еліта" },
	{ min = 50, title = "Легенда" },
}

return Config
