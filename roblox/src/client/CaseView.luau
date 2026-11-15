--!strict
-- Case windows in the web layout: "Склад" (contents, odds, metrics, case
-- passport) and the opening screen (multiplier, tickets, reel, result).
-- The reel only animates towards the item the server already granted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds) :: { [string]: string }
local Catalog = require(Shared.Catalog)
local Cases = require(Shared.Cases)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Defs = require(Shared.ProgressDefs)

local UI = require(script.Parent.UI)
local State = require(script.Parent.State)

local new = UI.new
local colors = UI.colors

type Context = { gui: GuiObject, toast: (string, string?) -> (), navigate: (string) -> () }

local CaseView = {}

local REEL_CARD = 160
local REEL_GAP = 8
local REEL_LENGTH = 56
local REEL_WIN_INDEX = 48
local REEL_SECONDS = 5.6
local CENTER = Enum.TextXAlignment.Center

local function caseTitle(caseId: string): string
	if caseId == Cases.FREE_ID then
		return "Щоденний кейс"
	end
	local config = Cases.resolve(caseId)
	return if config then config.name else caseId
end

local function tickets(): number
	local profile = State.profile
	return if profile and profile.progress then profile.progress.tickets or 0 else 0
end

-- Pool shown for a case; the daily case only drops from the cheapest tier.
local function visiblePool(caseId: string): { Economy.PoolEntry }
	local pool = Economy.casePool(caseId)
	if caseId ~= Cases.FREE_ID then
		return pool
	end
	local cheap = {}
	for _, entry in pool do
		if entry.price <= 6 then
			table.insert(cheap, entry)
		end
	end
	return if #cheap > 0 then cheap else pool
end

-- Reel -----------------------------------------------------------------------

local function buildReel(parent: Instance, caseId: string, winner: Catalog.Skin?, winnerWear: string?, order: number): (Frame, Frame)
	local holder = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b1018"),
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 158),
		LayoutOrder = order,
		Parent = parent,
	}, { UI.corner(14), UI.stroke(colors.border) })
	local strip = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.5, -REEL_CARD * 2.5, 0.5, 0),
		Size = UDim2.fromOffset(REEL_LENGTH * (REEL_CARD + REEL_GAP), 140),
		Parent = holder,
	})
	for index = 1, REEL_LENGTH do
		local skin = Economy.pickCaseSkin(caseId, math.random())
		local wear: string? = nil
		if index == REEL_WIN_INDEX and winner then
			skin, wear = winner, winnerWear
		end
		if skin then
			local card = UI.itemCard({ skin = skin, wear = wear, size = UDim2.fromOffset(REEL_CARD, 140) })
			card.Position = UDim2.fromOffset((index - 1) * (REEL_CARD + REEL_GAP), 0)
			card.Parent = strip
		end
	end
	-- Pointer with fading edges, as on the web reel.
	for _, side in { 0, 1 } do
		new("Frame", {
			BackgroundColor3 = Color3.fromHex("#0b1018"),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(side, 0),
			Position = UDim2.fromScale(side, 0),
			Size = UDim2.new(0.16, 0, 1, 0),
			ZIndex = 4,
			Parent = holder,
		}, {
			new("UIGradient", {
				Transparency = NumberSequence.new(if side == 0 then 0 else 1, if side == 0 then 1 else 0),
			}),
		})
	end
	new("Frame", {
		BackgroundColor3 = colors.amber,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 3, 1, 0),
		ZIndex = 5,
		Parent = holder,
	})
	return holder, strip
end

local function spin(strip: Frame): Tween
	-- Land somewhere inside the winning card, never exactly on an edge.
	local inside = (math.random() - 0.5) * (REEL_CARD * 0.7)
	local winnerCenter = (REEL_WIN_INDEX - 1) * (REEL_CARD + REEL_GAP) + REEL_CARD / 2
	local tween = TweenService:Create(
		strip,
		TweenInfo.new(REEL_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, -winnerCenter + inside, 0.5, 0) }
	)
	tween:Play()
	return tween
end

-- Shared header of both windows: eyebrow, big title, subtitle.
local function windowHead(body: Instance, eyebrow: string, title: string, subtitle: string?)
	UI.label(string.upper(eyebrow), 12, colors.amber, UI.fontBold, { LayoutOrder = 1, Size = UDim2.new(1, -260, 0, 16), Parent = body })
	UI.label(string.upper(title), 38, colors.text, UI.fontBlack, { LayoutOrder = 2, Size = UDim2.new(1, -260, 0, 44), Parent = body })
	if subtitle then
		UI.label(subtitle, 12, colors.muted, UI.font, {
			LayoutOrder = 3,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.new(1, -260, 0, 32),
			TextYAlignment = Enum.TextYAlignment.Top,
			Parent = body,
		})
	end
end

-- Result ---------------------------------------------------------------------

local function showResult(context: Context, panel: Frame, caseId: string, items: { State.PublicItem }, count: number, close: () -> (), reopen: (number) -> ())
	UI.clear(panel)
	UI.closeButton(panel, close)
	local body = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 22,
		Parent = panel,
	}, { UI.padding(30), UI.list(Enum.FillDirection.Vertical, 14, Enum.HorizontalAlignment.Center) })

	local total = 0
	for _, item in items do
		total += item.price
	end
	local cost = Economy.caseCost(caseId) * #items
	UI.label(`{string.upper(caseTitle(caseId))} · ТВІЙ ДРОП`, 12, colors.amber, UI.fontBold, { LayoutOrder = 1, TextXAlignment = CENTER, Parent = body })
	UI.label(Economy.formatPc(total), 52, if total >= cost then colors.green else colors.gold, UI.fontBlack, {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 58),
		TextXAlignment = CENTER,
		Parent = body,
	})
	if cost > 0 then
		UI.label(`Вартість відкриття: {Economy.formatPc(cost)}`, 12, colors.muted, UI.font, { LayoutOrder = 3, TextXAlignment = CENTER, Parent = body })
	end

	local cards = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 200),
		LayoutOrder = 4,
		Parent = body,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, item in items do
		local skin = Catalog.byId[item.skin]
		if skin then
			local card = UI.itemCard({
				skin = skin,
				wear = item.wear,
				price = item.price,
				footer = `Продаж: {Economy.formatPc(Economy.sellPrice(item.price))}`,
				size = UDim2.fromOffset(190, 186),
			})
			card.LayoutOrder = index
			card.Parent = cards
		end
	end

	local actions = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 46),
		LayoutOrder = 5,
		Parent = body,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local sellButton: TextButton
	sellButton = UI.button(`Продати · {Economy.formatPc(Economy.sellPrice(total))}`, colors.amber, function()
		local ids = {}
		for _, item in items do
			table.insert(ids, item.id)
		end
		sellButton.Active = false
		local result = State.call("sell", { ids = ids })
		if result.ok then
			context.toast(`Продано {result.sold} шт. за {Economy.formatPc(result.payout)}`, "success")
			close()
		else
			sellButton.Active = true
			context.toast(result.error or "Не вдалося продати.", "error")
		end
	end, { Size = UDim2.fromOffset(240, 46), LayoutOrder = 1, Parent = actions })
	UI.ghostButton("Забрати в інвентар", close, { Size = UDim2.fromOffset(200, 46), LayoutOrder = 2, Parent = actions })
	if caseId ~= Cases.FREE_ID then
		UI.ghostButton(`↻  Ще раз ×{count}`, function()
			reopen(count)
		end, { Size = UDim2.fromOffset(150, 46), LayoutOrder = 3, Parent = actions }).TextColor3 = colors.cyan
	end
end

-- Opening ------------------------------------------------------------------

local function runOpening(context: Context, panel: Frame, caseId: string, count: number, close: () -> (), reopen: (number) -> (), useTicket: boolean)
	local result = if caseId == Cases.FREE_ID
		then State.call("openFree")
		else State.call("openCase", { caseId = caseId, count = count, useTicket = useTicket })
	if not result.ok then
		context.toast(result.error or "Не вдалося відкрити кейс.", "error")
		return false
	end
	local items = result.items :: { State.PublicItem }
	UI.clear(panel)
	local body = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 22,
		Parent = panel,
	}, { UI.padding(30), UI.list(Enum.FillDirection.Vertical, 12) })
	windowHead(body, `{caseTitle(caseId)} · ×{#items}`, "Відкриваємо кейс", nil)
	local skip = false
	local tweens = {}
	for index, item in items do
		local skin = Catalog.byId[item.skin]
		if skin then
			local _, strip = buildReel(body, caseId, skin, item.wear, 10 + index)
			table.insert(tweens, spin(strip))
		end
	end
	UI.ghostButton("Пропустити анімацію", function()
		skip = true
	end, { LayoutOrder = 99, Size = UDim2.fromOffset(200, 38), TextSize = 12, Parent = body })
	local finishAt = os.clock() + REEL_SECONDS + 0.4
	while os.clock() < finishAt and not skip and panel.Parent do
		task.wait(0.05)
	end
	for _, tween in tweens do
		tween:Cancel()
	end
	if panel.Parent then
		showResult(context, panel, caseId, items, count, close, reopen)
	end
	return true
end

-- Metric tile of the contents window.
local function metric(parent: Instance, title: string, value: string, note: string, order: number)
	new("Frame", { BackgroundColor3 = Color3.fromHex("#0f1620"), LayoutOrder = order, Parent = parent }, {
		UI.corner(10),
		UI.stroke(colors.border),
		UI.padding(10, 12),
		UI.label(title, 10, colors.muted, UI.fontBold),
		UI.label(value, 24, colors.gold, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 28) }),
		UI.label(note, 9, colors.dim, UI.font, { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 12) }),
	})
end

-- Case passport block (five fixed items of this case).
local function passport(context: Context, parent: Instance, caseId: string, order: number, rerender: () -> ())
	local entries = Defs.caseCollectionEntries(caseId)
	if #entries == 0 then
		return
	end
	local profile = State.profile
	local owned = {}
	for _, item in if profile then profile.inventory else {} do
		owned[item.skin] = true
	end
	local count = 0
	for _, skin in entries do
		if owned[skin.id] then
			count += 1
		end
	end
	local claimed = profile ~= nil and profile.progress ~= nil and profile.progress.caseTrophies[caseId] ~= nil
	local box = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0d1621"),
		Size = UDim2.new(1, 0, 0, 216),
		LayoutOrder = order,
		Parent = parent,
	}, { UI.corner(14), UI.stroke(Color3.fromHex("#1d4f5f")), UI.padding(14) })
	UI.label("▤  ПАСПОРТ КОЛЕКЦІЇ", 10, colors.cyan, UI.fontBold, { Parent = box })
	UI.label(`{count} / {#entries} предметів`, 14, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, -200, 0, 18), Parent = box })
	UI.badge(if claimed then "🏆 Трофей отримано" else `Нагорода: +{Defs.XP_CASE_COLLECTION} XP`, colors.amber, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = box,
	})
	local row = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 126), Parent = box }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.2, -8, 1, 0), CellPadding = UDim2.fromOffset(10, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for index, skin in entries do
		local wear = Economy.preferredWear(skin)
		local card = UI.itemCard({
			skin = skin,
			priceText = `{Economy.formatPc(Economy.catalogPrice(skin, wear))} · {wear}`,
			footer = if owned[skin.id] then "✓ Є" else "🔒 Не знайдено",
		})
		card.LayoutOrder = index
		if not owned[skin.id] then
			card.BackgroundTransparency = 0.45
		end
		card.Parent = row
	end
	if not claimed and count >= #entries then
		UI.button(`Забрати трофей · +{Defs.XP_CASE_COLLECTION} XP`, colors.amber, function()
			local result = State.call("caseTrophyClaim", { caseId = caseId })
			context.toast(result.message or result.error or "", if result.ok then "success" else "error")
			rerender()
		end, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.fromScale(1, 1), Size = UDim2.fromOffset(240, 32), TextSize = 11, Parent = box })
	else
		UI.label("◎  Відкривай саме цей кейс, щоб зібрати набір.", 10, colors.muted, UI.font, {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0, 14),
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = box,
		})
	end
end

-- Windows --------------------------------------------------------------------------

-- startOnOpen: show the opening screen first ("Відкрити"), else contents ("Склад").
function CaseView.open(context: Context, caseId: string, startOnOpen: boolean?)
	local panel, destroy = UI.overlay(context.gui, Vector2.new(1100, 860))
	local closed = false
	local function close()
		closed = true
		destroy()
	end
	local count = 1
	local busy = false
	local useTicket = false
	local renderContents: () -> ()
	local renderOpen: () -> ()

	local function reopen(newCount: number)
		if busy or closed then
			return
		end
		busy = true
		count = newCount
		if useTicket and tickets() < count then
			useTicket = false
		end
		if not runOpening(context, panel, caseId, count, close, reopen, useTicket) and not closed then
			renderOpen()
		end
		busy = false
	end

	local config = Cases.resolve(caseId)
	local cost = Economy.caseCost(caseId)
	local free = caseId == Cases.FREE_ID

	-- Opening screen.
	renderOpen = function()
		UI.clear(panel)
		UI.closeButton(panel, close)
		local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, {
			UI.padding(30),
			UI.list(Enum.FillDirection.Vertical, 14),
		})
		windowHead(body, if free then "Раз на 24 години" else `{caseTitle(caseId)} · {Economy.formatPc(cost)}`, caseTitle(caseId),
			if config then config.desc else "Лише найдешевший рівень каталогу, до 6 PC.")

		local art = AssetIds[`case/{caseId}`]
		if art then
			new("ImageLabel", {
				BackgroundTransparency = 1,
				Image = art,
				ScaleType = Enum.ScaleType.Fit,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -40, 0, 20),
				Size = UDim2.fromOffset(200, 140),
				ZIndex = 22,
				Parent = panel,
			})
		end

		buildReel(body, caseId, nil, nil, 10)

		local controls = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 20, Parent = body }, {
			UI.list(Enum.FillDirection.Horizontal, 8),
		})
		local function label(): string
			if free then
				return "ВІДКРИТИ БЕЗКОШТОВНО"
			end
			return if useTicket then `ВІДКРИТИ ×{count} · {count} КВИТОК(И)` else `ВІДКРИТИ ×{count} · {Economy.formatPc(cost * count)}`
		end
		if not free then
			for value = 1, Config.CASE_MAX_MULTIPLIER do
				local pill = UI.pill(`×{value}`, nil, value == count, function()
					count = value
					if useTicket and tickets() < count then
						useTicket = false
					end
					renderOpen()
				end)
				pill.Size = UDim2.fromOffset(56, 46)
				pill.AutomaticSize = Enum.AutomaticSize.None
				pill.LayoutOrder = value
				pill.Parent = controls
			end
			if tickets() > 0 then
				local ticket = UI.pill(`🎟  Квитки: {tickets()}`, nil, useTicket, function()
					useTicket = not useTicket and tickets() >= count
					renderOpen()
				end)
				ticket.Size = UDim2.fromOffset(0, 46)
				ticket.LayoutOrder = 10
				ticket.Parent = controls
			end
		end
		local profile = State.profile
		local readyAt = if profile then profile.freeCaseAt + Config.FREE_CASE_COOLDOWN else 0
		local freeReady = State.serverNow() >= readyAt
		UI.button(if free and not freeReady then "ЩЕ ПЕРЕЗАРЯДЖАЄТЬСЯ" else label(), if free and not freeReady then colors.panel2 else colors.amber, function()
			if free and not freeReady then
				return
			end
			reopen(if free then 1 else count)
		end, { Size = UDim2.new(1, 0, 0, 52), TextSize = 15, LayoutOrder = 21, Parent = body })
		UI.ghostButton("☰  Склад і шанси", renderContents, { Size = UDim2.fromOffset(200, 38), TextSize = 12, LayoutOrder = 22, Parent = body })
		UI.label("Шанси ігрові, не офіційні CS2. PC — віртуальна валюта без грошової цінності.", 10, colors.dim, UI.font, {
			LayoutOrder = 23,
			Parent = body,
		})
	end

	-- Contents ("Склад").
	renderContents = function()
		UI.clear(panel)
		UI.closeButton(panel, close)
		local scroll = UI.scroll({ Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel })
		UI.padding(30).Parent = scroll
		UI.list(Enum.FillDirection.Vertical, 14).Parent = scroll
		local pool = visiblePool(caseId)
		windowHead(scroll, if free then "Щоденний кейс" else `{caseTitle(caseId)} · {Economy.formatPc(cost)}`, `Вміст кейсу ({#pool} скінів)`,
			"Спочатку скін, потім незалежний знос. Базові ваги FN / MW / FT / WW / BS: 10 / 18 / 47 / 15 / 10%; тільки доступні стани, із перерахунком до 100%. Вартість — лише ігрова оцінка.")
		UI.button(if free then "▣  ВІДКРИТИ" else "▣  ВІДКРИТИ ЦЕЙ КЕЙС", colors.amber, renderOpen, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -60, 0, 30),
			Size = UDim2.fromOffset(200, 42),
			TextSize = 12,
			ZIndex = 23,
			Parent = panel,
		})

		if not free then
			local metrics = Economy.caseMetrics(caseId)
			local grid = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), LayoutOrder = 4, Parent = scroll }, {
				new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 0, 70), CellPadding = UDim2.fromOffset(12, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
			})
			metric(grid, "ОКУПНІСТЬ", Economy.formatChance(metrics.breakEvenChance), "предмет не дешевший за кейс, не гарантується", 1)
			metric(grid, "РИЗИК ВТРАТИ", Economy.formatChance(metrics.lossChance), "предмет дешевший за ціну кейсу", 2)
			metric(grid, "ОЧІКУВАНЕ ПОВЕРНЕННЯ", `{math.round(metrics.returnRate * 100)}%`, "ціль економіки: 88%", 3)
			metric(grid, "РІДКІСНИЙ ДРОП", Economy.formatChance(metrics.rareChance), "вартість від 3× ціни кейсу", 4)
			metric(grid, "НАЙВИЩА ОЦІНКА", Economy.formatPc(metrics.maxValue), "серед доступних предметів", 5)
			passport(context, scroll, caseId, 5, renderContents)
		end

		local items = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 6,
			Parent = scroll,
		}, {
			new("UIGridLayout", { CellSize = UDim2.new(0.25, -12, 0, 150), CellPadding = UDim2.fromOffset(16, 16), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local chances = if free then nil else Economy.caseChances(caseId)
		for index, entry in pool do
			local low, high = Economy.wearPriceRange(entry.skin)
			local card = UI.itemCard({
				skin = entry.skin,
				priceText = if low == high then Economy.formatPc(low) else `{Economy.formatPc(low)} – {Economy.formatPc(high)}`,
				footer = "▸ Знос і шанси",
			})
			card.LayoutOrder = index
			if chances then
				UI.badge(`Chance {Economy.formatChance(chances[index])}`, Color3.fromHex("#fca5a5"), {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 8),
					ZIndex = 3,
					Parent = card,
				})
			end
			card.Parent = items
		end
		State.visit("oddsViews")
	end

	if startOnOpen or free then
		renderOpen()
	else
		renderContents()
	end
end

-- Kept for older callers: the passport now lives inside the contents window.
function CaseView.passport(context: Context, caseId: string)
	CaseView.open(context, caseId)
end

return CaseView
