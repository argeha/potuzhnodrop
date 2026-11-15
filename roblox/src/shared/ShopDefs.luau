--!strict
-- Robux shop, playtime gifts and social bonuses.
--
-- Fill the ids after creating the passes / products / group on
-- create.roblox.com (0 = not set up yet; the shop shows "незабаром").
-- Robux prices are set there too; `price` here is only the label until the
-- live price is read with MarketplaceService:GetProductInfo.
--
-- PC packs are hidden for players where Roblox restricts paid random items
-- (PolicyService.ArePaidRandomItemsRestricted).

local Shop = {}

-- Developer products, repeatable. 15 PC per Robux, bigger packs add a bonus.
Shop.PC_PACKS = {
	{ key = "pc_300", id = 3731251912, price = 20, pc = 300, bonus = 0 },
	{ key = "pc_800", id = 3731252184, price = 50, pc = 800, bonus = 7 },
	{ key = "pc_1700", id = 3731252345, price = 100, pc = 1700, bonus = 13, tag = "Популярне" },
	{ key = "pc_4500", id = 3731252519, price = 250, pc = 4500, bonus = 20 },
	{ key = "pc_10000", id = 3731252810, price = 500, pc = 10000, bonus = 33, tag = "Найвигідніше" },
	{ key = "pc_22000", id = 3731252959, price = 1000, pc = 22000, bonus = 47 },
}

Shop.PASSES = {
	{
		key = "vip",
		id = 2087889604,
		title = "VIP",
		price = 299,
		color = Color3.fromHex("#f6c64a"),
		perks = { "+25% XP за все", "Титул «VIP» і золота рамка профілю", "Золота корона в стрічці дропів", "×2 XP за подарунки онлайну" },
	},
	{
		key = "xp2",
		id = 2088039622,
		title = "×2 XP",
		price = 199,
		color = Color3.fromHex("#80d5e6"),
		perks = { "Подвійний XP назавжди", "Швидше до престижу й нагород пропуску", "Складається з VIP і бонусами" },
	},
}

Shop.PRODUCTS = {
	{
		key = "support",
		id = 3731253103,
		title = "Підтримати гру",
		price = 49,
		perks = { "Титул «Меценат ПОТУЖНО»", "Подяка всім гравцям на сервері", "Лише підтримка — без PC чи кейсів" },
	},
}

-- Roblox group for the community bonus (0 = off).
Shop.GROUP_ID = 0
Shop.GROUP_BONUS_PC = 25
Shop.GROUP_XP_BONUS = 0.10

-- Per friend on the same server, capped.
Shop.FRIEND_XP_BONUS = 0.05
Shop.FRIEND_XP_CAP = 0.20

Shop.VIP_XP_BONUS = 0.25

-- Daily online gifts (minutes played today on any server).
Shop.PLAYTIME_GIFTS = {
	{ minutes = 5, pc = 3, xp = 20 },
	{ minutes = 15, pc = 5, xp = 35 },
	{ minutes = 30, pc = 8, xp = 50 },
	{ minutes = 60, pc = 12, xp = 80 },
	{ minutes = 90, pc = 16, xp = 110 },
	{ minutes = 120, pc = 22, xp = 150 },
}

Shop.TICK_SECONDS = 15
-- Without input for this long a player stops earning playtime (anti-AFK).
Shop.IDLE_SECONDS = 5 * 60

return Shop
