local species = {
	{
		id = "human",
		name = "Человек",
		description = "В городе живут люди со всей округи. Одни выросли здесь, другие приехали на работу и остались."
	},
	{
		id = "tailed",
		name = "Хвостатый",
		description = "Хвостатые — выходцы из проекта «ЛАПА» и их потомки. Многие с детства живут в городе, учатся и работают здесь."
	}
}

local byID = {}

for _, entry in ipairs(species) do
	entry.portrait = "project_sdk/characters/" .. entry.id .. ".jpg"
	byID[entry.id] = entry

	if SERVER then resource.AddFile("materials/" .. entry.portrait) end
end

Schema.characterSpecies = species

function Schema:ShouldShowCreationFaction(faction)
	return faction.uniqueID == "resident"
end

ix.char.RegisterVar("projectSDKSpecies", {
	index = 0.5,
	default = "human",
	bNoDisplay = true,
	bNoNetworking = true,
	bNotModifiable = true,
	OnGet = function(character)
		local id = character:GetData("projectSDKSpecies", "human")
		return byID[id] and id or "human"
	end,
	OnValidate = function(_, value)
		if not isstring(value) or not byID[value] then return false, "Выберите расу персонажа." end

		return value
	end,
	OnAdjust = function(_, _, _, value, adjusted)
		adjusted.data = adjusted.data or {}
		adjusted.data.projectSDKSpecies = value
	end
})

function Schema:GetSpeciesInfo(character)
	return byID[character:GetProjectSDKSpecies()]
end
