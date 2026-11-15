--!strict
-- Studio-only self test: drives the real server actions for two connected
-- test players (Test → Server and Clients, 2 players) and prints a report.
-- Start it from the server command bar:  game.ServerStorage.PotuzhnoSelfTest:Fire()
-- It changes only the in-memory Studio profiles of the test players.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Economy = require(Shared.Economy)
local BattleCatalog = require(Shared.BattleCatalog)
local Config = require(Shared.Config)
local Profiles = require(script.Parent.Profiles)

type Ctx = { actions: { [string]: (Player, any, any) -> any }, grant: (any, any, string, string) -> any }

local results: { string } = {}
local passed, failed = 0, 0

local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
	end
	local line = `{if ok then "PASS" else "FAIL"} {name}{if detail then " — " .. detail else ""}`
	table.insert(results, line)
	print("SELFTEST", line)
end

local function count(profile: any): number
	return #profile.inventory
end

local function ids(items: { any }): { string }
	local out = {}
	for _, item in items do
		table.insert(out, item.id)
	end
	return out
end

local function variantNear(price: number): any
	local best, gap = nil, math.huge
	for _, variant in Economy.variants() do
		local d = math.abs(variant.price - price)
		if d < gap then
			best, gap = variant, d
		end
	end
	return best
end

return function(ctx: Ctx)
	results, passed, failed = {}, 0, 0
	local list = Players:GetPlayers()
	if #list < 2 then
		print("SELFTEST need 2 players, got", #list)
		return
	end
	local a, b = list[1], list[2]
	local pa, pb = Profiles.get(a), Profiles.get(b)
	if not pa or not pb then
		print("SELFTEST profiles not loaded")
		return
	end
	local act = ctx.actions
	pa.balance, pb.balance = 1000, 1000
	local function give(profile: any, price: number, n: number): { any }
		local out = {}
		local v = variantNear(price)
		for _ = 1, n do
			table.insert(out, ctx.grant(profile, v.skin, v.wear, "case"))
		end
		return out
	end

	-- Duel ----------------------------------------------------------------------
	local ia, ib = give(pa, 20, 1)[1], give(pb, 20, 1)[1]
	local beforeA, beforeB = count(pa), count(pb)
	local created = act.duelCreate(a, pa, { itemId = ia.id })
	check("duel create", created.ok == true, created.error)
	local accepted = created.ok and act.duelAccept(b, pb, { listingId = created.listingId, itemId = ib.id }) or { ok = false }
	check("duel accept", accepted.ok == true, accepted.error)
	task.wait(Config.DUEL_COUNTDOWN + 4)
	local da, db = count(pa) - beforeA, count(pb) - beforeB
	check("duel settled: winner got both skins", (da == 1 and db == -1) or (da == -1 and db == 1), `A {da}, B {db}`)

	-- Royale ----------------------------------------------------------------------
	local ra, rb = give(pa, 15, 2), give(pb, 15, 2)
	beforeA, beforeB = count(pa), count(pb)
	local room = act.royaleCreate(a, pa, { capacity = 2, ids = ids(ra) })
	check("royale create", room.ok == true, room.error)
	local joined = room.ok and act.royaleJoin(b, pb, { roomId = room.roomId, ids = ids(rb) }) or { ok = false }
	check("royale join", joined.ok == true, joined.error)
	task.wait(Config.ROYALE_COUNTDOWN + Config.ROYALE_SPIN_SECONDS + 5)
	da, db = count(pa) - beforeA, count(pb) - beforeB
	check("royale settled: winner got all 4 skins", (da == 2 and db == -2) or (da == -2 and db == 2), `A {da}, B {db}`)

	-- Rocket ----------------------------------------------------------------------
	local view = act.rocketState(a, pa, nil).round
	local waited = 0
	while view.phase ~= "open" and waited < 40 do
		task.wait(1)
		waited += 1
		view = act.rocketState(a, pa, nil).round
	end
	local balA, balB = pa.balance, pb.balance
	local ja = act.rocketJoin(a, pa, { roundId = view.id, stake = 10 })
	local jb = act.rocketJoin(b, pb, { roundId = view.id, stake = 10 })
	check("rocket join (both)", ja.ok == true and jb.ok == true, ja.error or jb.error)
	while workspace:GetServerTimeNow() < view.startAt + 0.3 do
		task.wait(0.1)
	end
	local cashed = act.rocketCash(a, pa, { roundId = view.id })
	check("rocket cash out early", cashed.ok == true, cashed.error)
	waited = 0
	repeat
		task.wait(1)
		waited += 1
		view = act.rocketState(a, pa, nil).round
	until view.phase == "ended" or waited > 120
	check("rocket A profit", pa.balance > balA - 10, `A {balA} → {pa.balance}`)
	check("rocket B lost stake (no cash out)", math.abs(pb.balance - (balB - 10)) < 0.01, `B {balB} → {pb.balance}`)

	-- Upgrade -----------------------------------------------------------------------
	local target = variantNear(40)
	local before
	local up = act.upgrade(a, pa, { mode = "balance", stake = 10, targetSkin = target.skin.id, targetWear = target.wear })
	-- Achievements may pay PC on the first roll, so check the charged stake itself.
	check("upgrade with PC", up.ok == true and up.balanceDelta == -10, up.error or (if up.win then "win" else "loss"))
	local skin = give(pa, 10, 1)[1]
	local up2 = act.upgrade(a, pa, { mode = "skin", ids = { skin.id }, targetSkin = target.skin.id, targetWear = target.wear })
	check("upgrade with a skin", up2.ok == true, up2.error or (if up2.win then "win" else "loss"))
	local multi = give(pa, 6, 3)
	local up3 = act.upgrade(a, pa, { mode = "multi", ids = ids(multi), targetSkin = target.skin.id, targetWear = target.wear })
	check("multi-upgrade", up3.ok == true, up3.error)

	-- Contract ------------------------------------------------------------------------
	local five = give(pa, 12, 5)
	before = count(pa)
	local contract = act.contract(a, pa, { ids = ids(five) })
	check("contract 5 → 1", contract.ok == true and count(pa) == before - 4, contract.error)

	-- Rewards ---------------------------------------------------------------------------
	local cal = act.calendarClaim(a, pa, nil)
	check("calendar claim", cal.ok == true, cal.error)
	local run = act.powerRunClaim(a, pa, nil)
	check("power run claim", run.ok == true, run.error)
	pa.xp += 2000
	local lvl = act.levelReward(a, pa, nil)
	check("level reward", lvl.ok == true, lvl.error)
	local pass = act.passBuy(a, pa, nil)
	check("pass buy (PC)", pass.ok == true, pass.error)

	-- Case Battle with a player leaving mid-battle -----------------------------------------
	local farm = BattleCatalog.get("farm_rush")
	local cost = farm and farm.cost or 0
	local battleBeforeA = count(pa)
	local battle = act.battleCreate(a, pa, { capacity = 2, cases = { "farm_rush", "farm_rush" }, expectedCost = cost * 2 })
	check("battle create", battle.ok == true, battle.error)
	local bj = battle.ok and act.battleJoin(b, pb, { roomId = battle.roomId, expectedCost = cost * 2 }) or { ok = false }
	check("battle join", bj.ok == true, bj.error)
	task.wait(7)
	local leftId = b.UserId
	b:Kick("SelfTest: leaving mid-battle")
	task.wait(BattleCatalog.ROUND * 2 + 6)
	local pending = Profiles.readPending(leftId)
	local gained = count(pa) - battleBeforeA
	check("battle settled after a player left: A won 4 skins, or the leaver's win is queued",
		gained == 4 or #pending >= 1, `A gained {gained}, pending for leaver {#pending}`)

	print("SELFTEST DONE", passed, "passed,", failed, "failed")
	print("SELFTEST REPORT\n" .. table.concat(results, "\n"))
end
