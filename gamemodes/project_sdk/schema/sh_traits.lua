local traits = {
	min = 1, max = 8, neutral = 4, budget = 24,
	list = {
		{key = "strength", name = "Сила", desc = "Физическая сила в её грубой форме. Высокое значение идеально для брутальных персонажей и влияет на показатель переносимого веса."},
		{key = "agility", name = "Ловкость", desc = "Выносливость отражает уровень физической подготовки. От нее зависят максимальный запас выносливости и время ее восстановления."},
		{key = "intelligence", name = "Интеллект", desc = "Интеллект отражает уровень знаний, мудрость и скорость мышления. Он важен для любого персонажа, влияет на возможность создания предметов. Чем выше интеллект, тем сложнее предметы вы сможете сделать."},
		{key = "attention", name = "Внимательность", desc = "Внимательность определяет, насколько хорошо персонаж видит, слышит и улавливает детали. Оно критично для создания некоторых вещей а также поиска лута."},
		{key = "composure", name = "Стрессоустойчивость", desc = "Помогает сохранять самообладание. Стресс от ранений, боли, голода и холода накапливается медленнее."},
		{key = "toughness", name = "Стойкость", desc = "Снижает скорость переохлаждения и ускоряет восстановление лёгких травм при нормальном питании и питье."},
		{key = "medical", name = "Медицина", min = 0, default = 0, desc = "Начальная медицинская подготовка. Навык растёт при лечении. Опытные медики получают доступ к диагностике и реанимации."}
	}
}
ix.wagtailTraits = traits

local byKey = {}
for _, field in ipairs(traits.list) do byKey[field.key] = field end

local function valid(value, field)
	return type(value) == "number" and value >= (field.min or traits.min) and value <= traits.max and value % 1 == 0
end

function traits.Defaults()
	local result = {}
	for _, field in ipairs(traits.list) do result[field.key] = field.default or traits.neutral end
	return result
end

function traits.Get(character, key)
	local data = character and character:GetData("wagtailTraits")
	local value = type(data) == "table" and data[key]
	local field = byKey[key]
	return field and (valid(value, field) and value or field.default or traits.neutral) or traits.neutral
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
			if number == nil and field.default ~= nil then number = field.default end
			if not valid(number, field) then
				return false, "wagtailTraitsRange", field.name, field.min or traits.min, traits.max
			end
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
		if values.medical == nil then values.medical = 0 end
		return traits.DrawCard(container, values, function() payload:Set("wagtailTraits", values) end)
	end
})

-- Родные атрибуты продолжают расти при игре. Стартовые значения выводятся из одной анкеты.
local attributes = ix.char.vars and ix.char.vars.attributes
if attributes then
	attributes.ShouldDisplay = function() return false end
	attributes.OnValidate = function(_, _, payload)
		local values = payload.wagtailTraits or traits.Defaults()
		local strength = math.max(0, values.strength - traits.neutral)
		local agility = math.max(0, values.agility - traits.neutral)
		return {str = strength * 2, ["end"] = agility, stm = agility, medical = values.medical or 0}
	end
end

ix.util.Include("cl_traits.lua")
