--!strict
-- Robux shop (PC packs, VIP, ×2 XP, support), daily playtime gifts and the
-- friends / group XP bonuses. Every purchase is granted here, on the server,
-- once per receipt, and the profile is saved before Roblox is told it went
-- through.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)
local ShopDefs = require(Shared.ShopDefs)
local Profiles = require(script.Parent.Profiles)
local Progress = require(script.Parent.Progress)
local Events = require(script.Parent.Events)

type Profile = Profiles.Profile

export type Deps = {
	notify: (Player, string, string?) -> (),
	notifyAll: (string, string?) -> (),
	push: (Player) -> (),
}

type Perks = { vip: boolean, xp2: boolean, group: boolean, friends: number }

local Shop = {}

local deps: Deps
local perks: { [Player]: Perks } = {}
local owners: { [Profile]: Player } = setmetatable({}, { __mode = "k" }) :: any
local lastActive: { [Player]: number } = {}

local RECEIPT_LIMIT = 200

local function state(profile: Profile): any
	local progress = Progress.state(profile)
	Progress.fill(progress, {
		shop = { receipts = {}, groupBonus = false, robux = 0, pcBought = 0, supporter = 0, play = { date = "", seconds = 0, claimed = {} } },
	})
	local shop = progress.shop
	local today = Defs.dayKey()
	if shop.play.date ~= today then
		shop.play = { date = today, seconds = 0, claimed = {} }
	end
	return shop
end

local function passByKey(key: string): any
	for _, pass in ShopDefs.PASSES do
		if pass.key == key then
			return pass
		end
	end
	return nil
end

local function owns(player: Player, key: string): boolean
	local pass = passByKey(key)
	if not pass or pass.id == 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
	end)
	return ok and result == true
end

local function countFriends(player: Player): number
	local count = 0
	for _, other in Players:GetPlayers() do
		if other ~= player then
			local ok, friends = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)
			if ok and friends then
				count += 1
			end
		end
	end
	return count
end

local function refreshFriends()
	for player, entry in perks do
		if player.Parent then
			entry.friends = countFriends(player)
		end
	end
end

-- Cosmetics a pass owner gets; granted once, kept forever.
local function applyPassRewards(player: Player, profile: Profile)
	local entry = perks[player]
	if entry and entry.vip then
		local newTitle = Events.grantCosmetic(profile, "vip_title")
		local newFrame = Events.grantCosmetic(profile, "vip_frame")
		if newTitle or newFrame then
			Profiles.markDirty(player)
		end
	end
end

function Shop.init(dependencies: Deps)
	deps = dependencies

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		local entry = perks[player]
		local profile = Profiles.get(player)
		if not entry or not profile then
			return
		end
		for _, pass in ShopDefs.PASSES do
			if pass.id == passId then
				(entry :: any)[pass.key] = true
				deps.notify(player, `{pass.title} активовано. Дякуємо!`, "success")
			end
		end
		applyPassRewards(player, profile)
		deps.push(player)
	end)

	MarketplaceService.ProcessReceipt = function(receipt)
		local player = Players:GetPlayerByUserId(receipt.PlayerId)
		local profile = player and Profiles.get(player)
		if not player or not profile then
			return Enum.ProductPurchaseDecision.NotYetProcessed
		end
		local shop = state(profile)
		if table.find(shop.receipts, receipt.PurchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end

		local granted = false
		for _, pack in ShopDefs.PC_PACKS do
			if pack.id ~= 0 and pack.id == receipt.ProductId then
				profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + pack.pc))
				shop.pcBought += pack.pc
				deps.notify(player, `+{Economy.formatPc(pack.pc)} зараховано на баланс.`, "success")
				granted = true
			end
		end
		for _, product in ShopDefs.PRODUCTS do
			if product.id ~= 0 and product.id == receipt.ProductId then
				shop.supporter += 1
				Events.grantCosmetic(profile, "supporter_title")
				deps.notifyAll(`{player.DisplayName} підтримав(-ла) ПОТУЖНО DROP. Дякуємо! 💛`, "success")
				granted = true
			end
		end
		if not granted then
			warn("[PotuzhnoDrop] Unknown developer product:", receipt.ProductId)
			return Enum.ProductPurchaseDecision.NotYetProcessed
		end

		shop.robux += receipt.CurrencySpent or 0
		table.insert(shop.receipts, receipt.PurchaseId)
		while #shop.receipts > RECEIPT_LIMIT do
			table.remove(shop.receipts, 1)
		end
		Profiles.markDirty(player)
		deps.push(player)
		-- Saved before Roblox charges for good; a failed save is retried later
		-- and the receipt id above stops a double grant.
		if not Profiles.save(player) then
			return Enum.ProductPurchaseDecision.NotYetProcessed
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	Players.PlayerRemoving:Connect(function(player)
		perks[player] = nil
		lastActive[player] = nil
		task.defer(refreshFriends)
	end)

	-- Playtime: counts only while the player has done something recently.
	task.spawn(function()
		while true do
			task.wait(ShopDefs.TICK_SECONDS)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local profile = Profiles.get(player)
				local active = lastActive[player]
				if profile and active and now - active <= ShopDefs.IDLE_SECONDS then
					local shop = state(profile)
					local before = shop.play.seconds
					shop.play.seconds += ShopDefs.TICK_SECONDS
					for _, gift in ShopDefs.PLAYTIME_GIFTS do
						local at = gift.minutes * 60
						if before < at and shop.play.seconds >= at then
							deps.notify(player, `🎁 Подарунок за {gift.minutes} хв онлайну готовий!`, "success")
							deps.push(player)
						end
					end
				end
			end
		end
	end)
end

-- Called when a profile is loaded.
function Shop.playerLoaded(player: Player, profile: Profile)
	owners[profile] = player
	lastActive[player] = os.clock()
	local entry: Perks = { vip = false, xp2 = false, group = false, friends = 0 }
	perks[player] = entry
	entry.vip = owns(player, "vip")
	entry.xp2 = owns(player, "xp2")
	applyPassRewards(player, profile)

	if ShopDefs.GROUP_ID ~= 0 then
		local ok, inGroup = pcall(function()
			return player:IsInGroup(ShopDefs.GROUP_ID)
		end)
		entry.group = ok and inGroup == true
		local shop = state(profile)
		if entry.group and not shop.groupBonus then
			shop.groupBonus = true
			profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + ShopDefs.GROUP_BONUS_PC))
			Events.grantCosmetic(profile, "community_title")
			Profiles.markDirty(player)
			deps.notify(player, `Дякуємо, що ти в групі! +{Economy.formatPc(ShopDefs.GROUP_BONUS_PC)} і титул «Своя людина».`, "success")
		end
	end
	refreshFriends()
	deps.push(player)
end

function Shop.touch(player: Player)
	lastActive[player] = os.clock()
end

function Shop.isVip(player: Player?): boolean
	local entry = player and perks[player]
	return entry ~= nil and entry.vip
end

function Shop.xpMultiplier(profile: Profile): number
	local player = owners[profile]
	local entry = player and perks[player]
	if not entry then
		return 1
	end
	local bonus = 0
	if entry.vip then
		bonus += ShopDefs.VIP_XP_BONUS
	end
	if entry.group then
		bonus += ShopDefs.GROUP_XP_BONUS
	end
	bonus += math.min(ShopDefs.FRIEND_XP_CAP, entry.friends * ShopDefs.FRIEND_XP_BONUS)
	return (1 + bonus) * (if entry.xp2 then 2 else 1)
end

function Shop.claimGift(player: Player, profile: Profile, index: any)
	local gift = type(index) == "number" and ShopDefs.PLAYTIME_GIFTS[index]
	if not gift then
		return { ok = false, error = "Невідомий подарунок." }
	end
	local shop = state(profile)
	if table.find(shop.play.claimed, index) then
		return { ok = false, error = "Цей подарунок уже забрано сьогодні." }
	end
	if shop.play.seconds < gift.minutes * 60 then
		return { ok = false, error = `Ще треба пограти до {gift.minutes} хв.` }
	end
	table.insert(shop.play.claimed, index)
	profile.balance = math.min(Config.MAX_STORED_BALANCE, Economy.roundPc(profile.balance + gift.pc))
	local xp = gift.xp * (if Shop.isVip(player) then 2 else 1)
	local gained = Progress.addXp(profile, xp)
	return { ok = true, message = `Подарунок: +{Economy.formatPc(gift.pc)} і +{gained} XP.` }
end

function Shop.public(profile: Profile)
	local shop = state(profile)
	local player = owners[profile]
	local entry = player and perks[player]
	return {
		vip = entry ~= nil and entry.vip,
		xp2 = entry ~= nil and entry.xp2,
		group = entry ~= nil and entry.group,
		friends = if entry then entry.friends else 0,
		xpMultiplier = Shop.xpMultiplier(profile),
		play = shop.play,
		supporter = shop.supporter,
	}
end

return Shop
