--!strict
-- Case catalogue, laid out like the web "Кейси" page: hero with the daily
-- case card, category pills with counts and four-column case cards.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds) :: { [string]: string }
local Cases = require(Shared.Cases)
local Config = require(Shared.Config)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local CaseView = require(script.Parent.Parent.CaseView)

local new = UI.new
local colors = UI.colors

-- Web category labels.
local CATEGORIES = {
	{ id = "all", label = "Всі кейси" },
	{ id = "hot", label = "Лімітовані" },
	{ id = "knives", label = "Ножі" },
	{ id = "gloves", label = "Рукавиці" },
	{ id = "weapons", label = "Зброя та AWP" },
	{ id = "budget", label = "Доступні" },
}

local BADGE_COLORS = {
	HOT = Color3.fromHex("#fecaca"),
	EXCLUSIVE = Color3.fromHex("#ddd6fe"),
	POPULAR = Color3.fromHex("#fde68a"),
	NEW = Color3.fromHex("#a5f3fc"),
	LUCKY = Color3.fromHex("#bbf7d0"),
	FARM = Color3.fromHex("#e5e7eb"),
}

local function formatCooldown(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

-- Case artwork: the uploaded web image, or a drawn box in the case theme.
local function caseArt(parent: Instance, caseId: string, theme: string, size: UDim2, position: UDim2)
	local image = AssetIds[`case/{caseId}`]
	if image then
		new("ImageLabel", {
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = position,
			Size = size,
			Parent = parent,
		})
		return
	end
	local palette = Config.CASE_THEMES[theme] or Config.CASE_THEMES.gray
	local holder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = position, Size = size, Parent = parent })
	new("Frame", {
		BackgroundColor3 = palette.accent,
		BackgroundTransparency = 0.82,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromScale(0.62, 0.9),
		Parent = holder,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local box = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(0.5, 0.5),
		Parent = holder,
	}, {
		UI.corner(8),
		UI.stroke(palette.accent, 2),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(palette.c1, palette.c2) }),
	})
	new("Frame", {
		BackgroundColor3 = palette.accent,
		Position = UDim2.new(-0.06, 0, -0.32, 0),
		Size = UDim2.fromScale(1.12, 0.32),
		Parent = box,
	}, { UI.corner(8), new("UIGradient", { Rotation = 90, Color = ColorSequence.new(palette.accent, palette.c1) }) })
	new("Frame", {
		BackgroundColor3 = colors.bg,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.18, 0.4),
		Parent = box,
	}, { UI.corner(3), UI.stroke(palette.accent, 1.5) })
end

return function(frame: Frame, context: any)
	local category = "all"

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll

	-- Hero with the daily case.
	local hero = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 132),
		LayoutOrder = 1,
		Parent = scroll,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(22, 26) })
	UI.label("КЕЙСИ", 48, colors.text, UI.fontBlack, { Size = UDim2.new(0.5, 0, 0, 54), Parent = hero })
	UI.label("Авторські добірки для твоєї CS2-колекції.", 13, colors.muted, UI.font, {
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(0.5, 0, 0, 18),
		Parent = hero,
	})
	local daily = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b1d18"),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(430, 92),
		Parent = hero,
	}, { UI.corner(12), UI.stroke(Color3.fromHex("#1f6b52")), UI.padding(14, 16) })
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#10b981"),
		BackgroundTransparency = 0.8,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(36, 36),
		Parent = daily,
	}, {
		UI.corner(9),
		UI.label("🎁", 16, colors.green, UI.fontBold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
	})
	UI.label("ЩОДЕННИЙ КЕЙС", 11, Color3.fromHex("#6ee7b7"), UI.fontBold, { Position = UDim2.fromOffset(50, 8), Size = UDim2.new(1, -150, 0, 14), Parent = daily })
	local dailyText = UI.label("", 11, colors.muted, UI.font, {
		Position = UDim2.fromOffset(50, 26),
		Size = UDim2.new(1, -150, 0, 30),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = daily,
	})
	local dailyButton = UI.button("ЗАБРАТИ", Color3.fromHex("#10b981"), function()
		CaseView.open(context, Cases.FREE_ID)
	end, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(84, 38),
		TextSize = 11,
		TextColor3 = Color3.new(0, 0, 0),
		Parent = daily,
	})
	new("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("#c7fff3")), Parent = dailyButton })

	-- Catalogue header and pills.
	local head = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 40), LayoutOrder = 2, Parent = scroll })
	UI.label(`Каталог   {#Cases.list}`, 18, colors.text, UI.fontBold, { Size = UDim2.fromOffset(170, 22), Parent = head })
	UI.label("Фіксовані ціни · склад і шанси відкриті", 10, colors.dim, UI.font, { Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(240, 14), Parent = head })
	local pills = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(250, 0),
		Size = UDim2.new(1, -250, 1, 0),
		Parent = head,
	}, { UI.list(Enum.FillDirection.Horizontal, 8) })

	local grid = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = scroll,
	}, {
		new("UIGridLayout", {
			CellSize = UDim2.new(0.25, -15, 0, 372),
			CellPadding = UDim2.fromOffset(20, 20),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local renderGrid: () -> ()

	local function caseCard(config: Cases.CaseConfig, order: number)
		local cost = Economy.caseCost(config.id)
		local pool = Economy.casePool(config.id)
		local card = new("Frame", {
			BackgroundColor3 = colors.panel,
			LayoutOrder = order,
			ClipsDescendants = true,
			Parent = grid,
		}, { UI.corner(15), UI.stroke(colors.border), UI.padding(14) })
		UI.badge(config.badge, BADGE_COLORS[config.badge] or colors.text, { Parent = card })
		caseArt(card, config.id, config.theme, UDim2.new(0.9, 0, 0, 128), UDim2.new(0.5, 0, 0, 20))
		UI.label(string.upper(config.name), 22, Color3.fromHex("#f8fbff"), UI.fontBlack, {
			Position = UDim2.fromOffset(0, 156),
			Size = UDim2.new(1, -70, 0, 26),
			Parent = card,
		})
		UI.label(`{#pool} скінів`, 10, colors.dim, UI.fontBold, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 164),
			Size = UDim2.fromOffset(70, 14),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = card,
		})
		new("Frame", { BackgroundColor3 = Color3.fromHex("#1f2836"), BorderSizePixel = 0, Position = UDim2.fromOffset(0, 188), Size = UDim2.new(1, 0, 0, 1), Parent = card })
		UI.label("◈  Фіксована ціна", 10, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 198), Size = UDim2.new(0.6, 0, 0, 14), Parent = card })
		UI.label(if cost > 0 then Economy.formatPc(cost) else "—", 15, colors.gold, UI.fontBold, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 0, 0, 195),
			Size = UDim2.new(0.5, 0, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = card,
		})
		UI.label(config.desc, 11, Color3.fromHex("#b1c0d0"), UI.font, {
			Position = UDim2.fromOffset(0, 222),
			Size = UDim2.new(1, 0, 0, 30),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = card,
		})
		-- Case passport progress.
		local owned = {}
		local profile = State.profile
		for _, item in if profile then profile.inventory else {} do
			owned[item.skin] = true
		end
		local entries = Defs.caseCollectionEntries(config.id)
		local count = 0
		for _, skin in entries do
			if owned[skin.id] then
				count += 1
			end
		end
		local trophy = profile and profile.progress and profile.progress.caseTrophies and profile.progress.caseTrophies[config.id]
		UI.label(if trophy then "🏆  Колекцію завершено" else `▤  {count}/{#entries} колекції`, 10, if trophy then colors.green else Color3.fromHex("#fca5a5"), UI.fontBold, {
			Position = UDim2.fromOffset(0, 262),
			Size = UDim2.new(1, 0, 0, 14),
			Parent = card,
		})
		local buttons = new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 42),
			Parent = card,
		})
		UI.button("▣  Відкрити", colors.amber, function()
			if cost > 0 then
				CaseView.open(context, config.id, true)
			end
		end, { Size = UDim2.new(1, -90, 1, 0), TextSize = 12, Parent = buttons })
		UI.ghostButton("☰  Склад", function()
			CaseView.open(context, config.id)
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(82, 42), TextSize = 12, Parent = buttons })
	end

	local function counts(): { [string]: number }
		local result = { all = #Cases.list }
		for _, config in Cases.list do
			result[config.category] = (result[config.category] or 0) + 1
		end
		return result
	end

	renderGrid = function()
		UI.clear(pills)
		local totals = counts()
		for index, entry in CATEGORIES do
			local pill = UI.pill(entry.label, totals[entry.id] or 0, entry.id == category, function()
				category = entry.id
				renderGrid()
			end)
			pill.LayoutOrder = index
			pill.Parent = pills
		end
		UI.clear(grid)
		local order = 0
		for _, config in Cases.list do
			if category == "all" or config.category == category then
				order += 1
				caseCard(config, order)
			end
		end
	end

	renderGrid()

	-- Daily case timer.
	task.spawn(function()
		while frame.Parent do
			local profile = State.profile
			if profile then
				local left = profile.freeCaseAt + Config.FREE_CASE_COOLDOWN - State.serverNow()
				if left <= 0 then
					dailyText.Text = "Раз на 24 години · фіксований стабільний каталог"
					dailyButton.Text = "ЗАБРАТИ"
				else
					dailyText.Text = `Наступний через {formatCooldown(left)} · фіксований стабільний каталог`
					dailyButton.Text = "СКЛАД"
				end
			end
			task.wait(1)
		end
	end)

	local lastInventory = -1
	State.changed:Connect(function(profile)
		-- Passport counters follow the inventory.
		if frame.Visible and #profile.inventory ~= lastInventory then
			lastInventory = #profile.inventory
			renderGrid()
		end
	end)

	return function()
		State.visit("catalogViews")
	end
end
