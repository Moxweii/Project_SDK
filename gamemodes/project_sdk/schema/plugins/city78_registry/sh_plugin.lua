PLUGIN.name = "Ведомственный реестр"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Терминалы ведомств с допуском по чипу или PIN."

ix.cityRegistry = {
	entity = "ix_city78_registry", state = "wagtailRegistryStateV3", input = "wagtailRegistryInputV3",
	width = 600, height = 362, scale = 0.077, distance = 144, entries = 48,
	lightRange = 220, fadeIn = 0.45, focusTime = 0.3, scanTime = 1.5, confirmTime = 24,
	states = {closed = 0, pin = 1, deniedPIN = 2, locked = 3, unset = 4,
		records = 5, reading = 6, granted = 7, denied = 8, second = 9, waiting = 10},
	reasons = {"НЕТ ДОПУСКА", "ЧИП НЕ НАЙДЕН", "ЧИП ОГРАНИЧЕН", "ЧИП ЗАБЛОКИРОВАН",
		"СИГНАЛ ПОТЕРЯН", "НУЖНА ЗАЯВКА", "НЕДОСТАТОЧНЫЙ РАНГ", "ВТОРОЙ КЛЮЧ НЕ ПОЛУЧЕН"},
	hints = {"Проверьте фракцию и должность в личном деле.", "Для входа нужен установленный чип.",
		"Для входа нужен исправный чип.", "Обратитесь к сотруднику вашего ведомства.",
		"Восстановите связь чипа и откройте терминал заново.", "Запросите допуск у администратора.",
		"Обратитесь за допуском к руководителю.", "Откройте терминал заново и позовите второго сотрудника."},
	status = {"В сети", "Слабый сигнал", "Потеря сигнала", "Отключён", "Вне карты", "Утрачен"}
}
local registry = ix.cityRegistry
ix.util.Include("sh_config.lua")
ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")

if SERVER then resource.AddFile("resource/fonts/IBMPlexMono-Medium.ttf") end

function registry.Surface(entity)
	local angles = entity:GetAngles()
	local position = entity:GetPos() + angles:Forward() * 18 + angles:Right() * 23 + angles:Up() * 66
	angles:RotateAroundAxis(angles:Up(), 90)
	angles:RotateAroundAxis(angles:Forward(), 76)
	return position, angles
end


function registry.IsEntity(entity)
	if not IsValid(entity) then return false end
	local class = entity:GetClass()
	return class == registry.entity or registry.byClass[class] ~= nil
end

function registry.Department(entity)
	if not registry.IsEntity(entity) then return end
	local index = entity:GetDepartment()
	if registry.departments[index] then return index end
	return registry.byClass[entity:GetClass()]
end

for index, department in ipairs(registry.departments) do
	local class = registry.entity .. "_" .. department.id
	registry.byClass[class] = index
	if scripted_ents then
		scripted_ents.Register({
			Base = registry.entity, Type = "anim", PrintName = "Терминал / " .. department.name,
			Category = "Project Wagtail", Spawnable = true, AdminOnly = true, WagtailDepartment = index
		}, class)
	end
end
