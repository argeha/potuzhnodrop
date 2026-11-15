--!strict
-- Case catalogue ported from CASE_TYPES in js/app.js. Prices are not stored
-- here: Economy derives each cost from the case's own pool (88% return).

local Catalog = require(script.Parent.Catalog)

type Skin = Catalog.Skin

export type CaseConfig = {
	id: string,
	name: string,
	category: string,
	badge: string,
	theme: string,
	desc: string,
	seasonal: string?,
	filter: (Skin) -> boolean,
}

local isWeapon, isKnife, isGlove, has = Catalog.isWeapon, Catalog.isKnife, Catalog.isGlove, Catalog.nameIncludes

local function rarityIn(...: string): (Skin) -> boolean
	local set = {}
	for _, rarity in { ... } do
		set[rarity] = true
	end
	return function(skin)
		return isWeapon(skin) and set[skin.rarity] == true
	end
end

local list: { CaseConfig } = {
	-- HOT & LIMITED
	{
		id = "icewire_cache", name = "ICEWIRE Cache", category = "hot", badge = "ZERO HOUR", theme = "blue",
		seasonal = "icewire-2026",
		desc = "Контейнер з чорного льоду: Ice Coaled, Whiteout, Asiimov та полярні сигнали",
		filter = function(s)
			return isWeapon(s) and has(s, "Ice Coaled", "Winterized", "Whiteout", "Asiimov", "Vulcan", "Printstream", "Coolant", "Snow Leopard", "Neo-Noir")
		end,
	},
	{
		id = "halloween_night", name = "Нічний кейс", category = "hot", badge = "HALLOWEEN", theme = "gold",
		seasonal = "halloween-2026",
		desc = "Темна добірка: Atheris, Neo-Noir, Wildfire та рідкісні дропи",
		filter = function(s)
			return isWeapon(s) and has(s, "Atheris", "Neo-Noir", "Wildfire", "See Ya Later", "Kill Confirmed", "Printstream", "Case Hardened", "Redline")
		end,
	},
	{
		id = "dragon_lair", name = "Dragon's Lair", category = "hot", badge = "HOT", theme = "red",
		desc = "AWP Dragon Lore, Fire Serpent та топові скіни",
		filter = function(s)
			return isWeapon(s) and has(s, "Dragon Lore", "Fire Serpent", "Printstream", "Fade", "Howl", "Wild Lotus", "Gungnir", "Medusa")
		end,
	},
	{
		id = "covert_ops", name = "Covert Ops", category = "hot", badge = "EXCLUSIVE", theme = "purple",
		desc = "Тільки таємна зброя найвищого рангу",
		filter = rarityIn("Covert", "Contraband"),
	},
	{
		id = "beast_mode", name = "Beast Mode", category = "hot", badge = "POPULAR", theme = "pink",
		desc = "Hyper Beast, Asiimov, Neo-Noir та неонові скіни",
		filter = function(s)
			return isWeapon(s) and has(s, "Hyper Beast", "Asiimov", "Neo-Noir", "Mecha", "Vaporwave", "Temukau", "Legion of Anubis")
		end,
	},
	-- KNIVES
	{
		id = "butterfly_fever", name = "Butterfly Fever", category = "knives", badge = "HOT", theme = "gold",
		desc = "Шанс на Butterfly Knife: Doppler, Fade, Marble",
		filter = function(s)
			return isKnife(s) and has(s, "Butterfly Knife")
		end,
	},
	{
		id = "karambit_rush", name = "Karambit Rush", category = "knives", badge = "EXCLUSIVE", theme = "blue",
		desc = "Легендарні керамбіти від Fade до Autotronic",
		filter = function(s)
			return isKnife(s) and has(s, "Karambit")
		end,
	},
	{
		id = "knife_club", name = "Knife Club", category = "knives", badge = "POPULAR", theme = "gold",
		desc = "Ножі різної цінності та рідкісний шанс на топ-дроп",
		filter = isKnife,
	},
	-- GLOVES
	{
		id = "sport_gloves", name = "Sport Edition", category = "gloves", badge = "HOT", theme = "blue",
		desc = "Рідкісні Sport Gloves: Vice, Pandora, Amphibious",
		filter = function(s)
			return isGlove(s) and has(s, "Sport Gloves")
		end,
	},
	{
		id = "moto_special", name = "Moto & Specialist", category = "gloves", badge = "POPULAR", theme = "purple",
		desc = "Стильні рукавиці Moto, Specialist та Hand Wraps",
		filter = function(s)
			return isGlove(s) and has(s, "Moto Gloves", "Specialist Gloves", "Hand Wraps")
		end,
	},
	-- WEAPONS
	{
		id = "awp_king", name = "AWP King", category = "weapons", badge = "HOT", theme = "purple",
		desc = "Снайперська еліта: Dragon Lore, Gungnir, Asiimov",
		filter = function(s)
			return isWeapon(s) and (s.weapon == "AWP" or has(s, "AWP |"))
		end,
	},
	{
		id = "ak47_master", name = "AK-47 Master", category = "weapons", badge = "POPULAR", theme = "gold",
		desc = "Wild Lotus, Case Hardened, Vulcan, Fuel Injector",
		filter = function(s)
			return isWeapon(s) and (s.weapon == "AK-47" or has(s, "AK-47 |"))
		end,
	},
	{
		id = "m4_storm", name = "M4A4 / M4A1-S", category = "weapons", badge = "NEW", theme = "blue",
		desc = "Howl, Printstream, Player Two, Decimator, Hot Rod",
		filter = function(s)
			return isWeapon(s) and (s.weapon == "M4A4" or s.weapon == "M4A1-S" or has(s, "M4A4 |", "M4A1-S |"))
		end,
	},
	-- BUDGET / FARM
	{
		id = "budget_covert", name = "Budget Covert", category = "budget", badge = "BEST VALUE", theme = "gold",
		desc = "Збалансований пул зі зрозумілим ризиком та рідкісними дропами",
		filter = rarityIn("Mil-Spec Grade", "Restricted", "Classified"),
	},
	{
		id = "lucky_strike", name = "Lucky Strike", category = "budget", badge = "LUCKY", theme = "emerald",
		desc = "Невеликий ризик з шансом на дроп за 5000+ PC",
		filter = rarityIn("Industrial Grade", "Mil-Spec Grade", "Restricted", "Classified", "Covert"),
	},
	{
		id = "farm_rush", name = "Farm Rush", category = "budget", badge = "FARM", theme = "gray",
		desc = "Швидкий фарм для щоденних місій та контрактів",
		filter = rarityIn("Consumer Grade", "Industrial Grade", "Mil-Spec Grade"),
	},
}

local Cases = {}
Cases.list = list
Cases.byId = {} :: { [string]: CaseConfig }
for _, config in list do
	Cases.byId[config.id] = config
end

-- Saved web routes used these legacy ids.
Cases.aliases = { budget = "farm_rush", standard = "budget_covert", premium = "awp_king", legendary = "dragon_lair" }

function Cases.resolve(caseId: string): CaseConfig?
	return Cases.byId[Cases.aliases[caseId] or caseId]
end

Cases.FREE_ID = "free"
Cases.freeFilter = rarityIn("Consumer Grade", "Industrial Grade", "Mil-Spec Grade")

return Cases
