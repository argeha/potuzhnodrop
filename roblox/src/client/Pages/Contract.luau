--!strict
-- Contracts in the web layout: hero, a centred card with the three steps,
-- five dashed slots, invested value and range, the 30% / 70% split and the
-- exchange button. Five distinct items become one catalogue item.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local ResultView = require(script.Parent.Parent.ResultView)

local new = UI.new
local colors = UI.colors

local PICKER_PAGE = 48
local CENTER = Enum.TextXAlignment.Center

return function(frame: Frame, context: any)
	local slots: { string? } = {}
	local busy = false
	local render: () -> ()

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16, Enum.HorizontalAlignment.Center).Parent = scroll

	-- Hero.
	local hero = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 110),
		LayoutOrder = 1,
		Parent = scroll,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(20, 26) })
	UI.eyebrow("Обмін колекції", colors.amber, { Parent = hero })
	UI.label("КОНТРАКТ", 52, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0.5, 0, 0, 56), Parent = hero })
	UI.label(
		`Обмінюй {Config.CONTRACT_SIZE} скінів на 1 новий. Є шанс отримати скін дорожчий за весь внесок, дорожчий результат не гарантований.`,
		12,
		colors.muted,
		UI.font,
		{
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.new(0.45, 0, 0, 40),
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Parent = hero,
		}
	)

	-- Centred contract card.
	local card = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = scroll,
	}, {
		new("UISizeConstraint", { MaxSize = Vector2.new(860, math.huge) }),
		UI.corner(16),
		UI.stroke(colors.border),
		UI.padding(20),
		UI.list(Enum.FillDirection.Vertical, 14),
	})
	local steps = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 1, Parent = card }, {
		UI.list(Enum.FillDirection.Horizontal, 22),
	})
	for index, text in { "Обери 5 скінів", "Перевір умови", "Отримай 1 скін" } do
		local step = new("Frame", { BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), LayoutOrder = index, Parent = steps }, {
			UI.list(Enum.FillDirection.Horizontal, 8),
		})
		UI.label(tostring(index), 11, colors.amber, UI.fontBold, {
			BackgroundTransparency = 0,
			BackgroundColor3 = Color3.fromHex("#1f1a10"),
			Size = UDim2.fromOffset(24, 24),
			TextXAlignment = CENTER,
			LayoutOrder = 1,
			Parent = step,
		})
		local badge = step:FindFirstChildOfClass("TextLabel") :: TextLabel
		new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
		UI.stroke(colors.amber, 1, 0.5).Parent = badge
		UI.label(text, 11, colors.muted, UI.font, { AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), LayoutOrder = 2, Parent = step })
	end
	local progressText = UI.label("", 12, colors.text, UI.fontBold, { LayoutOrder = 2, Parent = card })
	local slotRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 3, Parent = card }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.2, -10, 1, 0), CellPadding = UDim2.fromOffset(12, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local tiles = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 66), LayoutOrder = 4, Parent = card }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 1, 0), CellPadding = UDim2.fromOffset(12, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local function tile(order: number, title: string): TextLabel
		local box = new("Frame", { BackgroundColor3 = Color3.fromHex("#0b111a"), LayoutOrder = order, Parent = tiles }, { UI.corner(10), UI.stroke(colors.border) })
		UI.label(title, 9, colors.muted, UI.fontBold, { Position = UDim2.fromOffset(0, 12), TextXAlignment = CENTER, Parent = box })
		return UI.label("—", 24, colors.amber, UI.fontBlack, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 28), TextXAlignment = CENTER, Parent = box })
	end
	local investedText = tile(1, "ВКЛАДЕНО")
	local rangeText = tile(2, "ОЧІКУВАНИЙ ДІАПАЗОН")
	local odds = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 74), LayoutOrder = 5, Parent = card }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 1, 0), CellPadding = UDim2.fromOffset(12, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for index, entry in {
		{ math.round(Config.CONTRACT_PROFIT_CHANCE * 100), "Дорожчий скін", `{Config.CONTRACT_PROFIT_MIN}–{Config.CONTRACT_RETURN_MAX}× від внеску`, colors.green, "#0b1d17" },
		{ math.round((1 - Config.CONTRACT_PROFIT_CHANCE) * 100), "Дешевший скін", `{Config.CONTRACT_RETURN_MIN}–{Config.CONTRACT_LOSS_MAX}× від внеску`, colors.violet, "#13121f" },
	} do
		new("Frame", { BackgroundColor3 = Color3.fromHex(entry[5]), LayoutOrder = index, Parent = odds }, {
			UI.corner(10),
			UI.stroke(entry[4], 1, 0.6),
			UI.padding(10, 14),
			new("Frame", { BackgroundColor3 = entry[4], BorderSizePixel = 0, Position = UDim2.new(0, -14, 0, -10), Size = UDim2.new(0, 3, 1, 20) }),
			UI.label(`{entry[1]}%`, 24, entry[4], UI.fontBlack, { Size = UDim2.new(1, 0, 0, 26) }),
			UI.label(entry[2], 12, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 28) }),
			UI.label(entry[3], 10, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 44) }),
		})
	end
	local hintText = UI.label("", 11, colors.muted, UI.font, { LayoutOrder = 6, Parent = card })
	local actions = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = 7, Parent = card })
	UI.ghostButton("Очистити", function()
		if not busy then
			slots = {}
			render()
		end
	end, { Size = UDim2.new(0.3, -6, 1, 0), TextSize = 13, Parent = actions })
	local executeButton = UI.button("▣  ОБМІНЯТИ 5 СКІНІВ", colors.amber, function() end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.7, -6, 1, 0),
		TextSize = 15,
		Parent = actions,
	})
	UI.label("Усі 5 предметів буде списано. Вартості стосуються віртуального скіна, не суми його продажу.", 10, colors.dim, UI.font, {
		LayoutOrder = 8,
		TextXAlignment = CENTER,
		Parent = card,
	})

	local function ownedById(): { [string]: State.PublicItem }
		local map = {}
		for _, item in if State.profile then State.profile.inventory else {} do
			map[item.id] = item
		end
		return map
	end

	local function openPicker(slotIndex: number)
		if busy then
			return
		end
		local profile = State.profile
		if not profile or #profile.inventory == 0 then
			context.toast("Інвентар порожній", "error")
			return
		end
		local panel, close = UI.overlay(context.gui, Vector2.new(1000, 740))
		UI.closeButton(panel, close)
		local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, { UI.padding(24) })
		UI.label(`СЛОТ {slotIndex}: ОБЕРИ ПРЕДМЕТ`, 22, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 28), Parent = inner })
		local search = UI.textbox("Пошук за назвою…", { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, -170, 0, 38), Parent = inner })
		if slots[slotIndex] then
			UI.ghostButton("Прибрати", function()
				slots[slotIndex] = nil
				close()
				render()
			end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 40), Size = UDim2.fromOffset(160, 38), Parent = inner })
		end
		local countText = UI.label("", 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 86), Parent = inner })
		local scroll2 = UI.scroll({ Position = UDim2.fromOffset(0, 106), Size = UDim2.new(1, 0, 1, -106), Parent = inner })
		UI.list(Enum.FillDirection.Vertical, 10).Parent = scroll2
		local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = scroll2 }, {
			UI.grid(Vector2.new(172, 150), 10),
		})
		local limit = PICKER_PAGE
		local renderPicker: () -> ()
		local more = UI.ghostButton("Показати ще", function()
			limit += PICKER_PAGE
			renderPicker()
		end, { Size = UDim2.fromOffset(180, 36), LayoutOrder = 2, Parent = scroll2 })
		renderPicker = function()
			UI.clear(grid)
			local used = {}
			for index, id in slots do
				if index ~= slotIndex and id then
					used[id] = true
				end
			end
			local query = string.lower(search.Text)
			local available = {}
			for _, item in (State.profile :: State.Profile).inventory do
				local skin = Catalog.byId[item.skin]
				if skin and not used[item.id] and item.price > 0 and not item.bound and (query == "" or string.find(string.lower(skin.name), query, 1, true)) then
					table.insert(available, item)
				end
			end
			table.sort(available, function(a, b)
				return if a.price == b.price then a.at > b.at else a.price > b.price
			end)
			countText.Text = `Показано {math.min(limit, #available)} із {#available}`
			if #available == 0 then
				UI.label(if query ~= "" then "Нічого не знайдено. Спробуй іншу назву." else "Немає доступних предметів.", 13, colors.muted, UI.font, { Parent = grid })
			end
			for index = 1, math.min(limit, #available) do
				local item = available[index]
				local cardItem = UI.itemCard({
					skin = Catalog.byId[item.skin],
					wear = item.wear,
					price = item.price,
					size = UDim2.fromOffset(172, 150),
					onClick = function()
						slots[slotIndex] = item.id
						close()
						render()
					end,
				})
				cardItem.LayoutOrder = index
				cardItem.Parent = grid
			end
			more.Visible = #available > limit
		end
		local token = 0
		search:GetPropertyChangedSignal("Text"):Connect(function()
			token += 1
			local mine = token
			task.delay(0.15, function()
				if mine == token then
					limit = PICKER_PAGE
					renderPicker()
				end
			end)
		end)
		renderPicker()
	end

	local function contractState(): ({ State.PublicItem }, number, boolean)
		local owned = ownedById()
		local items, total = {}, 0
		for index = 1, Config.CONTRACT_SIZE do
			local id = slots[index]
			local item = id and owned[id]
			if item then
				table.insert(items, item)
				total += item.price
			else
				slots[index] = nil
			end
		end
		local ready = false
		if #items == Config.CONTRACT_SIZE then
			local lower, higher = Economy.contractPools(total)
			ready = #lower > 0 and #higher > 0
		end
		return items, total, ready
	end

	render = function()
		if not frame.Visible then
			return
		end
		local owned = ownedById()
		local items, total, ready = contractState()
		UI.clear(slotRow)
		for index = 1, Config.CONTRACT_SIZE do
			local id = slots[index]
			local item = id and owned[id]
			local skin = item and Catalog.byId[item.skin]
			if item and skin then
				local cardItem = UI.itemCard({
					skin = skin,
					wear = item.wear,
					price = item.price,
					footer = "Натисни, щоб замінити",
					onClick = function()
						openPicker(index)
					end,
				})
				cardItem.LayoutOrder = index
				cardItem.Parent = slotRow
			else
				-- Empty slot (Roblox strokes cannot be dashed).
				local slot = new("TextButton", {
					Text = "",
					BackgroundColor3 = Color3.fromHex("#0b111a"),
					LayoutOrder = index,
					Parent = slotRow,
				}, {
					UI.corner(12),
					UI.stroke(Color3.fromHex("#3a4558"), 1),
					UI.label("+", 34, colors.amber, UI.fontBlack, { Size = UDim2.fromScale(1, 1), TextXAlignment = CENTER }),
					UI.label("SLOT", 8, colors.dim, UI.fontBold, {
						AnchorPoint = Vector2.new(1, 1),
						Position = UDim2.new(1, -8, 1, -6),
						Size = UDim2.fromOffset(40, 12),
						TextXAlignment = Enum.TextXAlignment.Right,
					}),
				})
				slot.Activated:Connect(function()
					openPicker(index)
				end)
			end
		end
		progressText.Text = `Обрано {#items} із {Config.CONTRACT_SIZE}`
		investedText.Text = Economy.formatPc(total)
		rangeText.Text = if total > 0
			then `{Economy.formatPc(Economy.roundPc(total * Config.CONTRACT_RETURN_MIN))} — {Economy.formatPc(Economy.roundPc(total * Config.CONTRACT_RETURN_MAX))}`
			else "—"
		hintText.Text = if ready then "Усі 5 предметів готові. Перевір внесок і шанс перед обміном."
			elseif #items == Config.CONTRACT_SIZE then "Для цієї суми немає обох діапазонів результату. Зміни внесок — предмети не витрачено."
			else `Додай ще {Config.CONTRACT_SIZE - #items} предмет(и). Натисни на слот, щоб обрати або замінити скін.`
		executeButton.BackgroundColor3 = if ready and not busy then colors.amber else Color3.fromHex("#5a4a22")
		executeButton.TextColor3 = if ready and not busy then colors.goldText else Color3.fromHex("#b9a26a")
	end

	executeButton.Activated:Connect(function()
		if busy then
			return
		end
		local items, total, ready = contractState()
		if not ready then
			return
		end
		busy = true
		executeButton.Text = "Обмінюємо…"
		local ids = {}
		for _, item in items do
			table.insert(ids, item.id)
		end
		local result = State.call("contract", { ids = ids })
		busy = false
		executeButton.Text = "▣  ОБМІНЯТИ 5 СКІНІВ"
		if not result.ok then
			context.toast(result.error or "Контракт не вдався.", "error")
			render()
			return
		end
		slots = {}
		render()
		local item = result.item :: State.PublicItem
		ResultView.show(context.gui, {
			eyebrow = "КОНТРАКТ ОБМІНУ",
			title = if result.profit then "ДОРОЖЧИЙ ПРЕДМЕТ!" else "ОБМІН ЗАВЕРШЕНО",
			text = `Внесок {Economy.formatPc(total)} → {Economy.formatPc(item.price)}`,
			accent = if result.profit then colors.green else colors.amber,
			skin = Catalog.byId[item.skin],
			wear = item.wear,
			price = item.price,
			metrics = {
				{ label = "ВНЕСОК", value = Economy.formatPc(result.inputValue) },
				{ label = "РЕЗУЛЬТАТ", value = Economy.formatPc(item.price) },
				{ label = "КОЕФІЦІЄНТ", value = string.format("x%.2f", item.price / math.max(0.01, result.inputValue)) },
			},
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
				{ label = "Забрати", onClick = function(close)
					close()
				end },
			},
		})
	end)

	State.changed:Connect(render)
	return render
end
