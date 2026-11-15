--!strict
-- Result panel for single-item rounds (upgrade, contract): headline, the
-- item won or missed, a row of figures and action buttons.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared.Catalog)

local UI = require(script.Parent.UI)

local new = UI.new
local colors = UI.colors

export type Action = { label: string, color: Color3?, onClick: (close: () -> ()) -> () }
export type Options = {
	eyebrow: string,
	title: string,
	text: string,
	accent: Color3,
	skin: Catalog.Skin?,
	wear: string?,
	price: number?,
	missed: boolean?,
	metrics: { { label: string, value: string } },
	actions: { Action },
}

local ResultView = {}

function ResultView.show(gui: Instance, options: Options)
	local panel, close = UI.overlay(gui, Vector2.new(640, 560))
	UI.closeButton(panel, close)
	local body = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = panel,
	}, { UI.padding(28), UI.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Center) })

	local center = Enum.TextXAlignment.Center
	UI.label(string.upper(options.eyebrow), 11, colors.cyan, UI.fontBold, { LayoutOrder = 1, TextXAlignment = center, Parent = body })
	UI.label(options.title, 34, options.accent, UI.fontBlack, {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 40),
		TextXAlignment = center,
		Parent = body,
	})
	UI.label(options.text, 14, colors.muted, UI.font, { LayoutOrder = 3, TextXAlignment = center, Parent = body })

	if options.skin then
		local card = UI.itemCard({
			skin = options.skin,
			wear = options.wear,
			price = options.price,
			size = UDim2.fromOffset(220, 150),
		})
		card.LayoutOrder = 4
		if options.missed then
			card.BackgroundTransparency = 0.5
		end
		card.Parent = body
	end

	local metrics = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 56),
		LayoutOrder = 5,
		Parent = body,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, metric in options.metrics do
		new("Frame", {
			BackgroundColor3 = colors.panel2,
			Size = UDim2.fromOffset(134, 56),
			LayoutOrder = index,
			Parent = metrics,
		}, {
			UI.corner(10),
			UI.stroke(colors.border),
			UI.padding(8, 10),
			UI.label(string.upper(metric.label), 9, colors.muted, UI.fontBold),
			UI.label(metric.value, 16, colors.amber, UI.fontBlack, { Position = UDim2.fromOffset(0, 18) }),
		})
	end

	local actions = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 44),
		LayoutOrder = 6,
		Parent = body,
	}, {
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, action in options.actions do
		local handler = function()
			action.onClick(close)
		end
		local button = if action.color
			then UI.button(action.label, action.color, handler)
			else UI.ghostButton(action.label, handler)
		button.AutomaticSize = Enum.AutomaticSize.X
		button.Size = UDim2.fromOffset(0, 44)
		button.LayoutOrder = index
		UI.padding(0, 18).Parent = button
		button.Parent = actions
	end
	return close
end

return ResultView
