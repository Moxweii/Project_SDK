local med = PLUGIN.medical
local category = "scavCategory"
local function option(id, kind, value, data)
	data = data or {}
	data.category = category
	ix.option.Add(id, kind, value, data)
end

option("scavhudEnabled", ix.type.bool, true)
option("scavhudEffects", ix.type.bool, true)
option("scavhudScale", ix.type.number, 1, {min = 0.7, max = 1.5, decimals = 2})
option("scavhudPosition", ix.type.array, "left", {populate = function()
	return {left = L("scavLeft"), right = L("scavRight"), top = L("scavTopLeft")}
end})
option("scavhudSounds", ix.type.bool, true)
option("scavhudColor", ix.type.array, "green", {populate = function()
	return {green = L("scavGreen"), amber = L("scavAmber"), blue = L("scavBlue")}
end})
option("scavhudShowECG", ix.type.bool, true)
option("scavhudMedKey", ix.type.array, tostring(KEY_H), {populate = function()
	local keys = {}
	for key = KEY_A, KEY_Z do
		local name = input.GetKeyName(key)
		if name then keys[tostring(key)] = name:upper() end
	end
	return keys
end})

med.font = {small = "ScavHUDSmall", normal = "ScavHUDNormal", header = "ScavHUDHeader",
	big = "ScavHUDBig", field = "ScavHUDField", ui = "ScavHUDInterface", uiSmall = "ScavHUDInterfaceSmall",
	uiBold = "ScavHUDInterfaceBold", uiTitle = "ScavHUDInterfaceTitle"}
local sizes = {small = 12, normal = 16, header = 22, big = 32}
local interfaceFonts = {ui = {17, 500, 13}, uiSmall = {14, 500, 12}, uiBold = {18, 700, 14}, uiTitle = {24, 700, 17}}
local fontScale

function med.UpdateFonts()
	local scale = math.Clamp(ScrH() / 1080 * ix.option.Get("scavhudScale", 1), 0.45, 2)
	med.scale = scale
	if scale == fontScale then return end
	fontScale = scale
	local font = file.Exists("resource/fonts/PressStart2P-Regular.ttf", "GAME") and "Press Start 2P" or "Lucida Console"
	for role, size in pairs(sizes) do
		surface.CreateFont(med.font[role], {font = font, size = math.max(8, math.Round(scale * size)),
			antialias = false, extended = true, weight = 400})
	end
	for role, spec in pairs(interfaceFonts) do
		surface.CreateFont(med.font[role], {font = "Roboto", size = math.max(spec[3], math.Round(scale * spec[1])),
			weight = spec[2], extended = true, antialias = true})
	end
	surface.CreateFont(med.font.field, {font = "Georgia", size = math.max(12, math.Round(scale * 17)),
		weight = 600, italic = true, antialias = true, extended = true})
end

function med.Key()
	return tonumber(ix.option.Get("scavhudMedKey", tostring(KEY_H))) or KEY_H
end

med.UpdateFonts()
