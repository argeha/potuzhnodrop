--!strict
-- Duels: one skin each and a 50/50 coin. List a skin in this server's
-- showcase, accept a listing with a skin worth 65–145% of it, or duel a bot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local ResultView = require(script.Parent.Parent.ResultView)

local new = UI.new
local colors = UI.colors

local COIN_SECONDS = 3.6

type Stake = State.RoyaleStake

return function(frame: Frame, context: any)
	local localUserId = Players.LocalPlayer.UserId
	local selectedId: string? = nil
	local bot: { name: string, stake: Stake }? = nil
	local flipping = false
	local flipped: { [string]: boolean } = {}

	local render: () -> ()

	local tab = "open"
	local frameRoot = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = frame }, { UI.padding(20, 24) })

	-- Hero, as on the web "ПОТУЖНИЙ БІЙ".
	local hero = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, 0, 0, 104), Parent = frameRoot }, {
		UI.corner(16),
		UI.stroke(colors.border),
		UI.padding(18, 26),
	})
	UI.eyebrow("1v1 · синхронний раунд", colors.amber, { Parent = hero })
	UI.label("ПОТУЖНИЙ БІЙ", 50, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0.55, 0, 0, 54), Parent = hero })
	UI.label("Обери віртуальний предмет для відкритого 1v1 або прийми виклик іншого гравця. Жереб і результат сервер фіксує для обох профілів.", 12, colors.muted, UI.font, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0.42, 0, 0, 40),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Parent = hero,
	})

	-- Tab bar: "Відкриті бої" / "Створити бій".
	local tabBar = new("Frame", {
		BackgroundColor3 = colors.panel2,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 120),
		Size = UDim2.new(0.78, 0, 0, 50),
		Parent = frameRoot,
	}, { UI.corner(12), UI.stroke(colors.border), UI.padding(5), UI.list(Enum.FillDirection.Horizontal, 6) })
	local tabButtons: { [string]: TextButton } = {}
	for index, entry in { { id = "open", label = "⚔  Відкриті бої" }, { id = "create", label = "+  Створити бій" } } do
		local button = new("TextButton", {
			Text = entry.label,
			TextSize = 12,
			FontFace = UI.fontBold,
			BackgroundColor3 = Color3.fromHex("#13303a"),
			BackgroundTransparency = 1,
			TextColor3 = colors.muted,
			Size = UDim2.new(0.5, -3, 1, 0),
			LayoutOrder = index,
			Parent = tabBar,
		}, { UI.corner(9), UI.stroke(colors.cyan, 1, 1) })
		button.Activated:Connect(function()
			tab = entry.id
			render()
		end)
		tabButtons[entry.id] = button
	end

	local root = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 186), Size = UDim2.new(1, 0, 1, -186), Parent = frameRoot })

	local function column(title: string): Frame
		local panel = new("Frame", {
			BackgroundColor3 = colors.panel,
			Parent = root,
		}, { UI.corner(16), UI.stroke(colors.border), UI.padding(18) })
		UI.eyebrow(title, colors.cyan, { Parent = panel })
		return panel
	end

	local left = column("Твій предмет")
	local middle = column("Монетка")
	local right = column("Вітрина 1v1")
	UI.label("ВІДКРИТІ БОЇ", 26, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -160, 0, 30), Parent = right })
	UI.label("Прийми виклик, обери предмет у межах 65–145% — сервер зафіксує прозорий результат.", 11, colors.muted, UI.font, {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, -160, 0, 14),
		Parent = right,
	})
	UI.ghostButton("+  Створити бій", function()
		tab = "create"
		render()
	end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(150, 38), TextSize = 12, Parent = right })

	local mySlot = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 150), Parent = left })
	local leftButtons = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 182),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = left,
	}, { UI.list(Enum.FillDirection.Vertical, 8) })

	local coin = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 30),
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = colors.amber,
		Parent = middle,
	}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), UI.stroke(colors.text, 3, 0.4) })
	local coinLabel = UI.label("🪙", 34, colors.bg, UI.fontBlack, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = coin,
	})
	local statusText = UI.label("Обери свій предмет", 15, colors.text, UI.fontBold, {
		Position = UDim2.fromOffset(0, 196),
		Size = UDim2.new(1, 0, 0, 40),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = middle,
	})
	local opponentSlot = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 244), Size = UDim2.new(1, 0, 0, 130), Parent = middle })
	local middleButtons = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 384),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = middle,
	}, { UI.list(Enum.FillDirection.Vertical, 8) })

	local listingsScroll = UI.scroll({ Position = UDim2.fromOffset(0, 72), Size = UDim2.new(1, 0, 1, -72), Parent = right })
	new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 150), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder, Parent = listingsScroll })

	-- Helpers ------------------------------------------------------------------

	local function selectedItem(): State.PublicItem?
		if not selectedId or not State.profile then
			return nil
		end
		for _, item in State.profile.inventory do
			if item.id == selectedId then
				return item
			end
		end
		return nil
	end

	local function myListing(): State.DuelListing?
		for _, listing in State.duels do
			if listing.status ~= "settled" and (listing.owner.userId == localUserId or (listing.challenger and listing.challenger.userId == localUserId)) then
				return listing
			end
		end
		return nil
	end

	local function stakeCard(parent: Instance, stake: Stake, footer: string?, height: number)
		local skin = Catalog.byId[stake.skin]
		if skin then
			UI.itemCard({ skin = skin, wear = stake.wear, price = stake.price, footer = footer, size = UDim2.new(1, 0, 0, height) }).Parent = parent
		end
	end

	-- Flips the coin and lands on the winner's face.
	local function flip(youWin: boolean, opponentName: string)
		flipping = true
		local turns = 13 + math.random(0, 4) * 2 + (if youWin then 0 else 1)
		local step = COIN_SECONDS / turns
		for turn = 1, turns do
			local shrink = TweenService:Create(coin, TweenInfo.new(step / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { Size = UDim2.fromOffset(4, 150) })
			shrink:Play()
			shrink.Completed:Wait()
			local yours = turn % 2 == 0
			coin.BackgroundColor3 = if yours then colors.amber else colors.red
			coinLabel.Text = if yours then "ТИ" else string.upper(string.sub(opponentName, 1, 8))
			local grow = TweenService:Create(coin, TweenInfo.new(step / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(150, 150) })
			grow:Play()
			grow.Completed:Wait()
			step *= 1.04
		end
		coin.BackgroundColor3 = if youWin then colors.amber else colors.red
		coinLabel.Text = if youWin then "ТИ" else string.upper(string.sub(opponentName, 1, 8))
		flipping = false
	end

	local function showResult(youWin: boolean, own: Stake, other: Stake, opponentName: string)
		local otherSkin = Catalog.byId[other.skin]
		local name = if otherSkin then Catalog.displayName(otherSkin) else "предмет"
		ResultView.show(context.gui, {
			eyebrow = "ДУЕЛЬ",
			title = if youWin then "ПЕРЕМОГА!" else "НЕВДАЧА",
			text = if youWin
				then `🪙 Монетка впала на ТВОЮ сторону! Ти забираєш «{name}».`
				else `🪙 Монетка впала на сторону {opponentName}. Твій предмет вибуває з раунду.`,
			accent = if youWin then colors.green else colors.red,
			skin = otherSkin,
			wear = other.wear,
			price = other.price,
			missed = not youWin,
			metrics = {
				{ label = "ТВІЙ ПРЕДМЕТ", value = Economy.formatPc(own.price) },
				{ label = "СУПЕРНИК", value = Economy.formatPc(other.price) },
				{ label = "XP", value = if youWin then `+{Config.XP_DUEL_WIN}` else `+{Config.XP_DUEL_LOSS}` },
			},
			actions = { { label = "Закрити", onClick = function(close)
				close()
			end } },
		})
	end

	-- Picker -------------------------------------------------------------------

	-- range: price window of an open listing; onPick replaces the default choice.
	local function openPicker(range: { min: number, max: number }?, onPick: ((string) -> ())?)
		if flipping or myListing() then
			return
		end
		local profile = State.profile
		if not profile or #profile.inventory == 0 then
			context.toast("Інвентар порожній", "error")
			return
		end
		local panel, close = UI.overlay(context.gui, Vector2.new(980, 720))
		UI.closeButton(panel, close)
		local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, { UI.padding(24) })
		UI.label("ОБЕРИ ПРЕДМЕТ ДЛЯ БОЮ", 22, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 28), Parent = inner })
		UI.label(if range then `Потрібен предмет за {Economy.formatPc(range.min)} – {Economy.formatPc(range.max)}` else "Шанс завжди 50%", 11, colors.muted, UI.font, {
			Position = UDim2.fromOffset(0, 30),
			Parent = inner,
		})
		local scroll = UI.scroll({ Position = UDim2.fromOffset(0, 56), Size = UDim2.new(1, 0, 1, -56), Parent = inner })
		UI.grid(Vector2.new(172, 150), 10).Parent = scroll
		local items = table.clone(profile.inventory)
		table.sort(items, function(a, b)
			return if a.price == b.price then a.at > b.at else a.price > b.price
		end)
		local shown = 0
		for index = 1, #items do
			local item = items[index]
			local skin = Catalog.byId[item.skin]
			local inRange = not range or (item.price >= range.min and item.price <= range.max)
			if skin and item.price > 0 and not item.bound and inRange and shown < 200 then
				shown += 1
				local card = UI.itemCard({
					skin = skin,
					wear = item.wear,
					price = item.price,
					size = UDim2.fromOffset(172, 150),
					onClick = function()
						selectedId = item.id
						bot = nil
						close()
						if onPick then
							onPick(item.id)
						else
							render()
						end
					end,
				})
				card.LayoutOrder = index
				card.Parent = scroll
			end
		end
	end

	-- Actions ------------------------------------------------------------------

	local function loadBot()
		local item = selectedItem()
		if not item then
			return
		end
		local result = State.call("duelBotPreview", { itemId = item.id })
		if result.ok then
			bot = result.bot
		else
			context.toast(result.error or "Бот не знайшов предмет.", "error")
		end
		render()
	end

	local function fightBot()
		local item = selectedItem()
		if flipping or not item or not bot then
			return
		end
		local result = State.call("duelBotStart", { itemId = item.id })
		if not result.ok then
			context.toast(result.error or "Бій не почався.", "error")
			bot = nil
			render()
			return
		end
		selectedId = nil
		statusText.Text = "Монетка в повітрі…"
		flip(result.win, result.bot.name)
		showResult(result.win, result.own, result.bot.stake, result.bot.name)
		bot = nil
		render()
	end

	local function listItem()
		local item = selectedItem()
		if not item then
			return
		end
		local result = State.call("duelCreate", { itemId = item.id })
		if result.ok then
			selectedId = nil
			bot = nil
			context.toast("Твій бій у вітрині. Чекаємо суперника.", "success")
		else
			context.toast(result.error or "Не вдалося виставити бій.", "error")
		end
		render()
	end

	local function accept(listing: State.DuelListing)
		local item = selectedItem()
		if not item then
			context.toast("Спочатку обери свій предмет.", "error")
			return
		end
		local result = State.call("duelAccept", { listingId = listing.id, itemId = item.id })
		if result.ok then
			selectedId = nil
			bot = nil
		else
			context.toast(result.error or "Не вдалося прийняти бій.", "error")
		end
		render()
	end

	-- Live coin for a settled listing the player took part in.
	local function watchSettled()
		if flipping then
			return
		end
		for _, listing in State.duels do
			local challenger = listing.challenger
			if listing.status == "settled" and challenger and not flipped[listing.id]
				and (listing.owner.userId == localUserId or challenger.userId == localUserId) then
				flipped[listing.id] = true
				local mine = if listing.owner.userId == localUserId then listing.owner else challenger
				local other = if mine == listing.owner then challenger else listing.owner
				local youWin = listing.winnerUserId == localUserId
				task.spawn(function()
					statusText.Text = "Монетка в повітрі…"
					flip(youWin, other.name)
					showResult(youWin, mine.stake, other.stake, other.name)
					render()
				end)
				return
			end
		end
	end

	-- Rendering ------------------------------------------------------------------

	render = function()
		if not frame.Visible or flipping then
			return
		end
		local item = selectedItem()
		local listing = myListing()
		local function pickAny()
			openPicker()
		end

		-- An active duel always shows the coin.
		if listing then
			tab = "create"
		end
		for id, button in tabButtons do
			local active = id == tab
			button.BackgroundTransparency = if active then 0 else 1
			button.TextColor3 = if active then colors.text else colors.muted
			local stroke = button:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = if active then 0.4 else 1
			end
		end
		right.Visible = tab == "open"
		right.Size = UDim2.fromScale(1, 1)
		left.Visible = tab == "create"
		middle.Visible = tab == "create"
		left.Size = UDim2.new(0.4, -8, 1, 0)
		middle.Position = UDim2.new(0.4, 8, 0, 0)
		middle.Size = UDim2.new(0.6, -8, 1, 0)

		UI.clear(mySlot)
		UI.clear(leftButtons)
		if listing then
			local mine = if listing.owner.userId == localUserId then listing.owner else listing.challenger
			if mine then
				stakeCard(mySlot, mine.stake, "Заблоковано в бою", 150)
			end
		elseif item then
			local skin = Catalog.byId[item.skin]
			if skin then
				UI.itemCard({ skin = skin, wear = item.wear, price = item.price, size = UDim2.new(1, 0, 0, 150) }).Parent = mySlot
			end
		else
			UI.ghostButton("+ Обрати предмет", pickAny, { Size = UDim2.fromScale(1, 1), TextSize = 16, Parent = mySlot })
		end
		if not listing then
			UI.ghostButton("Змінити предмет", pickAny, { Size = UDim2.new(1, 0, 0, 36), TextSize = 13, LayoutOrder = 1, Parent = leftButtons })
			if item then
				UI.button("Виставити у вітрину", colors.cyan, listItem, { Size = UDim2.new(1, 0, 0, 40), TextSize = 13, LayoutOrder = 2, Parent = leftButtons })
				UI.label(
					`Суперник ставить предмет за {Economy.formatPc(item.price * Config.DUEL_MIN_RATIO)} – {Economy.formatPc(item.price * Config.DUEL_MAX_RATIO)}. Заявка діє 10 хв.`,
					11,
					colors.muted,
					UI.font,
					{ LayoutOrder = 3, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, 0, 0, 30), Parent = leftButtons }
				)
			end
		end

		UI.clear(opponentSlot)
		UI.clear(middleButtons)
		coin.BackgroundColor3 = colors.amber
		coinLabel.Text = "🪙"
		if listing then
			local challenger = listing.challenger
			if listing.status == "open" then
				local left = math.max(0, math.floor(listing.expiresAt - workspace:GetServerTimeNow()))
				statusText.Text = `Твій бій у вітрині. Чекаємо суперника · {left // 60}:{string.format("%02d", left % 60)}`
				UI.button("Скасувати й забрати скін", colors.red, function()
					local result = State.call("duelCancel")
					if not result.ok then
						context.toast(result.error or "Не вдалося скасувати.", "error")
					end
					render()
				end, { Size = UDim2.new(1, 0, 0, 40), TextSize = 13, LayoutOrder = 1, Parent = middleButtons })
			elseif challenger then
				local other = if listing.owner.userId == localUserId then challenger else listing.owner
				statusText.Text = `Суперник: {other.name}. Монетка через {math.max(1, math.ceil(listing.startAt - workspace:GetServerTimeNow()))}`
				stakeCard(opponentSlot, other.stake, other.name, 130)
			end
		elseif item then
			if bot then
				statusText.Text = `Суперник: {bot.name} (бот). Шанс 50%.`
				stakeCard(opponentSlot, bot.stake, bot.name, 130)
				UI.button("Битися з ботом", colors.amber, function()
					task.spawn(fightBot)
				end, { Size = UDim2.new(1, 0, 0, 44), TextSize = 15, LayoutOrder = 1, Parent = middleButtons })
				UI.ghostButton("Інший бот", function()
					task.spawn(loadBot)
				end, { Size = UDim2.new(1, 0, 0, 36), TextSize = 13, LayoutOrder = 2, Parent = middleButtons })
			else
				statusText.Text = "Прийми бій із вітрини, вистав свій або грай із ботом."
				UI.ghostButton("Знайти бота", function()
					task.spawn(loadBot)
				end, { Size = UDim2.new(1, 0, 0, 40), TextSize = 13, LayoutOrder = 1, Parent = middleButtons })
			end
		else
			statusText.Text = "Обери свій предмет"
		end

		UI.clear(listingsScroll)
		local shown = 0
		for _, entry in State.duels do
			if entry.status == "settled" then
				continue
			end
			shown += 1
			local own = entry.owner.userId == localUserId
			local card = new("Frame", {
				BackgroundColor3 = colors.panel2,
				Size = UDim2.new(1, -8, 0, 150),
				LayoutOrder = shown,
				Parent = listingsScroll,
			}, { UI.corner(10), UI.stroke(if own then colors.cyan else colors.border), UI.padding(8) })
			UI.label(`{entry.owner.name}{if own then " (ти)" else ""} · {if entry.status == "open" then "чекає" else "монетка…"}`, 13, colors.text, UI.fontBlack, { Parent = card })
			local slot = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, -130, 0, 112), Parent = card })
			stakeCard(slot, entry.owner.stake, nil, 112)
			local fits = item ~= nil and entry.owner.stake.price > 0
				and item.price / entry.owner.stake.price >= Config.DUEL_MIN_RATIO
				and item.price / entry.owner.stake.price <= Config.DUEL_MAX_RATIO
			if entry.status == "open" and not own and not listing then
				local range = { min = entry.owner.stake.price * Config.DUEL_MIN_RATIO, max = entry.owner.stake.price * Config.DUEL_MAX_RATIO }
				local button = UI.button(if fits then "Прийняти" else "Обрати предмет", if fits then colors.amber else colors.panel2, function()
					if fits then
						accept(entry)
					else
						openPicker(range, function()
							accept(entry)
						end)
					end
				end, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, 0, 0.5, 10),
					Size = UDim2.fromOffset(122, 40),
					TextSize = 12,
					TextWrapped = true,
					Parent = card,
				})
				if not fits then
					button.TextColor3 = colors.cyan
				end
			end
		end
		if shown == 0 then
			new("Frame", { BackgroundColor3 = Color3.fromHex("#0b111a"), Parent = listingsScroll }, {
				UI.corner(12),
				UI.stroke(Color3.fromHex("#3a4558")),
				UI.label("✦  Поки немає відкритих боїв. Створи перший у вкладці «Створити бій».", 12, colors.muted, UI.fontBold, {
					Size = UDim2.fromScale(1, 1),
					TextXAlignment = Enum.TextXAlignment.Center,
					TextWrapped = true,
				}),
			})
		end
		watchSettled()
	end

	State.duelsChanged:Connect(function()
		render()
	end)
	State.changed:Connect(function()
		render()
	end)
	task.spawn(function()
		while frame.Parent do
			task.wait(1)
			if frame.Visible and myListing() then
				render()
			end
		end
	end)
	return render
end
