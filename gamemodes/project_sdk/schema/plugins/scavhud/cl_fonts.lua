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

function med.Key()
	return tonumber(ix.option.Get("scavhudMedKey", tostring(KEY_H))) or KEY_H
end

med.UpdateFonts()
