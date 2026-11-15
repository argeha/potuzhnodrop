--!strict
-- Server authority for the economy: every roll, price and balance change
-- happens here. The client only asks and renders the answer.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BattleCatalog = require(Shared.BattleCatalog)
local Catalog = require(Shared.Catalog)
local Cases = require(Shared.Cases)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Profiles = require(script.Parent.Profiles)
local Battles = require(script.Parent.Battles)
local Rewards = require(script.Parent.Rewards)
local Royale = require(script.Parent.Royale)
local Duels = require(script.Parent.Duels)
local Progress = require(script.Parent.Progress)
local Leaderboard = require(script.Parent.Leaderboard)
local Events = require(script.Parent.Events)
local Feed = require(script.Parent.Feed)
local Rocket = require(script.Parent.Rocket)
local Shop = require(script.Parent.Shop)

type Profile = Profiles.Profile
type Item = Profiles.Item

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local request = Instance.new("RemoteFunction")
request.Name = "Request"
request.Parent = remotes
local profileChanged = Instance.new("RemoteEvent")
profileChanged.Name = "ProfileChanged"
profileChanged.Parent = remotes
local battlesChanged = Instance.new("RemoteEvent")
battlesChanged.Name = "BattlesChanged"
battlesChanged.Parent = remotes
local royaleChanged = Instance.new("RemoteEvent")
royaleChanged.Name = "RoyaleChanged"
royaleChanged.Parent = remotes
local duelsChanged = Instance.new("RemoteEvent")
duelsChanged.Name = "DuelsChanged"
duelsChanged.Parent = remotes
local notifyEvent = Instance.new("RemoteEvent")
notifyEvent.Name = "Notify"
notifyEvent.Parent = remotes
-- Target Arena hits skip the per-player action lock, so rapid shots are not dropped.
local arenaHit = Instance.new("RemoteFunction")
arenaHit.Name = "ArenaHit"
arenaHit.Parent = remotes
local feedEvent = Instance.new("RemoteEvent")
feedEvent.Name = "Feed"
feedEvent.Parent = remotes
local rocketChanged = Instance.new("RemoteEvent")
rocketChanged.Name = "RocketChanged"
rocketChanged.Parent = remotes
remotes.Parent = ReplicatedStorage
Feed.init(feedEvent)

local rng = Random.new()
local busy: { [Player]: boolean } = {}

local function itemPrice(item: Item): number
	local skin = Catalog.byId[item.skin]
	return if skin then Economy.catalogPrice(skin, item.wear) else 0
end

local function publicItem(item: Item)
	return {
		id = item.id,
		skin = item.skin,
		wear = item.wear,
		source = item.source,
		caseId = item.caseId,
		at = item.at,
		price = itemPrice(item),
		bound = item.bound == true,
	}
end

local function snapshot(profile: Profile)
	local inventory = table.create(#profile.inventory)
	for index, item in profile.inventory do
		inventory[index] = publicItem(item)
	end
	return {
		balance = profile.balance,
		xp = profile.xp,
		level = Economy.level(profile.xp),
		inventory = inventory,
		freeCaseAt = profile.freeCaseAt,
		serverTime = os.time(),
		stats = profile.stats,
		battleHistory = profile.battleHistory,
		royaleHistory = profile.royaleHistory,
		duelHistory = profile.duelHistory,
		progress = Progress.public(profile),
		events = Events.public(profile),
		shop = Shop.public(profile),
	}
end

local function push(player: Player)
	local profile = Profiles.get(player)
	if profile then
		profileChanged:FireClient(player, snapshot(profile))
	end
end

local function grant(profile: Profile, skin: Catalog.Skin, wear: string, source: string, caseId: string?, bound: boolean?): Item
	local item: Item = {
		id = `{profile.nextItemId}-{string.sub(HttpService:GenerateGUID(false), 1, 8)}`,
		skin = skin.id,
		wear = wear,
		source = source,
		caseId = caseId,
		at = os.time(),
		bound = bound or nil,
	}
	profile.nextItemId += 1
	table.insert(profile.inventory, item)
	local price = itemPrice(item)
	profile.stats.bestDrop = math.max(profile.stats.bestDrop, price)
	profile.stats.totalWon = Economy.roundPc(profile.stats.totalWon + price)
	return item
end

local function rollCase(profile: Profile, caseId: string, source: string): Item?
	local skin = Economy.pickCaseSkin(caseId, rng:NextNumber())
	if not skin then
		return nil
	end
	return grant(profile, skin, Economy.rollWear(skin, rng:NextNumber()), source, caseId)
end

local actions: { [string]: (Player, Profile, any) -> any } = {}

function actions.state(_player, profile)
	return { ok = true, profile = snapshot(profile) }
end

function actions.openCase(player, profile, payload)
	local caseId = type(payload) == "table" and payload.caseId
	local count = type(payload) == "table" and tonumber(payload.count) or 1
	if type(caseId) ~= "string" or not Cases.resolve(caseId) then
		return { ok = false, error = "Невідомий кейс." }
	end
	count = math.clamp(math.floor(count or 1), 1, Config.CASE_MAX_MULTIPLIER)
	local cost = Economy.caseCost(caseId)
	if cost <= 0 then
		return { ok = false, error = "Кейс тимчасово недоступний." }
	end
	if #profile.inventory + count > Config.MAX_INVENTORY then
		return { ok = false, error = "Інвентар заповнений. Продай частину предметів." }
	end
	-- A case ticket pays for one opening instead of PC.
	local useTickets = type(payload) == "table" and payload.useTicket == true
	local total = Economy.roundPc(cost * count)
	if useTickets then
		if not Progress.spendTickets(profile, count) then
			return { ok = false, error = "Недостатньо квитків." }
		end
	elseif profile.balance + 1e-9 < total then
		return { ok = false, error = `Для цього кейсу бракує {Economy.formatPc(total - profile.balance)}` }
	else
		profile.balance = Economy.roundPc(profile.balance - total)
	end
	local items, prices = {}, {}
	local best: Item? = nil
	for _ = 1, count do
		local item = rollCase(profile, caseId, "case")
		if item then
			table.insert(items, publicItem(item))
			table.insert(prices, itemPrice(item))
			if not best or itemPrice(item) > itemPrice(best) then
				best = item
			end
		end
	end
	if best then
		Feed.push(player, best.skin, best.wear, itemPrice(best), "case")
	end
	-- Never charge for a roll that produced nothing.
	if useTickets then
		Progress.state(profile).tickets += count - #items
	else
		profile.balance = Economy.roundPc(profile.balance + Economy.roundPc(cost * (count - #items)))
	end
	profile.stats.casesOpened += #items
	Progress.addXp(profile, Config.XP_PER_CASE * #items)
	Progress.event(player, profile, "case", { count = #items, prices = prices })
	Events.awardWinter(profile, "case", #items)
	local wonValue = 0
	for _, price in prices do
		wonValue += price
	end
	local config = Cases.resolve(caseId)
	Progress.recordRound(profile, {
		mode = "case",
		win = wonValue >= cost * #items,
		title = `{if config then config.name else caseId} ×{#items}`,
		input = if useTickets then 0 else Economy.roundPc(cost * #items),
		value = Economy.roundPc(wonValue),
	})
	Profiles.markDirty(player)
	return { ok = true, items = items, profile = snapshot(profile) }
end

function actions.openFree(player, profile)
	local now = os.time()
	if now < profile.freeCaseAt + Config.FREE_CASE_COOLDOWN then
		return { ok = false, error = "Безкоштовний кейс ще перезаряджається." }
	end
	if #profile.inventory >= Config.MAX_INVENTORY then
		return { ok = false, error = "Інвентар заповнений. Продай частину предметів." }
	end
	local item = rollCase(profile, Cases.FREE_ID, "free")
	if not item then
		return { ok = false, error = "Кейс тимчасово недоступний." }
	end
	profile.freeCaseAt = now
	profile.stats.casesOpened += 1
	Progress.addXp(profile, Config.XP_PER_CASE)
	Progress.event(player, profile, "case", { count = 1, free = true, prices = { itemPrice(item) } })
	Profiles.markDirty(player)
	return { ok = true, items = { publicItem(item) }, profile = snapshot(profile) }
end

local function sellWhere(player: Player, profile: Profile, shouldSell: (Item) -> boolean)
	local kept, payout, sold = {}, 0, 0
	for _, item in profile.inventory do
		if shouldSell(item) then
			payout += Economy.sellPrice(itemPrice(item))
			sold += 1
		else
			table.insert(kept, item)
		end
	end
	if sold == 0 then
		return { ok = false, error = "Немає предметів для продажу." }
	end
	payout = Economy.roundPc(payout)
	profile.inventory = kept
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + payout))
	profile.stats.totalSold = Economy.roundPc(profile.stats.totalSold + payout)
	Progress.event(player, profile, "sell", { count = sold, value = payout })
	Profiles.markDirty(player)
	return { ok = true, sold = sold, payout = payout, profile = snapshot(profile) }
end

function actions.sell(player, profile, payload)
	local ids = type(payload) == "table" and payload.ids
	if type(ids) ~= "table" then
		return { ok = false, error = "Некоректний запит." }
	end
	local wanted = {}
	local count = 0
	for _, id in ids do
		if type(id) == "string" and count < Config.MAX_INVENTORY then
			wanted[id] = true
			count += 1
		end
	end
	return sellWhere(player, profile, function(item)
		return wanted[item.id] == true
	end)
end

function actions.sellAll(player, profile)
	return sellWhere(player, profile, function()
		return true
	end)
end

function actions.sellDuplicates(player, profile)
	local seen = {}
	return sellWhere(player, profile, function(item)
		local duplicateKey = `{item.skin}:{item.wear}`
		if seen[duplicateKey] then
			return true
		end
		seen[duplicateKey] = true
		return false
	end)
end

-- Resolves a list of distinct owned item ids; nil plus an error otherwise.
local function ownedItems(profile: Profile, ids: any, minCount: number, maxCount: number): ({ Item }?, string?)
	if type(ids) ~= "table" or #ids < minCount or #ids > maxCount then
		return nil, "Некоректний набір предметів."
	end
	local byId = {}
	for _, item in profile.inventory do
		byId[item.id] = item
	end
	local seen, items = {}, {}
	for _, id in ids do
		if type(id) ~= "string" or seen[id] then
			return nil, "Потрібні різні предмети інвентарю."
		end
		seen[id] = true
		local item = byId[id]
		if not item or itemPrice(item) <= 0 then
			return nil, "Деяких предметів уже немає в інвентарі."
		end
		if item.bound then
			return nil, "Захищені або колекційні предмети не можуть бути внеском."
		end
		table.insert(items, item)
	end
	return items, nil
end

local function removeItems(profile: Profile, items: { Item })
	local remove = {}
	for _, item in items do
		remove[item] = true
	end
	local kept = {}
	for _, item in profile.inventory do
		if not remove[item] then
			table.insert(kept, item)
		end
	end
	profile.inventory = kept
end

function actions.upgrade(player, profile, payload)
	if type(payload) ~= "table" then
		return { ok = false, error = "Некоректний запит." }
	end
	local mode = payload.mode
	local target = type(payload.targetSkin) == "string" and Catalog.byId[payload.targetSkin]
	local targetWear = payload.targetWear
	if not target or type(targetWear) ~= "string" or not Economy.isVariant(target, targetWear) then
		return { ok = false, error = "Обери ціль." }
	end

	local inputs: { Item } = {}
	local stake = 0
	local inputValue = 0
	if mode == "balance" then
		stake = Economy.roundPc(tonumber(payload.stake) or 0)
		if stake <= 0 then
			return { ok = false, error = "Вкажи суму внеску." }
		end
		if stake > profile.balance + 1e-9 then
			return { ok = false, error = "Недостатньо кредитів." }
		end
		inputValue = stake
	elseif mode == "skin" or mode == "multi" then
		local minCount = if mode == "skin" then 1 else Config.MULTI_INPUT_MIN
		local maxCount = if mode == "skin" then 1 else Config.MULTI_INPUT_MAX
		local items, err = ownedItems(profile, payload.ids, minCount, maxCount)
		if not items then
			return { ok = false, error = err }
		end
		inputs = items
		for _, item in items do
			inputValue += itemPrice(item)
		end
	else
		return { ok = false, error = "Невідомий режим внеску." }
	end

	local targetValue = Economy.catalogPrice(target, targetWear)
	if targetValue <= inputValue then
		return { ok = false, error = `Ціль має бути дорожчою за {Economy.formatPc(inputValue)}` }
	end
	if #profile.inventory - #inputs + 1 > Config.MAX_INVENTORY then
		return { ok = false, error = "Інвентар заповнений. Продай частину предметів." }
	end

	local chance = Economy.upgradeChance(inputValue, targetValue)
	local roll = rng:NextNumber() * 100
	local win = roll <= chance

	-- Inputs are spent whatever the outcome.
	profile.balance = Economy.roundPc(profile.balance - stake)
	removeItems(profile, inputs)
	local stats = profile.stats
	stats.rounds += 1
	local won = nil
	if win then
		won = publicItem(grant(profile, target, targetWear, "upgrade", nil))
		Feed.push(player, target.id, targetWear, targetValue, "upgrade")
		stats.wins += 1
		stats.currentStreak += 1
		stats.bestStreak = math.max(stats.bestStreak, stats.currentStreak)
		stats.bestValue = math.max(stats.bestValue, targetValue)
	else
		stats.currentStreak = 0
	end
	Progress.addXp(profile, Config.XP_PER_ROUND + (if win then Config.XP_WIN_BONUS else 0))
	Progress.event(player, profile, "round", { win = win, value = targetValue, name = target.name, mode = mode })
	Progress.recordRound(profile, {
		mode = "upgrade",
		win = win,
		title = `{Catalog.displayName(target)} · {targetWear}`,
		input = Economy.roundPc(inputValue),
		value = targetValue,
		chance = chance,
	})
	Profiles.markDirty(player)
	return {
		ok = true,
		win = win,
		roll = roll,
		chance = chance,
		inputValue = inputValue,
		targetValue = targetValue,
		balanceDelta = -stake,
		item = won,
		profile = snapshot(profile),
	}
end

function actions.contract(player, profile, payload)
	local items, err = ownedItems(profile, type(payload) == "table" and payload.ids, Config.CONTRACT_SIZE, Config.CONTRACT_SIZE)
	if not items then
		return { ok = false, error = err }
	end
	local total = 0
	for _, item in items do
		total += itemPrice(item)
	end
	local lower, higher = Economy.contractPools(total)
	-- Never silently turn a missing profitable branch into a guaranteed loss.
	if #lower == 0 or #higher == 0 then
		return { ok = false, error = "Для цієї суми немає обох діапазонів результату. Зміни внесок — предмети не витрачено." }
	end
	local profit = rng:NextNumber() < Config.CONTRACT_PROFIT_CHANCE
	local branch = if profit then higher else lower
	local pick = branch[math.min(#branch, math.floor(rng:NextNumber() * #branch) + 1)]

	removeItems(profile, items)
	local item = publicItem(grant(profile, pick.skin, pick.wear, "contract", nil))
	Feed.push(player, pick.skin.id, pick.wear, pick.price, "contract")
	profile.stats.contracts += 1
	Progress.addXp(profile, Config.XP_CONTRACT)
	Progress.event(player, profile, "contract")
	Progress.recordRound(profile, {
		mode = "contract",
		win = profit,
		title = `{Catalog.displayName(pick.skin)} · {pick.wear}`,
		input = Economy.roundPc(total),
		value = pick.price,
	})
	Profiles.markDirty(player)
	return { ok = true, item = item, inputValue = Economy.roundPc(total), profit = profit, profile = snapshot(profile) }
end

local function withProfile(result: any, profile: Profile)
	if type(result) == "table" and result.ok then
		result.profile = snapshot(profile)
	end
	return result
end

function actions.battleList()
	return { ok = true, rooms = Battles.views() }
end

function actions.battleCreate(player, profile, payload)
	return withProfile(Battles.create(player, profile, payload), profile)
end

function actions.battleJoin(player, profile, payload)
	return withProfile(Battles.join(player, profile, payload), profile)
end

function actions.battleLeave(player, profile)
	return withProfile(Battles.leave(player, profile), profile)
end

Progress.init({
	grant = function(profile, skin, wear, source, bound)
		return grant(profile, skin, wear, source, nil, bound)
	end,
	notify = function(player, text, kind)
		notifyEvent:FireClient(player, text, kind)
	end,
})

-- Progression claims share one shape: { ok, message | error } plus the profile.
local function claim(handler: (Player, Profile, any) -> any)
	return function(player: Player, profile: Profile, payload: any)
		local result = handler(player, profile, payload)
		if result.ok then
			Profiles.markDirty(player)
			result.profile = snapshot(profile)
		end
		return result
	end
end

Progress.xpMultiplier = Shop.xpMultiplier
Feed.isVip = Shop.isVip
Shop.init({
	notify = function(player, text, kind)
		notifyEvent:FireClient(player, text, kind)
	end,
	notifyAll = function(text, kind)
		notifyEvent:FireAllClients(text, kind)
	end,
	push = push,
})

actions.giftClaim = claim(function(player, profile, payload)
	return Shop.claimGift(player, profile, type(payload) == "table" and payload.index)
end)

function actions.setLang(player, profile, payload)
	local lang = type(payload) == "table" and payload.lang
	if lang ~= "en" and lang ~= "uk" and lang ~= "es" then
		return { ok = false, error = "Невідома дія." }
	end
	Progress.state(profile).lang = lang
	Profiles.markDirty(player)
	return { ok = true }
end

function actions.ping()
	return { ok = true }
end

actions.taskClaim = claim(function(player, profile, payload)
	return Progress.claimTask(player, profile, type(payload) == "table" and payload.id, false)
end)
actions.weeklyClaim = claim(function(player, profile, payload)
	return Progress.claimTask(player, profile, type(payload) == "table" and payload.id, true)
end)
actions.calendarClaim = claim(Progress.claimCalendar)
actions.powerRunClaim = claim(Progress.claimPowerRun)
actions.levelReward = claim(Progress.claimLevelReward)
actions.prestige = claim(Progress.prestige)
actions.collectionClaim = claim(function(player, profile, payload)
	return Progress.claimCollection(player, profile, type(payload) == "table" and payload.id)
end)
actions.caseTrophyClaim = claim(function(player, profile, payload)
	return Progress.claimCaseTrophy(player, profile, type(payload) == "table" and payload.caseId)
end)
actions.passBuy = claim(Progress.buyPass)
actions.passClaim = claim(function(player, profile, payload)
	return Progress.claimPass(player, profile, type(payload) == "table" and payload.lane, type(payload) == "table" and payload.tier)
end)
actions.setStyle = claim(function(_player, profile, payload)
	return Progress.setStyle(profile, type(payload) == "table" and payload.id)
end)
actions.arenaStart = claim(Events.arenaStart)
actions.arenaFinish = claim(Events.arenaFinish)
actions.routeStart = claim(Events.routeStart)
actions.routeFinish = claim(Events.routeFinish)
actions.signalClaim = claim(function(player, profile, payload)
	return Events.claimSignal(player, profile, type(payload) == "table" and payload.step)
end)
actions.setShowcase = claim(function(_player, profile, payload)
	return Events.setShowcase(profile, type(payload) == "table" and payload.ids)
end)
actions.setCosmetic = claim(function(_player, profile, payload)
	return Events.setCosmetic(profile, type(payload) == "table" and payload.id)
end)

function actions.rocketState()
	return { ok = true, round = Rocket.view() }
end

function actions.rocketJoin(player, profile, payload)
	return withProfile(Rocket.join(player, profile, payload), profile)
end

function actions.rocketCash(player, profile, payload)
	return withProfile(Rocket.cash(player, profile, payload), profile)
end

Rocket.init({
	push = push,
	broadcast = function(view)
		rocketChanged:FireAllClients(view)
	end,
})

arenaHit.OnServerInvoke = function(player: Player, sessionId: any, index: any)
	return Events.arenaHit(player, sessionId, index)
end

function actions.leaderboard(player, profile)
	Leaderboard.update(player, profile, true)
	return { ok = true, rows = Leaderboard.top() }
end

-- "Це лише симулятор" notice, acknowledged once per profile.
actions.ack = claim(function(_player, profile)
	Progress.state(profile).ack = true
	return { ok = true }
end)

-- Starter tasks: catalogue, inventory and odds views.
actions.visit = claim(function(player, profile, payload)
	Progress.event(player, profile, "view", { field = type(payload) == "table" and payload.field })
	return { ok = true }
end)

Rewards.init({
	grant = function(profile, skin, wear, source)
		return grant(profile, skin, wear, source, nil)
	end,
	push = push,
})

Battles.init({
	push = push,
	broadcast = function(rooms)
		battlesChanged:FireAllClients(rooms)
	end,
})

function actions.royaleList()
	return { ok = true, rooms = Royale.views() }
end

function actions.royaleCreate(player, profile, payload)
	return withProfile(Royale.create(player, profile, payload), profile)
end

function actions.royaleJoin(player, profile, payload)
	return withProfile(Royale.join(player, profile, payload), profile)
end

function actions.royaleLeave(player, profile)
	return withProfile(Royale.leave(player), profile)
end

function actions.royaleBotsPreview(player, profile, payload)
	return Royale.botsPreview(player, profile, payload)
end

function actions.royaleBotsStart(player, profile, payload)
	return withProfile(Royale.botsStart(player, profile, payload), profile)
end

Royale.init({
	itemPrice = itemPrice,
	push = push,
	broadcast = function(rooms)
		royaleChanged:FireAllClients(rooms)
	end,
})

function actions.duelList()
	return { ok = true, listings = Duels.views() }
end

function actions.duelCreate(player, profile, payload)
	return withProfile(Duels.create(player, profile, payload), profile)
end

function actions.duelCancel(player, profile)
	return withProfile(Duels.cancel(player), profile)
end

function actions.duelAccept(player, profile, payload)
	return withProfile(Duels.accept(player, profile, payload), profile)
end

function actions.duelBotPreview(player, profile, payload)
	return Duels.botPreview(player, profile, payload)
end

function actions.duelBotStart(player, profile, payload)
	return withProfile(Duels.botStart(player, profile, payload), profile)
end

Duels.init({
	itemPrice = itemPrice,
	push = push,
	broadcast = function(list)
		duelsChanged:FireAllClients(list)
	end,
})

request.OnServerInvoke = function(player: Player, action: any, payload: any)
	if type(action) ~= "string" or not actions[action] then
		return { ok = false, error = "Невідома дія." }
	end
	local profile = Profiles.get(player)
	if not profile then
		return { ok = false, error = "Профіль ще завантажується." }
	end
	if busy[player] then
		return { ok = false, error = "Дочекайся завершення попередньої дії." }
	end
	busy[player] = true
	Shop.touch(player)
	local success, result = pcall(actions[action], player, profile, payload)
	busy[player] = nil
	Leaderboard.update(player, profile)
	if not success then
		warn("[PotuzhnoDrop] Action failed:", action, result)
		return { ok = false, error = "Сервер не зміг виконати дію." }
	end
	return result
end

local function onPlayerAdded(player: Player)
	local profile = Profiles.load(player)
	if not player.Parent then
		-- Left while the profile was loading: give the lock back.
		if profile then
			Profiles.release(player)
		end
		return
	end
	if not profile then
		player:Kick("Профіль ще відкритий на іншому сервері або сховище недоступне. Спробуй зайти за хвилину.")
		return
	end
	Rewards.claimPending(player, profile)
	Shop.playerLoaded(player, profile)
	push(player)
	battlesChanged:FireClient(player, Battles.views())
	royaleChanged:FireClient(player, Royale.views())
	duelsChanged:FireClient(player, Duels.views())
	rocketChanged:FireClient(player, Rocket.view())
end

-- Studio only: game.ServerStorage.PotuzhnoSelfTest:Fire() (server command bar)
-- drives every mode with two test players and prints a report.
if game:GetService("RunService"):IsStudio() then
	local trigger = Instance.new("BindableEvent")
	trigger.Name = "PotuzhnoSelfTest"
	trigger.Event:Connect(function()
		require(script.Parent.SelfTest)({ actions = actions, grant = grant })
	end)
	trigger.Parent = game:GetService("ServerStorage")
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	-- Order matters: an open battle seat is refunded into the profile
	-- before that profile is saved and released.
	Battles.playerRemoving(player)
	Royale.playerRemoving(player)
	Duels.playerRemoving(player)
	Events.playerRemoving(player)
	local profile = Profiles.get(player)
	if profile then
		Leaderboard.update(player, profile, true)
	end
	Leaderboard.forget(player)
	Profiles.release(player)
	busy[player] = nil
end)

game:BindToClose(function()
	Battles.shutdown()
	Royale.shutdown()
	Duels.shutdown()
	Rocket.shutdown()
	Profiles.shutdown()
end)

-- Warm the solver so the first open does not pay for it.
task.spawn(function()
	for _, config in Cases.list do
		Economy.caseChances(config.id)
		task.wait()
	end
	Economy.casePool(Cases.FREE_ID)
	Economy.variants()
	BattleCatalog.list()
end)
