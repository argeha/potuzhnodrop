--!strict
-- Profile in the web layout: the big header card (avatar · name and chips ·
-- level with prestige), the XP bar, four stat tiles, and the tabs
-- Інвентар / Вітрина / Досягнення / Стиль / Історія.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Catalog = require(Shared.Catalog)
local Defs = require(Shared.ProgressDefs)
local EventDefs = require(Shared.EventDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local LINE = Color3.fromHex("#1f2a3a")
local TABS = {
	{ id = "inventory", label = "🎒  Інвентар" },
	{ id = "showcase", label = "💎  Вітрина" },
	{ id = "achievements", label = "🏅  Досягнення" },
	{ id = "style", label = "🎨  Стиль" },
	{ id = "history", label = "⚔  Історія" },
}

local function chip(text: string, color: Color3, order: number, parent: Instance): TextLabel
	local label = UI.label(text, 10, color, UI.fontBold, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
		BackgroundTransparency = 0,
		BackgroundColor3 = color:Lerp(Color3.fromHex("#0b111a"), 0.86),
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = order,
	})
	label:SetAttribute("Upper", true)
	label.Parent = parent
	UI.corner(7).Parent = label
	UI.stroke(color, 1, 0.55).Parent = label
	UI.padding(0, 9).Parent = label
	return label
end

local function line(parent: Instance, vertical: boolean, position: UDim2)
	new("Frame", {
		BackgroundColor3 = LINE,
		BorderSizePixel = 0,
		Position = position,
		Size = if vertical then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1),
		Parent = parent,
	})
end

return function(frame: Frame, context: any)
	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 18).Parent = scroll
	local tab = "inventory"

	local player = Players.LocalPlayer
	local head = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -8, 0, 330),
		LayoutOrder = 1,
		ClipsDescendants = true,
		Parent = scroll,
	}, { UI.corner(16) })
	local headStroke = UI.stroke(colors.cyan, 1, 0.5)
	headStroke.Parent = head

	-- Top band: avatar | identity | level.
	local top = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 178), Parent = head })
	line(top, true, UDim2.fromOffset(150, 0))
	line(top, true, UDim2.new(1, -280, 0, 0))
	line(head, false, UDim2.fromOffset(0, 178))
	local avatarBox = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#16324a"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(75, 89),
		Size = UDim2.fromOffset(84, 84),
		Parent = top,
	}, { UI.corner(14) })
	local avatarStroke = UI.stroke(colors.cyan, 2, 0.1)
	avatarStroke.Parent = avatarBox
	local avatar = new("ImageLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = avatarBox,
	}, { UI.corner(14) })
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
		end)
		if ok then
			avatar.Image = image
		end
	end)

	local identity = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(170, 22),
		Size = UDim2.new(1, -470, 1, -34),
		Parent = top,
	})
	UI.eyebrow("Профіль гри", nil, { Size = UDim2.new(1, 0, 0, 12), Parent = identity })
	local nameLabel = UI.label(player.DisplayName, 40, colors.text, UI.fontBlack, {
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(0, 0, 0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = identity,
	})
	local prestigeBadge = UI.badge("P0", colors.amber, { Position = UDim2.fromOffset(0, 26), Parent = identity })
	local statusLabel = UI.label("●  Roblox · @" .. player.Name, 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 0, 14), Parent = identity })
	local chips = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 88),
		Size = UDim2.new(1, 0, 0, 26),
		Parent = identity,
	}, { UI.list(Enum.FillDirection.Horizontal, 6) })

	local levelBox = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 280, 1, 0),
		Parent = top,
	})
	UI.label("РІВЕНЬ", 10, colors.cyan, UI.fontBold, {
		Position = UDim2.fromOffset(0, 36),
		Size = UDim2.new(1, 0, 0, 12),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = levelBox,
	})
	local levelLabel = UI.label("LVL 1", 44, colors.amber, UI.fontBlack, {
		Position = UDim2.fromOffset(0, 50),
		Size = UDim2.new(1, 0, 0, 50),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = levelBox,
	})
	local prestigeButton = UI.button("♛  ПРЕСТИЖ", Color3.fromHex("#241a3d"), function()
		context.navigate("tasks")
	end, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 110),
		Size = UDim2.fromOffset(120, 30),
		TextSize = 11,
		TextColor3 = colors.violet,
		Parent = levelBox,
	})
	UI.stroke(colors.violet, 1, 0.5).Parent = prestigeButton

	-- XP band.
	local xpBand = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 179), Size = UDim2.new(1, 0, 0, 62), Parent = head }, { UI.padding(14, 18) })
	UI.label("ДОСВІД", 10, colors.muted, UI.fontBold, { Size = UDim2.new(0.5, 0, 0, 12), Parent = xpBand })
	local xpText = UI.label("", 10, colors.muted, UI.fontBold, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = xpBand,
	})
	local xpTrack = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#1a2433"),
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 8),
		Parent = xpBand,
	}, { UI.corner(4) })
	local xpFill = new("Frame", { BackgroundColor3 = colors.cyan, Size = UDim2.fromScale(0, 1), Parent = xpTrack }, { UI.corner(4) })
	line(head, false, UDim2.fromOffset(0, 241))

	-- Stat tiles.
	local tiles = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 242), Size = UDim2.new(1, 0, 0, 88), Parent = head })
	local tileValues: { TextLabel } = {}
	local tileDefs = {
		{ "РОЛЛИ", colors.text },
		{ "ВИГРАШІ", colors.green },
		{ "СЕРІЯ", colors.amber },
		{ "НАЙКРАЩИЙ PC", colors.cyan },
	}
	for index, def in tileDefs do
		local cell = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromScale((index - 1) / 4, 0),
			Size = UDim2.fromScale(0.25, 1),
			Parent = tiles,
		}, { UI.padding(16, 18) })
		if index > 1 then
			line(tiles, true, UDim2.fromScale((index - 1) / 4, 0))
		end
		tileValues[index] = UI.label("0", 28, def[2], UI.fontBlack, { Size = UDim2.new(1, 0, 0, 32), Parent = cell })
		UI.label(def[1], 10, colors.muted, UI.fontBold, { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 12), Parent = cell })
	end

	-- Tabs.
	local tabRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 38), LayoutOrder = 2, Parent = scroll }, {
		UI.list(Enum.FillDirection.Horizontal, 8),
	})
	local body = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Parent = scroll,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(20, 22), UI.list(Enum.FillDirection.Vertical, 12) })

	local render: () -> ()

	local function section(eyebrow: string, title: string, note: string?)
		UI.eyebrow(eyebrow, nil, { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 12), Parent = body })
		UI.label(title, 18, colors.text, UI.fontBold, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 24), Parent = body })
		if note then
			UI.label(note, 12, colors.muted, UI.font, {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Parent = body,
			})
		end
	end

	local function grid(cell: Vector2, order: number): Frame
		return new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = body,
		}, { UI.grid(cell, 10) })
	end

	-- Picks up to three items to show on the profile.
	local function openShowcasePicker(current: { string })
		local profile = State.profile
		if not profile then
			return
		end
		local picked = table.clone(current)
		local panel, close = UI.overlay(context.gui, Vector2.new(980, 720))
		UI.closeButton(panel, close)
		local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = panel }, { UI.padding(22) })
		local title = UI.label("", 20, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 26), Parent = inner })
		UI.button("Зберегти вітрину", colors.amber, function()
			local result = State.call("setShowcase", { ids = picked })
			context.toast(result.message or result.error or "", if result.ok then "success" else "error")
			close()
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 36), Size = UDim2.fromOffset(200, 36), Parent = inner })
		local grid = UI.scroll({ Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -84), Parent = inner })
		UI.grid(Vector2.new(170, 132), 10).Parent = grid
		local cards: { [string]: GuiObject } = {}
		local function refresh()
			title.Text = `Вітрина: {#picked} / {EventDefs.SHOWCASE_SIZE}`
			for id, card in cards do
				UI.setSelected(card, table.find(picked, id) ~= nil)
			end
		end
		local items = table.clone(profile.inventory)
		table.sort(items, function(a, b)
			return a.price > b.price
		end)
		for index = 1, math.min(#items, 200) do
			local item = items[index]
			local skin = Catalog.byId[item.skin]
			if skin then
				local card = UI.itemCard({
					skin = skin,
					wear = item.wear,
					price = item.price,
					size = UDim2.fromOffset(170, 132),
					onClick = function()
						local position = table.find(picked, item.id)
						if position then
							table.remove(picked, position)
						elseif #picked < EventDefs.SHOWCASE_SIZE then
							table.insert(picked, item.id)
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

	local function renderInventory(profile: any)
		local value = 0
		for _, item in profile.inventory do
			value += item.price
		end
		section("Інвентар", `Твої скіни · {#profile.inventory}`, `Вартість інвентарю: {Economy.formatPc(value)}. Найдорожчі предмети зверху.`)
		local items = table.clone(profile.inventory)
		table.sort(items, function(a, b)
			return a.price > b.price
		end)
		local cards = grid(Vector2.new(196, 150), 3)
		for index = 1, math.min(#items, 12) do
			local item = items[index]
			local skin = Catalog.byId[item.skin]
			if skin then
				local card = UI.itemCard({ skin = skin, wear = item.wear, price = item.price, size = UDim2.fromOffset(196, 150) })
				card.LayoutOrder = index
				card.Parent = cards
			end
		end
		if #items == 0 then
			UI.label("Інвентар порожній. Відкрий перший кейс!", 12, colors.muted, UI.font, { LayoutOrder = 3, Parent = body })
		end
		UI.ghostButton("Відкрити весь інвентар  →", function()
			context.navigate("inventory")
		end, { Size = UDim2.fromOffset(240, 40), TextSize = 12, LayoutOrder = 4, Parent = body })
	end

	local function renderShowcase(profile: any)
		local showcase = (profile.events or {}).showcase or {}
		section("Вітрина", `Вітрина · {#showcase} / {EventDefs.SHOWCASE_SIZE}`, "Обери до трьох скінів, якими пишаєшся найбільше.")
		local row = grid(Vector2.new(240, 170), 3)
		local byId = {}
		for _, item in profile.inventory do
			byId[item.id] = item
		end
		for index, id in showcase do
			local item = byId[id]
			local skin = item and Catalog.byId[item.skin]
			if item and skin then
				local card = UI.itemCard({ skin = skin, wear = item.wear, price = item.price, size = UDim2.fromOffset(240, 170) })
				card.LayoutOrder = index
				card.Parent = row
			end
		end
		for index = #showcase + 1, EventDefs.SHOWCASE_SIZE do
			new("Frame", { BackgroundColor3 = colors.panel2, LayoutOrder = index, Parent = row }, {
				UI.corner(12),
				UI.stroke(colors.border, 1, 0.3),
				UI.label("+  Вільне місце", 12, colors.dim, UI.fontBold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
			})
		end
		UI.button("Налаштувати вітрину", colors.amber, function()
			openShowcasePicker(showcase)
		end, { Size = UDim2.fromOffset(220, 40), TextSize = 12, LayoutOrder = 4, Parent = body })
	end

	local function renderAchievements(progress: any)
		local unlocked = 0
		for _ in progress.achievements or {} do
			unlocked += 1
		end
		section("Досягнення", `Відкрито {unlocked} / {#Defs.ACHIEVEMENTS}`, `Нараховуються автоматично: PC і +{Defs.XP_ACHIEVEMENT} XP.`)
		local cards = grid(Vector2.new(250, 84), 3)
		for index, achievement in Defs.ACHIEVEMENTS do
			local done = (progress.achievements or {})[achievement.id] ~= nil
			new("Frame", {
				BackgroundColor3 = if done then Color3.fromHex("#13261f") else colors.panel2,
				LayoutOrder = index,
				Parent = cards,
			}, {
				UI.corner(12),
				UI.stroke(if done then colors.green else colors.border, 1, if done then 0.4 else 0),
				UI.padding(10, 12),
				UI.label((if done then "🏆  " else "🔒  ") .. achievement.title, 13, if done then colors.text else colors.muted, UI.fontBold, { Size = UDim2.new(1, 0, 0, 18) }),
				UI.label(achievement.description, 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 14) }),
				UI.label(`+{Economy.formatPc(Defs.economyReward(achievement.reward))}`, 12, colors.amber, UI.fontBlack, { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 16) }),
			})
		end
	end

	local function renderStyle(profile: any, progress: any, style: any)
		section("Стиль", "Оформлення профілю", "Колір рамки й акцентів профілю. Нові стилі відкриваються з прогресом.")
		local achievements, collections = 0, 0
		for _ in progress.achievements or {} do
			achievements += 1
		end
		for _, done in progress.collections or {} do
			if done then
				collections += 1
			end
		end
		local view = { level = profile.level, cases = (progress.allTime or {}).cases or 0, achievements = achievements, collections = collections }
		local cards = grid(Vector2.new(200, 96), 3)
		for index, entry in Defs.PROFILE_STYLES do
			local unlocked = entry.unlock(view)
			local active = entry.id == style.id
			local button = new("TextButton", {
				Text = "",
				AutoButtonColor = unlocked and not active,
				BackgroundColor3 = if active then entry.color:Lerp(colors.panel2, 0.8) else colors.panel2,
				LayoutOrder = index,
				Parent = cards,
			}, {
				UI.corner(12),
				UI.stroke(entry.color, if active then 2 else 1, if unlocked then 0.2 else 0.75),
				UI.padding(12),
				new("Frame", { BackgroundColor3 = entry.color, Size = UDim2.fromOffset(22, 6), BorderSizePixel = 0 }, { UI.corner(3) }),
				UI.label((if unlocked then "" else "🔒 ") .. entry.title .. (if active then "  ✓" else ""), 14, if unlocked then colors.text else colors.muted, UI.fontBold, {
					Position = UDim2.fromOffset(0, 14),
					Size = UDim2.new(1, 0, 0, 18),
				}),
				UI.label(entry.note, 11, colors.muted, UI.font, {
					Position = UDim2.fromOffset(0, 36),
					Size = UDim2.new(1, 0, 0, 30),
					TextWrapped = true,
					TextTruncate = Enum.TextTruncate.None,
				}),
			})
			button.Activated:Connect(function()
				if not active and unlocked then
					local result = State.call("setStyle", { id = entry.id })
					context.toast(result.message or result.error or "", if result.ok then "success" else "error")
				end
			end)
		end

		local cosmetics = (profile.events or {}).cosmetics or { titles = {}, frames = {}, activeTitle = "", activeFrame = "" }
		UI.eyebrow("Косметика сезонів", nil, { LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 12), Parent = body })
		local owned = {}
		for _, id in cosmetics.titles do
			table.insert(owned, id)
		end
		for _, id in cosmetics.frames do
			table.insert(owned, id)
		end
		if #owned == 0 then
			UI.label("Титули й рамки відкриваються в івентах та сезоні «Сигнал».", 12, colors.muted, UI.font, { LayoutOrder = 6, Parent = body })
		end
		local list = grid(Vector2.new(260, 40), 6)
		for index, id in owned do
			local cosmetic = EventDefs.COSMETICS[id]
			if cosmetic then
				local active = cosmetics.activeTitle == id or cosmetics.activeFrame == id
				UI.ghostButton(`{if active then "✓ " else ""}{if cosmetic.kind == "title" then "Титул" else "Рамка"}: {cosmetic.title}`, function()
					local result = State.call("setCosmetic", { id = id })
					context.toast(result.message or result.error or "", if result.ok then "success" else "error")
				end, { TextSize = 12, LayoutOrder = index, Parent = list })
			end
		end
	end

	local function renderHistory(profile: any)
		local s = profile.stats
		section("Історія", "Статистика й останні бої")
		local stats = grid(Vector2.new(200, 70), 3)
		local entries = {
			{ "ВІДКРИТО КЕЙСІВ", tostring(s.casesOpened), colors.text },
			{ "ВИГРАНО ЗАГАЛОМ", Economy.formatPc(s.totalWon), colors.violet },
			{ "ПРОДАНО НА", Economy.formatPc(s.totalSold), colors.muted },
			{ "КОНТРАКТИ", tostring(s.contracts), colors.text },
			{ "CASE BATTLE · ПЕРЕМОГИ", `{s.battles} · {s.battleWins}`, colors.green },
			{ "ROYALE · ПЕРЕМОГИ", `{s.royale} · {s.royaleWins}`, colors.amber },
			{ "ДУЕЛІ · ПЕРЕМОГИ", `{s.duels} · {s.duelWins}`, colors.violet },
			{ "НАЙКРАЩА СЕРІЯ", tostring(s.bestStreak), colors.cyan },
		}
		for index, entry in entries do
			new("Frame", { BackgroundColor3 = colors.panel2, LayoutOrder = index, Parent = stats }, {
				UI.corner(12),
				UI.stroke(colors.border),
				UI.padding(10, 14),
				UI.label(entry[1], 10, colors.muted, UI.fontBold, { Size = UDim2.new(1, 0, 0, 12) }),
				UI.label(entry[2], 20, entry[3], UI.fontBlack, { Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 26) }),
			})
		end
		local records = {}
		for _, pair in { { "Case Battle", profile.battleHistory }, { "Royale", profile.royaleHistory }, { "Дуель", profile.duelHistory } } do
			for _, record in pair[2] or {} do
				table.insert(records, { label = pair[1], record = record })
			end
		end
		table.sort(records, function(a, b)
			return (a.record.at or 0) > (b.record.at or 0)
		end)
		UI.eyebrow("Останні бої, Royale та дуелі", nil, { LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 12), Parent = body })
		if #records == 0 then
			UI.label("Ще немає зіграних боїв.", 12, colors.muted, UI.font, { LayoutOrder = 5, Parent = body })
		end
		for index = 1, math.min(#records, 20) do
			local entry = records[index]
			local record = entry.record
			new("Frame", { BackgroundColor3 = colors.panel2, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 5 + index, Parent = body }, {
				UI.corner(10),
				UI.stroke(colors.border),
				UI.padding(0, 14),
				UI.label(`{entry.label} · {os.date("%d.%m %H:%M", record.at or 0)} · внесок {Economy.formatPc(record.cost or 0)}`, 12, colors.text, UI.fontBold, {
					Size = UDim2.new(1, -220, 1, 0),
				}),
				UI.label(if record.win then `✓ +{Economy.formatPc(record.total or 0)}` else `✕ {record.winner or ""}`, 12,
					if record.win then colors.green else colors.red, UI.fontBlack, {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, 0, 0, 0),
						Size = UDim2.new(0, 210, 1, 0),
						TextXAlignment = Enum.TextXAlignment.Right,
					}),
			})
		end
	end

	render = function()
		local profile = State.profile
		if not profile or not frame.Visible then
			return
		end
		local progress = profile.progress or {}
		local prestige = progress.prestige or 0
		local into = profile.xp % Config.PLAYER_LEVEL_XP
		local s = profile.stats

		-- Profile style colours the card.
		local style = Defs.PROFILE_STYLES[1]
		for _, entry in Defs.PROFILE_STYLES do
			if entry.id == progress.style then
				style = entry
			end
		end
		local cosmetics = (profile.events or {}).cosmetics or {}
		local frameColor = EventDefs.FRAME_COLORS[cosmetics.activeFrame or ""]
		headStroke.Color = frameColor or style.color
		headStroke.Thickness = if frameColor then 2 else 1
		avatarStroke.Color = frameColor or style.color
		xpFill.BackgroundColor3 = style.color

		nameLabel.Text = player.DisplayName
		prestigeBadge.Text = `♛ P{prestige}`
		prestigeBadge.Visible = prestige > 0
		task.defer(function()
			prestigeBadge.Position = UDim2.fromOffset(nameLabel.AbsoluteSize.X / UI.scale + 10, 30)
		end)
		local activeTitle = EventDefs.COSMETICS[cosmetics.activeTitle or ""]
		statusLabel.Text = "●  Roblox · @" .. player.Name .. (if activeTitle then `  ·  «{activeTitle.title}»` else "")
		levelLabel.Text = `LVL {profile.level}`
		xpText.Text = `{into} / {Config.PLAYER_LEVEL_XP} XP`
		xpFill.Size = UDim2.fromScale(into / Config.PLAYER_LEVEL_XP, 1)

		UI.clear(chips)
		chip(Economy.rank(profile.level), colors.cyan, 1, chips)
		chip(`{(progress.calendar or {}).current or 0} дн.`, colors.amber, 2, chips)
		chip(if (progress.pass or {}).premium then "Pass S1 ★" else "Pass S1", colors.amber, 3, chips)
		chip(style.title, style.color, 4, chips)
		chip(Economy.formatPc(profile.balance), colors.green, 5, chips)

		tileValues[1].Text = tostring(s.rounds)
		tileValues[2].Text = if s.rounds > 0 then `{math.floor(s.wins / s.rounds * 100 + 0.5)}%` else "0%"
		tileValues[3].Text = tostring(s.bestStreak)
		tileValues[4].Text = Economy.formatPc(s.bestDrop)

		UI.clear(tabRow)
		for index, entry in TABS do
			local pill = UI.pill(entry.label, nil, entry.id == tab, function()
				tab = entry.id
				render()
			end)
			pill.LayoutOrder = index
			pill.Parent = tabRow
		end

		for _, child in body:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if tab == "inventory" then
			renderInventory(profile)
		elseif tab == "showcase" then
			renderShowcase(profile)
		elseif tab == "achievements" then
			renderAchievements(progress)
		elseif tab == "style" then
			renderStyle(profile, progress, style)
		else
			renderHistory(profile)
		end
	end

	State.changed:Connect(render)
	return render
end
