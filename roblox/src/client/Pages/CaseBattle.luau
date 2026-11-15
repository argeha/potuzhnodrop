--!strict
-- Case Battle lobby in the web layout: hero, "01 · Обери кейси" grid with
-- quantity steppers and the sticky "02 · Налаштуй бій" cart; the room list
-- opens as its own view ("До списку кімнат"). Up to 50 cases for 2–4 seats.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds) :: { [string]: string }
local BattleCatalog = require(Shared.BattleCatalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local BattleRoom = require(script.Parent.Parent.BattleRoom)

local new = UI.new
local colors = UI.colors

type CartEntry = { id: string, count: number }

local KIND_LABELS = { weapons = "Зброя", knives = "Ножі", gloves = "Рукавиці" }
local CENTER = Enum.TextXAlignment.Center
-- Mixed battle cases reuse the artwork of their base case.
local ARTWORK = { urban_mix = "budget_covert", blade_signal = "knife_club", glove_signal = "sport_gloves", elite_mix = "covert_ops" }

local function caseName(id: string): string
	local battleCase = BattleCatalog.get(id)
	return if battleCase then battleCase.name else id
end

local function showOdds(context: any, battleCase: BattleCatalog.BattleCase)
	local panel, close = UI.overlay(context.gui, Vector2.new(1000, 760))
	UI.closeButton(panel, close)
	local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, { UI.padding(24) })
	UI.label(`{string.upper(battleCase.name)} · {Economy.formatPc(battleCase.cost)}`, 12, colors.amber, UI.fontBold, { Size = UDim2.new(1, -60, 0, 16), Parent = inner })
	UI.label(`СКЛАД І ШАНСИ ({#battleCase.pool} СКІНІВ)`, 30, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, -60, 0, 36), Parent = inner })
	UI.label("Шанси Case Battle: покращені рівні, до 96% очікуваної вартості.", 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 54), Parent = inner })
	local scroll = UI.scroll({ Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 1, -80), Parent = inner })
	UI.padding(2).Parent = scroll
	new("UIGridLayout", { CellSize = UDim2.new(0.25, -12, 0, 150), CellPadding = UDim2.fromOffset(14, 14), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
	for index, entry in battleCase.pool do
		local low, high = Economy.wearPriceRange(entry.skin)
		local card = UI.itemCard({
			skin = entry.skin,
			priceText = if low == high then Economy.formatPc(low) else `{Economy.formatPc(low)} – {Economy.formatPc(high)}`,
		})
		UI.badge(`Chance {Economy.formatChance(battleCase.weights[index] * 100)}`, Color3.fromHex("#fca5a5"), {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -8, 0, 8),
			ZIndex = 3,
			Parent = card,
		})
		card.LayoutOrder = index
		card.Parent = scroll
	end
end

-- Case artwork or a drawn box in the case theme.
local function caseArt(parent: Instance, id: string, theme: string)
	local image = AssetIds[`case/{ARTWORK[id] or id}`]
	if image then
		new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 4),
			Size = UDim2.new(0.8, 0, 0, 86),
			Parent = parent,
		})
		return
	end
	local palette = Config.CASE_THEMES[theme] or Config.CASE_THEMES.gray
	local box = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 30),
		Size = UDim2.fromOffset(80, 50),
		Parent = parent,
	}, {
		UI.corner(8),
		UI.stroke(palette.accent, 2),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(palette.c1, palette.c2) }),
	})
	new("Frame", { BackgroundColor3 = palette.accent, Position = UDim2.new(-0.06, 0, -0.32, 0), Size = UDim2.fromScale(1.12, 0.32), Parent = box }, { UI.corner(6) })
end

return function(frame: Frame, context: any)
	local localUserId = Players.LocalPlayer.UserId
	local capacity = 2
	local cart: { CartEntry } = {}
	local view = "builder"
	local openRoomId: string? = nil
	local closeRoom: (() -> ())? = nil
	local busy = false
	local render: () -> ()

	local lobby = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = lobby
	UI.list(Enum.FillDirection.Vertical, 16).Parent = lobby
	local roomHolder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false, Parent = frame })

	-- Hero.
	local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 132), LayoutOrder = 1, Parent = lobby })
	UI.eyebrow("Однакові кейси · різні дропи", colors.cyan, { Parent = hero })
	UI.label('CASE <font color="#f6c64a">BATTLE</font>', 58, colors.text, UI.fontBlack, {
		RichText = true,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, -220, 0, 62),
		Parent = hero,
	})
	UI.label("Збери набір кейсів. Найбільша сума дропів забирає всю колекцію бою.", 13, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 80), Parent = hero })
	UI.label(`{BattleCatalog.XP_PER_CASE} XP за кожен свій кейс після завершеного бою. Діє бонус престижу.`, 11, colors.dim, UI.font, { Position = UDim2.fromOffset(0, 106), Parent = hero })
	local viewButton = UI.ghostButton("До списку кімнат", function() end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 30),
		Size = UDim2.fromOffset(190, 42),
		TextSize = 12,
		Parent = hero,
	})

	-- Builder view: catalogue + cart.
	local builder = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = lobby })
	local catalogPanel = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -376, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = builder,
	}, { UI.corner(18), UI.stroke(colors.border), UI.padding(22), UI.list(Enum.FillDirection.Vertical, 16) })
	local catalogHead = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = catalogPanel })
	UI.eyebrow("01 · Обери кейси", colors.cyan, { Parent = catalogHead })
	UI.label("Твій набір", 22, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(0.6, 0, 0, 26), Parent = catalogHead })
	UI.label("Однаковий для всіх учасників", 11, colors.dim, UI.font, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 22),
		Size = UDim2.new(0.4, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = catalogHead,
	})
	local catalogGrid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = catalogPanel }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 0, 220), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local cartPanel = new("Frame", {
		BackgroundColor3 = colors.panel,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(360, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = builder,
	}, { UI.corner(18), UI.stroke(colors.border), UI.padding(22), UI.list(Enum.FillDirection.Vertical, 12) })
	UI.eyebrow("02 · Налаштуй бій", colors.cyan, { LayoutOrder = 1, Parent = cartPanel })
	UI.label("Кошик кейсів", 22, colors.text, UI.fontBold, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 26), Parent = cartPanel })
	UI.label("Гравців у кімнаті", 11, colors.muted, UI.font, { LayoutOrder = 3, Parent = cartPanel })
	local seatsRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 4, Parent = cartPanel }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local costRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 5, Parent = cartPanel })
	UI.label("Участь для кожного", 12, colors.text, UI.fontBold, { Size = UDim2.new(0.6, 0, 1, 0), Parent = costRow })
	local costText = UI.label("0 PC", 22, colors.gold, UI.fontBlack, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = costRow,
	})
	local countText = UI.label("", 10, colors.dim, UI.font, { LayoutOrder = 6, Parent = cartPanel })
	local createButton = UI.button("Створити Case Battle", colors.amber, function() end, { Size = UDim2.new(1, 0, 0, 46), TextSize = 13, LayoutOrder = 7, Parent = cartPanel })
	local cartList = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 8, Parent = cartPanel }, {
		UI.list(Enum.FillDirection.Vertical, 6),
	})
	UI.ghostButton("Очистити кошик", function()
		cart = {}
		render()
	end, { Size = UDim2.new(1, 0, 0, 38), TextSize = 12, LayoutOrder = 9, Parent = cartPanel })
	UI.label("Сума всіх обраних кейсів. До старту можна вийти й повернути внесок.", 10, colors.dim, UI.font, {
		LayoutOrder = 10,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, 28),
		Parent = cartPanel,
	})

	-- Rooms view.
	local roomsPanel = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Visible = false,
		Parent = lobby,
	}, { UI.corner(18), UI.stroke(colors.border), UI.padding(22), UI.list(Enum.FillDirection.Vertical, 10) })
	local roomsTitle = UI.label("", 22, colors.text, UI.fontBold, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 26), Parent = roomsPanel })
	local roomsList = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = roomsPanel }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 104), CellPadding = UDim2.fromOffset(12, 12), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	viewButton.Activated:Connect(function()
		view = if view == "builder" then "rooms" else "builder"
		render()
	end)

	-- Cart helpers -----------------------------------------------------------------------

	local function cartCases(): { string }
		local list = {}
		for _, entry in cart do
			for _ = 1, entry.count do
				table.insert(list, entry.id)
			end
		end
		return list
	end

	local function cartCost(): number
		local total = 0
		for _, entry in cart do
			local battleCase = BattleCatalog.get(entry.id)
			if battleCase then
				total += battleCase.cost * entry.count
			end
		end
		return Economy.roundPc(total)
	end

	local function countOf(id: string): number
		for _, entry in cart do
			if entry.id == id then
				return entry.count
			end
		end
		return 0
	end

	-- Quantity steppers keep one entry per case, in the order first added.
	local function change(id: string, delta: number)
		if delta > 0 and #cartCases() >= BattleCatalog.MAX_CASES then
			context.toast(`У бою до {BattleCatalog.MAX_CASES} кейсів.`, "error")
			return
		end
		for index, entry in cart do
			if entry.id == id then
				entry.count += delta
				if entry.count <= 0 then
					table.remove(cart, index)
				end
				render()
				return
			end
		end
		if delta > 0 then
			table.insert(cart, { id = id, count = 1 })
			render()
		end
	end

	-- Rooms ---------------------------------------------------------------------------------

	local function enterRoom(id: string)
		if closeRoom then
			closeRoom()
		end
		openRoomId = id
		lobby.Visible = false
		roomHolder.Visible = true
		local function back()
			if closeRoom then
				closeRoom()
			end
			closeRoom = nil
			openRoomId = nil
			roomHolder.Visible = false
			lobby.Visible = true
			render()
		end
		closeRoom = BattleRoom.mount(roomHolder, context, id, {
			back = back,
			repeatSet = function(room)
				-- Copies order, repeats and seats at current prices; creates nothing.
				cart = {}
				for _, caseId in room.cases do
					local last = cart[#cart]
					if last and last.id == caseId then
						last.count += 1
					else
						table.insert(cart, { id = caseId, count = 1 })
					end
				end
				capacity = room.capacity
				view = "builder"
				back()
			end,
		})
	end

	local function join(room: State.BattleRoom)
		if busy then
			return
		end
		busy = true
		local result = State.call("battleJoin", { roomId = room.id, expectedCost = room.cost })
		busy = false
		if result.ok then
			enterRoom(room.id)
		else
			context.toast(result.error or "Не вдалося приєднатися.", "error")
		end
	end

	local function renderRooms()
		UI.clear(roomsList)
		roomsTitle.Text = `Кімнати на сервері · {#State.rooms}`
		if #State.rooms == 0 then
			UI.label("Поки немає кімнат. Збери набір і створи першу!", 13, colors.muted, UI.font, { Parent = roomsList })
		end
		for index, room in State.rooms do
			local mine = false
			for _, seat in room.players do
				if seat.userId == localUserId then
					mine = true
				end
			end
			local counts, names = {}, {}
			for _, id in room.cases do
				if not counts[id] then
					table.insert(names, id)
				end
				counts[id] = (counts[id] or 0) + 1
			end
			local parts = {}
			for _, id in names do
				table.insert(parts, `{caseName(id)} ×{counts[id]}`)
			end
			local seatNames = {}
			for _, seat in room.players do
				table.insert(seatNames, seat.name)
			end
			local status = if room.status == "open" then `Очікує · {#room.players} / {room.capacity}` elseif room.status == "settled" then "Завершено" else "Іде бій"
			local card = new("Frame", { BackgroundColor3 = Color3.fromHex("#0f1620"), LayoutOrder = index, Parent = roomsList }, {
				UI.corner(12),
				UI.stroke(if mine then colors.amber else colors.border, 1, if mine then 0.4 else 0),
				UI.padding(12, 14),
			})
			UI.badge(status, if room.status == "open" then colors.green else colors.muted, { Parent = card })
			UI.label(`{#room.cases} кейсів · {table.concat(parts, ", ")}`, 12, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, -150, 0, 16), Parent = card })
			UI.label(table.concat(seatNames, ", "), 10, colors.dim, UI.font, { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, -150, 0, 14), Parent = card })
			UI.label(Economy.formatPc(room.cost), 18, colors.gold, UI.fontBlack, { Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, -150, 0, 22), Parent = card })
			local canJoin = room.status == "open" and not mine and #room.players < room.capacity
			local button = if canJoin
				then UI.button("Приєднатися", colors.amber, function()
					join(room)
				end)
				else UI.ghostButton(if mine then "Моя кімната" else "Дивитися", function()
					enterRoom(room.id)
				end)
			button.AnchorPoint = Vector2.new(1, 0.5)
			button.Position = UDim2.fromScale(1, 0.5)
			button.Size = UDim2.fromOffset(136, 40)
			button.TextSize = 12
			button.Parent = card
		end
	end

	-- Catalogue cards (built once; counts refresh in render).
	local countLabels: { [string]: TextLabel } = {}
	for index, battleCase in BattleCatalog.list() do
		local card = new("Frame", { BackgroundColor3 = Color3.fromHex("#101824"), LayoutOrder = index, Parent = catalogGrid }, {
			UI.corner(12),
			UI.stroke(Color3.fromHex("#283444")),
			UI.padding(12),
		})
		caseArt(card, battleCase.id, battleCase.theme)
		if battleCase.mixed then
			UI.badge("MIX", colors.amber, { Parent = card })
		end
		UI.label(battleCase.name, 12, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 96), TextXAlignment = CENTER, Parent = card })
		local kinds = {}
		for _, kind in battleCase.kinds do
			table.insert(kinds, KIND_LABELS[kind] or kind)
		end
		UI.label(table.concat(kinds, " · "), 10, colors.cyan, UI.font, { Position = UDim2.fromOffset(0, 114), TextXAlignment = CENTER, Parent = card })
		UI.label(Economy.formatPc(battleCase.cost), 12, colors.gold, UI.fontBold, { Position = UDim2.fromOffset(0, 134), TextXAlignment = CENTER, Parent = card })
		local stepper = new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 156),
			Size = UDim2.fromOffset(120, 34),
			Parent = card,
		})
		local minus = UI.ghostButton("−", function()
			change(battleCase.id, -1)
		end, { Size = UDim2.fromOffset(34, 34), TextSize = 18, Parent = stepper })
		minus.TextColor3 = Color3.fromHex("#f6d67c")
		countLabels[battleCase.id] = UI.label("0", 13, colors.text, UI.fontBold, {
			Position = UDim2.fromOffset(34, 0),
			Size = UDim2.fromOffset(52, 34),
			TextXAlignment = CENTER,
			Parent = stepper,
		})
		local plus = UI.ghostButton("+", function()
			change(battleCase.id, 1)
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(34, 34), TextSize = 18, Parent = stepper })
		plus.TextColor3 = Color3.fromHex("#f6d67c")
		local odds = new("TextButton", {
			Text = "Склад і шанси",
			TextSize = 10,
			FontFace = UI.font,
			TextColor3 = colors.cyan,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.new(1, 0, 0, 14),
			Parent = card,
		})
		odds.Activated:Connect(function()
			showOdds(context, battleCase)
		end)
	end

	createButton.Activated:Connect(function()
		local cases = cartCases()
		if busy or #cases == 0 then
			return
		end
		busy = true
		local result = State.call("battleCreate", { capacity = capacity, cases = cases, expectedCost = cartCost() })
		busy = false
		if result.ok then
			cart = {}
			enterRoom(result.roomId)
		else
			context.toast(result.error or "Не вдалося створити бій.", "error")
		end
	end)

	render = function()
		if not frame.Visible then
			return
		end
		viewButton.Text = if view == "builder" then "До списку кімнат" else "← До набору"
		builder.Visible = view == "builder"
		roomsPanel.Visible = view == "rooms"
		for players = BattleCatalog.MIN_PLAYERS, BattleCatalog.MAX_PLAYERS do
			local old = seatsRow:FindFirstChild(`Seats{players}`)
			if old then
				old:Destroy()
			end
			local pill = UI.pill(`{players} гравці`, nil, players == capacity, function()
				capacity = players
				render()
			end)
			pill.Name = `Seats{players}`
			pill.LayoutOrder = players
			pill.Parent = seatsRow
		end
		for id, label in countLabels do
			label.Text = tostring(countOf(id))
		end
		local count = #cartCases()
		costText.Text = Economy.formatPc(cartCost())
		countText.Text = `{count} / {BattleCatalog.MAX_CASES} · Це порядок раундів бою`
		createButton.BackgroundColor3 = if count > 0 and not busy then colors.amber else Color3.fromHex("#5a4a22")
		createButton.TextColor3 = if count > 0 and not busy then colors.goldText else Color3.fromHex("#b9a26a")
		UI.clear(cartList)
		if #cart == 0 then
			UI.label("Додай перший кейс ліворуч.", 12, colors.muted, UI.font, { Parent = cartList })
		end
		for index, entry in cart do
			local battleCase = BattleCatalog.get(entry.id)
			new("Frame", { BackgroundColor3 = Color3.fromHex("#0f1620"), Size = UDim2.new(1, 0, 0, 34), LayoutOrder = index, Parent = cartList }, {
				UI.corner(8),
				UI.stroke(colors.border),
				UI.padding(0, 10),
				UI.label(`{index}. {caseName(entry.id)} × {entry.count}`, 12, colors.text, UI.fontBold, { Size = UDim2.new(0.65, 0, 1, 0) }),
				UI.label(if battleCase then Economy.formatPc(battleCase.cost * entry.count) else "", 12, colors.gold, UI.fontBold, {
					Position = UDim2.fromScale(0.65, 0),
					Size = UDim2.new(0.35, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
		end
		if view == "rooms" then
			renderRooms()
		end
		-- Your own running seat always opens its room.
		if not openRoomId then
			for _, room in State.rooms do
				if room.status ~= "settled" then
					for _, seat in room.players do
						if seat.userId == localUserId then
							enterRoom(room.id)
							return
						end
					end
				end
			end
		end
	end

	State.roomsChanged:Connect(function()
		if lobby.Visible then
			render()
		end
	end)
	return render
end
