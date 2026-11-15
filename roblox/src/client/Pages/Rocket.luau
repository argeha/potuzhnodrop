--!strict
-- "Ракетка" in the web layout: huge title, the space board with the
-- countdown / flight multiplier, the "Пульт запуску" panel, recent flights
-- and the round's participants. One shared flight for this server; the
-- server decides every payout.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Economy = require(Shared.Economy)
local RocketDefs = require(Shared.RocketDefs)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local STAKES = { 10, 25, 100 }
local TRAIL = 46
local TEAL = Color3.fromHex("#5eead4")

return function(frame: Frame, context: any)
	local localUserId = Players.LocalPlayer.UserId
	local stake = 25
	local busy = false

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll

	-- Hero.
	local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 130), LayoutOrder = 1, Parent = scroll })
	UI.eyebrow("↻  Онлайн-режим", TEAL, { Parent = hero })
	UI.label('РАКЕТКА<font color="#f6c64a">.</font>', 104, colors.text, UI.fontBlack, {
		RichText = true,
		Position = UDim2.fromOffset(0, 10),
		Size = UDim2.new(0.6, 0, 0, 112),
		Parent = hero,
	})
	UI.label("Обери внесок до старту. Зафіксуй множник під час польоту, щоб отримати PC.", 12, colors.muted, UI.font, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(330, 36),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Parent = hero,
	})

	local row = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 470), LayoutOrder = 2, Parent = scroll })

	-- Space board.
	local board = new("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.new(1, -366, 1, 0),
		ClipsDescendants = true,
		Parent = row,
	}, {
		UI.corner(16),
		UI.stroke(colors.border),
		new("UIGradient", {
			Rotation = 70,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("#04070c")),
				ColorSequenceKeypoint.new(0.62, Color3.fromHex("#060b12")),
				ColorSequenceKeypoint.new(0.86, Color3.fromHex("#0d2f33")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("#1c6b67")),
			}),
		}),
	})
	-- Planet horizon glow.
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0a1d22"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.75, 0, 0.62, 0),
		Size = UDim2.fromOffset(1100, 1100),
		Parent = board,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.stroke(TEAL, 3, 0.35) })
	-- Stars.
	local starRng = Random.new(7)
	for _ = 1, 60 do
		new("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = starRng:NextNumber(0.3, 0.8),
			BorderSizePixel = 0,
			Position = UDim2.fromScale(starRng:NextNumber(), starRng:NextNumber() * 0.6),
			Size = UDim2.fromOffset(2, 2),
			Parent = board,
		})
	end
	local chip = UI.badge("Приймаємо внески", colors.text, { Position = UDim2.fromOffset(16, 16), Parent = board })
	local subLabel = UI.label("ДО СТАРТУ", 11, colors.text, UI.fontBold, { Position = UDim2.fromOffset(18, 52), Size = UDim2.fromOffset(300, 14), Parent = board })
	local bigLabel = UI.label("10.0", 76, TEAL, UI.fontBlack, {
		Position = UDim2.fromOffset(16, 64),
		Size = UDim2.new(1, -32, 0, 84),
		ZIndex = 3,
		Parent = board,
	})
	local sky = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 150), Size = UDim2.new(1, -60, 1, -200), Parent = board })
	local dots: { Frame } = {}
	for index = 1, TRAIL do
		dots[index] = new("Frame", {
			BackgroundColor3 = colors.amber,
			BackgroundTransparency = 0.2 + index / TRAIL * 0.6,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(6, 6),
			Visible = false,
			Parent = sky,
		}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	end
	local rocket = UI.label("🚀", 44, colors.text, UI.fontBold, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(56, 56),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = sky,
	})
	UI.label("Траєкторія польоту", 10, colors.text, UI.fontBold, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -14), Size = UDim2.fromOffset(200, 12), Parent = board })
	local clockLabel = UI.label("", 10, colors.text, UI.fontBold, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -14),
		Size = UDim2.fromOffset(120, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = board,
	})

	-- "Пульт запуску".
	local side = new("Frame", {
		BackgroundColor3 = colors.panel,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 350, 1, 0),
		Parent = row,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(16), UI.list(Enum.FillDirection.Vertical, 10) })
	UI.label("Пульт запуску", 16, colors.text, UI.fontBold, { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), Parent = side })
	local balanceBox = new("Frame", { BackgroundColor3 = Color3.fromHex("#0b111a"), Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 2, Parent = side }, {
		UI.corner(10),
		UI.stroke(colors.border),
		UI.padding(8, 12),
		UI.label("Ігровий баланс", 10, colors.muted, UI.font),
	})
	local balanceText = UI.label("—", 18, colors.amber, UI.fontBlack, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 22), Parent = balanceBox })
	UI.label("Внесок", 10, colors.muted, UI.font, { LayoutOrder = 3, Parent = side })
	local stakeBox = UI.textbox("Ціла кількість PC", { Text = tostring(stake), TextSize = 18, FontFace = UI.fontBlack, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 4, Parent = side })
	UI.label("PC", 11, colors.amber, UI.fontBold, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(30, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = stakeBox,
	})
	local quick = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = 5, Parent = side }, {
		new("UIGridLayout", { CellSize = UDim2.new(0.25, -6, 1, 0), CellPadding = UDim2.fromOffset(8, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for index, value in STAKES do
		UI.ghostButton(tostring(value), function()
			stake = value
			stakeBox.Text = tostring(value)
		end, { TextSize = 12, LayoutOrder = index, Parent = quick })
	end
	UI.ghostButton("Усе", function()
		stake = math.max(1, math.floor(if State.profile then State.profile.balance else 1))
		stakeBox.Text = tostring(stake)
	end, { TextSize = 12, LayoutOrder = 10, Parent = quick })
	stakeBox.FocusLost:Connect(function()
		stake = math.max(1, math.floor(tonumber(stakeBox.Text) or stake))
		stakeBox.Text = tostring(stake)
	end)
	local payoutBox = new("Frame", { BackgroundColor3 = Color3.fromHex("#0b111a"), Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 6, Parent = side }, {
		UI.corner(10),
		UI.stroke(colors.border),
		UI.padding(0, 12),
		UI.label("Виплата", 11, colors.muted, UI.fontBold, { Size = UDim2.fromScale(0.5, 1) }),
	})
	local payoutText = UI.label("—", 13, TEAL, UI.fontBold, {
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(0.5, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = payoutBox,
	})
	local actionButton = UI.button("Зробити внесок", colors.amber, function() end, { Size = UDim2.new(1, 0, 0, 52), TextSize = 14, LayoutOrder = 7, Parent = side })
	UI.label("Можна внести будь-яку цілу суму PC в межах балансу.", 10, colors.dim, UI.font, { LayoutOrder = 8, Parent = side })

	-- Recent flights + participants.
	local historyPanel = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, -6, 0, 60), LayoutOrder = 3, Parent = scroll }, {
		UI.corner(14),
		UI.stroke(colors.border),
		UI.padding(0, 18),
	})
	UI.label("Останні польоти", 16, colors.text, UI.fontBold, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(170, 20), Parent = historyPanel })
	local historyRow = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 180, 0.5, 0),
		Size = UDim2.new(1, -180, 0, 26),
		Parent = historyPanel,
	}, { UI.list(Enum.FillDirection.Horizontal, 6) })
	local playersPanel = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = scroll }, {
		UI.corner(14),
		UI.stroke(colors.border),
		UI.padding(16, 18),
		UI.list(Enum.FillDirection.Vertical, 8),
	})
	local playersTitle = UI.label("Учасники раунду", 16, colors.text, UI.fontBold, { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 22), Parent = playersPanel })
	local playersList = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = playersPanel }, {
		new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -8, 0, 40), CellPadding = UDim2.fromOffset(12, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local function myseat(view: any): any
		for _, seat in view.players do
			if seat.userId == localUserId then
				return seat
			end
		end
		return nil
	end

	local function act()
		local view = State.rocket
		if busy or not view then
			return
		end
		local seat = myseat(view)
		busy = true
		local result
		if view.phase == "open" and not seat then
			result = State.call("rocketJoin", { roundId = view.id, stake = stake })
		elseif view.phase == "flying" and seat and not seat.payout then
			result = State.call("rocketCash", { roundId = view.id })
			if result.ok then
				context.toast(`Зафіксовано {RocketDefs.format(result.multiplier)} · +{Economy.formatPc(result.payout)}`, "success")
			end
		end
		busy = false
		if result and not result.ok then
			context.toast(result.error or "Не вдалося.", "error")
		end
	end
	actionButton.Activated:Connect(act)

	local function renderLists(view: any)
		UI.clear(playersList)
		playersTitle.Text = `Учасники раунду · {#view.players} / {view.capacity or RocketDefs.MAX_PLAYERS}`
		if #view.players == 0 then
			UI.label("Поки немає внесків.", 12, colors.muted, UI.font, { Parent = playersList })
		end
		for index, seat in view.players do
			local status = if seat.status == "cashed" then `{RocketDefs.format(seat.multiplier)} · +{Economy.formatPc(seat.payout)}`
				elseif seat.status == "lost" then "Внесок втрачено"
				elseif view.phase == "flying" then "У польоті"
				else "Очікує старту"
			new("Frame", { BackgroundColor3 = colors.panel2, LayoutOrder = index, Parent = playersList }, {
				UI.corner(8),
				UI.stroke(if seat.userId == localUserId then colors.amber else colors.border, 1, 0.4),
				UI.padding(4, 10),
				UI.label(`{seat.name} · {Economy.formatPc(seat.stake)}`, 12, colors.text, UI.fontBold, { Size = UDim2.new(0.55, 0, 1, 0) }),
				UI.label(status, 11, if seat.status == "cashed" then colors.green elseif seat.status == "lost" then colors.red else colors.muted, UI.fontBold, {
					Position = UDim2.fromScale(0.55, 0),
					Size = UDim2.new(0.45, 0, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
		end
		UI.clear(historyRow)
		if #view.history == 0 then
			UI.label("Ще не було польотів.", 11, colors.dim, UI.font, { Parent = historyRow })
		end
		for index, entry in view.history do
			UI.badge(RocketDefs.format(entry.multiplier), if entry.multiplier >= 200 then TEAL else colors.red, { LayoutOrder = index, Parent = historyRow })
		end
	end

	State.rocketChanged:Connect(function(view)
		renderLists(view)
	end)

	-- Per-frame drawing.
	RunService.RenderStepped:Connect(function()
		if not frame.Visible then
			return
		end
		local profile = State.profile
		balanceText.Text = if profile then Economy.formatPc(profile.balance) else "—"
		local view = State.rocket
		if not view then
			return
		end
		local at = workspace:GetServerTimeNow()
		local seat = myseat(view)
		local phase = view.phase
		if phase == "open" and at >= view.startAt then
			phase = "flying"
		end
		local seconds = math.max(0, at - view.startAt)
		local multiplier = if phase == "flying" then RocketDefs.multiplier(seconds) elseif phase == "ended" then view.crash or 100 else 100

		-- Curve: x follows time, y follows the multiplier on a log scale.
		local width, height = sky.AbsoluteSize.X / UI.scale, sky.AbsoluteSize.Y / UI.scale
		local span = math.max(8, seconds * 1.15)
		local top = math.log(math.max(2, RocketDefs.multiplier(span) / 100))
		local function point(t: number): (number, number)
			local m = RocketDefs.multiplier(t)
			return t / span * width, height - math.clamp(math.log(m / 100) / top, 0, 1) * height
		end
		local flying = phase ~= "open"
		for index, dot in dots do
			local t = seconds * (1 - (index - 1) / TRAIL)
			local x, y = point(t)
			dot.Visible = flying and t > 0
			dot.Position = UDim2.fromOffset(x, y)
			dot.BackgroundColor3 = if phase == "ended" then colors.red else colors.amber
		end
		local rx, ry = point(seconds)
		rocket.Position = UDim2.fromOffset(if flying then rx else 20, if flying then ry else height - 10)
		rocket.Text = if phase == "ended" then "💥" else "🚀"
		clockLabel.Text = if phase == "flying" then string.format("%.1f с", seconds) else ""

		if phase == "open" then
			chip.Text = "ПРИЙМАЄМО ВНЕСКИ"
			subLabel.Text = "ДО СТАРТУ"
			bigLabel.Text = string.format("%04.1f", math.max(0, view.startAt - at))
			bigLabel.TextColor3 = TEAL
		elseif phase == "flying" then
			chip.Text = "РАКЕТА В ПОЛЬОТІ"
			subLabel.Text = "МНОЖНИК ПОЛЬОТУ"
			bigLabel.Text = RocketDefs.format(multiplier)
			bigLabel.TextColor3 = colors.gold
		else
			chip.Text = "ПОЛІТ ЗАВЕРШЕНО"
			subLabel.Text = if view.nextAt then string.format("НАСТУПНИЙ РАУНД ЧЕРЕЗ %.1f С", math.max(0, view.nextAt - at)) else ""
			bigLabel.Text = RocketDefs.format(multiplier)
			bigLabel.TextColor3 = colors.red
		end

		if phase == "open" then
			if seat then
				actionButton.Text = "Внесок прийнято"
				actionButton.BackgroundColor3 = colors.panel2
			else
				local balance = if profile then profile.balance else 0
				actionButton.Text = if balance < stake then "Недостатньо PC" else "Зробити внесок"
				actionButton.BackgroundColor3 = if balance < stake then colors.panel2 else colors.amber
			end
			payoutText.Text = if seat then `внесок {Economy.formatPc(seat.stake)}` else "—"
		elseif phase == "flying" and seat and not seat.payout then
			local payout = Economy.roundPc(seat.stake * multiplier / 100)
			actionButton.Text = `Зафіксувати · {Economy.formatPc(payout)}`
			actionButton.BackgroundColor3 = colors.green
			payoutText.Text = `Поточна виплата {Economy.formatPc(payout)}`
		elseif seat and seat.payout then
			actionButton.Text = "Зафіксовано"
			actionButton.BackgroundColor3 = colors.panel2
			payoutText.Text = `{Economy.formatPc(seat.payout)} ({RocketDefs.format(seat.multiplier)})`
		else
			actionButton.Text = "Чекай на наступний раунд"
			actionButton.BackgroundColor3 = colors.panel2
			payoutText.Text = if seat and phase == "ended" then "Внесок втрачено" else "—"
		end
		actionButton.TextColor3 = if actionButton.BackgroundColor3 == colors.panel2 then colors.muted else colors.goldText
	end)

	return function()
		if not State.rocket then
			task.spawn(function()
				local result = State.call("rocketState")
				if result.ok then
					State.rocket = result.round
					renderLists(result.round)
				end
			end)
		else
			renderLists(State.rocket)
		end
	end
end
