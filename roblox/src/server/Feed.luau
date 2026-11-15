--!strict
-- Community strip ("Стрічка спільноти"): the latest notable drops on this
-- server, pushed to every player.

local Players = game:GetService("Players")

local Feed = {}

local LIMIT = 16

export type Entry = { name: string, userId: number, vip: boolean?, skin: string, wear: string, price: number, kind: string, at: number }

local entries: { Entry } = {}
local remote: RemoteEvent

-- Set by Main: VIP owners get a crown in the strip.
Feed.isVip = nil :: ((Player) -> boolean)?

function Feed.init(event: RemoteEvent)
	remote = event
	Players.PlayerAdded:Connect(function(player)
		remote:FireClient(player, entries)
	end)
end

-- kind: "case", "upgrade", "contract", "battle", "royale", "duel".
function Feed.push(player: Player?, skin: string, wear: string, price: number, kind: string)
	table.insert(entries, 1, {
		name = if player then player.DisplayName else "Гравець",
		userId = if player then player.UserId else 0,
		vip = if player and Feed.isVip then Feed.isVip(player) else false,
		skin = skin,
		wear = wear,
		price = price,
		kind = kind,
		at = os.time(),
	})
	while #entries > LIMIT do
		table.remove(entries)
	end
	if remote then
		remote:FireAllClients(entries)
	end
end

function Feed.list(): { Entry }
	return entries
end

return Feed
