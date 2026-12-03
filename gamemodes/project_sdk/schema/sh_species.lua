local species = {
	{
		id = "human",
		name = "Человек",
		description = "Жители города. Городской учёт открывает доступ к сменам, пайкам и службе."
	},
	{
		id = "tailed",
		name = "Хвостатый",
		description = "Выходцы проекта «ЛАПА». Часть живёт в городе, часть нашла укрытие у Вольных стай."
	}
}

local byID = {}

for _, entry in ipairs(species) do
	entry.portrait = "project_sdk/characters/" .. entry.id .. ".jpg"
	byID[entry.id] = entry

	if SERVER then resource.AddFile("materials/" .. entry.portrait) end
end

Schema.characterSpecies = species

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
