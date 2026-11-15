--!strict
-- Duels, ported from the web "Battle" page: one skin each, a 50/50 coin.
-- A player lists a skin in this server's showcase; anyone can accept with a
-- skin worth 0.65–1.45× of it. The coin is thrown 5 s after acceptance and
-- the winner keeps their skin and takes the other. Without a human
-- opponent the player can duel a bot staking a catalogue variant in the
-- same value range.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Profiles = require(script.Parent.Profiles)
local Rewards = require(script.Parent.Rewards)

type Profile = Profiles.Profile
type Item = Profiles.Item
type Stake = { skin: string, wear: string, price: number }
type Side = { userId: number, name: string, item: Item, stake: Stake }
type Listing = {
	id: string,
	owner: Side,
	challenger: Side?,
	createdAt: number,
	status: string,
	startAt: number,
	settledAt: number,
	ownerWins: boolean,
}

export type Deps = {
	itemPrice: (Item) -> number,
	push: (Player) -> (),
	broadcast: ({ any }) -> (),
}

local MAX_LISTINGS = 60
local SETTLED_KEEP = 45

local Duels = {}

local listings: { [string]: Listing } = {}
local order: { string } = {}
local userListing: { [number]: string } = {}
local botPreviews: { [Player]: { itemId: string, name: string, stake: Stake } } = {}
local deps: Deps
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function stakeOf(item: Item): Stake
	return { skin = item.skin, wear = item.wear, price = deps.itemPrice(item) }
end

local function takeItem(profile: Profile, id: any): Item?
	if type(id) ~= "string" then
		return nil
	end
	for index, item in profile.inventory do
		if item.id == id and not item.bound and deps.itemPrice(item) > 0 then
			table.remove(profile.inventory, index)
			return item
		end
	end
	return nil
end

local function findItem(profile: Profile, id: any): Item?
	for _, item in profile.inventory do
		if item.id == id and not item.bound then
			return item
		end
	end
	return nil
end

local function compatible(listed: number, candidate: number): boolean
	if listed <= 0 or candidate <= 0 then
		return false
	end
	local ratio = candidate / listed
	return ratio >= Config.DUEL_MIN_RATIO and ratio <= Config.DUEL_MAX_RATIO
end

local function giveBack(side: Side)
	local player = game:GetService("Players"):GetPlayerByUserId(side.userId)
	local profile = player and Profiles.get(player)
	if player and profile then
		table.insert(profile.inventory, side.item)
		Profiles.markDirty(player)
		deps.push(player)
	end
end

local function view(listing: Listing)
	local challenger = listing.challenger
	local settled = listing.status == "settled"
	return {
		id = listing.id,
		status = listing.status,
		createdAt = listing.createdAt,
		expiresAt = listing.createdAt + Config.DUEL_LISTING_TTL,
		startAt = listing.startAt,
		owner = { userId = listing.owner.userId, name = listing.owner.name, stake = listing.owner.stake },
		challenger = if challenger then { userId = challenger.userId, name = challenger.name, stake = challenger.stake } else nil,
		-- Hidden until the coin lands.
		winnerUserId = if settled and challenger then (if listing.ownerWins then listing.owner.userId else challenger.userId) else 0,
	}
end

function Duels.views(): { any }
	local list = {}
	for _, id in order do
		local listing = listings[id]
		if listing then
			table.insert(list, view(listing))
		end
	end
	return list
end

local function broadcast()
	deps.broadcast(Duels.views())
end

local function removeListing(listing: Listing)
	listings[listing.id] = nil
	local index = table.find(order, listing.id)
	if index then
		table.remove(order, index)
	end
	for _, side in { listing.owner, listing.challenger } do
		if side and userListing[side.userId] == listing.id then
			userListing[side.userId] = nil
		end
	end
end

local function deliver(userId: number, id: string, win: boolean, own: Stake, other: Stake, opponent: string)
	Rewards.deliver(userId, {
		kind = "duel",
		id = id,
		items = if win then { { skin = own.skin, wear = own.wear }, { skin = other.skin, wear = other.wear } } else {},
		xp = if win then Config.XP_DUEL_WIN else Config.XP_DUEL_LOSS,
		record = {
			id = id,
			at = os.time(),
			win = win,
			cost = own.price,
			rounds = 1,
			total = if win then Economy.roundPc(own.price + other.price) else 0,
			winner = if win then "" else opponent,
		},
	})
end

local function settle(listing: Listing)
	local challenger = listing.challenger :: Side
	listing.status = "settled"
	listing.settledAt = now()
	local owner = listing.owner
	deliver(owner.userId, listing.id, listing.ownerWins, owner.stake, challenger.stake, challenger.name)
	deliver(challenger.userId, listing.id, not listing.ownerWins, challenger.stake, owner.stake, owner.name)
	userListing[owner.userId] = nil
	userListing[challenger.userId] = nil
end

function Duels.create(player: Player, profile: Profile, payload: any)
	if userListing[player.UserId] then
		return { ok = false, error = "У тебе вже є відкритий бій." }
	end
	if #order >= MAX_LISTINGS then
		return { ok = false, error = "Вітрина заповнена. Прийми один із наявних боїв." }
	end
	local item = takeItem(profile, type(payload) == "table" and payload.itemId)
	if not item then
		return { ok = false, error = "Обраного скіна вже немає в інвентарі." }
	end
	Profiles.markDirty(player)
	local listing: Listing = {
		id = HttpService:GenerateGUID(false):lower(),
		owner = { userId = player.UserId, name = player.DisplayName, item = item, stake = stakeOf(item) },
		challenger = nil,
		createdAt = now(),
		status = "open",
		startAt = 0,
		settledAt = 0,
		ownerWins = false,
	}
	listings[listing.id] = listing
	table.insert(order, 1, listing.id)
	userListing[player.UserId] = listing.id
	broadcast()
	return { ok = true, listingId = listing.id }
end

function Duels.cancel(player: Player)
	local id = userListing[player.UserId]
	local listing = id and listings[id]
	if not listing or listing.status ~= "open" or listing.owner.userId ~= player.UserId then
		return { ok = false, error = "Немає відкритого бою для скасування." }
	end
	giveBack(listing.owner)
	removeListing(listing)
	broadcast()
	return { ok = true }
end

function Duels.accept(player: Player, profile: Profile, payload: any)
	if type(payload) ~= "table" then
		return { ok = false, error = "Некоректний запит." }
	end
	local listing = type(payload.listingId) == "string" and listings[payload.listingId]
	if not listing or listing.status ~= "open" or now() >= listing.createdAt + Config.DUEL_LISTING_TTL then
		return { ok = false, error = "Цей бій уже недоступний." }
	end
	if listing.owner.userId == player.UserId or userListing[player.UserId] then
		return { ok = false, error = "Спочатку заверши свій поточний бій." }
	end
	local candidate = findItem(profile, payload.itemId)
	if not candidate or not compatible(listing.owner.stake.price, deps.itemPrice(candidate)) then
		return { ok = false, error = "Потрібен предмет вартістю 65–145% від ставки суперника." }
	end
	local item = takeItem(profile, payload.itemId) :: Item
	Profiles.markDirty(player)
	listing.challenger = { userId = player.UserId, name = player.DisplayName, item = item, stake = stakeOf(item) }
	listing.status = "matched"
	listing.startAt = now() + Config.DUEL_COUNTDOWN
	listing.ownerWins = rng:NextNumber() < 0.5
	userListing[player.UserId] = listing.id
	broadcast()
	return { ok = true, listingId = listing.id }
end

-- Bots -----------------------------------------------------------------------

local function pickBot(price: number): Stake?
	local list = Economy.variants()
	local low, high = price * Config.DUEL_MIN_RATIO, price * Config.DUEL_MAX_RATIO
	local first = Economy.firstVariantAbove(list, low - 0.005)
	local last = Economy.firstVariantAbove(list, high) - 1
	local variant = if last >= first then list[rng:NextInteger(first, last)] else list[rng:NextInteger(1, #list)]
	if not variant then
		return nil
	end
	return { skin = variant.skin.id, wear = variant.wear, price = variant.price }
end

function Duels.botPreview(player: Player, profile: Profile, payload: any)
	local item = findItem(profile, type(payload) == "table" and payload.itemId)
	if not item then
		return { ok = false, error = "Спочатку обери свій предмет." }
	end
	local stake = pickBot(deps.itemPrice(item))
	if not stake then
		return { ok = false, error = "Немає предмета для бота." }
	end
	local preview = { itemId = item.id, name = Config.DUEL_BOT_NAMES[rng:NextInteger(1, #Config.DUEL_BOT_NAMES)], stake = stake }
	botPreviews[player] = preview
	return { ok = true, bot = { name = preview.name, stake = stake } }
end

function Duels.botStart(player: Player, profile: Profile, payload: any)
	local preview = botPreviews[player]
	local itemId = type(payload) == "table" and payload.itemId
	if not preview or preview.itemId ~= itemId then
		return { ok = false, error = "Суперник змінився. Перевір бій ще раз." }
	end
	if userListing[player.UserId] then
		return { ok = false, error = "Спочатку заверши свій поточний бій." }
	end
	local item = takeItem(profile, itemId)
	if not item then
		return { ok = false, error = "Обраного скіна вже немає в інвентарі." }
	end
	botPreviews[player] = nil
	local own = stakeOf(item)
	local win = rng:NextNumber() < 0.5
	deliver(player.UserId, HttpService:GenerateGUID(false):lower(), win, own, preview.stake, preview.name)
	return { ok = true, win = win, bot = { name = preview.name, stake = preview.stake }, own = own }
end

-- Lifecycle ------------------------------------------------------------------

function Duels.currentListing(userId: number): string?
	return userListing[userId]
end

-- Must run before the profile is released, so an open listing is returned.
function Duels.playerRemoving(player: Player)
	botPreviews[player] = nil
	local id = userListing[player.UserId]
	local listing = id and listings[id]
	if listing and listing.status == "open" and listing.owner.userId == player.UserId then
		Duels.cancel(player)
	end
end

function Duels.shutdown()
	for _, listing in table.clone(listings) do
		if listing.status == "open" then
			giveBack(listing.owner)
			removeListing(listing)
		elseif listing.status == "matched" then
			settle(listing)
		end
	end
end

function Duels.init(dependencies: Deps)
	deps = dependencies
	task.spawn(function()
		while true do
			task.wait(0.25)
			local at = now()
			local changed = false
			for _, listing in table.clone(listings) do
				if listing.status == "open" and at >= listing.createdAt + Config.DUEL_LISTING_TTL then
					giveBack(listing.owner)
					removeListing(listing)
					changed = true
				elseif listing.status == "matched" and at >= listing.startAt then
					settle(listing)
					changed = true
				elseif listing.status == "settled" and at >= listing.settledAt + SETTLED_KEEP then
					removeListing(listing)
					changed = true
				end
			end
			if changed then
				broadcast()
			end
		end
	end)
end

return Duels
