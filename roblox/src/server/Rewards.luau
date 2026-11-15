--!strict
-- Delivers multiplayer round results (Case Battle, Royale): straight into an
-- online profile, or into the pending store for a player who left; claimed
-- on their next load. A history record per round id makes delivery
-- idempotent.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("Shared").Catalog)
local Economy = require(ReplicatedStorage:WaitForChild("Shared").Economy)
local Feed = require(script.Parent.Feed)
local Profiles = require(script.Parent.Profiles)
local Progress = require(script.Parent.Progress)
local Events = require(script.Parent.Events)

type Profile = Profiles.Profile
type PendingReward = Profiles.PendingReward

export type Deps = {
	grant: (Profile, Catalog.Skin, string, string) -> any,
	push: (Player) -> (),
}

local Rewards = {}

local deps: Deps

function Rewards.init(dependencies: Deps)
	deps = dependencies
end

local STAT_KEYS = {
	battle = { "battles", "battleWins" },
	royale = { "royale", "royaleWins" },
	duel = { "duels", "duelWins" },
}

-- Applies a reward to a loaded profile; false if it was already applied.
local function apply(player: Player?, profile: Profile, reward: PendingReward): boolean
	local kind = reward.kind or "battle"
	if Profiles.hasRecord(profile, kind, reward.id) then
		return false
	end
	local source = kind
	local best, bestPrice = nil, -1
	for _, item in reward.items do
		local skin = Catalog.byId[item.skin]
		if skin then
			deps.grant(profile, skin, item.wear, source)
			local price = Economy.catalogPrice(skin, item.wear)
			if price > bestPrice then
				best, bestPrice = item, price
			end
		end
	end
	if best and player then
		Feed.push(player, best.skin, best.wear, bestPrice, kind)
	end
	Progress.addXp(profile, reward.xp)
	local keys = STAT_KEYS[kind] or STAT_KEYS.battle
	profile.stats[keys[1]] += 1
	if reward.record.win then
		profile.stats[keys[2]] += 1
	end
	Profiles.addRecord(profile, kind, reward.record)
	Progress.event(player, profile, "battle", { win = reward.record.win, royale = kind == "royale" })
	if kind == "duel" and reward.record.win then
		Events.awardWinter(profile, "battle")
	end
	local labels = { battle = "Case Battle", royale = "Royale", duel = "Дуель" }
	Progress.recordRound(profile, {
		mode = kind,
		win = reward.record.win,
		title = if reward.record.win then `{labels[kind] or kind} · перемога` else `{labels[kind] or kind} · переміг {reward.record.winner}`,
		input = reward.record.cost,
		value = reward.record.total,
	})
	return true
end

function Rewards.deliver(userId: number, reward: PendingReward)
	local player = Players:GetPlayerByUserId(userId)
	local profile = player and Profiles.get(player)
	if player and profile then
		if apply(player, profile, reward) then
			Profiles.markDirty(player)
			deps.push(player)
		end
	else
		task.spawn(Profiles.queuePending, userId, reward)
	end
end

-- Applies rewards from rounds that finished while the player was away.
function Rewards.claimPending(player: Player, profile: Profile)
	local pending = Profiles.readPending(player.UserId)
	if #pending == 0 then
		return
	end
	local ids = {}
	local applied = false
	for _, reward in pending do
		table.insert(ids, reward.id)
		if apply(player, profile, reward) then
			applied = true
		end
	end
	if applied then
		Profiles.markDirty(player)
		-- Clear the queue only once the profile holding the rewards is saved.
		if not Profiles.save(player) then
			return
		end
	end
	Profiles.clearPending(player.UserId, ids)
end

return Rewards
