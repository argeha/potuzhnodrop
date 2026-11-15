--!strict
-- App shell, laid out like potuzhnodrop.com: sticky header (logo, grouped
-- navigation, balance), the community strip, the page area and toasts, plus
-- the "Це лише симулятор" notice on first launch.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Economy = require(Shared.Economy)
local ShopDefs = require(Shared.ShopDefs)
-- Registers the collection-exclusive skins in the catalogue before any render.
require(Shared.ProgressDefs)

local UI = require(script.Parent.UI)
local I18n = require(script.Parent.I18n)
local State = require(script.Parent.State)
local Pages = script.Parent.Pages

local new = UI.new
local colors = UI.colors
local player = Players.LocalPlayer

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end)

local gui = new("ScreenGui", {
	Name = "PotuzhnoDrop",
	AutoLocalize = false,
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = player:WaitForChild("PlayerGui"),
})

I18n.watch(gui)

-- Everything is laid out for a desktop browser. On narrower screens (phones,
-- tablets, small windows) the whole stage is scaled down uniformly so the
-- layout stays exactly as on the site instead of overlapping.
local DESIGN_WIDTH = 1300
-- Dark backdrop under Roblox's own top bar buttons; the stage starts below them.
new("Frame", {
	Name = "Backdrop",
	BackgroundColor3 = colors.header,
	BorderSizePixel = 0,
	Size = UDim2.fromScale(1, 1),
	Parent = gui,
})
local stage = new("Frame", {
	Name = "Stage",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(1, 1),
	Parent = gui,
})
local stageScale = new("UIScale", { Parent = stage })
local function rescale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local inset = GuiService:GetGuiInset().Y
	local scale = math.clamp(camera.ViewportSize.X / DESIGN_WIDTH, 0.45, 1)
	stageScale.Scale = scale
	UI.scale = scale
	stage.Position = UDim2.fromOffset(0, inset)
	stage.Size = UDim2.new(1 / scale, 0, 1 / scale, -inset / scale)
end
rescale()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	rescale()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end
end)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

local root = new("Frame", {
	BackgroundColor3 = colors.bg,
	Size = UDim2.fromScale(1, 1),
	Parent = stage,
})

-- Content is centred at the web's max width.
local MAX_WIDTH = 1280
local function centred(parent: Instance, props: { [string]: any }): Frame
	local frame = new("Frame", props)
	new("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, math.huge), Parent = frame })
	frame.AnchorPoint = Vector2.new(0.5, frame.AnchorPoint.Y)
	frame.Position = UDim2.new(0.5, 0, frame.Position.Y.Scale, frame.Position.Y.Offset)
	frame.Parent = parent
	return frame
end

-- Toasts ---------------------------------------------------------------------

local toastHolder = new("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -22),
	Size = UDim2.new(1, -40, 0, 220),
	ZIndex = 60,
	Parent = stage,
}, {
	new("UISizeConstraint", { MaxSize = Vector2.new(780, 220) }),
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local toastOrder = 0
local function toast(text: string, kind: string?)
	if text == "" then
		return
	end
	toastOrder += 1
	local accent = if kind == "error" then colors.red elseif kind == "success" then colors.green else Color3.fromHex("#2b3748")
	local frame = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#121a26"),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = toastOrder,
		ZIndex = 60,
		Parent = toastHolder,
	}, {
		UI.corner(10),
		UI.stroke(accent, 1, if kind then 0.35 else 0),
		UI.padding(13, 16),
		UI.label(text, 14, Color3.fromHex("#fff0bd"), UI.fontBold, {
			TextWrapped = true,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.new(1, 0, 0, 0),
			TextTruncate = Enum.TextTruncate.None,
			ZIndex = 61,
		}),
	})
	task.delay(3.4, function()
		frame:Destroy()
	end)
end

-- Header ---------------------------------------------------------------------------

local HEADER_HEIGHT = 76
local STRIP_HEIGHT = 58

local header = new("Frame", {
	BackgroundColor3 = colors.header,
	BorderSizePixel = 0,
	Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
	ZIndex = 5,
	Parent = root,
}, {
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#1c2431"),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
	}),
})
local headerInner = centred(header, {
	BackgroundTransparency = 1,
	Size = UDim2.new(1, -48, 1, 0),
})

-- Logo: gold mark + wordmark.
local brand = new("TextButton", {
	Text = "",
	BackgroundTransparency = 1,
	Size = UDim2.new(0, 250, 1, 0),
	Parent = headerInner,
})
new("Frame", {
	BackgroundColor3 = colors.amber,
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromOffset(42, 42),
	Parent = brand,
}, {
	UI.corner(10),
	new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.93, 0.83, 0.54)) }),
	new("Frame", {
		BackgroundColor3 = colors.header,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(30, 30),
	}, {
		UI.corner(7),
		UI.label("P", 26, colors.amber, UI.fontBlack, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }),
	}),
})
UI.label("ПОТУЖНО", 30, colors.text, UI.fontBlack, { Position = UDim2.new(0, 54, 0.5, -19), Size = UDim2.fromOffset(120, 34), Parent = brand })
UI.label("DROP", 22, colors.text, UI.fontBlack, { Position = UDim2.new(0, 164, 0.5, -13), Size = UDim2.fromOffset(60, 26), Parent = brand })
UI.label("COLLECTION", 8, colors.amber, UI.fontBold, { Position = UDim2.new(0, 166, 0.5, 9), Size = UDim2.fromOffset(80, 10), Parent = brand })

-- Grouped navigation in a glass pill.
local navGroup = new("Frame", {
	BackgroundColor3 = Color3.fromHex("#0d1118"),
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, -40, 0.5, 0),
	Size = UDim2.fromOffset(0, 48),
	AutomaticSize = Enum.AutomaticSize.X,
	Parent = headerInner,
}, {
	UI.corner(13),
	UI.stroke(Color3.fromHex("#1b2230")),
	UI.padding(5, 6),
	UI.list(Enum.FillDirection.Horizontal, 2),
})

-- Right cluster: settings, balance, quick buttons, player.
local rightCluster = new("Frame", {
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	Size = UDim2.fromOffset(0, 46),
	AutomaticSize = Enum.AutomaticSize.X,
	Parent = headerInner,
}, {
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

local balanceBox = new("Frame", {
	BackgroundColor3 = Color3.fromHex("#0d1118"),
	Size = UDim2.fromOffset(0, 46),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 2,
	Parent = rightCluster,
}, { UI.corner(11), UI.stroke(Color3.fromHex("#1b2230")), UI.padding(5, 12), UI.list(Enum.FillDirection.Horizontal, 10) })
local balanceText = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(86, 36), LayoutOrder = 1, Parent = balanceBox })
UI.label("БАЛАНС", 9, colors.dim, UI.fontBold, { Size = UDim2.new(1, 0, 0, 12), TextXAlignment = Enum.TextXAlignment.Right, Parent = balanceText })
local balanceValue = UI.label("…", 15, colors.amber, UI.fontBold, {
	Position = UDim2.fromOffset(0, 14),
	Size = UDim2.new(1, 0, 0, 20),
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = balanceText,
})
local levelChip = UI.label("LVL 1", 12, colors.violet, UI.fontBold, {
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 34),
	BackgroundTransparency = 0,
	BackgroundColor3 = Color3.fromHex("#1a1630"),
	TextXAlignment = Enum.TextXAlignment.Center,
	LayoutOrder = 2,
	Parent = balanceBox,
})
UI.corner(8).Parent = levelChip
UI.padding(0, 10).Parent = levelChip

local playerPill = new("TextButton", {
	Text = "",
	BackgroundColor3 = colors.amber,
	Size = UDim2.fromOffset(0, 44),
	AutomaticSize = Enum.AutomaticSize.X,
	LayoutOrder = 5,
	Parent = rightCluster,
}, {
	UI.corner(11),
	new("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.93, 0.83, 0.54)) }),
	UI.padding(5, 12),
	UI.list(Enum.FillDirection.Horizontal, 8),
})
local avatar = new("ImageLabel", { BackgroundColor3 = colors.goldText, Size = UDim2.fromOffset(28, 28), LayoutOrder = 1, Parent = playerPill }, {
	new("UICorner", { CornerRadius = UDim.new(1, 0) }),
})
UI.label(player.DisplayName, 13, colors.goldText, UI.fontBold, {
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 34),
	LayoutOrder = 2,
	Parent = playerPill,
})
task.spawn(function()
	local ok, image = pcall(function()
		return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
	end)
	if ok then
		avatar.Image = image
	end
end)

local function renderWallet()
	local profile = State.profile
	if not profile then
		return
	end
	balanceValue.Text = Economy.formatPc(profile.balance)
	local prestige = if profile.progress then profile.progress.prestige or 0 else 0
	levelChip.Text = (if prestige > 0 then `P{prestige} · ` else "") .. `LVL {profile.level}`
end
State.changed:Connect(renderWallet)

-- Community strip -------------------------------------------------------------------

local strip = new("Frame", {
	BackgroundColor3 = colors.strip,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(0, HEADER_HEIGHT),
	Size = UDim2.new(1, 0, 0, STRIP_HEIGHT),
	Parent = root,
}, {
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#151c27"),
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 1),
	}),
})
local stripInner = centred(strip, { BackgroundTransparency = 1, Size = UDim2.new(1, -48, 1, 0) })
UI.label("●  СТРІЧКА СПІЛЬНОТИ", 9, colors.amber, UI.fontBold, {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromOffset(150, 14),
	Parent = stripInner,
})
local feedRow = new("Frame", {
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	Position = UDim2.fromOffset(160, 7),
	Size = UDim2.new(1, -300, 1, -14),
	Parent = stripInner,
}, { UI.list(Enum.FillDirection.Horizontal, 8) })
local onlinePill = UI.label("", 10, colors.green, UI.fontBold, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.fromScale(1, 0.5),
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 24),
	BackgroundTransparency = 0,
	BackgroundColor3 = Color3.fromHex("#0c1a16"),
	TextXAlignment = Enum.TextXAlignment.Center,
	Parent = stripInner,
})
new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = onlinePill })
UI.stroke(colors.green, 1, 0.7).Parent = onlinePill
UI.padding(0, 10).Parent = onlinePill

local function renderOnline()
	local count = #Players:GetPlayers()
	onlinePill.Text = `●  {count} онлайн`
end
Players.PlayerAdded:Connect(renderOnline)
Players.PlayerRemoving:Connect(function()
	task.defer(renderOnline)
end)
renderOnline()

local function renderFeed()
	UI.clear(feedRow)
	for index, entry in State.feed do
		local skin = Catalog.byId[entry.skin]
		if not skin then
			continue
		end
		local color = UI.rarityColor(skin.rarity)
		local weapon, finish = UI.splitName(skin)
		new("Frame", {
			BackgroundColor3 = Color3.fromHex("#161e2a"),
			Size = UDim2.fromOffset(132, 44),
			LayoutOrder = index,
			Parent = feedRow,
		}, {
			UI.corner(9),
			UI.stroke(Color3.fromHex("#232c3a")),
			new("UIGradient", { Rotation = 145, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.55, 0.57, 0.62)) }),
			new("Frame", { BackgroundColor3 = color, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 3) }),
			UI.label(string.upper(weapon), 11, color:Lerp(colors.text, 0.3), UI.fontBlack, { Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 14) }),
			UI.label(finish, 10, colors.text, UI.fontBold, { Position = UDim2.fromOffset(8, 18), Size = UDim2.new(1, -16, 0, 12) }),
			UI.label((if entry.vip then "👑 " else "") .. entry.name, 9, if entry.vip then colors.amber else colors.dim, UI.font, { Position = UDim2.fromOffset(8, 30), Size = UDim2.new(1, -16, 0, 10) }),
		})
	end
end
State.feedChanged:Connect(renderFeed)

-- Pages ----------------------------------------------------------------------------

local TOP = HEADER_HEIGHT + STRIP_HEIGHT
local content = new("Frame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, TOP),
	Size = UDim2.new(1, 0, 1, -TOP),
	ClipsDescendants = true,
	Parent = root,
})
local pageArea = centred(content, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })

export type PageContext = {
	gui: GuiObject,
	toast: (string, string?) -> (),
	navigate: (string) -> (),
}

type Page = { id: string, title: string, frame: Frame?, module: ModuleScript, onShow: (() -> ())? }

local pages: { Page } = {
	{ id = "hub", title = "Головна", module = Pages.Hub },
	{ id = "inventory", title = "Колекція", module = Pages.Inventory },
	{ id = "profile", title = "Профіль", module = Pages.Profile },
	{ id = "case", title = "Кейси", module = Pages.Cases },
	{ id = "upgrader", title = "Апгрейд", module = Pages.Upgrader },
	{ id = "contract", title = "Контракт", module = Pages.Contract },
	{ id = "battle", title = "Дуелі 1v1", module = Pages.Duels },
	{ id = "casebattle", title = "Case Battle", module = Pages.CaseBattle },
	{ id = "royale", title = "Battle Royale", module = Pages.Royale },
	{ id = "rocket", title = "Ракетка", module = Pages.Rocket },
	{ id = "tasks", title = "Завдання", module = Pages.Tasks },
	{ id = "events", title = "Івенти", module = Pages.Events },
	{ id = "stats", title = "Статистика", module = Pages.Stats },
	{ id = "about", title = "Про гру", module = Pages.About },
	{ id = "shop", title = "Магазин", module = Pages.Shop },
}
local pageById: { [string]: Page } = {}
for _, page in pages do
	pageById[page.id] = page
end

-- Header groups, as on the web: Головна · Колекція · Режими ▾ · Профіль.
local NAV = {
	{ id = "hub", label = "Головна" },
	{ id = "inventory", label = "Колекція" },
	{ id = "modes", label = "Режими  ▾", children = { "case", "upgrader", "contract", "battle", "casebattle", "royale", "rocket", "tasks", "events" } },
	{ id = "profile", label = "Профіль" },
}
local MENU_EXTRA = { "shop", "stats", "about", "lang" }

local current: string? = nil
local context: PageContext
local navButtons: { [string]: TextButton } = {}
local openMenu: Frame? = nil

local function closeMenu()
	if openMenu then
		openMenu:Destroy()
		openMenu = nil
	end
end

local function isInGroup(entry: any, id: string): boolean
	return entry.id == id or (entry.children ~= nil and table.find(entry.children, id) ~= nil)
end

local function renderNav()
	for _, entry in NAV do
		local button = navButtons[entry.id]
		local active = current ~= nil and isInGroup(entry, current)
		button.BackgroundTransparency = if active then 0 else 1
		button.TextColor3 = if active then colors.goldSoft else Color3.fromHex("#9aa9b9")
	end
end

local openLanguage: () -> ()
local languageRow: (Instance, UDim2, Vector2) -> Frame

local function navigate(id: string)
	closeMenu()
	if id == "lang" then
		openLanguage()
		return
	end
	if current == id or not pageById[id] then
		return
	end
	current = id
	renderNav()
	for _, page in pages do
		local active = page.id == id
		if active and not page.frame then
			local frame = new("Frame", {
				Name = page.id,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Parent = pageArea,
			})
			page.frame = frame
			local mount = require(page.module) :: any
			page.onShow = mount(frame, context)
		end
		if page.frame then
			page.frame.Visible = active
		end
		if active and page.onShow then
			page.onShow()
		end
	end
end

-- Dropdown under a header button (Режими, Налаштування).
local function dropdown(anchor: GuiObject, ids: { string }, width: number)
	closeMenu()
	local menu = new("Frame", {
		BackgroundColor3 = Color3.fromHex("#101722"),
		Position = UDim2.fromOffset(
			(anchor.AbsolutePosition.X - stage.AbsolutePosition.X) / stageScale.Scale,
			(anchor.AbsolutePosition.Y + anchor.AbsoluteSize.Y - stage.AbsolutePosition.Y) / stageScale.Scale + 8
		),
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 40,
		Parent = stage,
	}, { UI.corner(12), UI.stroke(Color3.fromHex("#2b3748")), UI.padding(6), UI.list(Enum.FillDirection.Vertical, 2) })
	for index, id in ids do
		local page = pageById[id]
		local active = current == id
		local item = new("TextButton", {
			Text = if page then page.title else "🌐  Language · Мова · Idioma",
			TextSize = 13,
			FontFace = UI.fontBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = if active then colors.goldSoft else colors.text,
			BackgroundColor3 = Color3.fromHex("#3a3220"),
			BackgroundTransparency = if active then 0 else 1,
			Size = UDim2.new(1, 0, 0, 36),
			LayoutOrder = index,
			ZIndex = 41,
			Parent = menu,
		}, { UI.corner(8), UI.padding(0, 12) })
		item.Activated:Connect(function()
			navigate(id)
		end)
	end
	openMenu = menu
end

for index, entry in NAV do
	local button = new("TextButton", {
		Text = entry.label,
		TextSize = 12,
		FontFace = UI.fontBold,
		TextColor3 = Color3.fromHex("#9aa9b9"),
		BackgroundColor3 = Color3.fromHex("#2a2414"),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		LayoutOrder = index,
		Parent = navGroup,
	}, { UI.corner(9), UI.padding(0, 14) })
	button.Activated:Connect(function()
		if entry.children then
			if openMenu then
				closeMenu()
			else
				dropdown(button, entry.children, 200)
			end
		else
			navigate(entry.id)
		end
	end)
	navButtons[entry.id] = button
end

local settingsButton: TextButton
settingsButton = UI.ghostButton("⚙  Меню", function()
	if openMenu then
		closeMenu()
	else
		dropdown(settingsButton, MENU_EXTRA, 180)
	end
end, { Size = UDim2.fromOffset(110, 44), TextSize = 12, LayoutOrder = 1, Parent = rightCluster })
settingsButton.TextColor3 = Color3.fromHex("#f6d478")

-- Gift: today's calendar reward; "+": ways to earn PC.
local giftButton = UI.button("🎁", colors.amber, function()
	navigate("shop")
end, { Size = UDim2.fromOffset(40, 40), TextSize = 16, LayoutOrder = 3, Parent = rightCluster })
-- Red dot while an online gift is waiting.
local giftDot = new("Frame", {
	BackgroundColor3 = colors.red,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -4, 0, 4),
	Size = UDim2.fromOffset(12, 12),
	Visible = false,
	ZIndex = 8,
	Parent = giftButton,
}, { new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
State.changed:Connect(function()
	local shop = State.profile and (State.profile :: any).shop
	local ready = false
	if shop then
		for index, gift in ShopDefs.PLAYTIME_GIFTS do
			if shop.play.seconds >= gift.minutes * 60 and not table.find(shop.play.claimed, index) then
				ready = true
			end
		end
	end
	giftDot.Visible = ready
end)

-- Activity ping: the server counts online gift time only for active players.
local lastInput = os.clock()
UserInputService.InputBegan:Connect(function()
	lastInput = os.clock()
end)
UserInputService.InputChanged:Connect(function()
	lastInput = os.clock()
end)
task.spawn(function()
	while true do
		task.wait(60)
		if os.clock() - lastInput < ShopDefs.IDLE_SECONDS then
			State.call("ping")
		end
	end
end)
UI.ghostButton("+", function()
	local panel, close = UI.overlay(stage, Vector2.new(460, 520))
	UI.closeButton(panel, close)
	local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, {
		UI.padding(26),
		UI.list(Enum.FillDirection.Vertical, 10),
	})
	UI.label("ЗАРОБИТИ POTUZHNO COIN", 28, colors.text, UI.fontBlack, { LayoutOrder = 1, Size = UDim2.new(1, -40, 0, 34), Parent = body })
	UI.label("Лише віртуальні кредити для цієї гри — оплат, депозитів і виведення немає.", 12, colors.muted, UI.font, {
		LayoutOrder = 2,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		Size = UDim2.new(1, 0, 0, 32),
		Parent = body,
	})
	for index, entry in {
		{ "Купити PC за Robux", "shop" },
		{ "Подарунки за час у грі", "shop" },
		{ "Бонус за рівень · +50 PC", "tasks" },
		{ "Щоденний календар · до +30 PC", "tasks" },
		{ "Завдання дня й тижня", "tasks" },
		{ "Елітний тир · до 150%", "events" },
	} do
		UI.ghostButton(entry[1], function()
			close()
			navigate(entry[2])
		end, { Size = UDim2.new(1, 0, 0, 44), TextSize = 13, LayoutOrder = 2 + index, Parent = body })
	end
end, { Size = UDim2.fromOffset(40, 40), TextSize = 18, LayoutOrder = 4, Parent = rightCluster }).TextColor3 = colors.amber

playerPill.Activated:Connect(function()
	navigate("profile")
end)
brand.Activated:Connect(function()
	navigate("hub")
end)

context = { gui = stage, toast = toast, navigate = navigate }
State.notified:Connect(toast)

navigate("hub")
renderWallet()
renderFeed()

-- Balance flash on change, like the web header.
local lastBalance: number? = nil
State.changed:Connect(function(profile)
	if lastBalance and math.abs(profile.balance - lastBalance) >= 0.01 then
		balanceValue.TextColor3 = if profile.balance > lastBalance then colors.green else colors.red
		TweenService:Create(balanceValue, TweenInfo.new(0.8), { TextColor3 = colors.amber }):Play()
	end
	lastBalance = profile.balance
end)

-- Language ----------------------------------------------------------------------------

local function chooseLanguage(id: string)
	I18n.set(id)
	task.spawn(State.call, "setLang", { lang = id })
end

-- Three compact buttons: 🇬🇧 EN · 🇺🇦 UA · 🇪🇸 ES (current one gold).
languageRow = function(parent: Instance, position: UDim2, anchor: Vector2): Frame
	local row = new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = anchor,
		Position = position,
		Size = UDim2.fromOffset(3 * 64 + 2 * 6, 30),
		ZIndex = 23,
		Parent = parent,
	}, { UI.list(Enum.FillDirection.Horizontal, 6) })
	local buttons = {}
	local function paint()
		for id, button in buttons do
			local active = id == I18n.lang
			button.BackgroundColor3 = if active then Color3.fromHex("#3a3220") else Color3.fromHex("#0f1620")
			button.TextColor3 = if active then colors.goldSoft else Color3.fromHex("#aab8c7")
		end
	end
	for index, entry in I18n.LANGS do
		local short = if entry.id == "uk" then "UA" else string.upper(entry.id)
		local button = new("TextButton", {
			Text = `{entry.flag} {short}`,
			TextSize = 11,
			FontFace = UI.fontBold,
			Size = UDim2.fromOffset(64, 30),
			LayoutOrder = index,
			ZIndex = 24,
			Parent = row,
		}, { UI.corner(8), UI.stroke(Color3.fromHex("#263142")) })
		button.Activated:Connect(function()
			chooseLanguage(entry.id)
			paint()
		end)
		buttons[entry.id] = button
	end
	paint()
	I18n.changed:Connect(paint)
	return row
end

openLanguage = function()
	local panel, close = UI.overlay(stage, Vector2.new(420, 330))
	UI.closeButton(panel, close)
	local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, {
		UI.padding(26),
		UI.list(Enum.FillDirection.Vertical, 10),
	})
	UI.label("🌐  Language · Мова · Idioma", 18, colors.text, UI.fontBlack, { LayoutOrder = 0, Size = UDim2.new(1, -40, 0, 28), ZIndex = 23, Parent = body })
	for index, entry in I18n.LANGS do
		local active = entry.id == I18n.lang
		local button = UI.ghostButton(`{entry.flag}   {entry.name}{if active then "   ✓" else ""}`, function()
			chooseLanguage(entry.id)
			close()
		end, { Size = UDim2.new(1, 0, 0, 52), TextSize = 15, LayoutOrder = index, ZIndex = 23, Parent = body })
		if active then
			button.TextColor3 = colors.goldSoft
		end
	end
end

-- The saved language wins once the profile arrives (English until then).
local languageApplied = false
State.changed:Connect(function(profile)
	if languageApplied or not profile.progress then
		return
	end
	languageApplied = true
	local saved = (profile.progress :: any).lang
	if type(saved) == "string" and saved ~= "" then
		I18n.set(saved)
	end
end)

-- "Це лише симулятор" ---------------------------------------------------------------

local function showNotice()
	local panel, close = UI.overlay(stage, Vector2.new(560, 530))
	new("Frame", {
		BackgroundColor3 = colors.amber,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 6),
		ZIndex = 22,
		Parent = panel,
	}, { UI.corner(3) })
	local body = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 22, Parent = panel }, {
		UI.padding(28),
		UI.list(Enum.FillDirection.Vertical, 12),
	})
	local top = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 1, Parent = body })
	UI.badge("Важлива інформація", colors.amber, { Parent = top })
	languageRow(top, UDim2.new(1, 0, 0, 0), Vector2.new(1, 0))
	UI.label("ЦЕ ЛИШЕ СИМУЛЯТОР", 34, colors.text, UI.fontBlack, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 40), Parent = body })
	UI.label(
		"ПОТУЖНО DROP — цифрова CS2-колекція з ігровими режимами. Тут немає реальних виграшів, депозитів, трейдів або виведення скінів. Усі предмети та кредити існують лише в профілі й не мають грошової цінності.",
		13,
		colors.muted,
		UI.font,
		{ LayoutOrder = 3, TextWrapped = true, TextTruncate = Enum.TextTruncate.None, Size = UDim2.new(1, 0, 0, 70), Parent = body }
	)
	new("Frame", {
		BackgroundColor3 = Color3.fromHex("#241f14"),
		Size = UDim2.new(1, 0, 0, 54),
		LayoutOrder = 4,
		Parent = body,
	}, {
		UI.corner(12),
		UI.stroke(colors.amber, 1, 0.65),
		UI.padding(10, 14),
		UI.label("PC і скіни не можна вивести чи обміняти на реальні гроші або речі поза грою. Покупки за Robux не повертаються. Не передавай нікому свій пароль Roblox.", 12, colors.goldSoft, UI.fontBold, {
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			Size = UDim2.fromScale(1, 1),
		}),
	})
	local agreed = false
	local start: TextButton
	local check = UI.ghostButton("☐   Я розумію, що це лише гра без реальних грошей, скінів і призів.", function() end, {
		Size = UDim2.new(1, 0, 0, 48),
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 5,
		Parent = body,
	})
	UI.padding(0, 14).Parent = check
	start = UI.button("Почати гру", Color3.fromHex("#6b5a2b"), function()
		if agreed then
			close()
			task.spawn(State.call, "ack")
		end
	end, { Size = UDim2.new(1, 0, 0, 46), TextSize = 14, LayoutOrder = 6, Parent = body })
	check.Activated:Connect(function()
		agreed = not agreed
		check.Text = if agreed then "☑   Я розумію, що це лише гра без реальних грошей, скінів і призів."
			else "☐   Я розумію, що це лише гра без реальних грошей, скінів і призів."
		start.BackgroundColor3 = if agreed then colors.amber else Color3.fromHex("#6b5a2b")
	end)
end

task.spawn(function()
	while not State.profile do
		State.changed:Wait()
	end
	local profile = State.profile :: State.Profile
	if not (profile.progress and profile.progress.ack) then
		showNotice()
	end
end)

