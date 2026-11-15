--!strict
-- Stats: collection value, mode breakdown, the last 60 rounds and the
-- global top players.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defs = require(Shared.ProgressDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local MODE_LABELS = { upgrade = "Апгрейд", case = "Кейс", contract = "Контракт", battle = "Case Battle", duel = "Дуель", royale = "Royale" }

return function(frame: Frame, _context: any)
	local leaderboard: { any } = {}
	local loadedAt = 0

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(16, 20).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 12).Parent = scroll

	local function panel(title: string, order: number, parent: Instance?): Frame
		local box = new("Frame", {
			BackgroundColor3 = colors.panel,
			Size = if parent then UDim2.new(0.5, -8, 0, 0) else UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = parent or scroll,
		}, { UI.corner(16), UI.stroke(colors.border), UI.padding(18, 20), UI.list(Enum.FillDirection.Vertical, 8) })
		local eyebrow, heading = string.match(title, "^(.-) · (.+)$")
		UI.eyebrow(eyebrow or "", colors.muted, { LayoutOrder = -2, Size = UDim2.new(1, 0, 0, 12), Parent = box })
		UI.label(heading or title, 20, colors.text, UI.fontBold, { LayoutOrder = -1, Size = UDim2.new(1, 0, 0, 28), Parent = box })
		return box
	end

	local function pair(order: number): Frame
		return new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = scroll,
		}, {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Top,
			}),
		})
	end

	local function render()
		if not frame.Visible or not State.profile then
			return
		end
		local profile = State.profile
		local progress = profile.progress or {}
		local allTime = progress.allTime or {}
		local stats = profile.stats
		UI.clear(scroll)

		local value, duplicates, seen = 0, 0, {}
		for _, item in profile.inventory do
			value += item.price
			local key = `{item.skin}:{item.wear}`
			if seen[key] then
				duplicates += 1
			end
			seen[key] = true
		end
		local completed = 0
		for _, done in progress.collections or {} do
			if done then
				completed += 1
			end
		end
		local winRate = if stats.rounds > 0 then math.round(stats.wins / stats.rounds * 100) else 0

		local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 96), LayoutOrder = 0, Parent = scroll })
		UI.eyebrow("Прозора історія", nil, { Size = UDim2.new(0.6, 0, 0, 12), Parent = hero })
		UI.label('СТАТИСТИКА <font color="#f6c64a">ГРИ</font>', 60, colors.text, UI.fontBlack, {
			RichText = true,
			Position = UDim2.fromOffset(0, 14),
			Size = UDim2.new(0.6, 0, 0, 64),
			Parent = hero,
		})
		UI.label("Тільки факти з твого профілю: колекція, режими та останні зафіксовані раунди.", 12, colors.muted, UI.font, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.new(0.4, 0, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Parent = hero,
		})
		local grid = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 1,
			Parent = scroll,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(1 / 6, -10, 0, 108),
				CellPadding = UDim2.fromOffset(12, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		local cards = {
			{ "ВАРТІСТЬ КОЛЕКЦІЇ", Economy.formatPc(value), colors.cyan },
			{ "ВИГРАШІ АПГРЕЙДУ", `{winRate}% · {stats.wins}/{stats.rounds}`, colors.green },
			{ "ВІДКРИТО КЕЙСІВ", tostring(allTime.cases or stats.casesOpened), colors.amber },
			{ "НАЙКРАЩА ЦІЛЬ", Economy.formatPc(stats.bestValue), colors.violet },
			{ "ПРОДАНО", `{Economy.formatPc(allTime.sellValue or 0)} · {allTime.sells or 0} шт.`, colors.green },
			{ "ЗАПАС ДУБЛІВ", if duplicates > 0 then `×{duplicates}` else "—", colors.muted },
		}
		for index, card in cards do
			new("Frame", { BackgroundColor3 = colors.panel, LayoutOrder = index, Parent = grid }, {
				UI.corner(14),
				UI.stroke(colors.border),
				UI.padding(14, 14),
				UI.label(card[1], 9, colors.muted, UI.fontBold, { Size = UDim2.new(1, 0, 0, 12) }),
				UI.label(card[2], 24, card[3], UI.fontBlack, { Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 30) }),
			})
		end

		local row1 = pair(2)
		local modes = panel("Режими · Кар'єра", 1, row1)
		local rows = {
			{ "Кейси", tostring(allTime.cases or 0), `{allTime.freeCases or 0} безкоштовних`, "📦" },
			{ "Апгрейди", tostring(allTime.rounds or 0), `{allTime.wins or 0} перемог`, "⚡" },
			{ "Бої", tostring(allTime.battles or 0), `{allTime.battleWins or 0} перемог`, "⚔" },
			{ "Royale", tostring(allTime.royaleWins or 0), "перемог у спільних раундах", "♛" },
			{ "Контракти", tostring(allTime.contracts or 0), "укладено", "📜" },
			{ "Колекції", `{completed}/{#Defs.COLLECTIONS}`, "завершено", "🗂" },
		}
		for index, row in rows do
			local icon = UI.label(row[4], 14, colors.amber, UI.fontBold, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 0.5),
				Size = UDim2.fromOffset(30, 30),
				BackgroundTransparency = 0,
				BackgroundColor3 = Color3.fromHex("#2a2414"),
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			UI.corner(8).Parent = icon
			new("Frame", { BackgroundColor3 = colors.panel2, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = index, Parent = modes }, {
				UI.corner(10),
				UI.stroke(colors.border),
				UI.padding(0, 12),
				icon,
				UI.label(row[1], 12, colors.text, UI.fontBold, { Position = UDim2.fromOffset(42, 9), Size = UDim2.new(0.6, 0, 0, 16) }),
				UI.label(row[3], 10, colors.muted, UI.font, { Position = UDim2.fromOffset(42, 26), Size = UDim2.new(0.6, 0, 0, 14) }),
				UI.label(row[2], 20, colors.cyan, UI.fontBlack, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromOffset(120, 26),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
		end

		local history = panel(`Останні раунди · Журнал ({#(progress.rounds or {})})`, 2, row1)
		if #(progress.rounds or {}) == 0 then
			UI.label("Зіграний раунд з’явиться тут.", 13, colors.muted, UI.font, { LayoutOrder = 1, Parent = history })
		end
		for index, round in progress.rounds or {} do
			local delta = (round.value or 0) - (round.input or 0)
			new("Frame", { BackgroundColor3 = colors.panel2, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = index, Parent = history }, {
				UI.corner(8),
				UI.padding(4, 12),
				UI.label(`{MODE_LABELS[round.mode] or round.mode} · {round.title or ""}`, 13, colors.text, UI.fontBold, { Size = UDim2.new(1, -220, 0, 16) }),
				UI.label(os.date("%d.%m %H:%M", round.at or 0) .. (if round.chance then " · шанс " .. string.format("%.2f", round.chance) .. "%" else ""), 11, colors.muted, UI.font, {
					Position = UDim2.fromOffset(0, 16),
					Size = UDim2.new(1, -220, 0, 14),
				}),
				UI.label(`{if round.win then "✓" else "✕"} {Economy.formatPc(round.value or 0)}`, 14, if round.win then colors.green else colors.red, UI.fontBlack, {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.fromOffset(200, 18),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
				UI.label(`{if delta >= 0 then "+" else "−"}{Economy.formatPc(math.abs(delta))}`, 11, colors.muted, UI.font, {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, 0, 0, 18),
					Size = UDim2.fromOffset(200, 14),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
		end

		local top = panel("Усі сервери · Топ гравців (престиж, потім XP)", 4)
		if #leaderboard == 0 then
			UI.label("Рейтинг з’явиться після першого збереження в опублікованій грі.", 13, colors.muted, UI.font, { LayoutOrder = 1, Parent = top })
		end
		for index, row in leaderboard do
			local mine = row.userId == Players.LocalPlayer.UserId
			new("Frame", { BackgroundColor3 = colors.panel2, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = index, Parent = top }, {
				UI.corner(8),
				UI.stroke(if mine then colors.amber else colors.border, 1, 0.4),
				UI.padding(4, 12),
				UI.label(`#{row.rank}  {row.name}{if mine then " (ти)" else ""}`, 14, if mine then colors.amber else colors.text, UI.fontBlack, { Size = UDim2.new(1, -200, 1, 0) }),
				UI.label((if row.prestige > 0 then "P" .. row.prestige .. " · " else "") .. `LVL {row.level} · {row.xp} XP`, 13, colors.muted, UI.fontBold, {
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, 0, 0, 0),
					Size = UDim2.new(0, 200, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
		end
	end

	State.changed:Connect(render)
	return function()
		if os.clock() - loadedAt > 60 then
			loadedAt = os.clock()
			task.spawn(function()
				local result = State.call("leaderboard")
				if result.ok then
					leaderboard = result.rows
					render()
				end
			end)
		end
		render()
	end
end
