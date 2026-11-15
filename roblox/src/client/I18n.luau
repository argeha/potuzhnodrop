--!strict
-- In-game languages: English (default), Ukrainian (the source language of
-- the code) and Spanish.
--
-- The UI is written in Ukrainian. Instead of wrapping every string, the
-- translator watches every TextLabel / TextButton (and TextBox placeholder)
-- under the game's ScreenGui and swaps the Ukrainian text for the chosen
-- language as it appears or changes. Interpolated texts are matched against
-- templates ("Раунд {1} / {2}"), and composite texts are split on " · " and
-- " | " as a fallback. The original text of each label is remembered, so the
-- language can be switched live.

local Locales = require(script.Parent.Locales)

local I18n = {}

export type Lang = "en" | "uk" | "es"
I18n.LANGS = {
	{ id = "en", name = "English", flag = "🇬🇧" },
	{ id = "uk", name = "Українська", flag = "🇺🇦" },
	{ id = "es", name = "Español", flag = "🇪🇸" },
}

I18n.lang = "en" :: string
local changedEvent = Instance.new("BindableEvent")
I18n.changed = changedEvent.Event

type Template = { pattern: string, slots: number, out: string }
type Dict = { exact: { [string]: string }, templates: { Template } }

local dicts: { [string]: Dict } = {}

local MAGIC = "([%^%$%(%)%%%.%[%]%*%+%-%?])"

-- "Шанс %.2f%%" / "Раунд {1} / {2}" -> Lua pattern with one capture per slot.
local function compile(source: string): (string?, number)
	local slots = 0
	local pattern = ""
	local i = 1
	local length = #source
	while i <= length do
		local brace = string.match(source, "^{%d+}", i)
		local spec = string.match(source, "^%%[-0-9.]*[dsf]", i)
		if brace then
			slots += 1
			pattern ..= "(.-)"
			i += #brace
		elseif string.sub(source, i, i + 1) == "%%" then
			pattern ..= "%%"
			i += 2
		elseif spec then
			slots += 1
			pattern ..= "(.-)"
			i += #spec
		else
			local char = string.sub(source, i, i)
			pattern ..= (string.gsub(char, MAGIC, "%%%1"))
			i += 1
		end
	end
	if slots == 0 then
		return nil, 0
	end
	return "^" .. pattern .. "$", slots
end

local function literal(text: string): string
	-- Translations use {n} only; turn printf-only sources' %% into %.
	return text
end

local function add(dict: Dict, source: string, out: string)
	local pattern, slots = compile(source)
	if pattern then
		table.insert(dict.templates, { pattern = pattern, slots = slots, out = out })
	else
		local plain = string.gsub(source, "%%%%", "%%")
		if dict.exact[plain] == nil then
			dict.exact[plain] = literal(out)
		end
	end
end

local function split(text: string, separator: string): { string }
	local parts = {}
	local start = 1
	while true do
		local from, to = string.find(text, separator, start, true)
		if not from then
			table.insert(parts, string.sub(text, start))
			return parts
		end
		table.insert(parts, string.sub(text, start, from - 1))
		start = to + 1
	end
end

local function build(column: number): Dict
	local dict: Dict = { exact = {}, templates = {} }
	for _, row in Locales do
		add(dict, row[1], row[column])
	end
	-- Segments of composite strings, so split titles ("Щоденні · Завдання"
	-- shown as two labels) translate too.
	for _, row in Locales do
		for _, separator in { " | ", " · " } do
			local from, to = split(row[1], separator), split(row[column], separator)
			if #from > 1 and #from == #to then
				for index, part in from do
					local trimmed = string.match(part, "^%s*(.-)%s*$") :: string
					local target = string.match(to[index], "^%s*(.-)%s*$") :: string
					if trimmed ~= "" and string.find(trimmed, "[\208\209\210]") then
						add(dict, trimmed, target)
					end
				end
			end
		end
	end
	-- Longer templates first: more specific matches win.
	table.sort(dict.templates, function(a, b)
		return #a.pattern > #b.pattern
	end)
	return dict
end

local function dict(lang: string): Dict?
	if lang == "uk" then
		return nil
	end
	if not dicts[lang] then
		dicts[lang] = build(if lang == "es" then 3 else 2)
	end
	return dicts[lang]
end

local function hasCyrillic(text: string): boolean
	return string.find(text, "[\208\209\210]") ~= nil
end

local SPANISH_UPPER = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ", ["ü"] = "Ü" }

function I18n.upper(text: string): string
	local out = string.upper(text)
	for lower, upper in SPANISH_UPPER do
		out = string.gsub(out, lower, upper)
	end
	if string.find(out, "[\208\209\210]") then
		-- Cyrillic: а-я, ѐ-џ and ґ to capitals (string.upper is ASCII-only).
		local ok, mapped = pcall(function()
			local chars = {}
			for _, code in utf8.codes(out) do
				if code >= 0x430 and code <= 0x44F then
					code -= 0x20
				elseif code >= 0x450 and code <= 0x45F then
					code -= 0x50
				elseif code == 0x491 then
					code = 0x490
				end
				table.insert(chars, utf8.char(code))
			end
			return table.concat(chars)
		end)
		if ok then
			out = mapped
		end
	end
	return out
end

-- True when every Cyrillic letter is uppercase (a caps label like "БАЛАНС").
local function isCaps(text: string): boolean
	local upper, lower = 0, 0
	for _, code in utf8.codes(text) do
		if (code >= 0x430 and code <= 0x45F) or code == 0x491 then
			lower += 1
		elseif (code >= 0x400 and code <= 0x42F) or code == 0x490 then
			upper += 1
		end
	end
	return upper > 0 and lower == 0
end

local cache: { [string]: { [string]: string } } = {}
local CACHE_LIMIT = 4000
local cacheSize = 0

local translate: (string, number?) -> string

local function translateRaw(text: string, depth: number): string
	local d = dict(I18n.lang)
	if not d or not hasCyrillic(text) then
		return text
	end
	local exact = d.exact[text]
	if exact then
		return exact
	end
	-- Keep surrounding spaces / newlines.
	local lead, core, trail = string.match(text, "^(%s*)(.-)(%s*)$")
	if core and core ~= text and core ~= "" then
		local inner = d.exact[core :: string]
		if inner then
			return (lead :: string) .. inner .. (trail :: string)
		end
	end
	-- "•  Лише підтримка …": an exact entry after a symbol prefix wins over
	-- loose templates such as "{1} кейсів".
	local firstCyr = string.find(text, "[\208\209\210]")
	if firstCyr and firstCyr > 1 and string.sub(text, firstCyr - 1, firstCyr - 1) == " " then
		local hit = d.exact[string.sub(text, firstCyr)]
		if hit then
			return string.sub(text, 1, firstCyr - 1) .. hit
		end
	end
	for _, template in d.templates do
		local captures = { string.match(text, template.pattern) }
		if #captures == template.slots then
			local out = string.gsub(template.out, "{(%d+)}", function(index)
				local value = captures[tonumber(index) :: number]
				if value == nil then
					return ""
				end
				return if hasCyrillic(value) and depth < 3 then translate(value, depth + 1) else value
			end)
			return out
		end
	end
	if depth < 3 then
		-- "⇧  Внесок", "🎒  Інвентар": symbol prefix + text.
		-- Try each split after a space in the leading non-Cyrillic run
		-- ("•  ×2 XP за …" → "×2 XP за …").
		local firstCyrillic = string.find(text, "[\208\209\210]") or 1
		for index = 2, firstCyrillic do
			if string.sub(text, index - 1, index - 1) == " " and string.sub(text, index, index) ~= " " then
				local rest = string.sub(text, index)
				local inner = translate(rest, depth + 1)
				if inner ~= rest then
					return string.sub(text, 1, index - 1) .. inner
				end
			end
		end
		-- "Всі кейси   16": text + a trailing count.
		local head, count = string.match(text, "^(.-)(%s+[%d%.,/ ]+)$")
		if head and head ~= "" then
			local inner = translate(head :: string, depth + 1)
			if inner ~= head then
				return inner .. (count :: string)
			end
		end
		for _, separator in { " | ", " · ", "\n" } do
			if string.find(text, separator, 1, true) then
				local parts = split(text, separator)
				for index, part in parts do
					parts[index] = translate(part, depth + 1)
				end
				return table.concat(parts, separator)
			end
		end
	end
	return text
end

translate = function(text: string, depth: number?): string
	local lang = I18n.lang
	if lang == "uk" or not hasCyrillic(text) then
		return text
	end
	local byLang = cache[lang]
	if not byLang then
		byLang = {}
		cache[lang] = byLang
	end
	local hit = byLang[text]
	if hit then
		return hit
	end
	local out = translateRaw(text, depth or 0)
	if isCaps(text) then
		out = I18n.upper(out)
	end
	if cacheSize > CACHE_LIMIT then
		cache = {}
		cacheSize = 0
		byLang = {}
		cache[lang] = byLang
	end
	byLang[text] = out
	cacheSize += 1
	return out
end

I18n.t = function(text: string): string
	return translate(text)
end

-- Live translation of a GUI tree ----------------------------------------------------

local sources: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local outputs: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local placeholderSources: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any

local function render(object: Instance)
	local source = sources[object]
	if source == nil then
		return
	end
	local out = translate(source)
	if object:GetAttribute("Upper") then
		out = I18n.upper(out)
	end
	outputs[object] = out
	if (object :: any).Text ~= out then
		(object :: any).Text = out
	end
end

local function track(object: Instance)
	if object:IsA("TextBox") then
		placeholderSources[object] = object.PlaceholderText
		object.PlaceholderText = translate(object.PlaceholderText)
		return
	end
	if not (object:IsA("TextLabel") or object:IsA("TextButton")) then
		return
	end
	local function update()
		local current = (object :: any).Text :: string
		if current == outputs[object] then
			return
		end
		sources[object] = current
		render(object)
	end
	update()
	object:GetPropertyChangedSignal("Text"):Connect(update)
end

function I18n.watch(root: Instance)
	for _, object in root:GetDescendants() do
		track(object)
	end
	root.DescendantAdded:Connect(track)
end

function I18n.set(lang: string)
	if lang ~= "en" and lang ~= "uk" and lang ~= "es" then
		lang = "en"
	end
	if lang == I18n.lang then
		return
	end
	I18n.lang = lang
	for object in sources do
		if object.Parent then
			render(object)
		end
	end
	for object, source in placeholderSources do
		if object.Parent then
			(object :: TextBox).PlaceholderText = translate(source)
		end
	end
	changedEvent:Fire(lang)
end

return I18n
