local city = ix.wagtailCity
local cfg = city.config
local rules = cfg.archive
local money = ix.currency.Get
local filters = {all = true, service = true, personal = true}
city.ArchiveActions = {diaryOpen = true, diaryWrite = true, payrollOpen = true, payrollPrint = true, payrollDispute = true}

local function diarySnapshot(person, view)
	local notes, events = person.diary or {}, person.log
	local personal = view.filter ~= "service" and #notes or 0
	local service = view.filter ~= "personal" and #events or 0
	local pages = math.max(1, math.ceil((personal + service) / rules.pageSize))
	local page = math.Clamp(view.page, 1, pages)
	local items = {}
	for index = 1, math.min(personal + service, page * rules.pageSize) do
		local manual = service == 0 or personal > 0 and notes[personal].at >= events[service].at
		local row = manual and notes[personal] or events[service]
		if index > (page - 1) * rules.pageSize then
			items[#items + 1] = {date = city.CivicDate(row.at), text = row.detail, personal = manual}
		end
		if manual then personal = personal - 1 else service = service - 1 end
	end
	return {view = "diary", filter = view.filter, page = page, pages = pages, items = items}
end

city.Action("diaryOpen", "Личный дневник", nil, function(_, _, value, session)
	local filter, page = value:match("^(%a+) (%d+)$")
	session.archive = {view = "diary", filter = filters[filter] and filter or "all", page = tonumber(page) or 1}
end)

city.Action("diaryWrite", "Добавить запись", nil, function(_, char, value, session)
	session.archive = {view = "diary", filter = "personal", page = 1}
	local count = utf8.len(value)
	local _, lines = value:gsub("\n", "")
	if not count or count < 3 or lines >= rules.noteLines or #value > rules.noteBytes then
		return "Введите запись из 3 и более символов, до " .. rules.noteLines .. " строк."
	end
	local person = city.Person(char)
	person.diary = person.diary or {}
	local notes = person.diary
	notes[#notes + 1] = {at = city.Now(), detail = value}
	if #notes > rules.notes then table.remove(notes, 1) end
	city.SavePerson(char, person)
	return "Запись сохранена в личном дневнике."
end)

function city.RecordPayroll(person, week, department, base, gross, income, bio)
	person.payroll = person.payroll or {}
	local history = person.payroll
	local row = history[#history]
	if not row or row.week ~= week then
		-- Перевод часов назад не создаёт второй лист за ту же неделю.
		for _, old in ipairs(history) do
			if old.week == week then row = old break end
		end
		if not row or row.week ~= week then
			row = {week = week, departments = {}, shifts = 0, base = 0, gross = 0, income = 0, bio = 0}
			history[#history + 1] = row
			table.sort(history, function(a, b) return a.week < b.week end)
			if #history > rules.payrollWeeks then table.remove(history, 1) end
		end
	end
	row.departments[department] = (row.departments[department] or 0) + 1
	row.shifts = row.shifts + 1
	row.base = city.RoundMoney(row.base + base)
	row.gross = city.RoundMoney(row.gross + gross)
	row.income = city.RoundMoney(row.income + income)
	row.bio = city.RoundMoney(row.bio + bio)
end

function city.RecordPayrollPayout(person, gross, debt, paid)
	person.payrollPayout = {at = city.Now(), gross = gross, debt = debt, paid = paid}
end

local function findWeek(person, week, fallback)
	local history = person.payroll or {}
	if not week then return fallback and history[#history] or nil end
	for _, row in ipairs(history) do
		if row.week == week then return row end
	end
end

local function period(week)
	local first, last = week * cfg.week, (week + 1) * cfg.week - 1
	return city.CivicDate(first):sub(1, 10) .. " — " .. city.CivicDate(last):sub(1, 10)
end

local function periodState(row, now)
	if not row then return "", false end
	local ending = (row.week + 1) * cfg.week
	if now < ending then return "Текущая неделя", false end
	if now >= ending + rules.reviewDays * cfg.day then return "Архив", false end
	return "Неделя закрыта", true
end

local function earnings(row)
	return city.RoundMoney(row.gross - row.income - row.bio)
end

local function payLines(row)
	local lines = {{"Смены", tostring(row.shifts)}, {"Базовый тариф за смены", money(row.base)}}
	local adjustment = city.RoundMoney(row.gross - row.base)
	if adjustment ~= 0 then lines[#lines + 1] = {"Поправки за уровень и усталость", money(adjustment)} end
	lines[#lines + 1] = {"Начислено", money(row.gross)}
	lines[#lines + 1] = {"Подоходный удержан", money(row.income)}
	if row.bio > 0 then lines[#lines + 1] = {"Вычет за биоформу", money(row.bio)} end
	return lines
end

local function selectedWeek(person, session)
	local view = session.archive
	if view and view.view == "payroll" then return findWeek(person, view.week) end
end

local function payoutSnapshot(person)
	local row = person.payrollPayout
	if not row then return end
	return {date = city.CivicDate(row.at), gross = money(row.gross), debt = money(row.debt), paid = money(row.paid)}
end

local function payrollSnapshot(person, session)
	local row = selectedWeek(person, session)
	local history = person.payroll or {}
	local now = city.Now()
	local result = {view = "payroll", weeks = {}, payout = payoutSnapshot(person)}
	for index = #history, 1, -1 do
		local entry = history[index]
		local status = periodState(entry, now)
		result.weeks[#result.weeks + 1] = {tostring(entry.week), period(entry.week) .. " · " .. status}
	end
	if not row then
		local legacy = person.civic and person.civic.lastWage
		if legacy then result.legacy = "Последняя смена до введения листов · " .. money(legacy.gross)
			.. " начислено · " .. city.CivicDate(legacy.at) .. "." end
		return result
	end
	local status, available = periodState(row, now)
	local branch = {}
	for key, shifts in SortedPairs(row.departments) do branch[#branch + 1] = key:upper() .. " · " .. shifts end
	result.week = tostring(row.week)
	result.period = period(row.week)
	result.status = status
	result.departments = table.concat(branch, "  /  ")
	result.lines = payLines(row)
	result.net = money(earnings(row))
	result.printed = row.printed == true
	result.canDispute = available and (session.station == "civic" or session.station == "work")
	result.canPrint = result.canDispute and not result.printed
	return result
end

city.Action("payrollOpen", "Расчётный лист", nil, function(_, char, value, session)
	local input = value:match("^%d+$") and tonumber(value)
	local week = findWeek(city.Person(char), input, value == "")
	session.archive = {view = "payroll", week = week and week.week}
	if value ~= "" and not week then return "Такой недели нет в вашем расчётном архиве." end
end)

city.Action("payrollPrint", "Выдать расчётный лист", nil, function(_, char, _, session)
	local person = city.Person(char)
	local row = selectedWeek(person, session)
	local _, available = periodState(row, city.Now())
	if not row or not available then return "Для печати выберите закрытую неделю за последние 30 игровых дней." end
	if row.printed then return "Бумажная копия за эту неделю уже выдана." end
	local lines = {"Табельная ГСР · расчётный лист", char:GetName(), period(row.week)}
	for _, entry in ipairs(payLines(row)) do lines[#lines + 1] = entry[1] .. " · " .. entry[2] end
	lines[#lines + 1] = "После налогов · " .. money(earnings(row))
	if not city.Give(char, "wagtail_pay_statement", {letter = table.concat(lines, "\n"), week = row.week, taxpayer = char:GetID()}) then
		return "Освободите место в инвентаре."
	end
	row.printed = true
	city.PersonLog(char, "Выдан расчётный лист · " .. period(row.week))
	return "Бумажный лист добавлен в инвентарь."
end)

city.Action("payrollDispute", "Оспорить начисление", nil, function(_, char, value, session)
	local row = selectedWeek(city.Person(char), session)
	local _, available = periodState(row, city.Now())
	if not row or not available then return "Выберите закрытую неделю за последние 30 игровых дней." end
	if #value < 8 then return "Укажите строку листа и причину обращения." end
	return city.SubmitApplication(char, "payroll", "Расчётный лист · " .. period(row.week) .. " · " .. value)
end)

function city.ArchiveSnapshot(char, session)
	local view = session.archive
	if not view then return end
	local person = city.Person(char)
	if view.view == "diary" then return diarySnapshot(person, view) end
	return payrollSnapshot(person, session)
end
