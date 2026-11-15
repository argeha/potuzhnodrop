--!strict
-- Upgrader in the web layout: "Внесок" slot (one skin, 2–10 skins or PC),
-- the chance gauge with multiplier presets in the middle and the "Ціль"
-- slot. Inventory and catalogue open as pickers. The server rolls; the
-- gauge needle only replays where that roll landed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local ResultView = require(script.Parent.Parent.ResultView)

local new = UI.new
local colors = UI.colors

local PICKER_PAGE = 60
local SPIN_SECONDS = 3.2
local SPIN_TURNS = 5
local SEGMENTS = 72
local PRESETS = { 1.5, 2, 5, 10, 20, 50 }
local MODES = {
	{ id = "skin", label = "Скін" },
	{ id = "multi", label = "Мульти" },
	{ id = "balance", label = "Кредити" },
}
local STAKES = { 1, 5, 10, 25, 50 }
local CENTER = Enum.TextXAlignment.Center

type Variant = Economy.Variant

return function(frame: Frame, context: any)
	local mode = "skin"
	local selected: { string } = {}
	local stake = 0
	local target: Variant? = nil
	local spinning = false
	local fast = false
	local render: () -> ()

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll

	local hero = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 92),
		LayoutOrder = 1,
		Parent = scroll,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(18, 24) })
	UI.label("АПГРЕЙД", 44, colors.text, UI.fontBlack, { Size = UDim2.new(1, 0, 0, 48), Parent = hero })
	UI.label("Обери внесок і ціль. Перевір шанс до запуску.", 12, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 50), Parent = hero })

	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 560), LayoutOrder = 2, Parent = scroll }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -11, 1, 0), CellPadding = UDim2.fromOffset(16, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local function column(order: number, icon: string, title: string): (Frame, TextLabel)
		local panel = new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = order, Parent = row }, {
			UI.corner(16),
			UI.stroke(colors.border),
			UI.padding(16),
		})
		UI.label(`{icon}  {title}`, 15, colors.text, UI.fontBold, { Size = UDim2.new(1, -110, 0, 22), Parent = panel })
		local value = UI.label("0 PC", 18, colors.amber, UI.fontBlack, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(150, 22),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = panel,
		})
		return panel, value
	end

	-- Left: stake -------------------------------------------------------------------
	local left, leftValue = column(1, "⇧", "Внесок")
	local tabs = new("Frame", {
		BackgroundColor3 = colors.panel2,
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 44),
		Parent = left,
	}, { UI.corner(10), UI.stroke(colors.border), UI.padding(4), UI.list(Enum.FillDirection.Horizontal, 4) })
	local tabButtons: { [string]: TextButton } = {}
	local stakeSlot = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b111a"),
		Position = UDim2.fromOffset(0, 90),
		Size = UDim2.new(1, 0, 1, -146),
		ClipsDescendants = true,
		Parent = left,
	}, { UI.corner(12), UI.stroke(colors.border) })
	local inventoryButton = UI.ghostButton("▣  Інвентар", function() end, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		TextSize = 12,
		Parent = left,
	})

	-- Right: target -----------------------------------------------------------------
	local right, rightValue = column(3, "◎", "Ціль")
	local targetSlot = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b111a"),
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 1, -90),
		ClipsDescendants = true,
		Parent = right,
	}, { UI.corner(12), UI.stroke(colors.border) })
	local catalogButton = UI.ghostButton("▤  Каталог", function() end, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 44),
		TextSize = 12,
		Parent = right,
	})

	-- Middle: gauge -----------------------------------------------------------------
	local middle = new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = 2, Parent = row }, {
		UI.corner(16),
		UI.stroke(colors.border),
		UI.padding(16),
	})
	UI.label("ШАНС ВИГРАШУ", 10, colors.muted, UI.fontBold, { Size = UDim2.new(1, -120, 0, 14), Parent = middle })
	local chanceSmall = UI.label("—", 14, colors.amber, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -120, 0, 18), Parent = middle })
	local fastToggle = UI.ghostButton("Швидко: вимк.", function() end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(112, 30),
		TextSize = 11,
		Parent = middle,
	})
	fastToggle.Activated:Connect(function()
		fast = not fast
		fastToggle.Text = if fast then "Швидко: увімк." else "Швидко: вимк."
	end)
	local presetRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 34), Parent = middle }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / #PRESETS, -5, 1, 0), CellPadding = UDim2.fromOffset(6, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local gauge = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b111a"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 92),
		Size = UDim2.fromOffset(250, 250),
		Parent = middle,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.stroke(Color3.fromHex("#1b2433"), 2) })
	local segments: { Frame } = {}
	for index = 1, SEGMENTS do
		local angle = math.rad((index - 0.5) / SEGMENTS * 360 - 90)
		segments[index] = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#1d2735"),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.455, 0.5 + math.sin(angle) * 0.455),
			Size = UDim2.fromOffset(5, 14),
			Rotation = (index - 0.5) / SEGMENTS * 360,
			Parent = gauge,
		}, { UI.corner(2) })
	end
	local needle = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gauge,
	}, {
		new("Frame", {
			BackgroundColor3 = colors.text,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.02),
			Size = UDim2.fromOffset(4, 26),
		}, { UI.corner(2) }),
	})
	local inner = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0f1620"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.72, 0.72),
		Parent = gauge,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.stroke(Color3.fromHex("#263142")) })
	UI.label("МНОЖНИК", 10, colors.muted, UI.fontBold, { Position = UDim2.fromScale(0, 0.27), TextXAlignment = CENTER, Parent = inner })
	local multiplierText = UI.label("x0.00", 40, colors.text, UI.fontBlack, {
		Position = UDim2.fromScale(0, 0.36),
		Size = UDim2.new(1, 0, 0, 44),
		TextXAlignment = CENTER,
		Parent = inner,
	})
	local statusText = UI.label("ОБЕРИ ВНЕСОК", 10, colors.amber, UI.fontBold, { Position = UDim2.fromScale(0, 0.62), TextXAlignment = CENTER, Parent = inner })

	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#1b1810"),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -66),
		Size = UDim2.new(1, 0, 0, 38),
		Parent = middle,
	}, {
		UI.corner(10),
		UI.stroke(colors.amber, 1, 0.7),
		UI.label("Шанс = (внесок ÷ ціль) × 90%. Межі: 0.5–80%.", 11, colors.goldSoft, UI.font, { Size = UDim2.fromScale(1, 1), TextXAlignment = CENTER }),
	})
	local upgradeButton = UI.button("⚡  ОБЕРИ ВНЕСОК", colors.panel2, function() end, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 54),
		TextSize = 20,
		FontFace = UI.fontBlack,
		Parent = middle,
	})

	-- State helpers -------------------------------------------------------------------

	local function ownedById(): { [string]: State.PublicItem }
		local map = {}
		for _, item in if State.profile then State.profile.inventory else {} do
			map[item.id] = item
		end
		return map
	end

	local function inputValue(): number
		if mode == "balance" then
			return stake
		end
		local owned, total = ownedById(), 0
		for _, id in selected do
			local item = owned[id]
			if item then
				total += item.price
			end
		end
		return total
	end

	local function readiness(value: number, targetValue: number): (boolean, string)
		if mode == "multi" and #selected < Config.MULTI_INPUT_MIN then
			return false, `ДОДАЙ ЩЕ {Config.MULTI_INPUT_MIN - #selected}`
		elseif value <= 0 then
			return false, "ОБЕРИ ВНЕСОК"
		elseif targetValue <= 0 then
			return false, "ОБЕРИ ЦІЛЬ"
		elseif targetValue <= value then
			return false, "ЦІЛЬ МАЄ БУТИ ДОРОЖЧА"
		end
		return true, "АПГРЕЙД"
	end

	local function paintGauge(chance: number)
		local lit = math.round(chance / 100 * SEGMENTS)
		for index, segment in segments do
			segment.BackgroundColor3 = if index <= lit then colors.green else Color3.fromHex("#1d2735")
		end
	end

	local function emptySlot(slot: Frame, title: string, note: string, onClick: () -> ())
		local button = new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = slot })
		new("Frame", {
			BackgroundColor3 = Color3.fromHex("#151d29"),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(52, 52),
			Parent = button,
		}, {
			UI.corner(12),
			UI.stroke(colors.amber, 1, 0.55),
			UI.label("+", 30, colors.amber, UI.fontBlack, { Size = UDim2.fromScale(1, 1), TextXAlignment = CENTER }),
		})
		UI.label(title, 13, colors.text, UI.fontBold, { Position = UDim2.fromScale(0, 0.56), TextXAlignment = CENTER, Parent = button })
		UI.label(note, 10, colors.dim, UI.font, { Position = UDim2.new(0, 0, 0.56, 20), TextXAlignment = CENTER, Parent = button })
		button.Activated:Connect(onClick)
	end

	-- Pickers ---------------------------------------------------------------------------

	local function inventoryPicker()
		if spinning or mode == "balance" then
			return
		end
		local profile = State.profile
		if not profile or #profile.inventory == 0 then
			context.toast("Інвентар порожній", "error")
			return
		end
		local panel, close = UI.overlay(context.gui, Vector2.new(1000, 760))
		UI.closeButton(panel, close)
		local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, { UI.padding(24) })
		local title = UI.label("", 22, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 28), Parent = body })
		local picked = table.clone(selected)
		local limit = if mode == "skin" then 1 else Config.MULTI_INPUT_MAX
		UI.button("Готово", colors.amber, function()
			selected = picked
			close()
			render()
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -56, 0, 0), Size = UDim2.fromOffset(140, 36), Parent = body })
		local grid = UI.scroll({ Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -48), Parent = body })
		UI.grid(Vector2.new(172, 150), 10).Parent = grid
		local cards: { [string]: GuiObject } = {}
		local function refresh()
			title.Text = if mode == "skin" then "Обери предмет" else `Обрано {#picked} / {limit}`
			for id, card in cards do
				UI.setSelected(card, table.find(picked, id) ~= nil)
			end
		end
		local items = {}
		for _, item in profile.inventory do
			if not item.bound and item.price > 0 then
				table.insert(items, item)
			end
		end
		table.sort(items, function(a, b)
			return if a.price == b.price then a.at > b.at else a.price > b.price
		end)
		for index = 1, math.min(#items, 300) do
			local item = items[index]
			local skin = Catalog.byId[item.skin]
			if skin then
				local card = UI.itemCard({
					skin = skin,
					wear = item.wear,
					price = item.price,
					size = UDim2.fromOffset(172, 150),
					onClick = function()
						local position = table.find(picked, item.id)
						if position then
							table.remove(picked, position)
						elseif mode == "skin" then
							picked = { item.id }
							selected = picked
							close()
							render()
							return
						elseif #picked < limit then
							table.insert(picked, item.id)
						else
							context.toast(`Можна додати до {limit} скінів.`, "error")
						end
						refresh()
					end,
				})
				card.LayoutOrder = index
				card.Parent = grid
				cards[item.id] = card
			end
		end
		refresh()
	end

	local function catalogPicker()
		if spinning then
			return
		end
		local value = inputValue()
		local panel, close = UI.overlay(context.gui, Vector2.new(1000, 760))
		UI.closeButton(panel, close)
		local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, { UI.padding(24) })
		UI.label("КАТАЛОГ ЦІЛЕЙ", 22, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 28), Parent = body })
		UI.label(if value > 0 then `Дорожчі за внесок {Economy.formatPc(value)} · шанс на кожній картці` else "Спершу можна обрати внесок, тоді видно шанс", 11, colors.muted, UI.font, {
			Position = UDim2.fromOffset(0, 30),
			Parent = body,
		})
		local search = UI.textbox("Пошук скіна…", { Position = UDim2.fromOffset(0, 54), Parent = body })
		local grid = UI.scroll({ Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 1, -104), Parent = body })
		UI.list(Enum.FillDirection.Vertical, 10).Parent = grid
		local cells = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = grid }, {
			UI.grid(Vector2.new(172, 150), 10),
		})
		local shown = PICKER_PAGE
		local renderCells: () -> ()
		local more = UI.ghostButton("Показати ще", function()
			shown += PICKER_PAGE
			renderCells()
		end, { Size = UDim2.fromOffset(180, 36), LayoutOrder = 2, Parent = grid })
		renderCells = function()
			UI.clear(cells)
			local query = string.lower(search.Text)
			local list = Economy.variants()
			local count, hasMore = 0, false
			for index = if value > 0 then Economy.firstVariantAbove(list, value) else 1, #list do
				local variant = list[index]
				if query ~= "" and not string.find(string.lower(variant.skin.name), query, 1, true) then
					continue
				end
				if count >= shown then
					hasMore = true
					break
				end
				count += 1
				local card = UI.itemCard({
					skin = variant.skin,
					wear = variant.wear,
					price = variant.price,
					footer = if value > 0 then string.format("Шанс %.2f%%", Economy.upgradeChance(value, variant.price)) else nil,
					size = UDim2.fromOffset(172, 150),
					onClick = function()
						target = variant
						close()
						render()
					end,
				})
				card.LayoutOrder = count
				card.Parent = cells
			end
			more.Visible = hasMore
		end
		local token = 0
		search:GetPropertyChangedSignal("Text"):Connect(function()
			token += 1
			local mine = token
			task.delay(0.15, function()
				if mine == token then
					shown = PICKER_PAGE
					renderCells()
				end
			end)
		end)
		renderCells()
	end

	inventoryButton.Activated:Connect(inventoryPicker)
	catalogButton.Activated:Connect(catalogPicker)

	for index, entry in MODES do
		local button = new("TextButton", {
			Text = entry.label,
			TextSize = 12,
			FontFace = UI.fontBold,
			BackgroundColor3 = colors.amber,
			BackgroundTransparency = 1,
			TextColor3 = colors.muted,
			Size = UDim2.new(1 / #MODES, -3, 1, 0),
			LayoutOrder = index,
			Parent = tabs,
		}, { UI.corner(8) })
		new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.93, 0.83, 0.54)), Parent = button })
		button.Activated:Connect(function()
			if spinning then
				return
			end
			mode = entry.id
			if mode == "skin" and #selected > 1 then
				selected = { selected[1] }
			end
			render()
		end)
		tabButtons[entry.id] = button
	end

	for index, multiplier in PRESETS do
		local preset = UI.ghostButton(`{multiplier}x`, function()
			local value = inputValue()
			if value <= 0 then
				context.toast("Спочатку обери вхідний предмет", "error")
				return
			end
			local variant = Economy.suggestTarget(value, multiplier)
			if variant then
				target = variant
				render()
			else
				context.toast("Скін не знайдено", "error")
			end
		end, { TextSize = 12, LayoutOrder = index, Parent = presetRow })
		preset.Size = UDim2.fromScale(1, 1)
	end

	-- Rendering ------------------------------------------------------------------------

	local function renderStake()
		UI.clear(stakeSlot)
		if mode == "balance" then
			local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = stakeSlot }, {
				UI.padding(16),
				UI.list(Enum.FillDirection.Vertical, 10),
			})
			UI.label("СУМА ВНЕСКУ", 10, colors.muted, UI.fontBold, { LayoutOrder = 1, Parent = body })
			local box = UI.textbox("PC", { Text = if stake > 0 then tostring(stake) else "", LayoutOrder = 2, Parent = body })
			box.FocusLost:Connect(function()
				local balance = if State.profile then State.profile.balance else 0
				stake = Economy.roundPc(math.clamp(tonumber((string.gsub(box.Text, ",", "."))) or 0, 0, balance))
				render()
			end)
			local quick = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 3, Parent = body }, {
				UI.list(Enum.FillDirection.Horizontal, 6),
			})
			for index, value in STAKES do
				UI.ghostButton(tostring(value), function()
					local balance = if State.profile then State.profile.balance else 0
					stake = Economy.roundPc(math.min(value, balance))
					render()
				end, { Size = UDim2.fromOffset(40, 34), TextSize = 12, LayoutOrder = index, Parent = quick })
			end
			UI.ghostButton("Усе", function()
				stake = if State.profile then math.max(1, math.floor(State.profile.balance)) else 0
				render()
			end, { Size = UDim2.fromOffset(50, 34), TextSize = 12, LayoutOrder = 10, Parent = quick })
			UI.label("Кредити списуються з балансу незалежно від результату.", 11, colors.dim, UI.font, {
				LayoutOrder = 4,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.new(1, 0, 0, 30),
				Parent = body,
			})
			return
		end
		local owned = ownedById()
		local items = {}
		for _, id in selected do
			if owned[id] then
				table.insert(items, owned[id])
			end
		end
		if #items == 0 then
			emptySlot(stakeSlot, if mode == "skin" then "Обери предмет" else "Обери 2–10 предметів", "З твого інвентарю", inventoryPicker)
		elseif #items == 1 then
			local skin = Catalog.byId[items[1].skin]
			if skin then
				local card = UI.itemCard({ skin = skin, wear = items[1].wear, price = items[1].price, footer = "Натисни, щоб змінити", onClick = inventoryPicker })
				card.Size = UDim2.new(1, -24, 1, -24)
				card.Position = UDim2.fromOffset(12, 12)
				card.Parent = stakeSlot
			end
		else
			local grid = UI.scroll({ Size = UDim2.fromScale(1, 1), Parent = stakeSlot })
			UI.padding(10).Parent = grid
			new("UIGridLayout", { CellSize = UDim2.new(0.5, -5, 0, 118), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
			for index, item in items do
				local skin = Catalog.byId[item.skin]
				if skin then
					local card = UI.itemCard({ skin = skin, wear = item.wear, price = item.price, onClick = inventoryPicker })
					card.LayoutOrder = index
					card.Parent = grid
				end
			end
		end
	end

	local function renderTarget()
		UI.clear(targetSlot)
		if target then
			local card = UI.itemCard({ skin = target.skin, wear = target.wear, price = target.price, footer = "Натисни, щоб змінити", onClick = catalogPicker })
			card.Size = UDim2.new(1, -24, 1, -24)
			card.Position = UDim2.fromOffset(12, 12)
			card.Parent = targetSlot
		else
			emptySlot(targetSlot, "Обери скін", "Дорожчий за внесок", catalogPicker)
		end
	end

	render = function()
		if not frame.Visible then
			return
		end
		-- Drop selections that left the inventory.
		local owned, kept = ownedById(), {}
		for _, id in selected do
			if owned[id] and not owned[id].bound then
				table.insert(kept, id)
			end
		end
		selected = kept
		for id, button in tabButtons do
			local active = id == mode
			button.BackgroundTransparency = if active then 0 else 1
			button.TextColor3 = if active then colors.goldText else colors.muted
		end
		renderStake()
		renderTarget()
		local value = inputValue()
		local targetValue = if target then target.price else 0
		leftValue.Text = Economy.formatPc(value)
		rightValue.Text = Economy.formatPc(targetValue)
		local ready, status = readiness(value, targetValue)
		local chance = if ready then Economy.upgradeChance(value, targetValue) else 0
		chanceSmall.Text = if ready then string.format("%.2f%%", chance) else "—"
		paintGauge(chance)
		if not spinning then
			multiplierText.Text = if ready then string.format("x%.2f", targetValue / value) else "x0.00"
			statusText.Text = if ready then string.format("ШАНС %.2f%%", chance) else status
			upgradeButton.Text = `⚡  {status}`
			upgradeButton.BackgroundColor3 = if ready then colors.amber else colors.panel2
			upgradeButton.TextColor3 = if ready then colors.goldText else colors.muted
		end
	end

	-- Rolling ------------------------------------------------------------------------

	local function animate(roll: number)
		needle.Visible = true
		local final = SPIN_TURNS * 360 + roll / 100 * 360
		if fast then
			needle.Rotation = final % 360
			return
		end
		local started = os.clock()
		while true do
			local progress = math.min(1, (os.clock() - started) / SPIN_SECONDS)
			needle.Rotation = (1 - (1 - progress) ^ 3) * final
			if progress >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end

	local function showResult(result: { [string]: any }, targetVariant: Variant)
		local metrics = {
			{ label = if mode == "balance" then "ВНЕСОК · PC" else "ВНЕСОК · СКІНИ", value = Economy.formatPc(result.inputValue) },
			{ label = "ШАНС", value = string.format("%.2f%%", result.chance) },
			{ label = if result.win then "ОТРИМАНО" else "ЦІЛЬ · НЕ ОТРИМАНО", value = Economy.formatPc(result.targetValue) },
			{ label = "ЗМІНА БАЛАНСУ PC", value = if (result.balanceDelta or 0) < 0 then `−{Economy.formatPc(-result.balanceDelta)}` else "—" },
		}
		local function closeAction(close: () -> ())
			close()
		end
		if result.win and result.item then
			local item = result.item :: State.PublicItem
			ResultView.show(context.gui, {
				eyebrow = "АПГРЕЙД ПІДТВЕРДЖЕНО",
				title = "ПЕРЕМОГА!",
				text = "Скін уже у твоєму інвентарі.",
				accent = colors.green,
				skin = targetVariant.skin,
				wear = item.wear,
				price = item.price,
				metrics = metrics,
				actions = {
					{
						label = `Продати · {Economy.formatPc(Economy.sellPrice(item.price))}`,
						color = colors.amber,
						onClick = function(close)
							local sale = State.call("sell", { ids = { item.id } })
							context.toast(if sale.ok then `Продано за {Economy.formatPc(sale.payout)}` else sale.error or "Не вдалося продати.", if sale.ok then "success" else "error")
							if sale.ok then
								close()
							end
						end,
					},
					{
						label = "Апгрейднути далі",
						onClick = function(close)
							mode = "skin"
							selected = { item.id }
							target = nil
							close()
							render()
						end,
					},
					{ label = "Закрити", onClick = closeAction },
				},
			})
		else
			ResultView.show(context.gui, {
				eyebrow = "РАУНД ЗАВЕРШЕНО",
				title = "НЕВДАЧА",
				text = "Цільовий скін не отримано. Внесок списано.",
				accent = colors.red,
				skin = targetVariant.skin,
				wear = targetVariant.wear,
				price = targetVariant.price,
				missed = true,
				metrics = metrics,
				actions = { { label = "Закрити", onClick = closeAction } },
			})
		end
	end

	upgradeButton.Activated:Connect(function()
		local targetVariant = target
		if spinning or not targetVariant then
			return
		end
		local ready = readiness(inputValue(), targetVariant.price)
		if not ready then
			return
		end
		spinning = true
		upgradeButton.Text = "⚡  ОБЕРТАННЯ…"
		statusText.Text = "ОБЕРТАННЯ…"
		local result = State.call("upgrade", {
			mode = mode,
			ids = if mode == "balance" then nil else table.clone(selected),
			stake = if mode == "balance" then stake else nil,
			targetSkin = targetVariant.skin.id,
			targetWear = targetVariant.wear,
		})
		if not result.ok then
			spinning = false
			context.toast(result.error or "Апгрейд не вдався.", "error")
			render()
			return
		end
		selected = {}
		animate(result.roll)
		statusText.Text = if result.win then "ВИГРАШ!" else "НЕВДАЧА"
		multiplierText.TextColor3 = if result.win then colors.green else colors.red
		spinning = false
		showResult(result, targetVariant)
		task.delay(1.5, function()
			multiplierText.TextColor3 = colors.text
		end)
		if mode == "balance" then
			local balance = if State.profile then State.profile.balance else 0
			stake = math.min(stake, balance)
		end
		render()
	end)

	State.changed:Connect(function()
		if not spinning then
			render()
		end
	end)
	return render
end
