--!strict
-- "Колекція" in the web "Мої скіни" layout: summary tiles, weapon-type
-- pills, sort and search, and inventory cards with wear and source badges.
-- Selling one item, several (select mode), duplicates or everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local PAGE_SIZE = 60
local TYPES = {
	{ id = "all", label = "Усі" },
	{ id = "rifle", label = "Гвинтівки" },
	{ id = "pistol", label = "Пістолети" },
	{ id = "sniper", label = "Снайперські" },
	{ id = "smg", label = "ПП" },
	{ id = "heavy", label = "Важкі" },
	{ id = "knife", label = "Ножі" },
	{ id = "gloves", label = "Рукавиці" },
}
local SORTS = {
	{ id = "price-desc", label = "Ціна ↓" },
	{ id = "price-asc", label = "Ціна ↑" },
	{ id = "new", label = "Нові" },
}
local WEAR_COLORS = {
	FN = Color3.fromHex("#34d399"),
	MW = Color3.fromHex("#60a5fa"),
	FT = Color3.fromHex("#fbbf24"),
	WW = Color3.fromHex("#fb923c"),
	BS = Color3.fromHex("#f87171"),
}
local SOURCE_LABELS = {
	case = "DROP",
	free = "DROP",
	upgrade = "UPGRADE",
	contract = "CONTRACT",
	battle = "BATTLE",
	royale = "ROYALE",
	duel = "DUEL",
	calendar = "BONUS",
	pass = "PASS",
	collection = "EXCLUSIVE",
}

return function(frame: Frame, context: any)
	local kind = "all"
	local sort = "price-desc"
	local query = ""
	local shown = PAGE_SIZE
	local selecting = false
	local picked: { [string]: boolean } = {}
	local render: () -> ()

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 14).Parent = scroll

	local panel = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Parent = scroll,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(18), UI.list(Enum.FillDirection.Vertical, 14) })

	-- Header with sell buttons.
	local head = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 1, Parent = panel })
	UI.eyebrow("Інвентар", colors.cyan, { Parent = head })
	UI.label("▣  Мої скіни", 26, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0.5, 0, 0, 32), Parent = head })
	UI.label("Багато предметів? Натисни «Продати кілька», познач скіни й продай їх одним підтвердженням.", 11, colors.muted, UI.font, {
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(0.55, 0, 0, 14),
		Parent = head,
	})
	local headButtons = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = head,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local function outline(text: string, color: Color3, order: number, onClick: () -> ()): TextButton
		local button = UI.button(text, Color3.fromHex("#14120c"), onClick, {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 40),
			TextSize = 11,
			TextColor3 = color,
			LayoutOrder = order,
			Parent = headButtons,
		})
		UI.stroke(color, 1, 0.45).Parent = button
		UI.padding(0, 16).Parent = button
		return button
	end

	local function sell(action: string, payload: any?)
		local result = State.call(action, payload)
		if result.ok then
			context.toast(`Продано {result.sold} шт. за {Economy.formatPc(result.payout)}`, "success")
		else
			context.toast(result.error or "Не вдалося продати.", "error")
		end
	end

	local sellAllButton: TextButton
	local armed = false
	sellAllButton = outline("💰  ПРОДАТИ ВСЕ", colors.amber, 1, function()
		-- Two clicks: selling the whole inventory cannot be undone.
		if not armed then
			armed = true
			sellAllButton.Text = "ТОЧНО ПРОДАТИ ВСЕ?"
			task.delay(3, function()
				armed = false
				sellAllButton.Text = "💰  ПРОДАТИ ВСЕ"
			end)
			return
		end
		armed = false
		sellAllButton.Text = "💰  ПРОДАТИ ВСЕ"
		sell("sellAll")
	end)
	local selectButton: TextButton
	selectButton = outline("ПРОДАТИ КІЛЬКА", colors.amber, 2, function()
		if selecting then
			local ids = {}
			for id in picked do
				table.insert(ids, id)
			end
			if #ids > 0 then
				sell("sell", { ids = ids })
			end
			selecting = false
			picked = {}
		else
			selecting = true
		end
		render()
	end)
	outline("♻  ПРОДАТИ ДУБЛІ", colors.green, 3, function()
		sell("sellDuplicates")
	end)

	-- Summary tiles.
	local tiles = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 64), LayoutOrder = 2, Parent = panel }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / 6, -9, 1, 0), CellPadding = UDim2.fromOffset(10, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	-- Filters.
	local filters = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b111a"),
		Size = UDim2.new(1, 0, 0, 100),
		LayoutOrder = 3,
		Parent = panel,
	}, { UI.corner(12), UI.stroke(colors.border), UI.padding(12) })
	local typeRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), Parent = filters }, { UI.list(Enum.FillDirection.Horizontal, 6) })
	local sortRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 42), Size = UDim2.new(0.6, 0, 0, 34), Parent = filters }, {
		UI.list(Enum.FillDirection.Horizontal, 6),
	})
	local search = UI.textbox("Пошуку інвентарі…", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 40),
		Size = UDim2.new(0.38, 0, 0, 36),
		Parent = filters,
	})
	local token = 0
	search:GetPropertyChangedSignal("Text"):Connect(function()
		token += 1
		local mine = token
		task.delay(0.15, function()
			if mine == token then
				query = string.lower(search.Text)
				shown = PAGE_SIZE
				render()
			end
		end)
	end)

	local grid = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		Parent = panel,
	}, { UI.grid(Vector2.new(176, 214), 12) })
	local more = UI.ghostButton("Показати ще", function()
		shown += PAGE_SIZE
		render()
	end, { Size = UDim2.fromOffset(200, 38), LayoutOrder = 5, Parent = panel })

	local function inventoryCard(item: State.PublicItem, order: number)
		local skin = Catalog.byId[item.skin]
		if not skin then
			return
		end
		local color = UI.rarityColor(skin.rarity)
		local weapon, finish = UI.splitName(skin)
		local isPicked = picked[item.id] == true
		local card = new("TextButton", {
			Text = "",
			AutoButtonColor = selecting,
			BackgroundColor3 = Color3.fromHex("#141c28"),
			ClipsDescendants = true,
			LayoutOrder = order,
			Parent = grid,
		}, {
			UI.corner(12),
			UI.stroke(if isPicked then colors.amber else colors.border, if isPicked then 2 else 1),
			new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.62, 0.64, 0.7)) }),
			UI.padding(10),
		})
		new("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, -10, 1, 10),
			Size = UDim2.new(1, 20, 0.35, 0),
		}, {
			new("UIGradient", {
				Rotation = -90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.6),
					NumberSequenceKeypoint.new(0.4, 0.9),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		}).Parent = card
		UI.badge(item.wear, WEAR_COLORS[item.wear] or colors.text, { Parent = card })
		UI.badge(SOURCE_LABELS[item.source] or "DROP", colors.cyan, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Parent = card })
		UI.label(string.upper(weapon), 22, color:Lerp(colors.text, 0.35), UI.fontBlack, {
			Position = UDim2.fromOffset(0, 40),
			Size = UDim2.new(1, 0, 0, 28),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTransparency = 0.15,
			Parent = card,
		})
		UI.label(weapon, 10, colors.dim, UI.font, { Position = UDim2.fromOffset(0, 84), Parent = card })
		UI.label(finish, 13, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 98), Size = UDim2.new(1, 0, 0, 16), Parent = card })
		UI.label(`◉ {Economy.formatPc(item.price)}`, 12, colors.gold, UI.fontBold, { Position = UDim2.fromOffset(0, 124), Parent = card })
		if item.bound then
			UI.label("Колекційний · лише продаж", 9, colors.violet, UI.fontBold, { Position = UDim2.fromOffset(0, 142), Parent = card })
		end
		if not selecting then
			local sellButton = UI.button(`$  {Economy.formatPc(Economy.sellPrice(item.price))}`, Color3.fromHex("#0d1f19"), function()
				sell("sell", { ids = { item.id } })
			end, {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 1, -6),
				Size = UDim2.new(1, 0, 0, 30),
				TextSize = 11,
				TextColor3 = colors.green,
				Parent = card,
			})
			UI.stroke(colors.green, 1, 0.55).Parent = sellButton
		else
			UI.label(if isPicked then "✓ Позначено" else "Натисни, щоб позначити", 11, if isPicked then colors.amber else colors.muted, UI.fontBold, {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 1, -12),
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = card,
			})
			card.Activated:Connect(function()
				picked[item.id] = if picked[item.id] then nil else true
				render()
			end)
		end
	end

	render = function()
		local profile = State.profile
		if not profile or not frame.Visible then
			return
		end
		-- Summary.
		local total, best, unique, duplicates = 0, 0, 0, 0
		local seen = {}
		for _, item in profile.inventory do
			total += item.price
			best = math.max(best, item.price)
			local key = `{item.skin}:{item.wear}`
			if seen[key] then
				duplicates += 1
			else
				seen[key] = true
				unique += 1
			end
		end
		local completed = 0
		for _, done in (profile.progress or {}).collections or {} do
			if done then
				completed += 1
			end
		end
		UI.clear(tiles)
		for index, tile in {
			{ "ПРЕДМЕТІВ", tostring(#profile.inventory) },
			{ "СУМА PC", Economy.formatPc(total) },
			{ "НАЙДОРОЖЧИЙ", Economy.formatPc(best) },
			{ "УНІКАЛЬНИХ", tostring(unique) },
			{ "ДУБЛІ", if duplicates > 0 then `×{duplicates}` else "—" },
			{ "КОЛЕКЦІЇ", `{completed} / {#Defs.COLLECTIONS}` },
		} do
			new("Frame", { BackgroundColor3 = Color3.fromHex("#0b111a"), LayoutOrder = index, Parent = tiles }, {
				UI.corner(10),
				UI.stroke(colors.border),
				UI.padding(8, 12),
				UI.label(tile[1], 9, colors.muted, UI.fontBold),
				UI.label(tile[2], 22, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 26) }),
			})
		end

		UI.clear(typeRow)
		for index, entry in TYPES do
			local pill = UI.pill(entry.label, nil, entry.id == kind, function()
				kind = entry.id
				shown = PAGE_SIZE
				render()
			end)
			pill.Size = UDim2.fromOffset(0, 34)
			pill.LayoutOrder = index
			pill.Parent = typeRow
		end
		UI.clear(sortRow)
		for index, entry in SORTS do
			local pill = UI.pill(entry.label, nil, entry.id == sort, function()
				sort = entry.id
				render()
			end)
			pill.Size = UDim2.fromOffset(0, 34)
			pill.LayoutOrder = index
			pill.Parent = sortRow
		end

		local selectedCount = 0
		for _ in picked do
			selectedCount += 1
		end
		selectButton.Text = if selecting then (if selectedCount > 0 then `ПРОДАТИ ПОЗНАЧЕНІ ({selectedCount})` else "СКАСУВАТИ ВИБІР") else "ПРОДАТИ КІЛЬКА"

		local items = {}
		for _, item in profile.inventory do
			local skin = Catalog.byId[item.skin]
			if not skin then
				continue
			end
			if kind ~= "all" and Defs.categorize(skin.name) ~= kind then
				continue
			end
			if query ~= "" and not string.find(string.lower(skin.name), query, 1, true) then
				continue
			end
			table.insert(items, item)
		end
		table.sort(items, function(a, b)
			if sort == "price-asc" then
				return if a.price == b.price then a.at > b.at else a.price < b.price
			elseif sort == "new" then
				return a.at > b.at
			end
			return if a.price == b.price then a.at > b.at else a.price > b.price
		end)
		UI.clear(grid)
		if #items == 0 then
			UI.label(if #profile.inventory == 0 then "Інвентар порожній. Відкрий кейс, щоб отримати перший скін." else "Нічого не знайдено.", 13, colors.muted, UI.font, {
				Parent = grid,
			})
		end
		for index = 1, math.min(#items, shown) do
			inventoryCard(items[index], index)
		end
		more.Visible = #items > shown
	end

	State.changed:Connect(render)
	return function()
		State.visit("inventoryViews")
		render()
	end
end
