--!strict
-- Hub ("Головна"), laid out like the web command hub: collection hero with
-- the level ring, pulse stats, mode cards ("Наступний хід"), today's focus
-- and the inventory preview.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local MODES = {
	{ page = "case", title = "Кейси", note = "Відкривай добірки за фіксованою ціною", icon = "▣", color = Color3.fromHex("#f6c64a") },
	{ page = "upgrader", title = "Апгрейд", note = "Обери ціль за видимим шансом", icon = "⚡", color = Color3.fromHex("#2dd4bf") },
	{ page = "battle", title = "Відкритий бій", note = "1v1 з гравцем сервера або ботом", icon = "✊", color = Color3.fromHex("#f87171") },
	{ page = "royale", title = "Battle Royale", note = "Спільний раунд та один переможець", icon = "♛", color = Color3.fromHex("#a78bfa") },
	{ page = "rocket", title = "Ракетка", note = "Онлайн-режим", icon = "🚀", color = Color3.fromHex("#22d3ee") },
	{ page = "casebattle", title = "Case Battle", note = "Кейси наввипередки, найбільша сума забирає все", icon = "⚔", color = Color3.fromHex("#38bdf8") },
	{ page = "contract", title = "Контракт", note = "Збери п’ять у новий предмет", icon = "⇄", color = Color3.fromHex("#34d399") },
	{ page = "tasks", title = "Завдання", note = "Щоденні цілі й сезонний прогрес", icon = "☰", color = Color3.fromHex("#f472b6") },
	{ page = "events", title = "Івенти", note = "Елітний тир, сезон «Сигнал», ICEWIRE", icon = "◎", color = Color3.fromHex("#80d5e6") },
}

return function(frame: Frame, context: any)
	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll

	local function card(order: number, height: number?, props: { [string]: any }?): Frame
		local box = new("Frame", {
			BackgroundColor3 = colors.panel,
			Size = UDim2.new(1, -6, 0, height or 0),
			AutomaticSize = if height then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = scroll,
		}, { UI.corner(16), UI.stroke(colors.border) })
		for key, value in props or {} do
			(box :: any)[key] = value
		end
		return box
	end

	local function sectionHead(order: number, eyebrow: string, title: string, action: string?, onAction: (() -> ())?)
		local head = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 44), LayoutOrder = order, Parent = scroll })
		UI.eyebrow(eyebrow, colors.cyan, { Parent = head })
		UI.label(title, 24, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -200, 0, 30), Parent = head })
		if action and onAction then
			UI.ghostButton(action, onAction, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.fromScale(1, 0.5),
				Size = UDim2.fromOffset(170, 38),
				TextSize = 12,
				Parent = head,
			})
		end
	end

	local function render()
		local profile = State.profile
		if not frame.Visible or not profile then
			return
		end
		local progress = profile.progress or {}
		UI.clear(scroll)

		-- Ready rewards today (claimable daily tasks + calendar).
		local ready = 0
		local daily = progress.daily or {}
		for _, id in progress.dailyTaskIds or {} do
			local entry = Defs.taskById[id]
			if entry and (daily[entry.field] or 0) >= entry.goal and not table.find(daily.claimed or {}, id) then
				ready += 1
			end
		end
		local calendar = progress.calendar or {}
		if calendar.lastDay ~= progress.today then
			ready += 1
		end

		-- Hero.
		local hero = card(1, 236)
		local heroStroke = hero:FindFirstChildOfClass("UIStroke") :: UIStroke
		heroStroke.Color = Color3.fromHex("#284a5c")
		UI.padding(26, 30).Parent = hero
		UI.eyebrow("★  Твій простір колекції", colors.amber, { Parent = hero })
		UI.label('Твоя <font color="#f6c64a">колекція</font>', 58, colors.text, UI.fontBlack, {
			RichText = true,
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.new(1, -240, 0, 64),
			Parent = hero,
		})
		local name = Players.LocalPlayer.DisplayName
		UI.label(if ready > 0 then `{name}, у тебе {ready} {if ready == 1 then "готова нагорода" else "готові нагороди"} на сьогодні.`
			elseif #profile.inventory > 0 then `{name}, обери режим або продовжуй збирати колекцію.`
			else `{name}, почни з кейса — перший предмет з’явиться у вітрині.`, 13, colors.muted, UI.font, {
			Position = UDim2.fromOffset(0, 84),
			Size = UDim2.new(1, -240, 0, 18),
			Parent = hero,
		})
		local chips = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 112),
			Size = UDim2.new(1, -240, 0, 24),
			Parent = hero,
		}, { UI.list(Enum.FillDirection.Horizontal, 8) })
		UI.badge("Прозорі шанси", colors.cyan, { LayoutOrder = 1, Parent = chips })
		UI.badge("Без реальних призів", colors.muted, { LayoutOrder = 2, Parent = chips })
		local actions = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 146),
			Size = UDim2.new(1, -240, 0, 44),
			Parent = hero,
		}, { UI.list(Enum.FillDirection.Horizontal, 10) })
		UI.button("▣  Відкрити кейс", colors.amber, function()
			context.navigate("case")
		end, { Size = UDim2.fromOffset(170, 44), LayoutOrder = 1, Parent = actions })
		UI.ghostButton("Мій інвентар", function()
			context.navigate("inventory")
		end, { Size = UDim2.fromOffset(150, 44), LayoutOrder = 2, Parent = actions })

		-- Level ring.
		local into = profile.xp % Config.PLAYER_LEVEL_XP
		local ring = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#0b111a"),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.fromOffset(170, 170),
			Parent = hero,
		}, {
			new("UICorner", { CornerRadius = UDim.new(1, 0) }),
			UI.stroke(Color3.fromHex("#2b3748"), 8),
		})
		local arc = new("UIStroke", { Color = colors.cyan, Thickness = 8, Parent = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = ring,
		}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) }) })
		-- Progress shown as how much of the ring glows.
		new("UIGradient", {
			Rotation = -90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(math.clamp(into / Config.PLAYER_LEVEL_XP, 0.001, 0.998), 0),
				NumberSequenceKeypoint.new(math.clamp(into / Config.PLAYER_LEVEL_XP + 0.001, 0.002, 0.999), 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = arc,
		})
		UI.label("РІВЕНЬ", 9, colors.dim, UI.fontBold, { Position = UDim2.fromOffset(0, 46), TextXAlignment = Enum.TextXAlignment.Center, Parent = ring })
		UI.label(`LVL {profile.level}`, 40, colors.text, UI.fontBlack, {
			Position = UDim2.fromOffset(0, 60),
			Size = UDim2.new(1, 0, 0, 46),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = ring,
		})
		UI.label(`{into} / {Config.PLAYER_LEVEL_XP} XP`, 10, colors.muted, UI.fontBold, {
			Position = UDim2.fromOffset(0, 108),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = ring,
		})

		-- Pulse stats.
		local value, duplicates, seen = 0, 0, {}
		for _, item in profile.inventory do
			value += item.price
			local key = `{item.skin}:{item.wear}`
			if seen[key] then
				duplicates += 1
			end
			seen[key] = true
		end
		local stats = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 76), LayoutOrder = 2, Parent = scroll }, {
			new("UIGridLayout", {
				CellSize = UDim2.new(0.25, -9, 1, 0),
				CellPadding = UDim2.fromOffset(12, 0),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		for index, stat in {
			{ "БАЛАНС", Economy.formatPc(profile.balance), colors.amber, "◉" },
			{ "ВАРТІСТЬ КОЛЕКЦІЇ", Economy.formatPc(value), colors.cyan, "◆" },
			{ "СЕРІЯ", `{calendar.current or 0} ДН.`, Color3.fromHex("#fb923c"), "🔥" },
			{ "ДУБЛІ", if duplicates > 0 then `×{duplicates}` else "—", colors.violet, "❐" },
		} do
			new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = index, Parent = stats }, {
				UI.corner(14),
				UI.stroke(colors.border),
				UI.label(stat[4], 16, stat[3], UI.fontBold, {
					BackgroundTransparency = 0.8,
					BackgroundColor3 = stat[3],
					Position = UDim2.fromOffset(14, 18),
					Size = UDim2.fromOffset(38, 38),
					TextXAlignment = Enum.TextXAlignment.Center,
				}),
				UI.label(stat[1], 9, colors.dim, UI.fontBold, { Position = UDim2.fromOffset(64, 18), Size = UDim2.new(1, -72, 0, 12) }),
				UI.label(stat[2], 22, stat[3], UI.fontBlack, { Position = UDim2.fromOffset(64, 30), Size = UDim2.new(1, -72, 0, 28) }),
			})
		end

		-- Modes.
		sectionHead(3, "Обери режим", "Наступний хід", "▤  Вся статистика", function()
			context.navigate("stats")
		end)
		local modes = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -6, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 4,
			Parent = scroll,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(1 / 3, -10, 0, 76),
				CellPadding = UDim2.fromOffset(14, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		for index, mode in MODES do
			local button = new("TextButton", {
				Text = "",
				BackgroundColor3 = colors.panel,
				AutoButtonColor = true,
				ClipsDescendants = true,
				LayoutOrder = index,
				Parent = modes,
			}, { UI.corner(14), UI.stroke(colors.border) })
			new("Frame", {
				BackgroundColor3 = mode.color,
				BackgroundTransparency = 0.82,
				Position = UDim2.fromOffset(14, 19),
				Size = UDim2.fromOffset(38, 38),
				Parent = button,
			}, {
				UI.corner(9),
				UI.stroke(mode.color, 1, 0.6),
				UI.label(mode.icon, 17, mode.color, UI.fontBold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
			})
			UI.label(mode.title, 14, colors.text, UI.fontBold, { Position = UDim2.fromOffset(64, 18), Size = UDim2.new(1, -112, 0, 18), Parent = button })
			UI.label(mode.note, 11, colors.muted, UI.font, { Position = UDim2.fromOffset(64, 40), Size = UDim2.new(1, -112, 0, 14), Parent = button })
			new("Frame", {
				BackgroundColor3 = Color3.fromHex("#0f1620"),
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -14, 0.5, 0),
				Size = UDim2.fromOffset(28, 28),
				Parent = button,
			}, {
				UI.corner(7),
				UI.stroke(colors.border),
				UI.label("→", 13, colors.muted, UI.fontBold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
			})
			new("Frame", {
				BackgroundColor3 = mode.color,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -14, 1, 0),
				Size = UDim2.fromOffset(22, 2),
				Parent = button,
			})
			button.Activated:Connect(function()
				context.navigate(mode.page)
			end)
		end

		-- Focus + inventory.
		local row = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -6, 0, 300),
			LayoutOrder = 5,
			Parent = scroll,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(0.5, -8, 1, 0),
				CellPadding = UDim2.fromOffset(16, 0),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})

		local focus = new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = 1, Parent = row }, {
			UI.corner(16),
			UI.stroke(colors.border),
			UI.padding(18),
		})
		UI.eyebrow("Сьогоднішній фокус", colors.cyan, { Parent = focus })
		UI.label("◎  Три кроки", 22, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -150, 0, 28), Parent = focus })
		UI.ghostButton("Усі завдання", function()
			context.navigate("tasks")
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(130, 36), TextSize = 12, Parent = focus })
		local list = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 56),
			Size = UDim2.new(1, 0, 1, -56),
			Parent = focus,
		}, { UI.list(Enum.FillDirection.Vertical, 8) })
		local open = {}
		for _, id in progress.dailyTaskIds or {} do
			local entry = Defs.taskById[id]
			if entry and not table.find(daily.claimed or {}, id) then
				local current = math.min(entry.goal, daily[entry.field] or 0)
				table.insert(open, { entry = entry, current = current, done = current >= entry.goal })
			end
		end
		table.sort(open, function(a, b)
			if a.done ~= b.done then
				return a.done
			end
			return a.current / a.entry.goal > b.current / b.entry.goal
		end)
		if #open == 0 then
			UI.label("✓  На сьогодні все готово. Повернись завтра за новими цілями.", 13, colors.muted, UI.font, { Parent = list })
		end
		for index = 1, math.min(3, #open) do
			local item = open[index]
			local rowItem = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#0f1620"),
				Size = UDim2.new(1, 0, 0, 62),
				LayoutOrder = index,
				Parent = list,
			}, { UI.corner(10), UI.stroke(if item.done then colors.amber else colors.border, 1, if item.done then 0.5 else 0), UI.padding(10, 12) })
			UI.label(item.entry.title, 12, colors.text, UI.fontBold, { Size = UDim2.new(1, -110, 0, 16), Parent = rowItem })
			UI.label(if item.entry.money then `{Economy.formatPc(item.current)} / {Economy.formatPc(item.entry.goal)}` else `{item.current} / {item.entry.goal}`, 10, colors.muted, UI.font, {
				Position = UDim2.fromOffset(0, 18),
				Size = UDim2.new(1, -110, 0, 12),
				Parent = rowItem,
			})
			local track = new("Frame", { BackgroundColor3 = Color3.fromHex("#1b2433"), Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, -110, 0, 4), Parent = rowItem }, { UI.corner(2) })
			new("Frame", { BackgroundColor3 = colors.amber, Size = UDim2.fromScale(item.current / item.entry.goal, 1), Parent = track }, { UI.corner(2) })
			local button = if item.done
				then UI.button("Забрати", colors.amber, function()
					local result = State.call("taskClaim", { id = item.entry.id })
					context.toast(result.message or result.error or "", if result.ok then "success" else "error")
				end)
				else UI.ghostButton("До цілі", function()
					context.navigate("tasks")
				end)
			button.AnchorPoint = Vector2.new(1, 0.5)
			button.Position = UDim2.fromScale(1, 0.5)
			button.Size = UDim2.fromOffset(90, 30)
			button.TextSize = 11
			button.Parent = rowItem
		end

		local inventory = new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = 2, Parent = row }, {
			UI.corner(16),
			UI.stroke(colors.border),
			UI.padding(18),
		})
		UI.eyebrow("Інвентар", colors.cyan, { Parent = inventory })
		UI.label("▣  Твої предмети", 22, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -120, 0, 28), Parent = inventory })
		UI.ghostButton("Відкрити", function()
			context.navigate("inventory")
		end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(100, 36), TextSize = 12, Parent = inventory })
		local top = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 56),
			Size = UDim2.new(1, 0, 0, 118),
			Parent = inventory,
		}, {
			new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 1, 0), CellPadding = UDim2.fromOffset(9, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		local items = table.clone(profile.inventory)
		table.sort(items, function(a, b)
			return a.price > b.price
		end)
		if #items == 0 then
			UI.label("Інвентар ще порожній — перший предмет з’явиться тут.", 13, colors.muted, UI.font, { Parent = top })
		end
		for index = 1, math.min(3, #items) do
			local item = items[index]
			local skin = Catalog.byId[item.skin]
			if skin then
				local cardItem = UI.itemCard({ skin = skin, wear = item.wear, price = item.price })
				cardItem.LayoutOrder = index
				cardItem.Parent = top
			end
		end
		local owned = {}
		for _, item in profile.inventory do
			local skin = Catalog.byId[item.skin]
			if skin then
				owned[skin.name] = true
			end
		end
		local done = 0
		for _, entry in progress.collections and Defs.COLLECTIONS or {} do
			if progress.collections[entry.id] then
				done += 1
			end
		end
		local collectionList = new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(0, 184),
			Size = UDim2.new(1, 0, 1, -184),
			Parent = inventory,
		}, { UI.list(Enum.FillDirection.Vertical, 6) })
		UI.label(`Завершено колекцій  {done} / {#Defs.COLLECTIONS}`, 11, colors.muted, UI.fontBold, { LayoutOrder = 0, Parent = collectionList })
		for index, collection in Defs.COLLECTIONS do
			local count = 0
			for _, skinName in collection.items do
				if owned[skinName] then
					count += 1
				end
			end
			local line = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = index, Parent = collectionList })
			UI.label(collection.title, 10, colors.text, UI.font, { Size = UDim2.new(0.45, 0, 1, 0), Parent = line })
			local track = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#1b2433"),
				Position = UDim2.new(0.45, 0, 0.5, -2),
				Size = UDim2.new(0.45, 0, 0, 4),
				Parent = line,
			}, { UI.corner(2) })
			new("Frame", { BackgroundColor3 = colors.green, Size = UDim2.fromScale(count / #collection.items, 1), Parent = track }, { UI.corner(2) })
			UI.label(`{count}/{#collection.items}`, 10, colors.amber, UI.fontBold, {
				Position = UDim2.fromScale(0.92, 0),
				Size = UDim2.new(0.08, 0, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = line,
			})
		end
	end

	State.changed:Connect(render)
	return render
end
