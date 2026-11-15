--!strict
-- Royale: stake 1–10 skins; the chance to take the whole bank equals your
-- share of its value. Live rooms (2–8 players on this server) or a quick
-- round against three bots. The share tape stops on the winner the server
-- already drew.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = require(script.Parent.Parent.UI)
local State = require(script.Parent.Parent.State)
local ResultView = require(script.Parent.Parent.ResultView)

local new = UI.new
local colors = UI.colors

local TAPE_REPEAT = 640
local TAPE_COPIES = 12
local TAPE_TARGET_COPY = 9

type Stake = State.RoyaleStake
type Participant = { name: string, stakes: { Stake }, total: number, isYou: boolean }

return function(frame: Frame, context: any)
	local localUserId = Players.LocalPlayer.UserId
	local mode = "live"
	local selected: { string } = {}
	local capacity = 3
	local bots: { { name: string, stakes: { Stake }, total: number } } = {}
	local botsToken = 0
	local spinning = false
	local spunRooms: { [string]: boolean } = {}
	local viewRoomId: string? = nil

	local render: () -> ()

	-- Page in the web layout: hero, mode bar, rooms bar, then three columns
	-- "Арсенал раунду" · wheel · "Коло претендентів".
	local root = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = root
	UI.list(Enum.FillDirection.Vertical, 14).Parent = root

	local hero = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, -6, 0, 96), LayoutOrder = 1, Parent = root }, {
		UI.corner(16),
		UI.stroke(colors.border),
		UI.padding(18, 26),
	})
	UI.eyebrow("Спільний раунд · синхронно", colors.cyan, { Parent = hero })
	UI.label("BATTLE ROYALE", 44, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(0.55, 0, 0, 48), Parent = hero })
	UI.label("Збери спільну добірку з гравцями сервера або запусти миттєвий раунд із ботами. Відлік і результат синхронізує сервер.", 12, colors.muted, UI.font, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0.42, 0, 0, 40),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Parent = hero,
	})

	-- Mode bar.
	local tabs = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, -6, 0, 66), LayoutOrder = 2, Parent = root }, {
		UI.corner(14),
		UI.stroke(colors.border),
		UI.padding(8),
	})
	local modeButtons: { [string]: TextButton } = {}
	for index, entry in {
		{ id = "live", label = "Кімнати гравців", note = "2–8 місць · старт після заповнення · без ботів", icon = "👥" },
		{ id = "bots", label = "Швидкий VS ботів", note = "Збалансований раунд без очікування", icon = "🤖" },
	} do
		local button = new("TextButton", {
			Text = "",
			BackgroundColor3 = Color3.fromHex("#16233a"),
			BackgroundTransparency = 1,
			Position = UDim2.new((index - 1) * 0.36, (index - 1) * 8, 0, 0),
			Size = UDim2.new(0.36, 0, 1, 0),
			Parent = tabs,
		}, { UI.corner(10), UI.stroke(Color3.fromHex("#4f6ea8"), 1, 1), UI.padding(6, 10) })
		new("Frame", { BackgroundColor3 = Color3.fromHex("#1d2a40"), Size = UDim2.fromOffset(34, 34), Parent = button }, {
			UI.corner(9),
			UI.label(entry.icon, 16, colors.text, UI.font, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
		})
		UI.label(entry.label, 12, colors.text, UI.fontBold, { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -44, 0, 16), Parent = button })
		UI.label(entry.note, 9, colors.dim, UI.font, { Position = UDim2.fromOffset(44, 18), Size = UDim2.new(1, -44, 0, 12), Parent = button })
		button.Activated:Connect(function()
			if spinning then
				return
			end
			mode = entry.id
			render()
		end)
		modeButtons[entry.id] = button
	end
	local phaseText = UI.label("● ЗБІР УЧАСНИКІВ", 10, colors.green, UI.fontBold, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(200, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = tabs,
	})

	-- Rooms bar (live mode).
	local roomsPanel = new("Frame", { BackgroundColor3 = colors.panel, Size = UDim2.new(1, -6, 0, 186), LayoutOrder = 3, Parent = root }, {
		UI.corner(14),
		UI.stroke(colors.border),
		UI.padding(16, 20),
	})
	local roomsTitle = UI.label("", 22, colors.text, UI.fontBold, { Size = UDim2.new(0.5, 0, 0, 26), Parent = roomsPanel })
	UI.label("Обери кімнату або створи свою. Відлік почнеться, коли зайняті всі місця.", 11, colors.muted, UI.font, {
		Position = UDim2.fromOffset(0, 28),
		Size = UDim2.new(0.5, 0, 0, 14),
		Parent = roomsPanel,
	})
	local capacityRow = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -196, 0, 0),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = roomsPanel,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	UI.label("Місць у твоїй кімнаті", 10, colors.muted, UI.font, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 40),
		LayoutOrder = 0,
		Parent = capacityRow,
	})
	local capacityButtons: { [number]: TextButton } = {}
	for players = Config.ROYALE_MIN_PLAYERS, Config.ROYALE_MAX_PLAYERS do
		capacityButtons[players] = UI.ghostButton(tostring(players), function()
			capacity = players
			render()
		end, { Size = UDim2.fromOffset(30, 34), TextSize = 12, LayoutOrder = players, Parent = capacityRow })
	end
	local createButton = UI.button("", colors.amber, function() end, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(186, 40),
		TextSize = 12,
		Parent = roomsPanel,
	})
	local roomsScroll = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.new(1, 0, 1, -54),
		ScrollBarThickness = 4,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		Parent = roomsPanel,
	}, { UI.list(Enum.FillDirection.Horizontal, 10) })

	local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -6, 0, 600), LayoutOrder = 4, Parent = root })

	-- Stake column ------------------------------------------------------------

	local stakePanel = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(0.26, -8, 1, 0),
		Parent = body,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(16) })
	UI.eyebrow("Твій внесок", colors.cyan, { Parent = stakePanel })
	UI.label("Арсенал раунду", 20, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -90, 0, 24), Parent = stakePanel })
	local stakeTotal = UI.label("", 16, colors.amber, UI.fontBlack, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 16),
		Size = UDim2.new(0.5, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = stakePanel,
	})
	local stakeButtons = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = stakePanel,
	}, { UI.list(Enum.FillDirection.Horizontal, 6) })
	local stakeScroll = UI.scroll({ Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -100), Parent = stakePanel })
	UI.list(Enum.FillDirection.Vertical, 6).Parent = stakeScroll

	-- Arena column -------------------------------------------------------------

	local arena = new("Frame", {
		BackgroundColor3 = colors.panel,
		Position = UDim2.new(0.26, 8, 0, 0),
		Size = UDim2.new(0.46, -16, 1, 0),
		Parent = body,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(16) })
	local arenaTitle = UI.label("", 20, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -110, 0, 24), Parent = arena })
	local arenaInfo = UI.label("", 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 0, 14), Parent = arena })
	UI.eyebrow("Кімната гравців", colors.cyan, { Parent = arena })
	UI.label("СПІЛЬНИЙ ФОНД", 9, colors.dim, UI.fontBold, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(110, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = arena,
	})
	local poolText = UI.label("0 PC", 18, colors.amber, UI.fontBlack, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 14),
		Size = UDim2.fromOffset(140, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = arena,
	})

	-- Round wheel (web: circle with a gold pointer on top). Segments are
	-- coloured by each participant's share; the ring rotates to the winner.
	local WHEEL_SEGMENTS = 120
	local wheelHolder = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0b111a"),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(340, 340),
		Parent = arena,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.stroke(Color3.fromHex("#1b2433"), 2) })
	local strip = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = wheelHolder })
	local wheelSegments: { Frame } = {}
	for index = 1, WHEEL_SEGMENTS do
		local angle = math.rad((index - 0.5) / WHEEL_SEGMENTS * 360 - 90)
		wheelSegments[index] = new("Frame", {
			BackgroundColor3 = Color3.fromHex("#1d2735"),
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + math.cos(angle) * 0.44, 0.5 + math.sin(angle) * 0.44),
			Size = UDim2.fromOffset(7, 30),
			Rotation = (index - 0.5) / WHEEL_SEGMENTS * 360,
			Parent = strip,
		})
	end
	local hub = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#0f1620"),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.42, 0.42),
		ZIndex = 3,
		Parent = wheelHolder,
	}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }), UI.stroke(Color3.fromHex("#263142"), 2) })
	UI.label("ТВІЙ ШАНС", 9, colors.muted, UI.fontBold, { Position = UDim2.fromScale(0, 0.26), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Parent = hub })
	local chanceText = UI.label("0.00%", 30, colors.text, UI.fontBlack, {
		Position = UDim2.fromScale(0, 0.38),
		Size = UDim2.new(1, 0, 0, 34),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
		Parent = hub,
	})
	UI.label("додай скіни", 9, colors.amber, UI.fontBold, { Position = UDim2.fromScale(0, 0.66), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 4, Parent = hub })
	-- Gold pointer badge on top, as on the web wheel.
	new("Frame", {
		BackgroundColor3 = colors.amber,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.fromOffset(30, 30),
		ZIndex = 5,
		Parent = wheelHolder,
	}, {
		UI.corner(8),
		UI.label("▼", 14, colors.goldText, UI.fontBold, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 6 }),
	})

	-- Participants column ("Коло претендентів").
	local circlePanel = new("Frame", {
		BackgroundColor3 = colors.panel,
		Position = UDim2.new(0.72, 8, 0, 0),
		Size = UDim2.new(0.28, -8, 1, 0),
		Parent = body,
	}, { UI.corner(16), UI.stroke(colors.border), UI.padding(16) })
	UI.eyebrow("Учасники раунду", colors.cyan, { Parent = circlePanel })
	UI.label("Коло претендентів", 20, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -40, 0, 24), Parent = circlePanel })
	local circleCount = UI.label("0", 18, colors.amber, UI.fontBlack, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 16),
		Size = UDim2.fromOffset(40, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = circlePanel,
	})
	local participantsScroll = UI.scroll({ Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -50), Parent = circlePanel })
	UI.list(Enum.FillDirection.Vertical, 6).Parent = participantsScroll
	local actionRow = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 46),
		Parent = arena,
	}, { UI.list(Enum.FillDirection.Horizontal, 8) })

	-- Helpers ------------------------------------------------------------------

	local function ownedById(): { [string]: State.PublicItem }
		local map = {}
		if State.profile then
			for _, item in State.profile.inventory do
				map[item.id] = item
			end
		end
		return map
	end

	local function selectedStakes(): ({ Stake }, number)
		local owned = ownedById()
		local stakes, total = {}, 0
		local kept = {}
		for _, id in selected do
			local item = owned[id]
			if item then
				table.insert(kept, id)
				table.insert(stakes, { skin = item.skin, wear = item.wear, price = item.price })
				total += item.price
			end
		end
		selected = kept
		return stakes, Economy.roundPc(total)
	end

	local function myLiveRoom(): State.RoyaleRoom?
		for _, room in State.royaleRooms do
			if room.status ~= "settled" then
				for _, seat in room.seats do
					if seat.userId == localUserId then
						return room
					end
				end
			end
		end
		return nil
	end

	local function participantsOf(room: State.RoyaleRoom): { Participant }
		local list = {}
		for _, seat in room.seats do
			table.insert(list, { name = seat.name, stakes = seat.stakes, total = seat.total, isYou = seat.userId == localUserId })
		end
		return list
	end

	-- Colours the wheel: each participant owns a share of the circle.
	local function drawTape(participants: { Participant })
		local sum = 0
		for _, participant in participants do
			sum += math.max(1, participant.total)
		end
		local edge, owner = 0, 1
		for index, segment in wheelSegments do
			local position = (index - 0.5) / WHEEL_SEGMENTS
			if #participants == 0 or sum <= 0 then
				segment.BackgroundColor3 = Color3.fromHex("#1d2735")
				continue
			end
			while owner <= #participants and position > (edge + math.max(1, participants[owner].total)) / sum do
				edge += math.max(1, participants[owner].total)
				owner += 1
			end
			local color = Config.ROYALE_COLORS[(math.min(owner, #participants) - 1) % #Config.ROYALE_COLORS + 1]
			segment.BackgroundColor3 = color
		end
	end

	local function setTapeOffset(_offset: number)
		strip.Rotation = 0
	end

	-- Spins the wheel so the winner's share stops under the top pointer.
	local function spinTo(participants: { Participant }, winnerIndex: number)
		local sum = 0
		for _, participant in participants do
			sum += math.max(1, participant.total)
		end
		local before = 0
		for index = 1, winnerIndex - 1 do
			before += math.max(1, participants[index].total)
		end
		local share = math.max(1, participants[winnerIndex].total)
		local inside = (math.random() - 0.5) * 0.6 * share
		local angle = (before + share / 2 + inside) / sum * 360
		strip.Rotation = 0
		local tween = TweenService:Create(strip, TweenInfo.new(Config.ROYALE_SPIN_SECONDS, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Rotation = -(7 * 360 + angle),
		})
		tween:Play()
		tween.Completed:Wait()
	end

	local function participantRows(participants: { Participant }, winnerIndex: number?)
		UI.clear(participantsScroll)
		local sum, pot, mine = 0, 0, 0
		for _, participant in participants do
			sum += math.max(1, participant.total)
			pot += participant.total
			if participant.isYou then
				mine = math.max(1, participant.total)
			end
		end
		circleCount.Text = tostring(#participants)
		poolText.Text = Economy.formatPc(pot)
		chanceText.Text = string.format("%.2f%%", if sum > 0 then mine / sum * 100 else 0)
		if #participants == 0 then
			UI.label("✦  Створи кімнату на 2–8 гравців або обери наявну. Без ботів.", 11, colors.muted, UI.font, {
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.new(1, 0, 0, 30),
				Parent = participantsScroll,
			})
		end
		for index, participant in participants do
			local color = Config.ROYALE_COLORS[(index - 1) % #Config.ROYALE_COLORS + 1]
			local row = new("Frame", {
				BackgroundColor3 = colors.panel2,
				Size = UDim2.new(1, -8, 0, 52),
				LayoutOrder = index,
				Parent = participantsScroll,
			}, {
				UI.corner(10),
				UI.stroke(if winnerIndex == index then colors.green else colors.border, if winnerIndex == index then 2 else 1),
				UI.padding(6, 10),
			})
			new("Frame", { BackgroundColor3 = color, Size = UDim2.new(0, 6, 1, 0), Parent = row }, { UI.corner(3) })
			local nameText = participant.name .. (if participant.isYou then " (ти)" else "") .. (if winnerIndex == index then " 👑" else "")
			UI.label(nameText, 14, if participant.isYou then colors.cyan else colors.text, UI.fontBlack, {
				Position = UDim2.fromOffset(14, 0),
				Size = UDim2.new(1, -120, 0, 18),
				Parent = row,
			})
			UI.label(`{#participant.stakes} скін(ів) · {Economy.formatPc(participant.total)}`, 12, colors.muted, UI.font, {
				Position = UDim2.fromOffset(14, 20),
				Size = UDim2.new(1, -120, 0, 16),
				Parent = row,
			})
			UI.label(string.format("%.1f%%", sum > 0 and math.max(1, participant.total) / sum * 100 or 0), 18, color, UI.fontBlack, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 6),
				Size = UDim2.fromOffset(100, 24),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			})
		end
	end

	local function showResult(participants: { Participant }, winnerIndex: number)
		local pot, count = 0, 0
		for _, participant in participants do
			pot += participant.total
			count += #participant.stakes
		end
		local winner = participants[winnerIndex]
		local yourStake = 0
		for _, participant in participants do
			if participant.isYou then
				yourStake = participant.total
			end
		end
		ResultView.show(context.gui, {
			eyebrow = "ROYALE",
			title = if winner.isYou then "РАУНД ЗАВЕРШЕНО! 👑" else "РАУНД ЗАВЕРШЕНО",
			text = if winner.isYou
				then `Ти забираєш {Economy.formatPc(pot)} · {count} віртуальних скінів.`
				else `{winner.name} завершує раунд із добіркою {Economy.formatPc(pot)}. Наступний раунд може бути твоїм.`,
			accent = if winner.isYou then colors.green else colors.red,
			metrics = {
				{ label = "ТВІЙ ВНЕСОК", value = Economy.formatPc(yourStake) },
				{ label = "ШАНС", value = string.format("%.1f%%", if pot > 0 then yourStake / pot * 100 else 0) },
				{ label = "БАНК", value = Economy.formatPc(pot) },
				{ label = "XP", value = if winner.isYou then `+{Config.XP_ROYALE_WIN}` else `+{Config.XP_ROYALE_LOSS}` },
			},
			actions = { { label = "Закрити", onClick = function(close)
				close()
			end } },
		})
	end

	-- Stake picker -------------------------------------------------------------

	local function openPicker()
		if spinning or (mode == "live" and myLiveRoom()) then
			return
		end
		local profile = State.profile
		if not profile or #profile.inventory == 0 then
			context.toast("У сховищі немає доступних скінів.", "error")
			return
		end
		local remaining = Config.ROYALE_MAX_SKINS - #selected
		if remaining <= 0 then
			context.toast(`Максимум {Config.ROYALE_MAX_SKINS} скінів для цього режиму`, "error")
			return
		end
		local panel, close = UI.overlay(context.gui, Vector2.new(980, 720))
		UI.closeButton(panel, close)
		local inner = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = panel }, { UI.padding(22) })
		local title = UI.label("", 20, colors.text, UI.fontBlack, { Size = UDim2.new(1, -60, 0, 26), Parent = inner })
		local confirm = UI.button("", colors.amber, function() end, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -60, 0, 36),
			Size = UDim2.fromOffset(220, 36),
			Parent = inner,
		})
		local scroll = UI.scroll({ Position = UDim2.fromOffset(0, 84), Size = UDim2.new(1, 0, 1, -84), Parent = inner })
		UI.grid(Vector2.new(170, 132), 10).Parent = scroll
		local picked: { string } = {}
		local cards: { [string]: GuiObject } = {}
		local function refresh()
			title.Text = `Вибрано {#picked} із {remaining}`
			confirm.Text = if #picked > 0 then `Додати {#picked}` else "Обери скіни"
			for id, card in cards do
				UI.setSelected(card, table.find(picked, id) ~= nil)
			end
		end
		local items = table.clone(profile.inventory)
		table.sort(items, function(a, b)
			return if a.price == b.price then a.at > b.at else a.price > b.price
		end)
		local shown = 0
		for _, item in items do
			if table.find(selected, item.id) or item.price <= 0 or item.bound then
				continue
			end
			shown += 1
			if shown > 200 then
				break
			end
			local skin = Catalog.byId[item.skin]
			if not skin then
				continue
			end
			local card = UI.itemCard({
				skin = skin,
				wear = item.wear,
				price = item.price,
				size = UDim2.fromOffset(170, 132),
				onClick = function()
					local index = table.find(picked, item.id)
					if index then
						table.remove(picked, index)
					elseif #picked < remaining then
						table.insert(picked, item.id)
					else
						context.toast(`Можна додати ще {remaining} скін(ів) у цей раунд.`, "error")
					end
					refresh()
				end,
			})
			card.LayoutOrder = shown
			card.Parent = scroll
			cards[item.id] = card
		end
		confirm.Activated:Connect(function()
			if #picked == 0 then
				return
			end
			for _, id in picked do
				table.insert(selected, id)
			end
			close()
			render()
		end)
		refresh()
	end

	local addButton = UI.button("+  Додати скіни", Color3.fromHex("#1c170c"), openPicker, { Size = UDim2.new(1, -96, 1, 0), TextSize = 12, TextColor3 = colors.amber, LayoutOrder = 1, Parent = stakeButtons })
	UI.stroke(colors.amber, 1, 0.45).Parent = addButton
	UI.ghostButton("Очистити", function()
		if not spinning and not (mode == "live" and myLiveRoom()) then
			selected = {}
			render()
		end
	end, { Size = UDim2.new(0, 90, 1, 0), TextSize = 12, LayoutOrder = 2, Parent = stakeButtons })

	-- Bots ---------------------------------------------------------------------

	local function refreshBots()
		botsToken += 1
		local token = botsToken
		bots = {}
		if #selected == 0 then
			render()
			return
		end
		task.spawn(function()
			local result = State.call("royaleBotsPreview", { ids = table.clone(selected) })
			if token ~= botsToken then
				return
			end
			if result.ok then
				bots = result.bots
			else
				context.toast(result.error or "Не вдалося підібрати суперників.", "error")
			end
			render()
		end)
	end

	local function startBots()
		if spinning or #selected == 0 or #bots == 0 then
			return
		end
		spinning = true
		local result = State.call("royaleBotsStart", { ids = table.clone(selected) })
		if not result.ok then
			spinning = false
			context.toast(result.error or "Раунд не почався.", "error")
			refreshBots()
			return
		end
		selected = {}
		bots = {}
		local participants = result.participants :: { Participant }
		drawTape(participants)
		participantRows(participants, nil)
		local endsAt = os.clock() + Config.ROYALE_COUNTDOWN
		while os.clock() < endsAt do
			arenaTitle.Text = `Старт через {math.ceil(endsAt - os.clock())}`
			task.wait(0.1)
		end
		arenaTitle.Text = "Обертання…"
		spinTo(participants, result.winnerIndex)
		participantRows(participants, result.winnerIndex)
		spinning = false
		showResult(participants, result.winnerIndex)
		render()
	end

	-- Live -----------------------------------------------------------------------

	local function joinRoom(room: State.RoyaleRoom)
		if spinning or #selected == 0 then
			context.toast("Додай хоча б один скін до раунду.", "error")
			return
		end
		local result = State.call("royaleJoin", { roomId = room.id, ids = table.clone(selected) })
		if result.ok then
			selected = {}
			viewRoomId = room.id
		else
			context.toast(result.error or "Не вдалося приєднатися.", "error")
		end
		render()
	end

	createButton.Activated:Connect(function()
		if mode ~= "live" or spinning or myLiveRoom() then
			return
		end
		if #selected == 0 then
			context.toast("Додай хоча б один скін до раунду.", "error")
			return
		end
		local result = State.call("royaleCreate", { capacity = capacity, ids = table.clone(selected) })
		if result.ok then
			selected = {}
			viewRoomId = result.roomId
		else
			context.toast(result.error or "Не вдалося створити кімнату.", "error")
		end
		render()
	end)

	-- Plays the reveal once per settled room the player sat in or watched.
	local function watchSettled()
		local room = viewRoomId and State.royaleRoom(viewRoomId)
		if not room or room.status ~= "settled" or spunRooms[room.id] or spinning then
			return
		end
		spunRooms[room.id] = true
		spinning = true
		local participants = participantsOf(room)
		local winnerIndex = 1
		for index, seat in room.seats do
			if seat.seatId == room.winnerSeatId then
				winnerIndex = index
			end
		end
		task.spawn(function()
			drawTape(participants)
			arenaTitle.Text = "Обертання…"
			spinTo(participants, winnerIndex)
			participantRows(participants, winnerIndex)
			spinning = false
			showResult(participants, winnerIndex)
			viewRoomId = nil
			render()
		end)
	end

	-- Rendering --------------------------------------------------------------------

	local function renderStakes(stakes: { Stake }, total: number)
		stakeTotal.Text = `{#stakes} / {Config.ROYALE_MAX_SKINS} · {Economy.formatPc(total)}`
		UI.clear(stakeScroll)
		if #stakes == 0 then
			UI.label("Додай від 1 до 10 скінів. Більший внесок — більша частка банку.", 12, colors.muted, UI.font, {
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				Size = UDim2.new(1, 0, 0, 32),
				Parent = stakeScroll,
			})
		end
		for index, stake in stakes do
			local skin = Catalog.byId[stake.skin]
			if skin then
				local card = UI.itemCard({ skin = skin, wear = stake.wear, price = stake.price, size = UDim2.new(1, -8, 0, 96) })
				card.LayoutOrder = index
				card.Parent = stakeScroll
			end
		end
	end

	local function renderRooms()
		UI.clear(roomsScroll)
		local mine = myLiveRoom()
		roomsTitle.Text = `Кімнати гравців · {#State.royaleRooms}`
		for players, button in capacityButtons do
			button.BackgroundColor3 = if players == capacity then colors.amber else colors.panel2
			button.TextColor3 = if players == capacity then colors.goldText else colors.text
		end
		if #State.royaleRooms == 0 then
			UI.label("Вільних кімнат поки немає. Створи першу.", 11, colors.dim, UI.font, {
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 30),
				Parent = roomsScroll,
			})
		end
		createButton.Text = if mine then "Ти вже в кімнаті" else `Створити кімнату на {capacity}`
		createButton.BackgroundColor3 = if mine or #selected == 0 then colors.panel2 else colors.amber
		createButton.TextColor3 = if mine or #selected == 0 then colors.muted else colors.bg
		for index, room in State.royaleRooms do
			local total = 0
			for _, seat in room.seats do
				total += seat.total
			end
			local status = if room.status == "open" then `Очікує · {#room.seats} / {room.capacity}`
				elseif room.status == "countdown" then "Старт…"
				else "Завершено"
			local card = new("Frame", {
				BackgroundColor3 = colors.panel2,
				Size = UDim2.new(0, 260, 1, -8),
				LayoutOrder = index,
				Parent = roomsScroll,
			}, { UI.corner(10), UI.stroke(if mine and mine.id == room.id then colors.cyan else colors.border), UI.padding(8, 10) })
			UI.label(status, 13, if room.status == "open" then colors.green else colors.muted, UI.fontBlack, { Parent = card })
			UI.label(`Банк {Economy.formatPc(total)}`, 13, colors.amber, UI.fontBold, { Position = UDim2.fromOffset(0, 18), Parent = card })
			local names = {}
			for _, seat in room.seats do
				table.insert(names, seat.name)
			end
			UI.label(table.concat(names, ", "), 11, colors.muted, UI.font, { Position = UDim2.fromOffset(0, 36), Parent = card })
			local canJoin = room.status == "open" and not mine and #room.seats < room.capacity
			local button = if canJoin
				then UI.button("Приєднатися", colors.amber, function()
					joinRoom(room)
				end)
				else UI.ghostButton("Дивитися", function()
					viewRoomId = room.id
					render()
				end)
			button.Position = UDim2.fromOffset(0, 52)
			button.Size = UDim2.new(1, 0, 0, 26)
			button.TextSize = 12
			button.Parent = card
		end
	end

	render = function()
		if not frame.Visible then
			return
		end
		for id, button in modeButtons do
			local active = id == mode
			button.BackgroundTransparency = if active then 0 else 1
			local stroke = button:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = if active then 0.3 else 1
			end
		end
		roomsPanel.Visible = mode == "live"
		local liveRoom = mode == "live" and viewRoomId and State.royaleRoom(viewRoomId)
		phaseText.Text = if mode == "bots" then "● РАУНД З БОТАМИ"
			elseif liveRoom and liveRoom.status == "countdown" then "● ВІДЛІК"
			elseif liveRoom and liveRoom.status == "settled" then "● РАУНД ЗАВЕРШЕНО"
			else "● ЗБІР УЧАСНИКІВ"
		if spinning then
			return
		end
		UI.clear(actionRow)

		if mode == "live" then
			local mine = myLiveRoom()
			if mine then
				viewRoomId = mine.id
			end
			local room = viewRoomId and State.royaleRoom(viewRoomId)
			renderRooms()
			if mine then
				local myStakes = {}
				local myTotal = 0
				for _, seat in mine.seats do
					if seat.userId == localUserId then
						myStakes = seat.stakes
						myTotal = seat.total
					end
				end
				renderStakes(myStakes, myTotal)
			else
				local stakes, total = selectedStakes()
				renderStakes(stakes, total)
			end
			if room then
				local participants = participantsOf(room)
				drawTape(participants)
				setTapeOffset(TAPE_REPEAT * 0.5)
				participantRows(participants, nil)
				if room.status == "open" then
					arenaTitle.Text = `Очікуємо гравців · {#room.seats} / {room.capacity}`
					local left = math.max(0, math.floor(room.expiresAt - workspace:GetServerTimeNow()))
					arenaInfo.Text = `Старт через 5 с після заповнення. Закриється через {left // 60}:{string.format("%02d", left % 60)}.`
				elseif room.status == "countdown" then
					arenaTitle.Text = `Старт через {math.max(1, math.ceil(room.startAt - workspace:GetServerTimeNow()))}`
					arenaInfo.Text = "Переможця вже визначено сервером — колесо зупиниться на ньому."
				else
					arenaTitle.Text = "Раунд завершено"
					arenaInfo.Text = ""
				end
				if mine and mine.id == room.id and room.status == "open" then
					UI.button("Вийти й забрати скіни", colors.red, function()
						local result = State.call("royaleLeave")
						if result.ok then
							viewRoomId = nil
							context.toast("Скіни повернуто в інвентар.", "success")
						else
							context.toast(result.error or "Не вдалося вийти.", "error")
						end
						render()
					end, { Size = UDim2.fromOffset(220, 44), TextSize = 13, LayoutOrder = 1, Parent = actionRow })
				elseif not mine then
					UI.ghostButton("Закрити перегляд", function()
						viewRoomId = nil
						render()
					end, { Size = UDim2.fromOffset(160, 44), TextSize = 13, LayoutOrder = 1, Parent = actionRow })
				end
			else
				drawTape({})
				participantRows({}, nil)
				arenaTitle.Text = "Обери або створи кімнату"
				arenaInfo.Text = "Шанс забрати банк = частка твого внеску. Переможець забирає всі скіни."
			end
			watchSettled()
		else
			local stakes, total = selectedStakes()
			renderStakes(stakes, total)
			local participants: { Participant } = {}
			if #stakes > 0 then
				table.insert(participants, { name = Players.LocalPlayer.DisplayName, stakes = stakes, total = total, isYou = true })
				for _, bot in bots do
					table.insert(participants, { name = bot.name, stakes = bot.stakes, total = bot.total, isYou = false })
				end
			end
			drawTape(participants)
			setTapeOffset(TAPE_REPEAT * 0.5)
			participantRows(participants, nil)
			arenaTitle.Text = "Збалансований спільний раунд"
			arenaInfo.Text = "Кожен твій скін додає по скіну кожному боту; їхні ставки ростуть повільніше за твою."
			local ready = #stakes > 0 and #bots > 0
			UI.button(if ready then "Почати раунд" else "Додай скіни", if ready then colors.amber else colors.panel2, function()
				task.spawn(startBots)
			end, { Size = UDim2.fromOffset(200, 44), TextSize = 15, LayoutOrder = 1, Parent = actionRow })
			UI.ghostButton("Інші суперники", refreshBots, { Size = UDim2.fromOffset(160, 44), TextSize = 13, LayoutOrder = 2, Parent = actionRow })
		end
	end

	-- The bot preview follows the stake.
	local lastKey = ""
	local function maybeRefreshBots()
		local key = table.concat(selected, ",")
		if mode == "bots" and key ~= lastKey then
			lastKey = key
			refreshBots()
		end
	end

	State.royaleRoomsChanged:Connect(function()
		render()
	end)
	State.changed:Connect(function()
		if not spinning then
			render()
		end
	end)
	task.spawn(function()
		while frame.Parent do
			task.wait(0.5)
			if frame.Visible and not spinning then
				maybeRefreshBots()
				if mode == "live" and viewRoomId then
					render()
				end
			end
		end
	end)
	return render
end
