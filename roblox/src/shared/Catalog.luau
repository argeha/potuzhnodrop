--!strict
-- Parsed CS2 skin catalogue. Same source and filters as the web catalogue
-- (js/app.js normalizeCatalogSkin), baked in by scripts/build-roblox-catalog.mjs.

export type Skin = {
	id: string,
	name: string,
	weapon: string,
	category: string,
	rarity: string,
	wears: { string },
	phase: string,
	index: number,
}

local Catalog = {}

local skins: { Skin } = {}
local byId: { [string]: Skin } = {}

for _, chunk in require(script.Parent.CatalogData) :: { string } do
	for line in string.gmatch(chunk, "[^\n]+") do
		local fields = string.split(line, "\t")
		if #fields < 5 then
			continue
		end
		local wears = {}
		if fields[6] and fields[6] ~= "" then
			wears = string.split(fields[6], ",")
		end
		local skin: Skin = {
			id = fields[1],
			name = fields[2],
			weapon = fields[3],
			category = fields[4],
			rarity = fields[5],
			wears = wears,
			phase = fields[7] or "",
			index = #skins + 1,
		}
		table.insert(skins, skin)
		byId[skin.id] = skin
	end
end

Catalog.skins = skins
Catalog.byId = byId

local function lower(value: string): string
	return string.lower(value)
end

function Catalog.nameIncludes(skin: Skin, ...: string): boolean
	local name = lower(skin.name)
	for _, part in { ... } do
		if string.find(name, lower(part), 1, true) then
			return true
		end
	end
	return false
end

function Catalog.isGlove(skin: Skin): boolean
	return skin.category == "Gloves"
		or Catalog.nameIncludes(skin, "Gloves", "Hand Wraps", "Hydra Gloves", "Bloodhound Gloves")
end

function Catalog.isKnife(skin: Skin): boolean
	return skin.category == "Knives" or (string.find(skin.name, "^★%s") ~= nil and not Catalog.isGlove(skin))
end

function Catalog.isWeapon(skin: Skin): boolean
	return not Catalog.isKnife(skin) and not Catalog.isGlove(skin)
end

function Catalog.displayName(skin: { name: string, phase: string? }): string
	if skin.phase and skin.phase ~= "" then
		return `{skin.name} ({skin.phase})`
	end
	return skin.name
end

return Catalog
