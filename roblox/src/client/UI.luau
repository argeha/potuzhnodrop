--!strict
-- Helpers for building the interface in code, with the design tokens of the
-- web game (css/style.css, "pd-rebrand"): near-black background, navy
-- gradient panels, gold gradient buttons, Teko-style condensed headings.
-- Roblox has no Teko or Manrope, so headings use Oswald and text Montserrat;
-- both have Cyrillic.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Economy = require(Shared.Economy)

local UI = {}

-- Current stage scale (set by Main): divide Absolute* pixel sizes by it to
-- get layout units.
UI.scale = 1

UI.colors = {
	bg = Color3.fromHex("#070a10"),
	header = Color3.fromHex("#080b12"),
	strip = Color3.fromHex("#090d14"),
	-- Top of the panel gradient; UI.new adds the gradient automatically.
	panel = Color3.fromHex("#18212f"),
	panel2 = Color3.fromHex("#0f1620"),
	border = Color3.fromHex("#263142"),
	text = Color3.fromHex("#f4f7fb"),
	muted = Color3.fromHex("#a3b1c2"),
	dim = Color3.fromHex("#8291a7"),
	cyan = Color3.fromHex("#80d5e6"),
	amber = Color3.fromHex("#f6c64a"),
	gold = Color3.fromHex("#f8d76b"),
	goldText = Color3.fromHex("#1a1409"),
	goldSoft = Color3.fromHex("#fff0bd"),
	green = Color3.fromHex("#34d399"),
	red = Color3.fromHex("#f87171"),
	violet = Color3.fromHex("#a78bfa"),
}
local colors = UI.colors

local function family(name: string, weight: Enum.FontWeight): Font
	return Font.new(`rbxasset://fonts/families/{name}.json`, weight)
end

UI.font = family("Montserrat", Enum.FontWeight.Medium)
UI.fontBold = family("Montserrat", Enum.FontWeight.ExtraBold)
-- Headings and big numbers (Teko on the web).
UI.fontBlack = family("Oswald", Enum.FontWeight.Bold)

-- 156deg panel gradient #18212f → #090d14, as a multiplier over the base colour.
local PANEL_GRADIENT = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.375, 0.39, 0.425))
-- Gold buttons: #f6c64a → #e4a528.
local GOLD_GRADIENT = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.93, 0.83, 0.54))

function UI.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(className)
	local parent = nil
	for key, value in props or {} do
		if key == "Parent" then
			parent = value
		else
			(instance :: any)[key] = value
		end
	end
	-- Every panel-coloured surface gets the web's navy gradient.
	if instance:IsA("GuiObject") and props and props.BackgroundColor3 == colors.panel then
		local gradient = Instance.new("UIGradient")
		gradient.Name = "PanelGradient"
		gradient.Rotation = 66
		gradient.Color = PANEL_GRADIENT
		gradient.Parent = instance
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end
local new = UI.new

function UI.corner(radius: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UI.stroke(color: Color3, thickness: number?, transparency: number?): UIStroke
	return new("UIStroke", {
		Color = color,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UI.padding(all: number, horizontal: number?): UIPadding
	local h = UDim.new(0, horizontal or all)
	local v = UDim.new(0, all)
	return new("UIPadding", { PaddingTop = v, PaddingBottom = v, PaddingLeft = h, PaddingRight = h })
end

function UI.list(direction: Enum.FillDirection, gap: number, align: Enum.HorizontalAlignment?): UIListLayout
	return new("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	})
end

function UI.label(text: string, size: number, color: Color3?, font: Font?, props: { [string]: any }?): TextLabel
	local label = new("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		TextColor3 = color or colors.text,
		FontFace = font or UI.font,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, size + 4),
	})
	for key, value in props or {} do
		(label :: any)[key] = value
	end
	return label
end

-- Small uppercase eyebrow line ("ЩОДЕННИЙ КЕЙС", "ОБЕРИ РЕЖИМ").
-- Labels marked Upper are shown in capitals in every language (I18n).
local function withUpper(make: (props: { [string]: any }) -> TextLabel, props: { [string]: any }?): TextLabel
	local rest = table.clone(props or {})
	local parent = rest.Parent
	rest.Parent = nil
	local label = make(rest)
	label:SetAttribute("Upper", true)
	if parent then
		label.Parent = parent
	end
	return label
end

function UI.eyebrow(text: string, color: Color3?, props: { [string]: any }?): TextLabel
	return withUpper(function(rest)
		return UI.label(text, 10, color or colors.cyan, UI.fontBold, rest)
	end, props)
end

function UI.button(text: string, color: Color3, onClick: () -> (), props: { [string]: any }?): TextButton
	local button = new("TextButton", {
		Text = text,
		TextSize = 13,
		FontFace = UI.fontBold,
		TextColor3 = colors.goldText,
		BackgroundColor3 = color,
		AutoButtonColor = true,
		Size = UDim2.fromOffset(140, 40),
	}, { UI.corner(9) })
	-- Gold buttons carry the web gradient; it follows later colour changes.
	local sheen = new("UIGradient", { Name = "Sheen", Rotation = 45, Color = GOLD_GRADIENT, Parent = button })
	local function sync()
		sheen.Enabled = button.BackgroundColor3 == colors.amber
	end
	button:GetPropertyChangedSignal("BackgroundColor3"):Connect(sync)
	sync()
	for key, value in props or {} do
		(button :: any)[key] = value
	end
	button.Activated:Connect(onClick)
	return button
end

function UI.ghostButton(text: string, onClick: () -> (), props: { [string]: any }?): TextButton
	local button = UI.button(text, colors.panel2, onClick, props)
	button.TextColor3 = Color3.fromHex("#aebed0")
	UI.stroke(Color3.fromHex("#2b3748")).Parent = button
	return button
end

-- Filter pill: muted, or gold-tinted when active (case-cat-pill).
function UI.pill(text: string, count: number?, active: boolean, onClick: () -> ()): TextButton
	local button = new("TextButton", {
		Text = if count then `{text}   {count}` else text,
		TextSize = 12,
		FontFace = UI.fontBold,
		AutoButtonColor = true,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		BackgroundColor3 = if active then Color3.fromHex("#3a3220") else Color3.fromHex("#0f1620"),
		TextColor3 = if active then colors.goldSoft else Color3.fromHex("#aab8c7"),
	}, {
		UI.corner(9),
		UI.stroke(if active then colors.amber else Color3.fromHex("#263142"), 1, if active then 0.45 else 0),
		UI.padding(0, 14),
	})
	button.Activated:Connect(onClick)
	return button
end

-- Rounded badge ("HOT", "EXCLUSIVE", "CHANCE 0.058%").
function UI.badge(text: string, color: Color3, props: { [string]: any }?): TextLabel
	local badge = UI.label(text, 10, color, UI.fontBold, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		BackgroundTransparency = 0.22,
		BackgroundColor3 = Color3.fromHex("#080e17"),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
	UI.stroke(color, 1, 0.6).Parent = badge
	UI.padding(0, 10).Parent = badge
	badge:SetAttribute("Upper", true)
	for key, value in props or {} do
		(badge :: any)[key] = value
	end
	return badge
end

-- Page hero: big uppercase title with an optional gold word and a subtitle.
function UI.hero(parent: Instance, title: string, subtitle: string?, order: number?, accent: string?): Frame
	local box = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order or 0,
		Parent = parent,
	}, { UI.list(Enum.FillDirection.Vertical, 4) })
	local heading = UI.label("", 44, colors.text, UI.fontBlack, {
		Size = UDim2.new(1, 0, 0, 50),
		RichText = true,
		LayoutOrder = 1,
		Parent = box,
	})
	heading.Text = string.upper(title) .. (if accent then ` <font color="#f6c64a">{string.upper(accent)}</font>` else "")
	if subtitle then
		UI.label(subtitle, 13, colors.muted, UI.font, { LayoutOrder = 2, Parent = box })
	end
	return box
end

function UI.rarityColor(rarity: string): Color3
	local meta = Config.RARITY_META[rarity]
	return if meta then meta.color else Color3.fromHex("#b0c3d9")
end

function UI.rarityName(rarity: string): string
	local meta = Config.RARITY_META[rarity]
	return if meta then meta.name else string.upper(rarity)
end

-- Splits "AK-47 | Redline" into weapon line and finish line.
function UI.splitName(skin: Catalog.Skin): (string, string)
	local weapon, finish = string.match(skin.name, "^(.-)%s*|%s*(.+)$")
	local finishText = finish or skin.name
	if skin.phase ~= "" then
		finishText ..= ` · {skin.phase}`
	end
	return weapon or skin.weapon, finishText
end

export type CardOptions = {
	skin: Catalog.Skin,
	wear: string?,
	price: number?,
	priceText: string?,
	footer: string?,
	size: UDim2?,
	onClick: (() -> ())?,
}

-- Item card in the web's case-contents style: centred, rarity glow along the
-- bottom. Roblox cannot show Steam images, so the weapon name stands where
-- the artwork would be.
function UI.itemCard(options: CardOptions): Frame
	local skin = options.skin
	local color = UI.rarityColor(skin.rarity)
	local weapon, finish = UI.splitName(skin)
	local card = new(if options.onClick then "TextButton" else "Frame", {
		Size = options.size or UDim2.fromOffset(170, 132),
		BackgroundColor3 = Color3.fromHex("#141c28"),
		Text = if options.onClick then "" else nil,
		AutoButtonColor = if options.onClick then true else nil,
		ClipsDescendants = true,
	}, {
		UI.corner(12),
		UI.stroke(colors.border),
		new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.62, 0.64, 0.7)),
		}),
	})
	if options.onClick then
		(card :: any).Activated:Connect(options.onClick)
	end
	-- Rarity glow (web: coloured light under the card).
	new("Frame", {
		Name = "Glow",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0.45, 0),
		Parent = card,
	}, {
		new("UIGradient", {
			Rotation = -90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(0.35, 0.86),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	new("Frame", {
		Name = "RarityBar",
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.new(0.7, 0, 0, 3),
		Parent = card,
	}, { UI.corner(2) })

	local body = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = card,
	}, { UI.padding(8), UI.list(Enum.FillDirection.Vertical, 1, Enum.HorizontalAlignment.Center) })
	local center = Enum.TextXAlignment.Center
	if options.wear then
		UI.label(options.wear, 10, colors.dim, UI.fontBold, { LayoutOrder = 0, TextXAlignment = center, Parent = body })
	end
	-- Weapon in place of the artwork.
	UI.label(string.upper(weapon), 20, color:Lerp(colors.text, 0.35), UI.fontBlack, {
		LayoutOrder = 1,
		TextXAlignment = center,
		TextTransparency = 0.15,
		Size = UDim2.new(1, 0, 0, 24),
		Parent = body,
	})
	UI.label(finish, 13, colors.text, UI.fontBold, {
		LayoutOrder = 2,
		TextXAlignment = center,
		Size = UDim2.new(1, 0, 0, 17),
		Parent = body,
	})
	UI.label(UI.rarityName(skin.rarity), 10, color, UI.fontBold, { LayoutOrder = 3, TextXAlignment = center, Parent = body })
	local priceText = options.priceText or (if options.price then Economy.formatPc(options.price) else "")
	if priceText ~= "" then
		UI.label(priceText, 13, colors.gold, UI.fontBold, { LayoutOrder = 4, TextXAlignment = center, Parent = body })
	end
	if options.footer then
		UI.label(options.footer, 10, colors.muted, UI.font, { LayoutOrder = 5, TextXAlignment = center, Parent = body })
	end
	return card
end

function UI.scroll(props: { [string]: any }?): ScrollingFrame
	local frame = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = Color3.fromHex("#2b3748"),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Size = UDim2.fromScale(1, 1),
	})
	for key, value in props or {} do
		(frame :: any)[key] = value
	end
	return frame
end

function UI.grid(cell: Vector2, gap: number): UIGridLayout
	return new("UIGridLayout", {
		CellSize = UDim2.fromOffset(cell.X, cell.Y),
		CellPadding = UDim2.fromOffset(gap, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	})
end

function UI.textbox(placeholder: string, props: { [string]: any }?): TextBox
	local box = new("TextBox", {
		Text = "",
		PlaceholderText = placeholder,
		PlaceholderColor3 = colors.dim,
		TextColor3 = colors.text,
		TextSize = 13,
		FontFace = UI.font,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundColor3 = colors.panel2,
		Size = UDim2.new(1, 0, 0, 38),
	}, { UI.corner(9), UI.stroke(colors.border), UI.padding(0, 12) })
	for key, value in props or {} do
		(box :: any)[key] = value
	end
	return box
end

-- Marks a card from UI.itemCard as selected or not.
function UI.setSelected(card: GuiObject, selected: boolean)
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if selected then colors.amber else colors.border
		stroke.Thickness = if selected then 2 else 1
	end
end

-- Full-screen shade with a centred modal (web: dark glass dialog).
-- Returns the panel and a close function.
function UI.overlay(gui: Instance, maxSize: Vector2?): (Frame, () -> ())
	local shade = new("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromHex("#03050a"),
		BackgroundTransparency = 0.25,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = gui,
	})
	local panel = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 1, -48),
		BackgroundColor3 = Color3.fromHex("#101722"),
		ZIndex = 21,
		Parent = shade,
	}, {
		UI.corner(18),
		UI.stroke(Color3.fromHex("#2b3748")),
		new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.55, 0.57, 0.62)) }),
		new("UISizeConstraint", { MaxSize = maxSize or Vector2.new(1180, 820) }),
	})
	return panel, function()
		shade:Destroy()
	end
end

function UI.closeButton(parent: Instance, onClose: () -> ()): TextButton
	local button = UI.button("✕", colors.panel2, onClose, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 14),
		Size = UDim2.fromOffset(36, 36),
		TextSize = 16,
		TextColor3 = colors.muted,
		BackgroundTransparency = 1,
		ZIndex = 30,
		Parent = parent,
	})
	return button
end

function UI.clear(container: Instance)
	for _, child in container:GetChildren() do
		if not child:IsA("UIBase") then
			child:Destroy()
		end
	end
end

return UI
