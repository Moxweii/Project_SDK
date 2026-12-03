local PLUGIN = PLUGIN

PLUGIN.name = "Накладная № 78"
PLUGIN.description = "Учёт выдачи лекарств со склада и приёмки больницей."

ix.util.Include("sv_plugin.lua")

local commands = {
	{"SupplyRole", "AssignRole", "Назначить роль снабжения. Роли: medic, warehouse, courier, none.",
		{ix.type.character, ix.type.string}, {"персонаж", "роль"}, true},
	{"SupplyRestock", "Restock", "Пополнить склад лекарствами.",
		{ix.type.number}, {"количество"}, true},
	{"SupplyRequest", "Request", "Запросить лекарства для больницы.",
		{ix.type.number}, {"количество"}},
	{"SupplyReserve", "Reserve", "Зарезервировать лекарства по накладной.",
		{ix.type.number}, {"номер"}},
	{"SupplyIssue", "Issue", "Выдать зарезервированный груз курьеру.",
		{ix.type.number, ix.type.character}, {"номер", "курьер"}},
	{"SupplyDeliver", "Deliver", "Отметить прибытие груза в больницу.",
		{ix.type.number}, {"номер"}},
	{"SupplyReceive", "Receive", "Подтвердить приёмку прибывшего груза.",
		{ix.type.number}, {"номер"}},
	{"SupplyCancel", "Cancel", "Отменить свою заявку до выдачи груза.",
		{ix.type.number}, {"номер"}},
	{"SupplyClose", "Close", "Закрыть незавершённую накладную.",
		{ix.type.number}, {"номер"}, true},
	{"SupplyOrder", "ShowOrder", "Посмотреть состояние накладной.",
		{ix.type.number}, {"номер"}},
	{"SupplyStatus", "ShowStatus", "Посмотреть складской остаток и последние накладные."}
}

for _, entry in ipairs(commands) do
	local name, method, description, arguments, argumentNames, adminOnly = unpack(entry)

	ix.command.Add(name, {
		description = description,
		arguments = arguments,
		argumentNames = argumentNames,
		adminOnly = adminOnly,
		OnRun = function(_, client, ...)
			if not PLUGIN.supply then return "Учёт снабжения ещё не загрузился." end

			return PLUGIN[method](PLUGIN, client, ...)
		end
	})
end
