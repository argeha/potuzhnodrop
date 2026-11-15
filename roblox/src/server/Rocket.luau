--!strict
-- "Ракетка", ported from src/rocket.mjs: one shared round for this server.
-- 10 s to place a whole-PC stake, then the multiplier climbs until a crash
-- point drawn in advance (kept secret until the flight ends). Cashing out
-- pays stake × the multiplier at the server's moment of the request.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local RocketDefs = require(Shared.RocketDefs)
local Profiles = require(script.Parent.Profiles)
local Progress = require(script.Parent.Progress)

type Profile = Profiles.Profile
type Seat = { userId: number, name: string, stake: number, multiplier: number?, payout: number? }
type Round = {
	id: string,
	number: number,
	startAt: number,
	crashAt: number,
	nextAt: number,
	crash: number,
	players: { Seat },
	settled: boolean,
}

export type Deps = {
	push: (Player) -> (),
	broadcast: (any) -> (),
}

local Rocket = {}

local deps: Deps
local rng = Random.new()
local round: Round
local history: { { number: number, multiplier: number, players: number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function phaseOf(at: number): string
	if at < round.startAt then
		return "open"
	end
	return if at < round.crashAt then "flying" else "ended"
end

local function newRound()
	local crash = RocketDefs.crashPoint(rng:NextNumber())
	local startAt = now() + RocketDefs.OPEN_SECONDS
	local crashAt = startAt + RocketDefs.flightSeconds(crash)
	round = {
		id = HttpService:GenerateGUID(false),
		number = if round then round.number + 1 else 1,
		startAt = startAt,
		crashAt = crashAt,
		nextAt = crashAt + RocketDefs.RESULT_SECONDS,
		crash = crash,
		players = {},
		settled = false,
	}
end

function Rocket.view()
	local at = now()
	local phase = phaseOf(at)
	local players = {}
	for _, seat in round.players do
		table.insert(players, {
			userId = seat.userId,
			name = seat.name,
			stake = seat.stake,
			multiplier = seat.multiplier,
			payout = seat.payout,
			status = if seat.payout then "cashed" elseif phase == "ended" then "lost" else "joined",
		})
	end
	return {
		id = round.id,
		number = round.number,
		phase = phase,
		startAt = round.startAt,
		-- The crash point stays private until the flight has ended.
		crash = if phase == "ended" then round.crash else nil,
		endedAt = if phase == "ended" then round.crashAt else nil,
		nextAt = if phase == "ended" then round.nextAt else nil,
		players = players,
		history = history,
		capacity = RocketDefs.MAX_PLAYERS,
	}
end

local function broadcast()
	deps.broadcast(Rocket.view())
end

local function seatOf(userId: number): Seat?
	for _, seat in round.players do
		if seat.userId == userId then
			return seat
		end
	end
	return nil
end

function Rocket.join(player: Player, profile: Profile, payload: any)
	local stake = type(payload) == "table" and tonumber(payload.stake)
	if type(payload) ~= "table" or payload.roundId ~= round.id then
		return { ok = false, error = "Раунд уже змінився." }
	end
	if phaseOf(now()) ~= "open" then
		return { ok = false, error = "Старт уже відбувся." }
	end
	if seatOf(player.UserId) then
		return { ok = false, error = "Внесок прийнято." }
	end
	if #round.players >= RocketDefs.MAX_PLAYERS then
		return { ok = false, error = "У цьому раунді всі місця зайняті." }
	end
	if not stake or stake < 1 or stake % 1 ~= 0 then
		return { ok = false, error = "Введи цілу кількість PC." }
	end
	if profile.balance + 1e-9 < stake then
		return { ok = false, error = "Недостатньо PC для цього внеску." }
	end
	profile.balance = Economy.roundPc(profile.balance - stake)
	Profiles.markDirty(player)
	table.insert(round.players, { userId = player.UserId, name = player.DisplayName, stake = stake })
	broadcast()
	return { ok = true }
end

function Rocket.cash(player: Player, profile: Profile, payload: any)
	local at = now()
	if type(payload) ~= "table" or payload.roundId ~= round.id then
		return { ok = false, error = "Раунд уже змінився." }
	end
	local seat = seatOf(player.UserId)
	if not seat then
		return { ok = false, error = "У тебе немає внеску в цьому раунді." }
	end
	if seat.payout then
		return { ok = false, error = "Зафіксовано." }
	end
	local phase = phaseOf(at)
	if phase ~= "flying" then
		return { ok = false, error = if phase == "ended" then "Ракета вже зупинилась." else "Дочекайся старту ракети." }
	end
	local multiplier = RocketDefs.multiplier(at - round.startAt, round.crash)
	local payout = Economy.roundPc(seat.stake * multiplier / 100)
	seat.multiplier = multiplier
	seat.payout = payout
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + payout))
	Progress.recordRound(profile, {
		mode = "rocket",
		win = payout >= seat.stake,
		title = `Ракетка · {RocketDefs.format(multiplier)}`,
		input = seat.stake,
		value = payout,
	})
	Profiles.markDirty(player)
	broadcast()
	return { ok = true, payout = payout, multiplier = multiplier }
end

-- Records the losses of a finished flight in each online player's history.
local function settle()
	round.settled = true
	for _, seat in round.players do
		if not seat.payout then
			local player = Players:GetPlayerByUserId(seat.userId)
			local profile = player and Profiles.get(player)
			if player and profile then
				Progress.recordRound(profile, {
					mode = "rocket",
					win = false,
					title = `Ракетка · краш {RocketDefs.format(round.crash)}`,
					input = seat.stake,
					value = 0,
				})
				Profiles.markDirty(player)
			end
		end
	end
	table.insert(history, 1, { number = round.number, multiplier = round.crash, players = #round.players })
	while #history > RocketDefs.HISTORY do
		table.remove(history)
	end
end

-- Stakes of an unfinished round are returned when the server closes.
function Rocket.shutdown()
	if round.settled then
		return
	end
	for _, seat in round.players do
		if not seat.payout then
			local player = Players:GetPlayerByUserId(seat.userId)
			local profile = player and Profiles.get(player)
			if player and profile then
				profile.balance = Economy.roundPc(profile.balance + seat.stake)
				Profiles.markDirty(player)
			end
		end
	end
end

function Rocket.init(dependencies: Deps)
	deps = dependencies
	newRound()
	task.spawn(function()
		local lastPhase = "open"
		while true do
			task.wait(0.1)
			local at = now()
			local phase = phaseOf(at)
			if phase == "ended" and not round.settled then
				settle()
			end
			if at >= round.nextAt then
				newRound()
				phase = "open"
				broadcast()
			elseif phase ~= lastPhase then
				broadcast()
			end
			lastPhase = phase
		end
	end)
end

return Rocket
