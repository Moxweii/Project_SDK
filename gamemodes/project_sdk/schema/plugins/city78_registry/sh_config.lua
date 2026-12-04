local registry = ix.cityRegistry
local salmon, blue, amber = Color(232, 165, 140), Color(79, 163, 217), Color(217, 164, 65)

-- Порядок первых трёх записей сохраняет терминалы, уже размещённые на картах.
-- Допуск 0 разрешает вход всем подходящим должностям; числовой выдается командой RegistryGrade.
registry.departments = {
	{id = "kvd", name = "КВД", caption = "ВЕДОМСТВЕННЫЙ РЕЕСТР", color = salmon,
		chip = {kvd = true, kpgb = true, ms = true}, pin = {gik = true, gsr = true, schop = true, bsms = true},
		approval = {bsms = true}, grade = 0, digits = 4, lock = 60, signal = true, ledger = true},
	{id = "gik", name = "ГИК", caption = "КАНЦЕЛЯРИЯ", color = blue,
		chip = {gik = true}, pin = {kvd = true, gsr = true, schop = true},
		grade = 0, digits = 4, lock = 60, signal = true, ledger = true},
	{id = "gsr", name = "ГСР", caption = "РАБОЧИЙ УЧЁТ", color = amber,
		chip = {gsr = true}, pin = {gik = true, kvd = true},
		grade = 0, digits = 4, lock = 60, signal = true, ledger = true},
	{id = "nkt", name = "НКТ", caption = "УЧЁТ ТРУДА", color = amber,
		chip = {nkt = true}, pin = {gik = true, kvd = true},
		grade = 0, digits = 4, lock = 60, ledger = true},
	{id = "nkz", name = "НКЗ", caption = "СИГНАЛЫ НОСИТЕЛЕЙ", color = blue,
		chip = {nkz = true}, pin = {gik = true, kvd = true},
		grade = 0, digits = 4, lock = 60, signal = true},
	{id = "ors", name = "ОРС", caption = "РАСПРЕДЕЛИТЕЛЬ", color = amber,
		chip = {ors = true}, pin = {gik = true, nkt = true},
		grade = 0, digits = 4, lock = 60, ledger = true},
	{id = "gph", name = "ГПХ", caption = "ХОЗЯЙСТВЕННЫЙ УЧЁТ", color = amber,
		chip = {gph = true}, pin = {gik = true, kvd = true},
		grade = 0, digits = 4, lock = 60, ledger = true},
	{id = "schop", name = "СЧОП", caption = "ЗАКРЫТЫЙ УЗЕЛ", color = salmon,
		chip = {schop = true}, pin = {osnksh = true}, cosign = "osnksh",
		grade = 0, digits = 4, lock = 60, signal = true},
	{id = "vdk", name = "ВДК", caption = "РЕЕСТР ЯЧЕЕК", color = Color(142, 175, 129),
		chip = {}, pin = {}, cohort = "vdk", grade = 0, digits = 4, lock = 60, signal = true},
	{id = "pack", name = "СТАЯ", caption = "СВЯЗЬ ПОСЕЛЕНИЯ", color = Color(182, 170, 212),
		chip = {}, pin = {}, cohort = "pack", grade = 0, digits = 4, lock = 60, signal = true}
}
registry.byID, registry.byClass = {}, {}
for index, department in ipairs(registry.departments) do
	registry.byID[department.id] = index
end
