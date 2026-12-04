local registry = ix.cityRegistry
local salmon, blue, amber = Color(232, 165, 140), Color(79, 163, 217), Color(217, 164, 65)

-- Индексы существующих терминалов сохраняются в данных карты.
registry.departments = {
	{id = "kvd", name = "КВД", caption = "ВЕДОМСТВЕННЫЙ РЕЕСТР", color = salmon, faction = "gs", signal = true, ledger = true},
	{id = "gik", name = "ГИК", caption = "КАНЦЕЛЯРИЯ", color = blue, faction = "gs", signal = true, ledger = true},
	{id = "gsr", name = "ГСР", caption = "РАБОЧИЙ УЧЁТ", color = amber, faction = "gsr", signal = true, ledger = true},
	{id = "nkt", name = "НКТ", caption = "УЧЁТ ТРУДА", color = amber, faction = "gsr", ledger = true},
	{id = "nkz", name = "НКЗ", caption = "СИГНАЛЫ НОСИТЕЛЕЙ", color = blue, faction = "gsr", signal = true},
	{id = "ors", name = "ОРС", caption = "РАСПРЕДЕЛИТЕЛЬ", color = amber, faction = "gsr", ledger = true},
	{id = "gph", name = "ГПХ", caption = "ХОЗЯЙСТВЕННЫЙ УЧЁТ", color = amber, faction = "gsr", ledger = true},
	{id = "schop", name = "СЧОП", caption = "ЗАКРЫТЫЙ УЗЕЛ", color = salmon, faction = "gs", signal = true},
	{id = "vdk", name = "ВДК", caption = "РЕЕСТР ЯЧЕЕК", color = Color(142, 175, 129), faction = "vdk", signal = true},
	{id = "pack", name = "СТАЯ", caption = "СВЯЗЬ ПОСЕЛЕНИЯ", color = Color(182, 170, 212), faction = "pack", signal = true}
}
registry.byID, registry.byClass = {}, {}
for index, department in ipairs(registry.departments) do
	registry.byID[department.id] = index
end
