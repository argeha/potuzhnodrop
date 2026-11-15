--!strict
-- Stable virtual economy ported from js/app.js: catalogue prices
-- (stableCatalogPrice), exterior odds, case pools, case cost solver and the
-- six value bands of the drop table. Shared so the client can show the same
-- odds the server rolls with.

local Catalog = require(script.Parent.Catalog)
local Cases = require(script.Parent.Cases)
local Config = require(script.Parent.Config)

type Skin = Catalog.Skin

export type PoolEntry = { skin: Skin, price: number }
export type WearEntry = { code: string, probability: number }

local Economy = {}

function Economy.roundPc(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.floor((value + 2.220446049250313e-16) * 100 + 0.5) / 100
end
local roundPc = Economy.roundPc

-- FNV-1a over UTF-16 code units, identical to stableHash() in the browser.
local function stableHash(value: string): number
	local hash = 2166136261
	for _, codepoint in utf8.codes(value) do
		local unit = codepoint
		if codepoint > 0xFFFF then
			unit = 0xD800 + bit32.rshift(codepoint - 0x10000, 10)
		end
		hash = bit32.bxor(hash, unit)
		-- Math.imul(hash, 16777619) without losing precision in doubles.
		local low = hash * 0x0193
		local high = (hash * 0x0100) % 4294967296 * 65536
		hash = (low + high) % 4294967296
	end
	return hash
end
Economy.stableHash = stableHash

local function lowerHasAny(text: string, parts: { string }): boolean
	for _, part in parts do
		if string.find(text, part, 1, true) then
			return true
		end
	end
	return false
end

local DOPPLER = { "doppler", "sapphire", "ruby", "emerald", "black pearl" }
local FADE = { "fade" }
local LORE = { "lore", "slaughter", "crimson web", "tiger tooth" }
local POPULAR = { "printstream", "vulcan", "asiimov", "neo-noir", "kill confirmed", "fuel injector", "the empress", "case hardened" }
local KNIFE_HINTS = { "knife", "karambit", "bayonet", "talon", "falchion", "navaja", "daggers" }
local GLOVE_HINTS = { "gloves", "wraps", "hand wraps", "hydra gloves", "sport gloves", "specialist gloves" }
local GLOVE_PREMIUM = { "pandora", "vice", "spearmint", "hedge maze", "superconductor" }
local KNIFE_TYPES = {
	{ "butterfly", 1.7 }, { "karambit", 1.55 }, { "m9", 1.45 }, { "talon", 1.3 },
	{ "bayonet", 1.15 }, { "falchion", 0.8 }, { "gut", 0.72 },
}

local function startsWithAny(text: string, prefixes: { string }): boolean
	for _, prefix in prefixes do
		if string.sub(text, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local priceCache: { [string]: number } = {}

function Economy.catalogPrice(skin: { name: string, category: string?, weapon: string?, rarity: string? }, wear: string?): number
	local wearCode = if wear and Config.STABLE_WEAR_MULTIPLIERS[wear] then wear else "FT"
	local name = skin.name ~= "" and skin.name or "CS2 Skin"
	local category = skin.category or ""
	local weapon = skin.weapon or ""
	local rarity = skin.rarity or "Consumer Grade"
	local cacheKey = `{name}|{category}|{weapon}|{rarity}|{wearCode}`
	local cached = priceCache[cacheKey]
	if cached then
		return cached
	end

	local lowerName = string.lower(name)
	local inferredKnife = string.find(name, "^★") ~= nil or lowerHasAny(lowerName, KNIFE_HINTS)
	local inferredGloves = lowerHasAny(lowerName, GLOVE_HINTS)
	local kind = category ~= "" and category or (inferredGloves and "Gloves" or (inferredKnife and "Knives" or ""))
	local hashFactor = 0.94 + (stableHash(`{name}:v1`) % 13) / 100
	local finish = if lowerHasAny(lowerName, DOPPLER) then 3.2
		elseif lowerHasAny(lowerName, FADE) then 2.25
		elseif lowerHasAny(lowerName, LORE) then 1.65
		elseif lowerHasAny(lowerName, POPULAR) then 1.45
		else 1

	local base = Config.STABLE_ANCHOR_VALUES[name] or 0
	if base == 0 and kind == "Knives" then
		local knifeType = 1
		for _, entry in KNIFE_TYPES do
			if string.find(lowerName, entry[1] :: string, 1, true) then
				knifeType = entry[2] :: number
				break
			end
		end
		base = 260 * knifeType * finish * hashFactor
	elseif base == 0 and kind == "Gloves" then
		local premium = if lowerHasAny(lowerName, GLOVE_PREMIUM) then 2.8 else finish
		base = 180 * premium * hashFactor
	elseif base == 0 then
		local lowerWeapon = string.lower(weapon)
		local weaponFactor = if startsWithAny(lowerWeapon, { "awp", "ak-47", "m4a1-s", "m4a4", "desert eagle" }) then 1.15
			elseif startsWithAny(lowerWeapon, { "usp-s", "glock-18", "five-seven", "p250" }) then 1
			else 0.85
		base = (Config.STABLE_RARITY_VALUES[rarity] or 16) * weaponFactor * finish * hashFactor
	end

	local halves = math.floor(base * Config.STABLE_WEAR_MULTIPLIERS[wearCode] * 2 + 0.5) / 2
	local value = math.max(1, math.min(1_000_000, roundPc(halves)))
	priceCache[cacheKey] = value
	return value
end

local distributionCache: { [Skin]: { WearEntry } } = {}

function Economy.wearDistribution(skin: Skin): { WearEntry }
	local cached = distributionCache[skin]
	if cached then
		return cached
	end
	local declared = {}
	for _, code in skin.wears do
		declared[code] = true
	end
	local allowed = {}
	for _, tier in Config.WEAR_TIERS do
		if #skin.wears == 0 or declared[tier.code] then
			table.insert(allowed, tier.code)
		end
	end
	local total = 0
	for _, code in allowed do
		total += Config.WEAR_DROP_WEIGHTS[code]
	end
	local result = {}
	for _, code in allowed do
		table.insert(result, { code = code, probability = Config.WEAR_DROP_WEIGHTS[code] / total })
	end
	distributionCache[skin] = result
	return result
end

function Economy.preferredWear(skin: Skin): string
	local distribution = Economy.wearDistribution(skin)
	for _, entry in distribution do
		if entry.code == "FT" then
			return "FT"
		end
	end
	return distribution[1].code
end

function Economy.rollWear(skin: Skin, roll: number): string
	local distribution = Economy.wearDistribution(skin)
	for _, entry in distribution do
		if roll < entry.probability then
			return entry.code
		end
		roll -= entry.probability
	end
	return distribution[#distribution].code
end

function Economy.expectedWearValue(skin: Skin): number
	local sum = 0
	for _, entry in Economy.wearDistribution(skin) do
		sum += Economy.catalogPrice(skin, entry.code) * entry.probability
	end
	return sum
end

function Economy.wearPriceRange(skin: Skin): (number, number)
	local low, high = math.huge, 0
	for _, entry in Economy.wearDistribution(skin) do
		local price = Economy.catalogPrice(skin, entry.code)
		low = math.min(low, price)
		high = math.max(high, price)
	end
	return low, high
end

-- Case pools ---------------------------------------------------------------

local poolCache: { [string]: { PoolEntry } } = {}

local function sortByName(list: { Skin })
	table.sort(list, function(a, b)
		if a.name == b.name then
			return a.index < b.index
		end
		return a.name < b.name
	end)
end

function Economy.casePool(caseId: string): { PoolEntry }
	local key = caseId
	local filter
	if caseId == Cases.FREE_ID then
		filter = Cases.freeFilter
	else
		local config = Cases.resolve(caseId)
		if not config then
			return {}
		end
		key = config.id
		filter = config.filter
	end
	local cached = poolCache[key]
	if cached then
		return cached
	end
	local pool = Economy.buildPool(Economy.samplePool(Economy.candidates(filter), Config.CASE_POOL_SAMPLE))
	poolCache[key] = pool
	return pool
end

-- Catalogue skins matching a filter, by name and then by their usual
-- (FT-preferred) price, as the web pool builder orders them.
function Economy.candidates(filter: (Skin) -> boolean): { Skin }
	local candidates = {}
	for _, skin in Catalog.skins do
		if filter(skin) then
			table.insert(candidates, skin)
		end
	end
	sortByName(candidates)
	local order = {}
	local preferredPrice = {}
	for position, skin in candidates do
		order[skin] = position
		preferredPrice[skin] = Economy.catalogPrice(skin, Economy.preferredWear(skin))
	end
	table.sort(candidates, function(a, b)
		if preferredPrice[a] == preferredPrice[b] then
			return order[a] < order[b]
		end
		return preferredPrice[a] < preferredPrice[b]
	end)
	return candidates
end

-- sampleByPrice: spread up to `limit` entries evenly across the price range.
function Economy.samplePool(candidates: { Skin }, limit: number): { Skin }
	if #candidates <= limit then
		return candidates
	end
	local sampled = {}
	for index = 0, limit - 1 do
		local position = math.floor(index * (#candidates - 1) / (limit - 1) + 0.5)
		table.insert(sampled, candidates[position + 1])
	end
	return sampled
end

-- Odds are priced from all exteriors; the pool is ordered dearest first.
function Economy.buildPool(sampled: { Skin }): { PoolEntry }
	local pool: { PoolEntry } = {}
	for position, skin in sampled do
		pool[position] = { skin = skin, price = Economy.expectedWearValue(skin) }
	end
	local sampledOrder = {}
	for position, entry in pool do
		sampledOrder[entry] = position
	end
	table.sort(pool, function(a, b)
		if a.price == b.price then
			return sampledOrder[a] < sampledOrder[b]
		end
		return a.price > b.price
	end)
	return pool
end

-- 58% clear loss, 25% close loss, 12% around break-even, 3.5% profit,
-- 1% premium and 0.5% jackpot (before unavailable-tier rollover).
local TIER_WEIGHTS = { 58, 25, 12, 3.5, 1, 0.5 }

local function tierFor(price: number, cost: number): number
	local ratio = math.max(0, price) / cost
	if ratio <= 0.45 then
		return 1
	elseif ratio <= 0.85 then
		return 2
	elseif ratio <= 1.5 then
		return 3
	elseif ratio <= 3 then
		return 4
	elseif ratio <= 7 then
		return 5
	end
	return 6
end

-- Returns chances in percent, aligned with the pool order. Case Battle
-- passes its own band weights.
function Economy.dropChances(pool: { PoolEntry }, cost: number, tierWeights: { number }?): { number }
	local chances = table.create(#pool, 0)
	if #pool == 0 or cost <= 0 then
		return chances
	end
	local buckets: { { number } } = {}
	for index = 1, #TIER_WEIGHTS do
		buckets[index] = {}
	end
	for index, entry in pool do
		table.insert(buckets[tierFor(entry.price, cost)], index)
	end
	local weights = table.clone(tierWeights or TIER_WEIGHTS)
	for index, bucket in buckets do
		if #bucket > 0 then
			continue
		end
		local target = -1
		for nextIndex = index + 1, #buckets do
			if #buckets[nextIndex] > 0 then
				target = nextIndex
				break
			end
		end
		if target < 0 then
			for previous = index - 1, 1, -1 do
				if #buckets[previous] > 0 then
					target = previous
					break
				end
			end
		end
		if target > 0 then
			weights[target] += weights[index]
			weights[index] = 0
		end
	end
	local active = 0
	for _, weight in weights do
		active += weight
	end
	if active <= 0 then
		return chances
	end
	for index, bucket in buckets do
		if #bucket == 0 then
			continue
		end
		local raw, rawSum = {}, 0
		for position, poolIndex in bucket do
			raw[position] = 1 / math.max(1, pool[poolIndex].price) ^ 0.22
			rawSum += raw[position]
		end
		for position, poolIndex in bucket do
			chances[poolIndex] = (weights[index] / active) * (raw[position] / rawSum) * 100
		end
	end
	return chances
end

local function expectedValue(pool: { PoolEntry }, cost: number): number
	local chances = Economy.dropChances(pool, cost)
	local sum = 0
	for index, entry in pool do
		sum += entry.price * chances[index] / 100
	end
	return sum
end

-- Prices a pool near an 88% return (never above 90%) and keeps its cheapest
-- entry meaningfully below the price, so every paid case can lose.
function Economy.solveCost(pool: { PoolEntry }): number
	local values = {}
	for _, entry in pool do
		if entry.price > 0 then
			table.insert(values, entry.price)
		end
	end
	table.sort(values)
	if #values < 8 then
		return 0
	end

	local minimumRiskPrice = roundPc(values[1] / Config.CASE_MIN_LOSS_PRICE_RATIO + 0.01)
	local cost = math.max(0.25, roundPc(values[math.floor((#values - 1) * 0.5) + 1] * 0.7))
	for _ = 1, 36 do
		local target = math.max(minimumRiskPrice, 0.25, roundPc(expectedValue(pool, cost) / Config.CASE_TARGET_RETURN_RATE))
		if math.abs(target - cost) < 0.01 then
			cost = target
			break
		end
		cost = roundPc(cost * 0.25 + target * 0.75)
	end
	cost = math.max(cost, minimumRiskPrice)
	for _ = 1, 16 do
		local value = expectedValue(pool, cost)
		if value / cost <= Config.CASE_MAX_RETURN_RATE then
			break
		end
		cost = math.max(minimumRiskPrice, roundPc(math.max(cost + 0.01, value / Config.CASE_MAX_RETURN_RATE)))
	end
	return roundPc(cost)
end

local costCache: { [string]: number } = {}

function Economy.caseCost(caseId: string): number
	if caseId == Cases.FREE_ID then
		return 0
	end
	local config = Cases.resolve(caseId)
	if not config then
		return 0
	end
	local cached = costCache[config.id]
	if cached then
		return cached
	end
	local cost = Economy.solveCost(Economy.casePool(config.id))
	costCache[config.id] = cost
	return cost
end

local chanceCache: { [string]: { number } } = {}

function Economy.caseChances(caseId: string): { number }
	local config = Cases.resolve(caseId)
	if not config then
		return {}
	end
	local cached = chanceCache[config.id]
	if cached then
		return cached
	end
	local result = Economy.dropChances(Economy.casePool(config.id), Economy.caseCost(config.id))
	chanceCache[config.id] = result
	return result
end

export type CaseMetrics = {
	count: number,
	breakEvenChance: number,
	lossChance: number,
	rareChance: number,
	expectedValue: number,
	returnRate: number,
	maxValue: number,
}

function Economy.caseMetrics(caseId: string): CaseMetrics
	local pool = Economy.casePool(caseId)
	local cost = Economy.caseCost(caseId)
	local metrics = { count = #pool, breakEvenChance = 0, lossChance = 0, rareChance = 0, expectedValue = 0, returnRate = 0, maxValue = 0 }
	if cost <= 0 then
		return metrics
	end
	local chances = Economy.caseChances(caseId)
	for index, entry in pool do
		for _, wear in Economy.wearDistribution(entry.skin) do
			local price = Economy.catalogPrice(entry.skin, wear.code)
			local variantChance = chances[index] * wear.probability
			metrics.expectedValue += price * variantChance / 100
			if price >= cost then
				metrics.breakEvenChance += variantChance
			end
			if price >= cost * 3 then
				metrics.rareChance += variantChance
			end
			metrics.maxValue = math.max(metrics.maxValue, price)
		end
	end
	metrics.lossChance = math.max(0, 100 - metrics.breakEvenChance)
	metrics.returnRate = metrics.expectedValue / cost
	return metrics
end

-- Picks a pool entry for a roll in [0, 1).
function Economy.pickCaseSkin(caseId: string, roll: number): Skin?
	if caseId == Cases.FREE_ID then
		local pool = Economy.casePool(Cases.FREE_ID)
		if #pool == 0 then
			return nil
		end
		-- Free drops stay inside the lowest fixed catalogue tier.
		local available = {}
		for _, entry in pool do
			if entry.price <= 6 then
				table.insert(available, entry)
			end
		end
		if #available == 0 then
			available = pool
		end
		local tiers = { {}, {}, {} }
		for _, entry in available do
			local tier = if entry.price <= 4.5 then 1 elseif entry.price <= 5.5 then 2 else 3
			table.insert(tiers[tier], entry)
		end
		local weights = { 75, 22, 3 }
		local total = 0
		for index, tier in tiers do
			if #tier > 0 then
				total += weights[index]
			end
		end
		local value = roll * total
		for index, tier in tiers do
			if #tier == 0 then
				continue
			end
			if value < weights[index] then
				local itemIndex = math.min(#tier, math.floor(value / weights[index] * #tier) + 1)
				return tier[itemIndex].skin
			end
			value -= weights[index]
		end
		return available[1].skin
	end

	local pool = Economy.casePool(caseId)
	if #pool == 0 then
		return nil
	end
	local chances = Economy.caseChances(caseId)
	local total = 0
	for _, chance in chances do
		total += chance
	end
	local value = roll * total
	for index, entry in pool do
		if value < chances[index] then
			return entry.skin
		end
		value -= chances[index]
	end
	return pool[#pool].skin
end

-- Every skin × exterior the catalogue can produce, cheapest first. Upgrade
-- targets and contract results are both drawn from this list.
export type Variant = { skin: Skin, wear: string, price: number }

local variantCache: { Variant }? = nil

function Economy.variants(): { Variant }
	if variantCache then
		return variantCache
	end
	local list: { Variant } = {}
	for _, skin in Catalog.skins do
		for _, entry in Economy.wearDistribution(skin) do
			table.insert(list, { skin = skin, wear = entry.code, price = Economy.catalogPrice(skin, entry.code) })
		end
	end
	table.sort(list, function(a, b)
		if a.price == b.price then
			if a.skin.index == b.skin.index then
				return a.wear < b.wear
			end
			return a.skin.index < b.skin.index
		end
		return a.price < b.price
	end)
	variantCache = list
	return list
end

-- Index of the first variant priced strictly above `value`.
local function firstAbove(list: { Variant }, value: number): number
	local low, high = 1, #list + 1
	while low < high do
		local middle = (low + high) // 2
		if list[middle].price > value then
			high = middle
		else
			low = middle + 1
		end
	end
	return low
end
Economy.firstVariantAbove = firstAbove

function Economy.isVariant(skin: Skin, wear: string): boolean
	for _, entry in Economy.wearDistribution(skin) do
		if entry.code == wear then
			return true
		end
	end
	return false
end

function Economy.upgradeChance(inputValue: number, targetValue: number): number
	if inputValue <= 0 or targetValue <= 0 or targetValue <= inputValue then
		return 0
	end
	local base = 100 * (inputValue / targetValue) * Config.UPGRADE_RETURN_RATE
	return math.min(Config.CHANCE_MAX, math.max(Config.CHANCE_MIN, base))
end

-- Closest variant to inputValue × multiplier that is still dearer than the input.
function Economy.suggestTarget(inputValue: number, multiplier: number): Variant?
	local list = Economy.variants()
	local start = firstAbove(list, inputValue)
	if start > #list then
		return nil
	end
	local wanted = inputValue * multiplier
	local position = math.max(start, firstAbove(list, wanted))
	local best: Variant? = nil
	for _, index in { position - 1, position } do
		local candidate = list[index]
		if index >= start and candidate and (not best or math.abs(candidate.price - wanted) < math.abs(best.price - wanted)) then
			best = candidate
		end
	end
	return best
end

function Economy.contractPools(total: number): ({ Variant }, { Variant })
	local lower, higher = {}, {}
	if total <= 0 then
		return lower, higher
	end
	local lowerMin = roundPc(total * Config.CONTRACT_RETURN_MIN)
	local lowerMax = roundPc(total * Config.CONTRACT_LOSS_MAX)
	local higherMin = roundPc(total * Config.CONTRACT_PROFIT_MIN)
	local higherMax = roundPc(total * Config.CONTRACT_RETURN_MAX)
	local list = Economy.variants()
	for index = firstAbove(list, lowerMin - 0.005), #list do
		local variant = list[index]
		if variant.price > higherMax then
			break
		end
		if variant.price >= lowerMin and variant.price <= lowerMax and variant.price < total then
			table.insert(lower, variant)
		end
		if variant.price >= higherMin and variant.price <= higherMax and variant.price > total then
			table.insert(higher, variant)
		end
	end
	return lower, higher
end

function Economy.sellPrice(price: number): number
	return roundPc(price * Config.SELL_RATE)
end

function Economy.level(xp: number): number
	return math.floor(math.max(0, xp) / Config.PLAYER_LEVEL_XP) + 1
end

function Economy.rank(level: number): string
	local title = Config.PLAYER_RANKS[1].title
	for _, rank in Config.PLAYER_RANKS do
		if level >= rank.min then
			title = rank.title
		end
	end
	return title
end

function Economy.formatPc(value: number): string
	local rounded = roundPc(value)
	local whole = math.floor(rounded)
	local cents = math.floor((rounded - whole) * 100 + 0.5)
	local digits = tostring(whole):reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
	return `{digits}.{string.format("%02d", cents)} {Config.CURRENCY}`
end

function Economy.formatChance(value: number): string
	return if value < 0.1 then string.format("%.3f%%", value) else string.format("%.2f%%", value)
end

return Economy
