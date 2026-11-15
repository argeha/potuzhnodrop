--!strict
-- Events: the Signal campaign, Target Arena and ICEWIRE. Arena targets and
-- route sequences come from the server, which also counts every point.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EventDefs = require(Shared.EventDefs)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)

local new = UI.new
local colors = UI.colors

local arenaHit = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ArenaHit") :: RemoteFunction

local ARROWS = { "↑", "→", "↓", "←" }

return function(frame: Frame, context: any)
	local busy = false
	local stake = EventDefs.ARENA.stakes[1]
	local render: () -> ()

	local scroll = UI.scroll({ Parent = frame })
	UI.padding(16, 20).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 12).Parent = scroll

	local function call(action: string, payload: any?): { [string]: any }
		local result = State.call(action, payload)
		if result.message then
			context.toast(result.message, if result.ok then "success" else "info")
		elseif not result.ok then
			context.toast(result.error or "Не вдалося.", "error")
		end
		return result
	end

	local function panel(title: string, subtitle: string?, order: number, accent: Color3?): Frame
		local box = new("Frame", {
			BackgroundColor3 = colors.panel,
			Size = UDim2.new(1, -8, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Parent = scroll,
		}, { UI.corner(18), UI.stroke(accent or colors.border, 1, if accent then 0.55 else 0), UI.padding(22, 24), UI.list(Enum.FillDirection.Vertical, 10) })
		local eyebrow, heading = string.match(title, "^(.-) | (.+)$")
		if eyebrow then
			UI.eyebrow(eyebrow, accent, { LayoutOrder = -1, Size = UDim2.new(1, 0, 0, 12), Parent = box })
		end
		UI.label(heading or title, 40, colors.text, UI.fontBlack, { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 46), Parent = box })
		if subtitle then
			UI.label(subtitle, 12, colors.muted, UI.font, {
				LayoutOrder = 1,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 0),
				Parent = box,
			})
		end
		return box
	end

	-- Target Arena board ---------------------------------------------------------------

	local function playArena(practice: boolean)
		if busy then
			return
		end
		busy = true
		local start = call("arenaStart", { stake = stake, practice = practice })
		if not start.ok then
			busy = false
			return
		end
		local targets = start.targets :: { EventDefs.ArenaTarget }
		local sessionId = start.sessionId
		local panelFrame, close = UI.overlay(context.gui, Vector2.new(1100, 720))
		local hud = UI.label("", 18, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(22, 16), Size = UDim2.new(1, -44, 0, 24), Parent = panelFrame })
		local callout = UI.label("СКАНУВАННЯ ЛІНІЇ...", 13, colors.cyan, UI.fontBold, { Position = UDim2.fromOffset(22, 44), Size = UDim2.new(1, -44, 0, 18), Parent = panelFrame })
		local board = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#0f1a24"),
			Position = UDim2.fromOffset(22, 70),
			Size = UDim2.new(1, -44, 1, -130),
			ClipsDescendants = true,
			Parent = panelFrame,
		}, { UI.corner(12), UI.stroke(colors.border) })
		for index, depth in EventDefs.ARENA_DEPTHS do
			UI.label(`{depth.label} · +{depth.points}`, 11, colors.muted, UI.fontBold, {
				Position = UDim2.new((depth.minX + depth.maxX) / 2 - 0.1, 0, 0, 8),
				Size = UDim2.new(0.2, 0, 0, 14),
				TextXAlignment = Enum.TextXAlignment.Center,
				LayoutOrder = index,
				Parent = board,
			})
		end
		local payoutsText = {}
		for _, tier in EventDefs.ARENA_PAYOUTS do
			table.insert(payoutsText, `{tier.minimumScore}+ → {math.round(tier.multiplier * 100)}%`)
		end
		UI.label(table.concat(payoutsText, " · ") .. "  ·  Обманка скидає стрік. Влучання додають час (до +5 с).", 11, colors.muted, UI.font, {
			Position = UDim2.new(0, 22, 1, -50),
			Size = UDim2.new(1, -44, 0, 30),
			TextWrapped = true,
			Parent = panelFrame,
		})

		local score, hits, streak = 0, 0, 0
		local deadline = os.clock() + EventDefs.ARENA.duration
		local index = 0
		local current: TextButton? = nil
		local nextAt = 0
		local finished = false

		local function show(nextIndex: number)
			if current then
				current:Destroy()
				current = nil
			end
			index = nextIndex
			local target = targets[index]
			if not target then
				return
			end
			local depth = EventDefs.ARENA_DEPTHS[target.depth]
			local size = math.clamp(math.round(math.min(board.AbsoluteSize.X, board.AbsoluteSize.Y) / UI.scale * depth.scale * 0.32), 44, 150)
			local color = if target.kind == "decoy" then colors.red elseif target.kind == "elite" then colors.amber else colors.cyan
			local button = new("TextButton", {
				Text = if target.kind == "decoy" then "✕" else `+{target.points}`,
				TextSize = 18,
				FontFace = UI.fontBlack,
				TextColor3 = colors.bg,
				BackgroundColor3 = color,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(target.x, target.y),
				Size = UDim2.fromOffset(size, size),
				Parent = board,
			}, { new("UICorner", { CornerRadius = UDim.new(0.5, 0) }), UI.stroke(colors.text, 3, 0.3) })
			current = button
			callout.Text = if target.kind == "decoy" then `ХИБНИЙ СИГНАЛ · {depth.label}` else `{EventDefs.ARENA_TARGETS[target.kind].label} · {depth.label}`
			nextAt = os.clock() + depth.next
			local shown = index
			button.Activated:Connect(function()
				if finished or index ~= shown then
					return
				end
				button.Active = false
				if target.kind == "decoy" then
					callout.Text = "ХИБНИЙ СИГНАЛ · стрік скинуто"
					streak = 0
					nextAt = os.clock() + 0.25
				else
					callout.Text = `ТОЧНО · очки: +{target.points}`
					nextAt = os.clock() + 0.125
				end
				button.Visible = false
				task.spawn(function()
					local ok, totals = pcall(function()
						return arenaHit:InvokeServer(sessionId, shown)
					end)
					if ok and type(totals) == "table" then
						score, hits, streak = totals.score, totals.hits, totals.streak
						deadline = os.clock() + totals.remaining
					end
				end)
			end)
		end

		show(1)
		while os.clock() < deadline and panelFrame.Parent do
			local left = deadline - os.clock()
			local tier = EventDefs.arenaPayout(score)
			hud.Text = string.format("%.1f с · очки %d · влучань %d · стрік ×%d · %s", left, score, hits, streak,
				if start.practice then "тренування без PC" else `{tier.label} → {Economy.formatPc(start.stake * tier.multiplier)}`)
			if os.clock() >= nextAt then
				show(index + 1)
			end
			task.wait(0.03)
		end
		finished = true
		-- Let in-flight hits land before asking for the result.
		task.wait(0.3)
		local result = call("arenaFinish", { sessionId = sessionId })
		close()
		busy = false
		if result.ok then
			render()
		end
	end

	-- ICEWIRE route ---------------------------------------------------------------------

	local function playRoute()
		if busy then
			return
		end
		busy = true
		local start = call("routeStart")
		if not start.ok then
			busy = false
			return
		end
		local sequence = start.sequence :: { number }
		local panelFrame, close = UI.overlay(context.gui, Vector2.new(640, 560))
		local hud = UI.label("", 18, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(22, 16), Size = UDim2.new(1, -44, 0, 24), Parent = panelFrame })
		local hint = UI.label("Запам’ятай траєкторію…", 14, colors.cyan, UI.fontBold, {
			Position = UDim2.fromOffset(22, 46),
			Size = UDim2.new(1, -44, 0, 20),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = panelFrame,
		})
		local grid = new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 90),
			Size = UDim2.fromOffset(330, 330),
			Parent = panelFrame,
		}, { UI.grid(Vector2.new(160, 160), 10) })
		local presses = {}
		local length, position, score = 1, 0, 0
		local revealing = true
		local nodes: { TextButton } = {}

		local function light(node: number, on: boolean)
			nodes[node].BackgroundColor3 = if on then colors.amber else colors.panel2
		end

		local function reveal()
			revealing = true
			hint.Text = "Запам’ятай траєкторію…"
			task.spawn(function()
				for step = 1, length do
					task.wait(0.21)
					light(sequence[step], true)
					task.wait(0.21)
					light(sequence[step], false)
				end
				revealing = false
				hint.Text = "Проведи сигнал крізь заметіль."
			end)
		end

		for node = 1, 4 do
			local button = UI.ghostButton(ARROWS[node], function()
				if revealing then
					return
				end
				table.insert(presses, node)
				if node == sequence[position + 1] then
					position += 1
					light(node, true)
					task.delay(0.12, function()
						light(node, false)
					end)
					if position >= length then
						score += length
						length += 1
						position = 0
						reveal()
					end
				else
					score = math.max(0, score - 1)
					nodes[node].BackgroundColor3 = colors.red
					task.delay(0.2, function()
						light(node, false)
					end)
				end
			end, { TextSize = 48, LayoutOrder = node, Parent = grid })
			nodes[node] = button
		end

		reveal()
		local deadline = os.clock() + (start.seconds or 20)
		while os.clock() < deadline and panelFrame.Parent do
			hud.Text = string.format("БУРЯ %.1f · СИГНАЛИ %d", deadline - os.clock(), score)
			task.wait(0.05)
		end
		close()
		call("routeFinish", { routeId = start.routeId, presses = presses })
		busy = false
	end

	-- Rendering ------------------------------------------------------------------------

	render = function()
		if not frame.Visible or not State.profile then
			return
		end
		local events = State.profile.events
		if not events then
			return
		end
		UI.clear(scroll)
		local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 92), LayoutOrder = 0, Parent = scroll })
		UI.eyebrow("Події та сезони", colors.amber, { Size = UDim2.new(0.6, 0, 0, 12), Parent = hero })
		UI.label('ІВЕНТИ<font color="#f6c64a">.</font>', 60, colors.text, UI.fontBlack, {
			RichText = true,
			Position = UDim2.fromOffset(0, 14),
			Size = UDim2.new(0.6, 0, 0, 64),
			Parent = hero,
		})
		UI.label("Сигнал, Елітний тир і сезонні експедиції. Нагороди — лише косметика та ігрові PC.", 12, colors.muted, UI.font, {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.new(0.4, 0, 0, 34),
			TextXAlignment = Enum.TextXAlignment.Right,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Parent = hero,
		})

		-- Signal.
		local signal = events.signal
		local completed = 0
		for _, done in signal.nodes do
			if done then
				completed += 1
			end
		end
		local signalPanel = panel(`Постійна кампанія · лише косметика | Сезон: Сигнал  {completed}/{#EventDefs.SIGNAL_NODES}`,
			"Постійна кампанія з косметичними нагородами: вони не впливають на баланс чи шанси.", 1, colors.violet)
		local nodeGrid = new("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Parent = signalPanel,
		}, {
			new("UIGridLayout", {
				CellSize = UDim2.new(1 / 3, -10, 0, 96),
				CellPadding = UDim2.fromOffset(14, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		})
		local nextNode = 0
		for index in EventDefs.SIGNAL_NODES do
			if not signal.nodes[index] and nextNode == 0 then
				nextNode = index
			end
		end
		for index, node in EventDefs.SIGNAL_NODES do
			local done = signal.nodes[index]
			local isNext = index == nextNode
			new("Frame", {
				BackgroundColor3 = if done then Color3.fromHex("#0f2620") elseif isNext then Color3.fromHex("#1d1a12") else colors.panel2,
				LayoutOrder = index,
				Parent = nodeGrid,
			}, {
				UI.corner(12),
				UI.stroke(if done then colors.green elseif isNext then colors.amber else colors.border, 1, if done or isNext then 0.4 else 0),
				UI.padding(12, 14),
				UI.label(string.format("%02d", index), 10, colors.muted, UI.fontBold, { Size = UDim2.fromOffset(30, 12) }),
				UI.label(`ВУЗОЛ {string.format("%02d", index)}`, 9, colors.muted, UI.fontBold, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 12) }),
				UI.label(node.title, 14, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 18) }),
				UI.label(node.note, 10, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 52), Size = UDim2.new(1, 0, 0, 14) }),
				UI.label(if done then "СИГНАЛ ЗАФІКСОВАНО" elseif isNext then "НАСТУПНИЙ СИГНАЛ" else "ОЧІКУЄ МАРШРУТУ", 9,
					if done then colors.green elseif isNext then colors.amber else colors.dim, UI.fontBold, { Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 12) }),
			})
		end
		local rewardRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 20, Parent = signalPanel }, {
			UI.list(Enum.FillDirection.Horizontal, 8),
		})
		for index, reward in EventDefs.SIGNAL_REWARDS do
			local claimed = table.find(signal.claimed, reward.step) ~= nil
			local ready = completed >= reward.step and not claimed
			UI.button(if claimed then `✓ {reward.title}` else `{reward.step} вузли: {reward.title}`, if ready then colors.violet else colors.panel2, function()
				if ready then
					call("signalClaim", { step = reward.step })
				end
			end, { Size = UDim2.fromOffset(250, 38), TextSize = 12, LayoutOrder = index, Parent = rewardRow }).TextColor3 = if ready then colors.bg else colors.muted
		end

		-- Target Arena.
		local arena = events.arena
		local used = if arena.dailyDate == events.arenaToday then arena.dailyRounds else 0
		local arenaPanel = panel("Zero-Sight · основний полігон | ЕЛІТНИЙ ТИР",
			`15 секунд, три лінії: ближня +1, середня +2, дальня +3; еліта ще +1, обманка скидає стрік. Спроб сьогодні: {used} / {EventDefs.ARENA.dailyLimit}. Найкращий рахунок: {arena.bestScore}.`,
			2, colors.cyan)
		local payoutRow = {}
		for _, tier in EventDefs.ARENA_PAYOUTS do
			table.insert(payoutRow, `{tier.minimumScore}+ очок → {math.round(tier.multiplier * 100)}%`)
		end
		UI.label(table.concat(payoutRow, " · "), 12, colors.text, UI.fontBold, {
			LayoutOrder = 2,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			Parent = arenaPanel,
		})
		local stakeRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 3, Parent = arenaPanel }, {
			UI.list(Enum.FillDirection.Horizontal, 8),
		})
		for index, value in EventDefs.ARENA.stakes do
			local button = UI.ghostButton(Economy.formatPc(value), function()
				stake = value
				render()
			end, { Size = UDim2.fromOffset(120, 38), TextSize = 13, LayoutOrder = index, Parent = stakeRow })
			button.BackgroundColor3 = if value == stake then colors.amber else colors.panel2
			button.TextColor3 = if value == stake then colors.bg else colors.text
		end
		UI.button(`Почати · {Economy.formatPc(stake)}`, colors.amber, function()
			task.spawn(playArena, false)
		end, { Size = UDim2.fromOffset(200, 38), TextSize = 13, LayoutOrder = 10, Parent = stakeRow })
		UI.ghostButton("Тренування без PC", function()
			task.spawn(playArena, true)
		end, { Size = UDim2.fromOffset(180, 38), TextSize = 13, LayoutOrder = 11, Parent = stakeRow })
		UI.label(`Усього спроб: {arena.rounds} · витрачено {Economy.formatPc(arena.totalSpent)} · повернуто {Economy.formatPc(arena.totalPayout)}`, 12, colors.muted, UI.font, {
			LayoutOrder = 4,
			Parent = arenaPanel,
		})

		-- ICEWIRE.
		local winterStatus = events.winterStatus
		local winter = events.winter
		if winterStatus.active then
			local reactor = events.reactor or { charge = 0, max = EventDefs.WINTER.reactorMax, recent = {}, complete = false }
			local runs = if winter.routeDate == winterStatus.date then winter.routeRuns else 0
			local icePanel = panel("Сезонний івент | " .. EventDefs.WINTER.title, "12 грудня 2026 — 17 січня 2027 · Київ. Заряджай Ядро полярного сяйва разом з усіма гравцями.", 3, Color3.fromHex("#67e8f9"))
			UI.label(`СПІЛЬНИЙ РЕАКТОР: {reactor.charge} / {reactor.max} енергії{if reactor.complete then " · AURORA ONLINE" else ""}`, 14, colors.cyan, UI.fontBlack, {
				LayoutOrder = 2,
				Parent = icePanel,
			})
			local track = new("Frame", { BackgroundColor3 = colors.bg, Size = UDim2.new(1, 0, 0, 10), LayoutOrder = 3, Parent = icePanel }, { UI.corner(5) })
			new("Frame", { BackgroundColor3 = colors.cyan, Size = UDim2.fromScale(math.clamp(reactor.charge / reactor.max, 0, 1), 1), Parent = track }, { UI.corner(5) })
			local recent = {}
			for _, entry in reactor.recent do
				table.insert(recent, `{entry.name} +{entry.energy}`)
			end
			UI.label(if #recent > 0 then "Свіжі сигнали: " .. table.concat(recent, " · ") else "Станція чекає на перший сигнал.", 12, colors.muted, UI.font, { LayoutOrder = 4, Parent = icePanel })
			local caps = EventDefs.WINTER.dailyCaps
			UI.label(`Frost Shards: {winter.shards} · сьогодні: кейси {winter.dailySources.case or 0}/{caps.case}, дуелі {winter.dailySources.battle or 0}/{caps.battle}, тир 13+ {winter.dailySources.arena or 0}/{caps.arena}`,
				13, colors.text, UI.fontBold, { LayoutOrder = 5, Parent = icePanel })
			local canRoute = runs < EventDefs.WINTER.routeRuns and not reactor.complete
			UI.button(if reactor.complete then "Ядро заряджено до завтра" elseif canRoute then `Провести сигнал · {runs}/{EventDefs.WINTER.routeRuns}` else "Маршрути на сьогодні завершено",
				if canRoute then colors.amber else colors.panel2, function()
					if canRoute then
						task.spawn(playRoute)
					end
				end, { Size = UDim2.fromOffset(320, 40), TextSize = 13, LayoutOrder = 6, Parent = icePanel })
			UI.label(`Кращий маршрут: {winter.bestRoute} сигналів. 12+ — титул «Провідник сяйва», 13 уламків — «Той, хто пережив заметіль», 24 — рамка Aurora.`, 12, colors.muted, UI.font, {
				LayoutOrder = 7,
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.new(1, 0, 0, 0),
				Parent = icePanel,
			})
		else
			panel("Сезонний івент | " .. EventDefs.WINTER.title,
				if winterStatus.upcoming then "Зимова експедиція стартує 12 грудня 2026 (Київ) і триватиме до 17 січня 2027: Frost Shards, маршрути крізь заметіль і спільний реактор."
					else "Зимова експедиція 2026/27 завершилась. Отримані титули й рамки лишаються у профілі.",
				3, Color3.fromHex("#67e8f9"))
		end

		local halloween = events.halloweenStatus
		panel("Сезонний івент | " .. EventDefs.HALLOWEEN.title,
			if halloween.active then "Nightfall триває до 3 листопада."
				elseif halloween.upcoming then "Nightfall стартує 18 жовтня."
				else "Nightfall 2026 завершився 3 листопада. Отримані титули й рамки лишаються у профілі.",
			4, Color3.fromHex("#f97316"))
	end

	State.changed:Connect(function()
		if not busy then
			render()
		end
	end)
	return render
end
