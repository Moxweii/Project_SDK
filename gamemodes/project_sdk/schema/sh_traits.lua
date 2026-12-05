local traits = {
	min = 1, max = 8, neutral = 4, budget = 24,
	list = {
		{key = "strength", name = "Сила", desc = "Физическая сила в её грубой форме. Высокое значение идеально для брутальных персонажей и влияет на показатель переносимого веса."},
		{key = "agility", name = "Ловкость", desc = "Выносливость отражает уровень физической подготовки. От нее зависят максимальный запас выносливости и время ее восстановления."},
		{key = "intelligence", name = "Интеллект", desc = "Интеллект отражает уровень знаний, мудрость и скорость мышления. Он важен для любого персонажа, влияет на возможность создания предметов. Чем выше интеллект, тем сложнее предметы вы сможете сделать."},
		{key = "attention", name = "Внимательность", desc = "Внимательность определяет, насколько хорошо персонаж видит, слышит и улавливает детали. Оно критично для создания некоторых вещей а также поиска лута."},
		{key = "composure", name = "Стрессоустойчивость", desc = "Помогает сохранять самообладание. Стресс от ранений, боли, голода и холода накапливается медленнее."},
		{key = "toughness", name = "Стойкость", desc = "Снижает скорость переохлаждения и ускоряет восстановление лёгких травм при нормальном питании и питье."}
	}
}
ix.wagtailTraits = traits

local function valid(value)
	return type(value) == "number" and value >= traits.min and value <= traits.max and value % 1 == 0
end

function traits.Defaults()
	local result = {}
	for _, field in ipairs(traits.list) do result[field.key] = traits.neutral end
	return result
end

function traits.Get(character, key)
	local data = character and character:GetData("wagtailTraits")
	local value = type(data) == "table" and data[key]
	return valid(value) and value or traits.neutral
end

function traits.Offset(character, key)
	return traits.Get(character, key) - traits.neutral
end

function traits.StaminaCapacity(character)
	return 100 + 6 * traits.Offset(character, "agility")
end

function Schema:AdjustStaminaOffset(client, offset)
	local character = client:GetCharacter()
	local agility = traits.Offset(character, "agility")
	local rate = offset > 0 and 1 + 0.12 * agility or 1
	return offset * rate * 100 / traits.StaminaCapacity(character)
end

ix.lang.AddTable("russian", {wagtailTraits = "Характеристики", wagtailTraitsRange = "%s — целое число от %d до %d.",
	wagtailTraitsBudget = "Распределите ровно %d очка характеристик."})
ix.lang.AddTable("english", {wagtailTraits = "Characteristics", wagtailTraitsRange = "%s must be an integer from %d to %d.",
	wagtailTraitsBudget = "Allocate exactly %d characteristic points."})

ix.char.RegisterVar("wagtailTraits", {
	index = 3.5, category = "attributes", bNoNetworking = true, bNotModifiable = true,
	OnValidate = function(_, value)
		if value == nil then return traits.Defaults() end
		if type(value) ~= "table" then return false, "wagtailTraitsBudget", traits.budget end
		local clean, sum = {}, 0
		for _, field in ipairs(traits.list) do
			local number = value[field.key]
			if not valid(number) then return false, "wagtailTraitsRange", field.name, traits.min, traits.max end
			clean[field.key] = number
			sum = sum + number
		end
		if sum ~= traits.budget then return false, "wagtailTraitsBudget", traits.budget end
		return clean
	end,
	OnAdjust = function(_, _, payload, _, adjusted)
		adjusted.data = adjusted.data or {}
		adjusted.data.wagtailTraits = payload.wagtailTraits
	end,
	OnDisplay = function(_, container, payload)
		local values = payload.wagtailTraits or traits.Defaults()
		return traits.DrawCard(container, values, function() payload:Set("wagtailTraits", values) end)
	end
})

ix.util.Include("cl_traits.lua")
