--!strict
-- Case Battle catalogue, odds and the seeded draw, ported from
-- src/case-battle.mjs. Shared so players can check odds and, after a battle,
-- recompute every drop from the revealed seed.

local Catalog = require(script.Parent.Catalog)
local Config = require(script.Parent.Config)
local Economy = require(script.Parent.Economy)
local Sha256 = require(script.Parent.Sha256)

type Skin = Catalog.Skin
type PoolEntry = Economy.PoolEntry

export type BattleCase = {
	id: string,
	name: string,
	theme: string,
	cost: number,
	pool: { PoolEntry },
	weights: { number },
	mixed: boolean,
	kinds: { string },
}

local function weapon(skin: Skin): boolean
	return skin.category ~= "Knives" and skin.category ~= "Gloves"
end

local function named(skin: Skin, ...: string): boolean
	return Catalog.nameIncludes(skin, ...)
end

local function rarityIn(skin: Skin, ...: string): boolean
	return table.find({ ... }, skin.rarity) ~= nil
end

type Definition = { id: string, name: string, theme: string, mixed: boolean?, filter: (Skin) -> boolean }

local DEFINITIONS: { Definition } = {
	{ id = "dragon_lair", name = "Dragon's Lair", theme = "red", filter = function(s)
		return weapon(s) and named(s, "Dragon Lore", "Fire Serpent", "Printstream", "Fade", "Howl", "Wild Lotus", "Gungnir", "Medusa")
	end },
	{ id = "covert_ops", name = "Covert Ops", theme = "purple", filter = function(s)
		return weapon(s) and rarityIn(s, "Covert", "Contraband")
	end },
	{ id = "beast_mode", name = "Beast Mode", theme = "pink", filter = function(s)
		return weapon(s) and named(s, "Hyper Beast", "Asiimov", "Neo-Noir", "Mecha", "Vaporwave", "Temukau", "Legion of Anubis")
	end },
	{ id = "butterfly_fever", name = "Butterfly Fever", theme = "gold", filter = function(s)
		return s.category == "Knives" and named(s, "Butterfly Knife")
	end },
	{ id = "karambit_rush", name = "Karambit Rush", theme = "blue", filter = function(s)
		return s.category == "Knives" and named(s, "Karambit")
	end },
	{ id = "knife_club", name = "Knife Club", theme = "gold", filter = function(s)
		return s.category == "Knives"
	end },
	{ id = "sport_gloves", name = "Sport Edition", theme = "blue", filter = function(s)
		return s.category == "Gloves" and named(s, "Sport Gloves")
	end },
	{ id = "moto_special", name = "Moto & Specialist", theme = "purple", filter = function(s)
		return s.category == "Gloves" and named(s, "Moto Gloves", "Specialist Gloves", "Hand Wraps")
	end },
	{ id = "awp_king", name = "AWP King", theme = "purple", filter = function(s)
		return weapon(s) and (s.weapon == "AWP" or named(s, "AWP |"))
	end },
	{ id = "ak47_master", name = "AK-47 Master", theme = "gold", filter = function(s)
		return weapon(s) and (s.weapon == "AK-47" or named(s, "AK-47 |"))
	end },
	{ id = "m4_storm", name = "M4A4 / M4A1-S", theme = "blue", filter = function(s)
		return weapon(s) and (s.weapon == "M4A4" or s.weapon == "M4A1-S" or named(s, "M4A4 |", "M4A1-S |"))
	end },
	{ id = "budget_covert", name = "Budget Covert", theme = "gold", filter = function(s)
		return weapon(s) and rarityIn(s, "Mil-Spec Grade", "Restricted", "Classified")
	end },
	{ id = "lucky_strike", name = "Lucky Strike", theme = "emerald", filter = function(s)
		return weapon(s) and rarityIn(s, "Industrial Grade", "Mil-Spec Grade", "Restricted", "Classified", "Covert")
	end },
	{ id = "farm_rush", name = "Farm Rush", theme = "gray", filter = function(s)
		return weapon(s) and rarityIn(s, "Consumer Grade", "Industrial Grade", "Mil-Spec Grade")
	end },
	{ id = "urban_mix", name = "Urban Mix", theme = "gold", mixed = true, filter = function(s)
		return weapon(s) and rarityIn(s, "Mil-Spec Grade", "Restricted", "Classified")
			or s.category == "Knives" and named(s, "Navaja Knife", "Shadow Daggers", "Gut Knife")
	end },
	{ id = "blade_signal", name = "Blade Signal", theme = "gold", mixed = true, filter = function(s)
		return weapon(s) and rarityIn(s, "Classified", "Covert") or s.category == "Knives"
	end },
	{ id = "glove_signal", name = "Glove Signal", theme = "blue", mixed = true, filter = function(s)
		return weapon(s) and rarityIn(s, "Restricted", "Classified", "Covert") or s.category == "Gloves"
	end },
	{ id = "elite_mix", name = "Elite Mix", theme = "purple", mixed = true, filter = function(s)
		return weapon(s) and rarityIn(s, "Covert", "Contraband") or not weapon(s)
	end },
}

-- Same normal band weights as paid cases, then "improved" Battle bands
-- blended in only as far as an all-wear expectation of 96% of the price.
local IMPROVED_WEIGHTS = { 56, 25, 13, 4, 1.3, 0.7 }

local function battleWeights(pool: { PoolEntry }, cost: number): { number }
	local baseline = Economy.dropChances(pool, cost)
	local improved = Economy.dropChances(pool, cost, IMPROVED_WEIGHTS)
	local before, after = 0, 0
	for index, entry in pool do
		baseline[index] /= 100
		improved[index] /= 100
		before += baseline[index] * entry.price
		after += improved[index] * entry.price
	end
	local blend = if after > before then math.clamp((0.96 * cost - before) / (after - before), 0, 1) else 0
	local weights = table.create(#pool, 0)
	for index in pool do
		weights[index] = baseline[index] + blend * (improved[index] - baseline[index])
	end
	return weights
end

local function kindOf(skin: Skin): string
	return if weapon(skin) then "weapons" elseif skin.category == "Knives" then "knives" else "gloves"
end

local function build(definition: Definition): BattleCase?
	local candidates = Economy.candidates(definition.filter)
	local sampled: { Skin }
	if definition.mixed then
		-- Reserve room for every included category so one large weapon
		-- family cannot crowd knives or gloves out of the sample.
		local groups = {}
		for _, kind in { "weapons", "knives", "gloves" } do
			local group = {}
			for _, skin in candidates do
				if kindOf(skin) == kind then
					table.insert(group, skin)
				end
			end
			if #group > 0 then
				table.insert(groups, group)
			end
		end
		if #groups < (if definition.id == "elite_mix" then 3 else 2) then
			return nil
		end
		sampled = {}
		for _, group in groups do
			for _, skin in Economy.samplePool(group, math.floor(Config.CASE_POOL_SAMPLE / #groups)) do
				table.insert(sampled, skin)
			end
		end
	else
		sampled = Economy.samplePool(candidates, Config.CASE_POOL_SAMPLE)
	end
	local pool = Economy.buildPool(sampled)
	if #pool < 8 then
		return nil
	end
	local cost = Economy.solveCost(pool)
	local kinds, seen = {}, {}
	for _, entry in pool do
		local kind = kindOf(entry.skin)
		if not seen[kind] then
			seen[kind] = true
			table.insert(kinds, kind)
		end
	end
	return {
		id = definition.id,
		name = definition.name,
		theme = definition.theme,
		cost = cost,
		pool = pool,
		weights = battleWeights(pool, cost),
		mixed = definition.mixed == true,
		kinds = kinds,
	}
end

local BattleCatalog = {}

BattleCatalog.COUNTDOWN = 5
BattleCatalog.ROUND = 4
BattleCatalog.MAX_CASES = 50
BattleCatalog.MIN_PLAYERS = 2
BattleCatalog.MAX_PLAYERS = 4
BattleCatalog.WAIT = 12 * 60
BattleCatalog.XP_PER_CASE = 30

local cases: { BattleCase }? = nil
local byId: { [string]: BattleCase } = {}

function BattleCatalog.list(): { BattleCase }
	if cases then
		return cases
	end
	local list = {}
	for _, definition in DEFINITIONS do
		local built = build(definition)
		if built then
			table.insert(list, built)
			byId[built.id] = built
		end
	end
	cases = list
	return list
end

function BattleCatalog.get(id: string): BattleCase?
	BattleCatalog.list()
	return byId[id]
end

local function pick<T>(values: { T }, weights: { number }, roll: number): T
	local remaining = roll
	for index, value in values do
		if remaining < weights[index] then
			return value
		end
		remaining -= weights[index]
	end
	return values[#values]
end

export type Drop = { skin: string, wear: string, price: number }

-- drawCaseBattle(): one skin roll and one exterior roll per seat and case,
-- labelled `${roomId}:${seatId}:${index}:skin|wear` with 0-based indexes.
function BattleCatalog.drawSeat(seed: string, roomId: string, seatId: string, caseIds: { string }): { Drop }
	local drops = {}
	for index, caseId in caseIds do
		local battleCase = BattleCatalog.get(caseId) :: BattleCase
		local label = `{roomId}:{seatId}:{index - 1}`
		local entry = pick(battleCase.pool, battleCase.weights, Sha256.roll(seed, `{label}:skin`))
		local distribution = Economy.wearDistribution(entry.skin)
		local probabilities = {}
		for position, wear in distribution do
			probabilities[position] = wear.probability
		end
		local wear = pick(distribution, probabilities, Sha256.roll(seed, `{label}:wear`))
		table.insert(drops, { skin = entry.skin.id, wear = wear.code, price = Economy.catalogPrice(entry.skin, wear.code) })
	end
	return drops
end

function BattleCatalog.tieRoll(seed: string, roomId: string): number
	return Sha256.roll(seed, `{roomId}:tie`)
end

return BattleCatalog
