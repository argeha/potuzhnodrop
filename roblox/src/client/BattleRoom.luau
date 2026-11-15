--!strict
-- One Case Battle room: seats, a reel per seat for each revealed case,
-- running totals, the winner and seed verification. Reels only stop on
-- drops the server has already revealed; totals change after the stop.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BattleCatalog = require(Shared.BattleCatalog)
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)
local Sha256 = require(Shared.Sha256)

local UI = require(script.Parent.UI)
local State = require(script.Parent.State)

local new = UI.new
local colors = UI.colors

local REEL_CARD = 140
local REEL_GAP = 0
local REEL_LENGTH = 30
local REEL_WIN_INDEX = 25
local REEL_SECONDS = 2.6

type Room = State.BattleRoom

export type Handlers = {
	back: () -> (),
	repeatSet: (Room) -> (),
}

local BattleRoom = {}

local function serverNow(): number
	return workspace:GetServerTimeNow()
end

local function pickFiller(caseId: string): Catalog.Skin?
	local battleCase = BattleCatalog.get(caseId)
	if not battleCase then
		return nil
	end
	local roll = math.random()
	for index, entry in battleCase.pool do
		if roll < battleCase.weights[index] then
			return entry.skin
		end
		roll -= battleCase.weights[index]
	end
	return battleCase.pool[#battleCase.pool].skin
end

local function caseName(id: string): string
	local battleCase = BattleCatalog.get(id)
	return if battleCase then battleCase.name else id
end

type Column = {
	seatId: string,
	frame: Frame,
	nameLabel: TextLabel,
	totalLabel: TextLabel,
	reel: Frame,
	list: ScrollingFrame,
	shown: number,
	total: number,
	spinning: boolean,
}

function BattleRoom.mount(container: Frame, context: any, roomId: string, handlers: Handlers): () -> ()
	local alive = true
	local connections: { RBXScriptConnection } = {}
	local localUserId = Players.LocalPlayer.UserId

	local root = UI.scroll({ Parent = container })
	UI.padding(16, 20).Parent = root
	UI.list(Enum.FillDirection.Vertical, 14).Parent = root

	-- Arena panel (cb-panel): header, round track, seats, actions, proof.
	local arena = new("Frame", {
		BackgroundColor3 = colors.panel,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = root,
	}, { UI.corner(18), UI.stroke(Color3.fromHex("#2a3545")), UI.padding(22), UI.list(Enum.FillDirection.Vertical, 16) })

	local header = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 1, Parent = arena })
	UI.eyebrow("Case Battle · арена", nil, { Size = UDim2.new(1, -220, 0, 12), Parent = header })
	local statusLabel = UI.label("", 22, colors.text, UI.fontBlack, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, -220, 0, 26), Parent = header })
	local infoLabel = UI.label("", 12, Color3.fromHex("#a3afc0"), UI.font, { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, -220, 0, 16), Parent = header })
	UI.label("Вартість входу", 10, Color3.fromHex("#8d9fb7"), UI.font, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 8),
		Size = UDim2.fromOffset(210, 12),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = header,
	})
	local priceLabel = UI.label("", 23, Color3.fromHex("#f7cd61"), UI.fontBlack, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 22),
		Size = UDim2.fromOffset(210, 28),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = header,
	})

	-- Round track (cb-round-track).
	local strip = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 70),
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Color3.fromHex("#60718b"),
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.new(),
		LayoutOrder = 2,
		Parent = arena,
	}, { UI.list(Enum.FillDirection.Horizontal, 8) })

	local seatsFrame = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 500),
		LayoutOrder = 3,
		Parent = arena,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 14),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local buttons = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 4,
		Parent = arena,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local seedLabel = UI.label("", 10, Color3.fromHex("#8b9cb4"), UI.font, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		LayoutOrder = 5,
		Parent = arena,
	})

	local columns: { Column } = {}
	local columnKey = ""
	local stripKey = ""
	local stripChips: { Frame } = {}
	local lastRoom: Room? = nil

	local function buildStrip(room: Room)
		local key = table.concat(room.cases, ",")
		if key == stripKey then
			return
		end
		stripKey = key
		UI.clear(strip)
		stripChips = {}
		for index, id in room.cases do
			local chip = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#0a111b"),
				Size = UDim2.fromOffset(96, 60),
				LayoutOrder = index,
				Parent = strip,
			}, {
				UI.corner(8),
				UI.stroke(Color3.fromHex("#2b394c")),
				UI.padding(6),
				UI.label(caseName(id), 10, colors.text, UI.fontBold, {
					Name = "CaseName",
					Size = UDim2.new(1, 0, 0, 30),
					TextWrapped = true,
					TextTruncate = Enum.TextTruncate.None,
					TextXAlignment = Enum.TextXAlignment.Center,
				}),
				UI.label(tostring(index), 9, Color3.fromHex("#c9d4e2"), UI.fontBold, {
					AnchorPoint = Vector2.new(1, 1),
					Position = UDim2.fromScale(1, 1),
					Size = UDim2.fromOffset(20, 10),
					TextXAlignment = Enum.TextXAlignment.Right,
				}),
			})
			stripChips[index] = chip
		end
	end

	local function initials(name: string): string
		local letters = {}
		for word in string.gmatch(name, "[^%s_%-]+") do
			table.insert(letters, utf8.char(utf8.codepoint(word, 1)))
			if #letters == 2 then
				break
			end
		end
		return string.upper(table.concat(letters))
	end

	local function buildColumns(room: Room)
		local seatIds = {}
		for _, seat in room.players do
			table.insert(seatIds, seat.seatId)
		end
		local key = `{room.capacity}|{table.concat(seatIds, ",")}`
		if key == columnKey then
			return
		end
		columnKey = key
		-- Seats only change while the room is open, before any drop exists.
		for _, column in columns do
			column.frame:Destroy()
		end
		columns = {}
		for index = 1, room.capacity do
			local seat = room.players[index]
			local you = seat ~= nil and seat.userId == localUserId
			local frame = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#0c131f"),
				Size = UDim2.new(1 / room.capacity, -14 * (room.capacity - 1) / room.capacity, 1, 0),
				LayoutOrder = index,
				ClipsDescendants = true,
				Parent = seatsFrame,
			}, { UI.corner(13), UI.stroke(if you then Color3.fromHex("#68858a") else Color3.fromHex("#334055")) })
			if not seat then
				UI.label("👤", 32, Color3.fromHex("#63758e"), UI.fontBold, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.45),
					Size = UDim2.fromOffset(60, 40),
					TextXAlignment = Enum.TextXAlignment.Center,
					Parent = frame,
				})
			end
			local head = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), Parent = frame }, {
				UI.padding(0, 14),
				new("Frame", {
					BackgroundColor3 = Color3.fromHex("#293446"),
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, -14, 1, 0),
					Size = UDim2.new(1, 28, 0, 1),
				}),
			})
			if seat then
				local avatar = UI.label(initials(seat.name), 9, colors.cyan, UI.fontBold, {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
					Size = UDim2.fromOffset(29, 29),
					BackgroundTransparency = 0,
					BackgroundColor3 = Color3.fromHex("#1b293b"),
					TextXAlignment = Enum.TextXAlignment.Center,
					Parent = head,
				})
				UI.corner(9).Parent = avatar
				UI.stroke(colors.cyan).Parent = avatar
			end
			local nameLabel = UI.label(if seat then seat.name else "Очікуємо гравця", 12, if seat then colors.text else Color3.fromHex("#63758e"), UI.fontBold, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, if seat then 38 else 0, 0.5, 0),
				Size = UDim2.new(1, if seat then -110 else 0, 0, 16),
				Parent = head,
			})
			if seat then
				UI.label(if you then "ТИ" else `МІСЦЕ {index}`, 10, Color3.fromHex("#f0cf73"), UI.fontBold, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.fromScale(1, 0.5),
					Size = UDim2.fromOffset(70, 14),
					TextXAlignment = Enum.TextXAlignment.Right,
					Parent = head,
				})
			end
			local reel = new("Frame", {
				BackgroundColor3 = Color3.fromHex("#0a111c"),
				BorderSizePixel = 0,
				Position = UDim2.fromOffset(0, 50),
				Size = UDim2.new(1, 0, 0, 154),
				ClipsDescendants = true,
				Visible = seat ~= nil,
				Parent = frame,
			}, {
				new("Frame", {
					BackgroundColor3 = Color3.fromHex("#354258"),
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.fromScale(0, 1),
					Size = UDim2.new(1, 0, 0, 1),
					ZIndex = 6,
				}),
			})
			local footer = new("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 204),
				Size = UDim2.new(1, 0, 0, 44),
				Visible = seat ~= nil,
				Parent = frame,
			}, {
				UI.padding(0, 14),
				UI.label("Сума дропу", 11, Color3.fromHex("#8b9ab0"), UI.font, { Size = UDim2.fromScale(0.5, 1) }),
				new("Frame", {
					BackgroundColor3 = Color3.fromHex("#293446"),
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, -14, 1, 0),
					Size = UDim2.new(1, 28, 0, 1),
				}),
			})
			local totalLabel = UI.label("", 13, Color3.fromHex("#f2d17b"), UI.fontBlack, {
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromScale(0.5, 1),
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = footer,
			})
			local list = UI.scroll({ Position = UDim2.fromOffset(0, 252), Size = UDim2.new(1, 0, 1, -256), ScrollBarThickness = 4, Parent = frame })
			UI.padding(4, 10).Parent = list
			UI.list(Enum.FillDirection.Vertical, 6).Parent = list
			local column: Column = {
				seatId = if seat then seat.seatId else "",
				frame = frame,
				nameLabel = nameLabel,
				totalLabel = totalLabel,
				reel = reel,
				list = list,
				shown = 0,
				total = 0,
				spinning = false,
			}
			table.insert(columns, column)
		end
	end

	local function addDropRow(column: Column, drop: State.BattleDrop, index: number)
		local skin = Catalog.byId[drop.skin]
		if not skin then
			return
		end
		local card = UI.itemCard({
			skin = skin,
			wear = drop.wear,
			price = drop.price,
			size = UDim2.new(1, 0, 0, 96),
		})
		card.LayoutOrder = -index
		card.Parent = column.list
	end

	local function setTotal(column: Column)
		column.totalLabel.Text = Economy.formatPc(column.total)
	end

	local function spinTo(column: Column, caseId: string, drop: State.BattleDrop, index: number, animate: boolean)
		column.spinning = true
		UI.clear(column.reel)
		local winner = Catalog.byId[drop.skin]
		if not winner then
			column.spinning = false
			return
		end
		local function finish()
			column.shown = math.max(column.shown, index)
			column.total = Economy.roundPc(column.total + drop.price)
			setTotal(column)
			addDropRow(column, drop, index)
			column.spinning = false
		end
		if not animate then
			local card = UI.itemCard({ skin = winner, wear = drop.wear, price = drop.price, size = UDim2.new(1, -24, 0, 128) })
			card.Position = UDim2.fromOffset(12, 13)
			card.Parent = column.reel
			finish()
			return
		end
		local track = new("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.fromOffset(REEL_LENGTH * (REEL_CARD + REEL_GAP), 128),
			Parent = column.reel,
		})
		for position = 1, REEL_LENGTH do
			local skin = if position == REEL_WIN_INDEX then winner else (pickFiller(caseId) or winner)
			local card = UI.itemCard({
				skin = skin,
				wear = if position == REEL_WIN_INDEX then drop.wear else nil,
				size = UDim2.fromOffset(REEL_CARD, 128),
			})
			card.Position = UDim2.fromOffset((position - 1) * (REEL_CARD + REEL_GAP), 0)
			card.Parent = track
		end
		new("Frame", {
			BackgroundColor3 = colors.amber,
			BorderSizePixel = 0,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.new(0, 3, 1, 0),
			ZIndex = 5,
			Parent = column.reel,
		})
		local center = (REEL_WIN_INDEX - 1) * (REEL_CARD + REEL_GAP) + REEL_CARD / 2
		local inside = (math.random() - 0.5) * REEL_CARD * 0.6
		local tween = TweenService:Create(track, TweenInfo.new(REEL_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, -center + inside, 0.5, 0),
		})
		tween.Completed:Once(function()
			if alive then
				finish()
			end
		end)
		tween:Play()
	end

	-- Advances each seat towards the server's revealed count. After a long
	-- absence (tab switch, late join) older drops appear at once, so no
	-- queue of stale animations builds up.
	local function advance(room: Room)
		for _, column in columns do
			if column.seatId == "" or column.spinning then
				continue
			end
			local seat = nil
			for _, candidate in room.players do
				if candidate.seatId == column.seatId then
					seat = candidate
				end
			end
			if not seat then
				continue
			end
			local target = math.min(room.revealed, #seat.drops)
			while column.shown < target - 1 do
				local index = column.shown + 1
				spinTo(column, room.cases[index], seat.drops[index], index, false)
			end
			if column.shown < target then
				local index = column.shown + 1
				spinTo(column, room.cases[index], seat.drops[index], index, room.status ~= "settled" or target - column.shown <= 1)
			end
			setTotal(column)
		end
	end

	local function verify(room: Room)
		if room.seed == "" then
			return
		end
		if Sha256.hex(room.seed) ~= room.seedHash then
			context.toast("Сід не збігається з опублікованим хешем!", "error")
			return
		end
		for _, seat in room.players do
			local expected = BattleCatalog.drawSeat(room.seed, room.id, seat.seatId, room.cases)
			for index, drop in seat.drops do
				local check = expected[index]
				if not check or check.skin ~= drop.skin or check.wear ~= drop.wear then
					context.toast(`Дроп {index} у {seat.name} не відтворюється із сіда.`, "error")
					return
				end
			end
		end
		context.toast("Перевірено: хеш збігається, усі дропи відтворюються із сіда.", "success")
	end

	local buttonsKey = ""
	local function renderButtons(room: Room, mine: boolean)
		local key = `{room.status}|{mine}`
		if key == buttonsKey then
			return
		end
		buttonsKey = key
		UI.clear(buttons)
		if room.status == "open" and mine then
			UI.button("Вийти й повернути внесок", colors.red, function()
				local result = State.call("battleLeave")
				if result.ok then
					context.toast("Внесок повернуто.", "success")
					handlers.back()
				else
					context.toast(result.error or "Не вдалося вийти.", "error")
				end
			end, { Size = UDim2.fromOffset(230, 40), TextSize = 13, LayoutOrder = 1, Parent = buttons })
		end
		if room.status == "settled" then
			UI.ghostButton("Перевірити сід", function()
				verify(room)
			end, { Size = UDim2.fromOffset(140, 40), TextSize = 13, LayoutOrder = 1, Parent = buttons })
			UI.button("Повторити набір", colors.cyan, function()
				handlers.repeatSet(room)
			end, { Size = UDim2.fromOffset(150, 40), TextSize = 13, LayoutOrder = 2, Parent = buttons })
		end
		if not (room.status == "open" and mine) then
			UI.ghostButton("До лобі", handlers.back, { Size = UDim2.fromOffset(100, 40), TextSize = 13, LayoutOrder = 3, Parent = buttons })
		end
	end

	local function render()
		if not alive then
			return
		end
		local room = State.room(roomId)
		if not room then
			-- Settled rooms disappear after a while; keep the last state.
			room = lastRoom
			if not room then
				statusLabel.Text = "Кімнату закрито"
				infoLabel.Text = "Якщо внесок не було використано, його повернуто."
				UI.clear(buttons)
				buttonsKey = ""
				UI.ghostButton("До лобі", handlers.back, { Size = UDim2.fromOffset(100, 40), Parent = buttons })
				return
			end
		end
		lastRoom = room
		local now = serverNow()
		local mine = false
		for _, seat in room.players do
			if seat.userId == localUserId then
				mine = true
			end
		end
		buildStrip(room)
		buildColumns(room)
		renderButtons(room, mine)

		local n = #room.cases
		if room.status == "open" then
			statusLabel.Text = `Очікуємо гравців · {#room.players} / {room.capacity}`
			local left = math.max(0, math.floor(room.expiresAt - now))
			infoLabel.Text = `Старт через 5 с після заповнення. Закриється через {left // 60}:{string.format("%02d", left % 60)} без повного складу.`
		elseif room.status == "countdown" or (room.status == "running" and now < room.startAt) then
			statusLabel.Text = `Старт через {math.max(1, math.ceil(room.startAt - now))}`
			infoLabel.Text = `{n} кейсів · внесок {Economy.formatPc(room.cost)} · найбільша сума забирає всі скіни`
		elseif room.status == "running" then
			local round = math.clamp(math.floor((now - room.startAt) / BattleCatalog.ROUND) + 1, 1, n)
			statusLabel.Text = `Раунд {round} / {n} · {caseName(room.cases[round])}`
			infoLabel.Text = `Внесок {Economy.formatPc(room.cost)} · найбільша сума забирає всі скіни`
		else
			local winner = ""
			for _, seat in room.players do
				if seat.seatId == room.winnerSeatId then
					winner = seat.name
				end
			end
			statusLabel.Text = `Переможець: {winner}`
			infoLabel.Text = if #room.tieSeatIds > 1
				then `Нічия серед {#room.tieSeatIds} лідерів — переможця обрано лише серед них за сідом.`
				else `Забирає всі {n * #room.players} скінів.`
		end
		seedLabel.Text = if room.seed ~= "" then `Сід: {room.seed}` else `SHA-256 сіда: {room.seedHash}`

		seedLabel.Text = `Перевірка чесності · {seedLabel.Text}`
		priceLabel.Text = Economy.formatPc(room.cost)

		local current = if room.status == "settled" then 0 else room.revealed + 1
		for index, chip in stripChips do
			local isCurrent = index == current and room.status ~= "open"
			local isDone = index <= room.revealed
			chip.BackgroundColor3 = if isCurrent then Color3.fromHex("#332c1a") else Color3.fromHex("#0a111b")
			chip.BackgroundTransparency = if isCurrent or isDone then 0 else 0.5
			local stroke = chip:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if isCurrent then Color3.fromHex("#e9bc51") elseif isDone then Color3.fromHex("#3c6461") else Color3.fromHex("#2b394c")
			end
			local label = chip:FindFirstChild("CaseName") :: TextLabel?
			if label then
				label.TextTransparency = if isCurrent then 0 elseif isDone then 0.15 else 0.5
			end
		end

		advance(room)

		if room.status == "settled" then
			for _, column in columns do
				local winner = column.seatId == room.winnerSeatId
				local stroke = column.frame:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = if winner then Color3.fromHex("#ebc966") else Color3.fromHex("#334055")
					stroke.Thickness = if winner then 2 else 1
				end
				if winner then
					column.frame.BackgroundColor3 = Color3.fromHex("#1f1c14")
				end
				if winner and not column.nameLabel.Text:find("🏆", 1, true) then
					column.nameLabel.Text = `🏆 {column.nameLabel.Text}`
				end
			end
		end
	end

	table.insert(connections, State.roomsChanged:Connect(render))
	task.spawn(function()
		while alive do
			render()
			task.wait(0.25)
		end
	end)
	render()

	return function()
		alive = false
		for _, connection in connections do
			connection:Disconnect()
		end
		root:Destroy()
	end
end

return BattleRoom
