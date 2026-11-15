--!strict
-- Shop: daily online gifts, PC packs, VIP / ×2 XP passes, support and the
-- friends / group bonuses. Purchases are prompted here and granted by the
-- server (Shop.luau) once Roblox confirms them.

local GroupService = game:GetService("GroupService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Economy)
local ShopDefs = require(Shared.ShopDefs)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors
local player = Players.LocalPlayer

-- Live Robux prices from the dashboard (falls back to the label in ShopDefs).
local prices: { [number]: number } = {}
local function livePrice(id: number, kind: Enum.InfoType, fallback: number): number
	if id == 0 then
		return fallback
	end
	if prices[id] == nil then
		prices[id] = fallback
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(id, kind)
			end)
			if ok and info and info.PriceInRobux then
				prices[id] = info.PriceInRobux
			end
		end)
	end
	return prices[id]
end

return function(frame: Frame, context: any)
	local render: () -> ()
	local packsAllowed = true
	local receivedAt = os.clock()
	local receivedSeconds = 0

	task.spawn(function()
		local ok, policy = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and policy and policy.ArePaidRandomItemsRestricted then
			packsAllowed = false
			if render then
				render()
			end
		end
	end)

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 18).Parent = scroll

	local function section(eyebrow: string, title: string, order: number, note: string?): Frame
		local box = new("Frame", {
			BackgroundColor3 = colors.panel,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = scroll,
		}, { UI.corner(18), UI.stroke(colors.border), UI.padding(20, 22), UI.list(Enum.FillDirection.Vertical, 12) })
		UI.eyebrow(eyebrow, colors.muted, { LayoutOrder = -2, Size = UDim2.new(1, 0, 0, 12), Parent = box })
		UI.label(title, 20, colors.text, UI.fontBold, { LayoutOrder = -1, Size = UDim2.new(1, 0, 0, 26), Parent = box })
		if note then
			UI.label(note, 12, colors.muted, UI.font, {
				LayoutOrder = 0,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Parent = box,
			})
		end
		return box
	end

	local function grid(parent: Instance, columns: number, height: number, order: number): Frame
		return new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = parent,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(1 / columns, -12 + 12 / columns, 0, height),
				CellPadding = UDim2.fromOffset(12, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
	end

	local function call(action: string, payload: any?)
		local result = State.call(action, payload)
		if result.ok then
			if result.message then
				context.toast(result.message, "success")
			end
		else
			context.toast(result.error or "Не вдалося.", "error")
		end
	end

	local function soon()
		context.toast("Покупки з’являться незабаром.", "info")
	end

	-- Live gift timers.
	local giftLabels: { { label: TextLabel, minutes: number } } = {}
	local function playedSeconds(): number
		return receivedSeconds + (os.clock() - receivedAt)
	end
	task.spawn(function()
		while true do
			task.wait(1)
			if frame.Visible then
				local played = playedSeconds()
				for _, entry in giftLabels do
					if entry.label.Parent then
						local left = math.max(0, entry.minutes * 60 - played)
						if left > 0 then
							entry.label.Text = string.format("ще %d:%02d", left // 60, left % 60)
						end
					end
				end
			end
		end
	end)

	render = function()
		local profile = State.profile
		if not profile or not frame.Visible then
			return
		end
		local shop = (profile :: any).shop or { play = { seconds = 0, claimed = {} }, xpMultiplier = 1, friends = 0 }
		receivedSeconds = shop.play.seconds
		receivedAt = os.clock()
		UI.clear(scroll)
		giftLabels = {}

		local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 96), LayoutOrder = 0, Parent = scroll })
		UI.eyebrow("Бонуси та покупки", colors.amber, { Size = UDim2.new(0.6, 0, 0, 12), Parent = hero })
		UI.label('МАГАЗИН<font color="#f6c64a">.</font>', 60, colors.text, UI.fontBlack, {
			RichText = true,
			Position = UDim2.fromOffset(0, 14),
			Size = UDim2.new(0.6, 0, 0, 64),
			Parent = hero,
		})
		UI.label(`Баланс: {Economy.formatPc(profile.balance)} · бонус XP ×{string.format("%.2f", shop.xpMultiplier or 1)}`, 13, colors.goldSoft, UI.fontBold, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.new(0.4, 0, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = hero,
		})

		-- Online gifts.
		local gifts = section("Щодня", "Подарунки за час у грі", 1, "Грай — і щодня забирай подарунки. Таймер іде, поки ти активний у грі. VIP отримує подвійний XP.")
		local giftGrid = grid(gifts, #ShopDefs.PLAYTIME_GIFTS, 132, 1)
		for index, gift in ShopDefs.PLAYTIME_GIFTS do
			local claimed = table.find(shop.play.claimed, index) ~= nil
			local ready = not claimed and shop.play.seconds >= gift.minutes * 60
			local card = new("Frame", {
				BackgroundColor3 = if ready then Color3.fromHex("#1d1a12") else colors.panel2,
				LayoutOrder = index,
				Parent = giftGrid,
			}, {
				UI.corner(12),
				UI.stroke(if ready then colors.amber elseif claimed then colors.green else colors.border, 1, if ready or claimed then 0.4 else 0),
				UI.padding(12),
				UI.label("🎁", 22, colors.text, UI.fontBold, { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = Enum.TextXAlignment.Center }),
				UI.label(`{gift.minutes} хв`, 14, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center }),
				UI.label(`+{Economy.formatPc(gift.pc)} · +{gift.xp} XP`, 10, colors.amber, UI.fontBold, { Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 14), TextXAlignment = Enum.TextXAlignment.Center }),
			})
			if ready then
				UI.button("Забрати", colors.amber, function()
					call("giftClaim", { index = index })
				end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 30), TextSize = 11, Parent = card })
			else
				local status = UI.label(if claimed then "✓ Забрано" else "", 11, if claimed then colors.green else colors.muted, UI.fontBold, {
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.new(1, 0, 0, 30),
					TextXAlignment = Enum.TextXAlignment.Center,
					Parent = card,
				})
				if not claimed then
					table.insert(giftLabels, { label = status, minutes = gift.minutes })
				end
			end
		end

		-- PC packs.
		if packsAllowed then
			local packs = section("Potuzhno Coin", "Поповнити баланс PC", 2, "PC зараховуються одразу після покупки. Великі пакети — з бонусом.")
			local packGrid = grid(packs, 3, 150, 1)
			for index, pack in ShopDefs.PC_PACKS do
				local price = livePrice(pack.id, Enum.InfoType.Product, pack.price)
				local card = new("Frame", {
					BackgroundColor3 = colors.panel2,
					LayoutOrder = index,
					Parent = packGrid,
				}, {
					UI.corner(14),
					UI.stroke(if pack.tag then colors.amber else colors.border, 1, if pack.tag then 0.35 else 0),
					UI.padding(14),
					UI.label("PC", 11, colors.amber, UI.fontBold, { Size = UDim2.new(1, 0, 0, 14) }),
					UI.label(Economy.formatPc(pack.pc), 30, colors.goldSoft, UI.fontBlack, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 36) }),
					UI.label(if pack.bonus > 0 then `+{pack.bonus}% бонус` else "Стартовий пакет", 11, if pack.bonus > 0 then colors.green else colors.muted, UI.fontBold, {
						Position = UDim2.fromOffset(0, 54),
						Size = UDim2.new(1, 0, 0, 14),
					}),
				})
				if pack.tag then
					UI.badge(pack.tag, colors.amber, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = card })
				end
				UI.button(`R$ {price}`, colors.amber, function()
					if pack.id == 0 then
						soon()
						return
					end
					MarketplaceService:PromptProductPurchase(player, pack.id)
				end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 38), TextSize = 14, Parent = card })
			end
		end

		-- Passes + support.
		local passes = section("Назавжди", "Пропуски та підтримка", 3)
		local passGrid = grid(passes, 3, 220, 1)
		local entries = {}
		for _, pass in ShopDefs.PASSES do
			table.insert(entries, { def = pass, owned = (shop :: any)[pass.key] == true, kind = "pass" })
		end
		for _, product in ShopDefs.PRODUCTS do
			table.insert(entries, { def = product, owned = false, kind = "product" })
		end
		for index, entry in entries do
			local def = entry.def
			local accent = def.color or colors.violet
			local price = livePrice(def.id, if entry.kind == "pass" then Enum.InfoType.GamePass else Enum.InfoType.Product, def.price)
			local card = new("Frame", { BackgroundColor3 = colors.panel2, LayoutOrder = index, Parent = passGrid }, {
				UI.corner(14),
				UI.stroke(accent, 1, 0.45),
				UI.padding(16),
				UI.label(def.title, 24, accent, UI.fontBlack, { Size = UDim2.new(1, 0, 0, 30) }),
			})
			for line, perk in def.perks do
				UI.label(`•  {perk}`, 11, colors.text, UI.font, {
					Position = UDim2.fromOffset(0, 32 + line * 20),
					Size = UDim2.new(1, 0, 0, 16),
					Parent = card,
				})
			end
			local buy = UI.button(if entry.owned then "✓ Придбано" else `R$ {price}`, if entry.owned then Color3.fromHex("#13261f") else colors.amber, function()
				if entry.owned then
					return
				end
				if def.id == 0 then
					soon()
				elseif entry.kind == "pass" then
					MarketplaceService:PromptGamePassPurchase(player, def.id)
				else
					MarketplaceService:PromptProductPurchase(player, def.id)
				end
			end, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 38), TextSize = 14, Parent = card })
			if entry.owned then
				buy.TextColor3 = colors.green
				buy.AutoButtonColor = false
			end
		end

		-- Social bonuses.
		local social = section("Разом веселіше", "Бонуси за друзів і групу", 4,
			`Кожен друг на сервері: +{math.round(ShopDefs.FRIEND_XP_BONUS * 100)}% XP (до +{math.round(ShopDefs.FRIEND_XP_CAP * 100)}%). Учасник групи: +{math.round(ShopDefs.GROUP_XP_BONUS * 100)}% XP і разово +{Economy.formatPc(ShopDefs.GROUP_BONUS_PC)}.`)
		local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = social }, {
			UI.list(Enum.FillDirection.Horizontal, 12),
		})
		UI.button(`👥  Запросити друзів · зараз тут: {shop.friends or 0}`, colors.amber, function()
			local ok, canInvite = pcall(function()
				return SocialService:CanSendGameInviteAsync(player)
			end)
			if ok and canInvite then
				pcall(function()
					SocialService:PromptGameInvite(player)
				end)
			else
				context.toast("Запрошення зараз недоступні.", "info")
			end
		end, { Size = UDim2.fromOffset(320, 44), TextSize = 12, LayoutOrder = 1, Parent = row })
		if ShopDefs.GROUP_ID ~= 0 then
			UI.ghostButton(if shop.group then "✓ Ти в групі" else "⭐  Вступити в групу", function()
				if shop.group then
					return
				end
				pcall(function()
					GroupService:PromptJoinAsync(ShopDefs.GROUP_ID)
				end)
				context.toast("Після вступу перезайди в гру, щоб отримати бонус.", "info")
			end, { Size = UDim2.fromOffset(240, 44), TextSize = 12, LayoutOrder = 2, Parent = row })
		end
	end

	State.changed:Connect(render)
	return render
end
