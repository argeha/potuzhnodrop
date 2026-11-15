--!strict
-- Client copy of the server profile plus the request helper. The profile is
-- only ever replaced by what the server sends back.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local request = remotes:WaitForChild("Request") :: RemoteFunction
local profileChanged = remotes:WaitForChild("ProfileChanged") :: RemoteEvent

export type PublicItem = { id: string, skin: string, wear: string, source: string, caseId: string?, at: number, price: number, bound: boolean? }
export type Profile = {
	balance: number,
	xp: number,
	level: number,
	inventory: { PublicItem },
	freeCaseAt: number,
	serverTime: number,
	stats: {
		casesOpened: number,
		bestDrop: number,
		totalSold: number,
		totalWon: number,
		rounds: number,
		wins: number,
		currentStreak: number,
		bestStreak: number,
		bestValue: number,
		contracts: number,
		battles: number,
		battleWins: number,
		royale: number,
		royaleWins: number,
		duels: number,
		duelWins: number,
	},
	battleHistory: { any },
	royaleHistory: { any },
	duelHistory: { any },
	-- Progress.public() on the server: tasks, calendar, pass, achievements...
	progress: { [string]: any },
	-- Events.public() on the server: arena, Signal, ICEWIRE, cosmetics, showcase.
	events: { [string]: any },
}

local State = {}
State.profile = nil :: Profile?
-- Server clock minus local clock, for cooldown timers.
State.clockOffset = 0

local changed = Instance.new("BindableEvent")
State.changed = changed.Event

local function apply(profile: Profile)
	State.profile = profile
	State.clockOffset = profile.serverTime - os.time()
	changed:Fire(profile)
end

profileChanged.OnClientEvent:Connect(apply)

-- "Ракетка": the shared round of this server.
State.rocket = nil :: { [string]: any }?
local rocketChangedEvent = Instance.new("BindableEvent")
State.rocketChanged = rocketChangedEvent.Event
local rocketRemote = remotes:WaitForChild("RocketChanged") :: RemoteEvent
rocketRemote.OnClientEvent:Connect(function(view)
	State.rocket = view
	rocketChangedEvent:Fire(view)
end)

-- Community strip: latest notable drops on this server.
export type FeedEntry = { name: string, userId: number, skin: string, wear: string, price: number, kind: string, at: number }
State.feed = {} :: { FeedEntry }
local feedChangedEvent = Instance.new("BindableEvent")
State.feedChanged = feedChangedEvent.Event
local feedRemote = remotes:WaitForChild("Feed") :: RemoteEvent
feedRemote.OnClientEvent:Connect(function(list)
	State.feed = list
	feedChangedEvent:Fire(list)
end)

-- Server-side toasts (achievements and similar).
local notifyRemote = remotes:WaitForChild("Notify") :: RemoteEvent
local notifyEvent = Instance.new("BindableEvent")
State.notified = notifyEvent.Event
notifyRemote.OnClientEvent:Connect(function(text, kind)
	notifyEvent:Fire(text, kind)
end)

-- Case Battle rooms on this server, as last pushed by the server.
export type BattleDrop = { skin: string, wear: string, price: number }
export type BattleSeat = { seatId: string, userId: number, name: string, drops: { BattleDrop }, total: number }
export type BattleRoom = {
	id: string,
	capacity: number,
	cost: number,
	cases: { string },
	createdAt: number,
	expiresAt: number,
	status: string,
	revealed: number,
	startAt: number,
	finishAt: number,
	seedHash: string,
	seed: string,
	winnerSeatId: string,
	tieSeatIds: { string },
	players: { BattleSeat },
}

State.rooms = {} :: { BattleRoom }
local roomsChanged = Instance.new("BindableEvent")
State.roomsChanged = roomsChanged.Event

local battlesChanged = remotes:WaitForChild("BattlesChanged") :: RemoteEvent
battlesChanged.OnClientEvent:Connect(function(rooms)
	State.rooms = rooms
	roomsChanged:Fire(rooms)
end)

-- Royale rooms on this server.
export type RoyaleStake = { skin: string, wear: string, price: number }
export type RoyaleSeat = { seatId: string, userId: number, name: string, stakes: { RoyaleStake }, total: number }
export type RoyaleRoom = {
	id: string,
	capacity: number,
	hostSeatId: string,
	createdAt: number,
	expiresAt: number,
	status: string,
	startAt: number,
	settledAt: number,
	winnerSeatId: string,
	seats: { RoyaleSeat },
}

State.royaleRooms = {} :: { RoyaleRoom }
local royaleRoomsChanged = Instance.new("BindableEvent")
State.royaleRoomsChanged = royaleRoomsChanged.Event

local royaleChanged = remotes:WaitForChild("RoyaleChanged") :: RemoteEvent
royaleChanged.OnClientEvent:Connect(function(rooms)
	State.royaleRooms = rooms
	royaleRoomsChanged:Fire(rooms)
end)

-- Duel showcase on this server.
export type DuelSide = { userId: number, name: string, stake: RoyaleStake }
export type DuelListing = {
	id: string,
	status: string,
	createdAt: number,
	expiresAt: number,
	startAt: number,
	owner: DuelSide,
	challenger: DuelSide?,
	winnerUserId: number,
}

State.duels = {} :: { DuelListing }
local duelsChangedEvent = Instance.new("BindableEvent")
State.duelsChanged = duelsChangedEvent.Event

local duelsChanged = remotes:WaitForChild("DuelsChanged") :: RemoteEvent
duelsChanged.OnClientEvent:Connect(function(list)
	State.duels = list
	duelsChangedEvent:Fire(list)
end)

function State.royaleRoom(id: string): RoyaleRoom?
	for _, room in State.royaleRooms do
		if room.id == id then
			return room
		end
	end
	return nil
end

function State.room(id: string): BattleRoom?
	for _, room in State.rooms do
		if room.id == id then
			return room
		end
	end
	return nil
end

-- Marks a starter-task visit (catalogViews, inventoryViews, oddsViews) once a day.
function State.visit(field: string)
	local profile = State.profile
	local daily = profile and profile.progress and profile.progress.daily
	if daily and (daily[field] or 0) == 0 then
		daily[field] = 1
		task.spawn(State.call, "visit", { field = field })
	end
end

function State.serverNow(): number
	return os.time() + State.clockOffset
end

-- Returns the server result table; applies a returned profile first.
function State.call(action: string, payload: any?): { [string]: any }
	local ok, result = pcall(function()
		return request:InvokeServer(action, payload)
	end)
	if not ok or type(result) ~= "table" then
		return { ok = false, error = "Немає зв'язку із сервером." }
	end
	if result.profile then
		apply(result.profile)
	end
	return result
end

task.spawn(function()
	if not State.profile then
		State.call("state")
	end
	local list = State.call("battleList")
	if list.ok then
		State.rooms = list.rooms
		roomsChanged:Fire(list.rooms)
	end
	local royale = State.call("royaleList")
	if royale.ok then
		State.royaleRooms = royale.rooms
		royaleRoomsChanged:Fire(royale.rooms)
	end
	local duels = State.call("duelList")
	if duels.ok then
		State.duels = duels.listings
		duelsChangedEvent:Fire(duels.listings)
	end
end)

return State
