--!strict
-- About: how the game works, odds, fairness and the virtual currency.

local UI = require(script.Parent.Parent.UI)

local new = UI.new
local colors = UI.colors

local SECTIONS = {
	{
		title = "ЩО ЦЕ ЗА ГРА",
		body = "ПОТУЖНО DROP — симулятор кейсів зі скінами CS2. Відкривай кейси, апгрейдь предмети, укладай контракти, грай Case Battle, дуелі та Royale з іншими гравцями цього сервера, виконуй завдання й збирай колекції.",
	},
	{
		title = "ВІРТУАЛЬНА ВАЛЮТА",
		body = "PC — ігровий баланс. Його можна заробити в грі або поповнити за Robux у магазині, але не можна вивести чи обміняти на будь-що поза грою. Скіни — віртуальні предмети без грошової цінності і не пов’язані зі Steam.",
	},
	{
		title = "ШАНСИ",
		body = "Ціна кожного кейсу розрахована так, щоб очікуване повернення було близько 88% (не більше 90%), і в кожному кейсі є програшний результат. Шанси кожного предмета видно у вікні кейсу. Зноси FN/MW/FT/WW/BS випадають з вагами 10/18/47/15/10. Шанси ігрові, не офіційні CS2.",
	},
	{
		title = "АПГРЕЙД І КОНТРАКТИ",
		body = "Шанс апгрейду = (внесок ÷ ціль) × 90%, від 0.5% до 80%. Контракт: 5 предметів → 1; з шансом 30% дорожчий (1.05–1.80×), інакше дешевший (0.55–0.95×).",
	},
	{
		title = "ЧЕСНІСТЬ",
		body = "Усі ролли робить сервер Roblox; клієнт лише показує результат. У Case Battle сід публікується як SHA-256 до старту, а після бою його можна перевірити кнопкою «Перевірити сід». Очки тиру рахує сервер за кожним влучанням.",
	},
	{
		title = "ЗБЕРЕЖЕННЯ",
		body = "Профіль зберігається в Roblox і відкритий лише на одному сервері одночасно. Якщо ти вийдеш посеред бою, нагорода чекатиме до наступного входу.",
	},
}

return function(frame: Frame, _context: any)
	local scroll = UI.scroll({ Parent = frame })
	UI.padding(20, 24).Parent = scroll
	UI.list(Enum.FillDirection.Vertical, 16).Parent = scroll
	local hero = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, -8, 0, 96), LayoutOrder = 0, Parent = scroll })
	UI.eyebrow("Правила й безпека", nil, { Size = UDim2.new(0.6, 0, 0, 12), Parent = hero })
	UI.label('ПРО <font color="#f6c64a">ГРУ</font>', 60, colors.text, UI.fontBlack, {
		RichText = true,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(0.6, 0, 0, 64),
		Parent = hero,
	})
	UI.label("ЦЕ ЛИШЕ СИМУЛЯТОР: виграші не виводяться і не мають реальної цінності.", 12, colors.muted, UI.font, {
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
			CellSize = UDim2.new(0.5, -8, 0, 150),
			CellPadding = UDim2.fromOffset(16, 16),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for index, section in SECTIONS do
		new("Frame", {
			BackgroundColor3 = colors.panel,
			LayoutOrder = index,
			Parent = grid,
		}, {
			UI.corner(16),
			UI.stroke(colors.border),
			UI.padding(18, 20),
			UI.label(string.format("%02d", index), 10, colors.amber, UI.fontBold, { Size = UDim2.fromOffset(30, 12) }),
			UI.label(section.title, 16, colors.text, UI.fontBold, { Position = UDim2.fromOffset(0, 16), Size = UDim2.new(1, 0, 0, 22) }),
			UI.label(section.body, 12, Color3.fromHex("#a3afc0"), UI.font, {
				Position = UDim2.fromOffset(0, 44),
				Size = UDim2.new(1, 0, 1, -44),
				TextWrapped = true,
				TextTruncate = Enum.TextTruncate.None,
				TextYAlignment = Enum.TextYAlignment.Top,
			}),
		})
	end
	return nil
end
