--!strict
-- Case Battle rooms for this server, ported from src/case-battle.mjs.
-- 2–4 seats, 1–50 cases; the room starts 5 s after the last seat fills and
-- reveals one case every 4 s. Every drop is drawn at fill time from a seed
-- whose SHA-256 is published first; the highest total takes every drop and a
-- tie is settled only among the leaders. Unfilled rooms close after 12 min.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BattleCatalog = require(Shared.BattleCatalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Sha256 = require(Shared.Sha256)
local Profiles = require(script.Parent.Profiles)
local Rewards = require(script.Parent.Rewards)

type Profile = Profiles.Profile
type Drop = BattleCatalog.Drop

type Seat = { seatId: string, userId: number, name: string }
type Room = {
	id: string,
	createdAt: number,
	capacity: number,
	cases: { string },
	cost: number,
	players: { Seat },
	status: string,
	seed: string,
	seedHash: string,
	drops: { [string]: { Drop } },
	winnerSeatId: string,
	tieSeatIds: { string },
	startAt: number,
	finishAt: number,
	settledAt: number,
	lastRevealed: number,
}

export type Deps = {
	push: (Player) -> (),
	broadcast: ({ any }) -> (),
}

local MAX_ACTIVE_ROOMS = 30
local SETTLED_KEEP = 90

local Battles = {}

local rooms: { [string]: Room } = {}
local order: { string } = {}
local userRoom: { [number]: string } = {}
local deps: Deps
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function newSeed(): string
	local bytes = table.create(32)
	for index = 1, 32 do
		bytes[index] = string.format("%02x", rng:NextInteger(0, 255))
	end
	return table.concat(bytes)
end

local function revealed(room: Room, at: number): number
	if room.status == "settled" then
		return #room.cases
	elseif room.status ~= "running" then
		return 0
	end
	return math.clamp(math.floor((at - room.startAt) / BattleCatalog.ROUND), 0, #room.cases)
end

local function view(room: Room, at: number)
	local shown = revealed(room, at)
	local settled = room.status == "settled"
	local players = {}
	for _, seat in room.players do
		local drops = {}
		local total = 0
		for index = 1, shown do
			local drop = room.drops[seat.seatId][index]
			drops[index] = drop
			total += drop.price
		end
		table.insert(players, { seatId = seat.seatId, userId = seat.userId, name = seat.name, drops = drops, total = Economy.roundPc(total) })
	end
	local status = room.status
	if status == "running" and at < room.startAt then
		status = "countdown"
	end
	return {
		id = room.id,
		capacity = room.capacity,
		cost = room.cost,
		cases = room.cases,
		createdAt = room.createdAt,
		expiresAt = room.createdAt + BattleCatalog.WAIT,
		status = status,
		revealed = shown,
		startAt = room.startAt,
		finishAt = room.finishAt,
		seedHash = room.seedHash,
		seed = if settled then room.seed else "",
		winnerSeatId = if settled then room.winnerSeatId else "",
		tieSeatIds = if settled then room.tieSeatIds else {},
		players = players,
	}
end

function Battles.views(): { any }
	local at = now()
	local list = {}
	for _, id in order do
		local room = rooms[id]
		if room and room.status ~= "cancelled" then
			table.insert(list, view(room, at))
		end
	end
	return list
end

local function broadcast()
	deps.broadcast(Battles.views())
end

local function removeRoom(room: Room)
	rooms[room.id] = nil
	local index = table.find(order, room.id)
	if index then
		table.remove(order, index)
	end
	for _, seat in room.players do
		if userRoom[seat.userId] == room.id then
			userRoom[seat.userId] = nil
		end
	end
end

local function onlineProfile(userId: number): (Player?, Profile?)
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return nil, nil
	end
	return player, Profiles.get(player)
end

local function refundSeat(room: Room, seat: Seat)
	local player, profile = onlineProfile(seat.userId)
	if player and profile then
		profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + room.cost))
		Profiles.markDirty(player)
		deps.push(player)
	else
		-- Open rooms drop a seat when its player leaves the server, so this
		-- only happens if a refund races a disconnect.
		warn("[PotuzhnoDrop] Battle refund for an offline player:", seat.userId, room.id)
	end
	if userRoom[seat.userId] == room.id then
		userRoom[seat.userId] = nil
	end
end

local function cancel(room: Room)
	room.status = "cancelled"
	for _, seat in room.players do
		refundSeat(room, seat)
	end
	removeRoom(room)
end

local function draw(room: Room)
	local maxCents = -1
	for _, seat in room.players do
		local drops = BattleCatalog.drawSeat(room.seed, room.id, seat.seatId, room.cases)
		room.drops[seat.seatId] = drops
		local total = 0
		for _, drop in drops do
			total += drop.price
		end
		maxCents = math.max(maxCents, math.round(Economy.roundPc(total) * 100))
	end
	local tied = {}
	for _, seat in room.players do
		local total = 0
		for _, drop in room.drops[seat.seatId] do
			total += drop.price
		end
		if math.round(Economy.roundPc(total) * 100) == maxCents then
			table.insert(tied, seat.seatId)
		end
	end
	room.tieSeatIds = tied
	room.winnerSeatId = tied[math.floor(BattleCatalog.tieRoll(room.seed, room.id) * #tied) + 1]
	room.startAt = now() + BattleCatalog.COUNTDOWN
	room.finishAt = room.startAt + #room.cases * BattleCatalog.ROUND
	room.status = "running"
	room.lastRevealed = 0
end

local function settle(room: Room)
	if room.status ~= "running" then
		return
	end
	room.status = "settled"
	room.settledAt = now()
	local winnerName = ""
	local allDrops: { Drop } = {}
	for _, seat in room.players do
		if seat.seatId == room.winnerSeatId then
			winnerName = seat.name
		end
		for _, drop in room.drops[seat.seatId] do
			table.insert(allDrops, drop)
		end
	end
	local prize = 0
	for _, drop in allDrops do
		prize += drop.price
	end
	local xp = #room.cases * BattleCatalog.XP_PER_CASE
	for _, seat in room.players do
		local win = seat.seatId == room.winnerSeatId
		local record = {
			id = room.id,
			at = os.time(),
			win = win,
			cost = room.cost,
			rounds = #room.cases,
			total = if win then Economy.roundPc(prize) else 0,
			winner = winnerName,
		}
		local items = {}
		if win then
			for _, drop in allDrops do
				table.insert(items, { skin = drop.skin, wear = drop.wear })
			end
		end
		Rewards.deliver(seat.userId, { kind = "battle", id = room.id, items = items, xp = xp, record = record })
		if userRoom[seat.userId] == room.id then
			userRoom[seat.userId] = nil
		end
	end
end

local function validateCases(value: any): ({ string }?, number)
	if type(value) ~= "table" or #value < 1 or #value > BattleCatalog.MAX_CASES then
		return nil, 0
	end
	local list, cost = {}, 0
	for _, id in value do
		local battleCase = type(id) == "string" and BattleCatalog.get(id)
		if not battleCase then
			return nil, 0
		end
		table.insert(list, id)
		cost += battleCase.cost
	end
	return list, Economy.roundPc(cost)
end

local function charge(player: Player, profile: Profile, room: Room, maxRewards: number): string?
	if userRoom[player.UserId] then
		return "Спочатку заверши поточний Case Battle."
	end
	if #profile.inventory + maxRewards > Config.MAX_INVENTORY then
		return "Звільни місце в інвентарі перед боєм."
	end
	if math.round(profile.balance * 100) < math.round(room.cost * 100) then
		return "Недостатньо монет для участі."
	end
	profile.balance = Economy.roundPc(profile.balance - room.cost)
	Profiles.markDirty(player)
	userRoom[player.UserId] = room.id
	table.insert(room.players, { seatId = HttpService:GenerateGUID(false):lower(), userId = player.UserId, name = player.DisplayName })
	return nil
end

local function seatOf(room: Room, userId: number): (Seat?, number?)
	for index, seat in room.players do
		if seat.userId == userId then
			return seat, index
		end
	end
	return nil, nil
end

function Battles.create(player: Player, profile: Profile, payload: any)
	if type(payload) ~= "table" then
		return { ok = false, error = "Некоректний запит." }
	end
	local capacity = payload.capacity
	local cases, cost = validateCases(payload.cases)
	if type(capacity) ~= "number" or capacity % 1 ~= 0 or capacity < BattleCatalog.MIN_PLAYERS or capacity > BattleCatalog.MAX_PLAYERS or not cases then
		return { ok = false, error = "Обери 2–4 гравців і від 1 до 50 кейсів." }
	end
	if math.round((tonumber(payload.expectedCost) or 0) * 100) ~= math.round(cost * 100) then
		return { ok = false, error = "Ціна набору змінилася. Перевір кошик ще раз." }
	end
	local active = 0
	for _, room in rooms do
		if room.status == "open" or room.status == "running" then
			active += 1
		end
	end
	if active >= MAX_ACTIVE_ROOMS then
		return { ok = false, error = "Усі кімнати зайняті. Приєднайся до наявної." }
	end
	local seed = newSeed()
	local room: Room = {
		id = HttpService:GenerateGUID(false):lower(),
		createdAt = now(),
		capacity = capacity,
		cases = cases,
		cost = cost,
		players = {},
		status = "open",
		seed = seed,
		seedHash = Sha256.hex(seed),
		drops = {},
		winnerSeatId = "",
		tieSeatIds = {},
		startAt = 0,
		finishAt = 0,
		settledAt = 0,
		lastRevealed = 0,
	}
	local err = charge(player, profile, room, capacity * #cases)
	if err then
		return { ok = false, error = err }
	end
	rooms[room.id] = room
	table.insert(order, 1, room.id)
	broadcast()
	return { ok = true, roomId = room.id }
end

function Battles.join(player: Player, profile: Profile, payload: any)
	local room = type(payload) == "table" and type(payload.roomId) == "string" and rooms[payload.roomId]
	if not room or room.status ~= "open" or now() >= room.createdAt + BattleCatalog.WAIT or #room.players >= room.capacity then
		return { ok = false, error = "Кімната вже заповнена або закрита." }
	end
	if math.round((tonumber(payload.expectedCost) or 0) * 100) ~= math.round(room.cost * 100) then
		return { ok = false, error = "Перевір актуальну ціну кімнати." }
	end
	local err = charge(player, profile, room, room.capacity * #room.cases)
	if err then
		return { ok = false, error = err }
	end
	if #room.players == room.capacity then
		draw(room)
	end
	broadcast()
	return { ok = true, roomId = room.id }
end

function Battles.leave(player: Player, _profile: Profile?)
	local roomId = userRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if not room then
		return { ok = false, error = "Ти не береш участі в бою." }
	end
	if room.status ~= "open" then
		return { ok = false, error = "Бій уже почався — участь не можна скасувати." }
	end
	local seat, index = seatOf(room, player.UserId)
	if seat and index then
		table.remove(room.players, index)
		refundSeat(room, seat)
	end
	if #room.players == 0 then
		room.status = "cancelled"
		removeRoom(room)
	end
	broadcast()
	return { ok = true }
end

function Battles.currentRoom(userId: number): string?
	return userRoom[userId]
end

-- Must run before the profile is released, so an open seat is refunded.
function Battles.playerRemoving(player: Player)
	local roomId = userRoom[player.UserId]
	local room = roomId and rooms[roomId]
	if room and room.status == "open" then
		Battles.leave(player, Profiles.get(player))
	end
end

function Battles.shutdown()
	for _, room in table.clone(rooms) do
		if room.status == "open" then
			cancel(room)
		elseif room.status == "running" then
			-- Results are already drawn; deliver them before profiles save.
			settle(room)
		end
	end
end

function Battles.init(dependencies: Deps)
	deps = dependencies
	task.spawn(function()
		while true do
			task.wait(0.25)
			local at = now()
			local changed = false
			for _, room in table.clone(rooms) do
				if room.status == "open" and at >= room.createdAt + BattleCatalog.WAIT then
					cancel(room)
					changed = true
				elseif room.status == "running" then
					local shown = revealed(room, at)
					-- Unrevealed drops never leave the server; push each new case.
					if shown ~= room.lastRevealed then
						room.lastRevealed = shown
						changed = true
					end
					if at >= room.finishAt then
						settle(room)
						changed = true
					end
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

return Battles
