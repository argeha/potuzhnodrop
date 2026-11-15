--!strict
-- Royale, ported from the worker's live rooms and the web "VS bots" mode.
-- Live: rooms for 2–8 players on this server, each staking 1–10 skins; the
-- winner is drawn when the last seat fills (weight = stake value, at least
-- 1) and revealed after a 5 s countdown; the winner takes every skin.
-- Unfilled rooms close after 12 minutes and return the stakes.
-- Bots: three bots stake catalogue variants sized to the player's stake; the
-- player sees their loadouts before committing.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Profiles = require(script.Parent.Profiles)
local Rewards = require(script.Parent.Rewards)

type Profile = Profiles.Profile
type Item = Profiles.Item

type Stake = { skin: string, wear: string, price: number }
type Seat = { seatId: string, userId: number, name: string, items: { Item }, stakes: { Stake }, total: number }
type Room = {
	id: string,
	capacity: number,
	createdAt: number,
	hostSeatId: string,
	status: string,
	startAt: number,
	settledAt: number,
	winnerSeatId: string,
	seats: { Seat },
}
type BotPreview = { key: string, bots: { { name: string, stakes: { Stake }, total: number } }, at: number }

export type Deps = {
	itemPrice: (Item) -> number,
	push: (Player) -> (),
	broadcast: ({ any }) -> (),
}

local MAX_ACTIVE_ROOMS = 30
local SETTLED_KEEP = 60
local PREVIEW_TTL = 10 * 60

local Royale = {}

local rooms: { [string]: Room } = {}
local order: { string } = {}
local userRoom: { [number]: string } = {}
local previews: { [Player]: BotPreview } = {}
local deps: Deps
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function stakesOf(items: { Item }): ({ Stake }, number)
	local stakes, total = {}, 0
	for _, item in items do
		local price = deps.itemPrice(item)
		table.insert(stakes, { skin = item.skin, wear = item.wear, price = price })
		total += price
	end
	return stakes, Economy.roundPc(total)
end

-- Weighted draw by stake value (each participant counts at least 1).
local function pickWinner(totals: { number }): number
	local sum = 0
	for _, total in totals do
		sum += math.max(1, total)
	end
	local cursor = rng:NextNumber() * sum
	for index, total in totals do
		cursor -= math.max(1, total)
		if cursor <= 0 then
			return index
		end
	end
	return #totals
end

-- Takes 1–10 distinct owned items out of the inventory.
local function takeItems(profile: Profile, ids: any): ({ Item }?, string?)
	if type(ids) ~= "table" or #ids < 1 or #ids > Config.ROYALE_MAX_SKINS then
		return nil, `Обери від 1 до {Config.ROYALE_MAX_SKINS} віртуальних скінів.`
	end
	local wanted, count = {}, 0
	for _, id in ids do
		if type(id) ~= "string" or wanted[id] then
			return nil, "Потрібні різні предмети інвентарю."
		end
		wanted[id] = true
		count += 1
	end
	local taken, kept = {}, {}
	for _, item in profile.inventory do
		if wanted[item.id] and not item.bound and deps.itemPrice(item) > 0 then
			table.insert(taken, item)
		else
			table.insert(kept, item)
		end
	end
	if #taken ~= count then
		return nil, "Деяких скінів уже немає в інвентарі."
	end
	profile.inventory = kept
	return taken, nil
end

local function giveBack(userId: number, items: { Item })
	local player = Players:GetPlayerByUserId(userId)
	local profile = player and Profiles.get(player)
	if player and profile then
		for _, item in items do
			table.insert(profile.inventory, item)
		end
		Profiles.markDirty(player)
		deps.push(player)
	else
		warn("[PotuzhnoDrop] Royale stake return for an offline player:", userId)
	end
end

-- Live rooms -------------------------------------------------------------

local function view(room: Room, at: number)
	local revealed = room.status == "settled"
	local seats = {}
	for _, seat in room.seats do
		table.insert(seats, { seatId = seat.seatId, userId = seat.userId, name = seat.name, stakes = seat.stakes, total = seat.total })
	end
	local status = room.status
	return {
		id = room.id,
		capacity = room.capacity,
		hostSeatId = room.hostSeatId,
		createdAt = room.createdAt,
		expiresAt = room.createdAt + Config.ROYALE_WAIT,
		status = status,
		startAt = room.startAt,
		settledAt = room.settledAt,
		-- Withheld until the draw is revealed, so the wheel cannot spoil it.
		winnerSeatId = if revealed then room.winnerSeatId else "",
		seats = seats,
		serverNow = at,
	}
end

function Royale.views(): { any }
	local at = now()
	local list = {}
	for _, id in order do
		local room = rooms[id]
		if room then
			table.insert(list, view(room, at))
		end
	end
	return list
end

local function broadcast()
	deps.broadcast(Royale.views())
end

local function removeRoom(room: Room)
	rooms[room.id] = nil
	local index = table.find(order, room.id)
	if index then
		table.remove(order, index)
	end
	for _, seat in room.seats do
		if userRoom[seat.userId] == room.id then
			userRoom[seat.userId] = nil
		end
	end
end

local function cancel(room: Room)
	for _, seat in room.seats do
		giveBack(seat.userId, seat.items)
	end
	removeRoom(room)
end

local function settle(room: Room)
	room.status = "settled"
	room.settledAt = now()
	local winner = room.seats[1]
	for _, seat in room.seats do
		if seat.seatId == room.winnerSeatId then
			winner = seat
		end
	end
	local bank, pot = {}, 0
	for _, seat in room.seats do
		for _, stake in seat.stakes do
			table.insert(bank, { skin = stake.skin, wear = stake.wear })
			pot += stake.price
		end
	end
	for _, seat in room.seats do
		local win = seat.seatId == winner.seatId
		Rewards.deliver(seat.userId, {
			kind = "royale",
			id = room.id,
			items = if win then bank else {},
			xp = if win then Config.XP_ROYALE_WIN else Config.XP_ROYALE_LOSS,
			record = {
				id = room.id,
				at = os.time(),
				win = win,
				cost = seat.total,
				rounds = #room.seats,
				total = if win then Economy.roundPc(pot) else 0,
				winner = winner.name,
			},
		})
		if userRoom[seat.userId] == room.id then
			userRoom[seat.userId] = nil
		end
	end
end

local function seatFor(player: Player, profile: Profile, ids: any): (Seat?, string?)
	if userRoom[player.UserId] then
		return nil, "Спочатку заверши участь у поточному раунді."
	end
	local items, err = takeItems(profile, ids)
	if not items then
		return nil, err
	end
	local stakes, total = stakesOf(items)
	Profiles.markDirty(player)
	return {
		seatId = HttpService:GenerateGUID(false):lower(),
		userId = player.UserId,
		name = player.DisplayName,
		items = items,
		stakes = stakes,
		total = total,
	}, nil
end

local function fill(room: Room)
	if #room.seats < room.capacity then
		return
	end
	local totals = {}
	for index, seat in room.seats do
		totals[index] = seat.total
	end
	room.winnerSeatId = room.seats[pickWinner(totals)].seatId
	room.status = "countdown"
	room.startAt = now() + Config.ROYALE_COUNTDOWN
end

function Royale.create(player: Player, profile: Profile, payload: any)
	local capacity = type(payload) == "table" and payload.capacity
	if type(capacity) ~= "number" or capacity % 1 ~= 0 or capacity < Config.ROYALE_MIN_PLAYERS or capacity > Config.ROYALE_MAX_PLAYERS then
		return { ok = false, error = "Кімната має вміщувати від 2 до 8 гравців." }
	end
	local active = 0
	for _ in rooms do
		active += 1
	end
	if active >= MAX_ACTIVE_ROOMS then
		return { ok = false, error = "Усі кімнати зайняті. Приєднайся до наявної." }
	end
	local seat, err = seatFor(player, profile, payload.ids)
	if not seat then
		return { ok = false, error = err }
	end
	local room: Room = {
		id = HttpService:GenerateGUID(false):lower(),
		capacity = capacity,
		createdAt = now(),
		hostSeatId = seat.seatId,
		status = "open",
		startAt = 0,
		settledAt = 0,
		winnerSeatId = "",
		seats = { seat },
	}
	rooms[room.id] = room
	table.insert(order, 1, room.id)
	userRoom[player.UserId] = room.id
	broadcast()
	return { ok = true, roomId = room.id }
end

function Royale.join(player: Player, profile: Profile, payload: any)
	local room = type(payload) == "table" and type(payload.roomId) == "string" and rooms[payload.roomId]
	if not room or room.status ~= "open" or #room.seats >= room.capacity then
		return { ok = false, error = "Кімната вже заповнена або закрита. Обери іншу." }
	end
	local seat, err = seatFor(player, profile, payload.ids)
	if not seat then
		return { ok = false, error = err }
	end
	table.insert(room.seats, seat)
	userRoom[player.UserId] = room.id
	fill(room)
	broadcast()
	return { ok = true, roomId = room.id }
end

function Royale.leave(player: Player)
	local roomId = userRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if not room then
		return { ok = false, error = "Ти не береш участі в раунді." }
	end
	if room.status ~= "open" then
		return { ok = false, error = "Раунд уже почався — участь не можна скасувати." }
	end
	for index, seat in room.seats do
		if seat.userId == player.UserId then
			table.remove(room.seats, index)
			giveBack(seat.userId, seat.items)
			break
		end
	end
	userRoom[player.UserId] = nil
	if #room.seats == 0 then
		removeRoom(room)
	else
		local hostStayed = false
		for _, seat in room.seats do
			if seat.seatId == room.hostSeatId then
				hostStayed = true
			end
		end
		if not hostStayed then
			-- The host left: the room passes to the earliest remaining player.
			room.hostSeatId = room.seats[1].seatId
		end
	end
	broadcast()
	return { ok = true }
end

-- Bots ---------------------------------------------------------------------

-- Closest catalogue variants to `wanted` by log-distance, as on the web: one
-- of the ten best fits that this round has not used yet.
local function pickVariant(wanted: number, used: { [string]: boolean }): Economy.Variant?
	local list = Economy.variants()
	local desired = math.max(1, wanted)
	local start = Economy.firstVariantAbove(list, desired)
	local fits = {}
	local low, high = start - 1, start
	local function distance(variant: Economy.Variant): number
		return math.abs(math.log((math.max(1, variant.price) + 10) / (desired + 10)))
	end
	while #fits < 10 and (low >= 1 or high <= #list) do
		local lowVariant, highVariant = list[low], list[high]
		local takeLow = lowVariant ~= nil and (highVariant == nil or distance(lowVariant) <= distance(highVariant))
		local candidate = if takeLow then lowVariant else highVariant
		if takeLow then
			low -= 1
		else
			high += 1
		end
		if candidate and not used[candidate.skin.id] then
			table.insert(fits, candidate)
		end
	end
	if #fits == 0 then
		return list[math.clamp(start, 1, #list)]
	end
	return fits[rng:NextInteger(1, #fits)]
end

local function buildBots(playerTotal: number, playerCount: number)
	local reference = math.max(20, playerTotal)
	local count = math.max(1, math.min(Config.ROYALE_MAX_SKINS, playerCount))
	-- Each player skin unlocks one skin per bot; the bots' stakes grow less
	-- than the player's, so a fuller stack improves the player's odds.
	local boost = math.min(0.4, math.max(0, count - 1) * 0.045)
	local used = {}
	local bots = {}
	for index, factor in { 0.58, 0.84, 1.12 } do
		local remaining = math.max(count, math.round(reference * factor * (1 - boost)))
		local stakes, total = {}, 0
		for slot = 1, count do
			local variant = pickVariant(remaining / (count - slot + 1), used)
			if not variant then
				break
			end
			used[variant.skin.id] = true
			table.insert(stakes, { skin = variant.skin.id, wear = variant.wear, price = variant.price })
			total += variant.price
			remaining = math.max(0, remaining - variant.price)
		end
		table.insert(bots, { name = Config.ROYALE_BOT_NAMES[index], stakes = stakes, total = Economy.roundPc(total) })
	end
	return bots
end

local function idsKey(ids: any): string?
	if type(ids) ~= "table" or #ids < 1 or #ids > Config.ROYALE_MAX_SKINS then
		return nil
	end
	local copy = {}
	for _, id in ids do
		if type(id) ~= "string" then
			return nil
		end
		table.insert(copy, id)
	end
	table.sort(copy)
	return table.concat(copy, ",")
end

function Royale.botsPreview(player: Player, profile: Profile, payload: any)
	local ids = type(payload) == "table" and payload.ids
	local key = idsKey(ids)
	if not key then
		return { ok = false, error = `Обери від 1 до {Config.ROYALE_MAX_SKINS} віртуальних скінів.` }
	end
	local owned = {}
	for _, item in profile.inventory do
		owned[item.id] = item
	end
	local total = 0
	for _, id in ids do
		local item = owned[id]
		if not item then
			return { ok = false, error = "Деяких скінів уже немає в інвентарі." }
		end
		total += deps.itemPrice(item)
	end
	local preview = { key = key, bots = buildBots(total, #ids), at = os.time() }
	previews[player] = preview
	return { ok = true, bots = preview.bots }
end

function Royale.botsStart(player: Player, profile: Profile, payload: any)
	local ids = type(payload) == "table" and payload.ids
	local key = idsKey(ids)
	local preview = previews[player]
	if not key or not preview or preview.key ~= key or os.time() - preview.at > PREVIEW_TTL then
		return { ok = false, error = "Склад раунду змінився. Перевір суперників ще раз." }
	end
	if userRoom[player.UserId] then
		return { ok = false, error = "Спочатку заверши участь у поточному раунді." }
	end
	local items, err = takeItems(profile, ids)
	if not items then
		return { ok = false, error = err }
	end
	previews[player] = nil
	local stakes, total = stakesOf(items)
	local participants = { { name = player.DisplayName, stakes = stakes, total = total, isYou = true } }
	for _, bot in preview.bots do
		table.insert(participants, { name = bot.name, stakes = bot.stakes, total = bot.total, isYou = false })
	end
	local totals = {}
	for index, participant in participants do
		totals[index] = participant.total
	end
	local winnerIndex = pickWinner(totals)
	local win = winnerIndex == 1
	local bank, pot = {}, 0
	for _, participant in participants do
		for _, stake in participant.stakes do
			table.insert(bank, { skin = stake.skin, wear = stake.wear })
			pot += stake.price
		end
	end
	local id = HttpService:GenerateGUID(false):lower()
	Rewards.deliver(player.UserId, {
		kind = "royale",
		id = id,
		items = if win then bank else {},
		xp = if win then Config.XP_ROYALE_WIN else Config.XP_ROYALE_LOSS,
		record = {
			id = id,
			at = os.time(),
			win = win,
			cost = total,
			rounds = #participants,
			total = if win then Economy.roundPc(pot) else 0,
			winner = participants[winnerIndex].name,
		},
	})
	return { ok = true, participants = participants, winnerIndex = winnerIndex, pot = Economy.roundPc(pot) }
end

-- Lifecycle ------------------------------------------------------------------

function Royale.currentRoom(userId: number): string?
	return userRoom[userId]
end

-- Must run before the profile is released, so an open seat gets its skins back.
function Royale.playerRemoving(player: Player)
	previews[player] = nil
	local roomId = userRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if room and room.status == "open" then
		Royale.leave(player)
	end
end

function Royale.shutdown()
	for _, room in table.clone(rooms) do
		if room.status == "open" then
			cancel(room)
		elseif room.status == "countdown" then
			-- The winner is already drawn; deliver before profiles save.
			settle(room)
		end
	end
end

function Royale.init(dependencies: Deps)
	deps = dependencies
	task.spawn(function()
		while true do
			task.wait(0.25)
			local at = now()
			local changed = false
			for _, room in table.clone(rooms) do
				if room.status == "open" and at >= room.createdAt + Config.ROYALE_WAIT then
					cancel(room)
					changed = true
				elseif room.status == "countdown" and at >= room.startAt then
					settle(room)
					changed = true
				elseif room.status == "settled" and at >= room.settledAt + SETTLED_KEEP then
					removeRoom(room)
					changed = true
				end
			end
			if changed then
				broadcast()
			end
		end
	end)
end

return Royale
