local city = ix.wagtailCity
local cfg = city.config
local function actorRole(client, char, roles)
	return client:IsAdmin() or roles[city.Job(char)] == true
end

local function admin(client) return client:IsAdmin() end
local function departments(...)
	local allow = {}
	for _, id in ipairs({...}) do allow[id] = true end
	return function(client, char) return actorRole(client, char, allow) end
end

local court, clinic, engineering = departments("kvd", "gik", "kpgb", "ms"), departments("nkz"), departments("gph")
local managers = departments("nkt", "gik", "kvd", "kpgb", "nkz", "ors", "gph")
local function itemName(id)
	local item = ix.item.list[id]
	return item and item.name or id
end

local function integer(text, cap)
	local n = tonumber(text)
	if n and n >= 1 and n <= (cap or 10000000) and n == math.floor(n) then return n end
end

local function moneyAmount(input, cap)
	if input == nil then return end
	local amount = (ix.currency.ParseAmount or tonumber)(input)
	if amount and amount >= 0.01 and amount <= cap then return amount end
end

local function activeCharacter(id)
	for _, player in player.Iterator() do
		local char = player:GetCharacter()
		if char and char:GetID() == id then return char, player end
	end
end
city.ActiveCharacter = activeCharacter

local function findByID(rows, id)
	for index, row in ipairs(rows) do if row.id == id then return row, index end end
end

local function paid(char, price)
	if not char:HasMoney(price) then return false end
	char:TakeMoney(price)
	city.Budget(price)
	return true
end
city.PayCash = paid

city.Action("paperLetter", "Написать бумажное письмо", "Текст письма · бумага стоит 0,60 ₽", function(_, char, value)
	if #value < 4 then return "Введите текст письма." end
	local cost = 0.60
	if not char:HasMoney(cost) then return "Бумага стоит " .. ix.currency.Get(cost) .. "." end
	if not city.Give(char, "wagtail_letter", {letter = "От " .. char:GetName() .. ". " .. value}) then
		return "Освободите место в инвентаре."
	end
	paid(char, cost)
	return "Письмо у вас в инвентаре. Его можно передать вручную."
end)

local vouchers = {
	bath = {item = "wagtail_bath_voucher", price = 1.80},
	meal = {item = "wagtail_meal_voucher", price = 23.50}
}
city.Action("buyVoucher", "Купить бумажный талон", "Выберите талон", function(_, char, value)
	local voucher = vouchers[value]
	if not voucher then return "Выберите bath или meal." end
	if not char:HasMoney(voucher.price) then return "Стоимость талона · " .. ix.currency.Get(voucher.price) .. "." end
	if not city.Give(char, voucher.item) then return "Освободите место в инвентаре." end
	paid(char, voucher.price)
	return "Получен передаваемый талон."
end)

city.Action("voucherMeal", "Получить обед по талону", nil, function(_, char, _, session)
	local tickets = city.FindMaterials(char, {wagtail_meal_voucher = 1})
	if not tickets then return "Нужен бумажный талон на обед." end
	if city.state.stock.food < 1 then return "Склад пуст. Талон остался у вас." end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	if not city.Give(char, "scav_ration_city") then return "Освободите место в инвентаре." end
	city.UseMaterials(tickets)
	city.state.stock.food = city.state.stock.food - 1
	city.Changed()
	city.CompleteQueue(session, turn)
	return "Обед выдан. Талон погашен."
end)

local function cycle(person, key, period)
	if person[key .. "Period"] ~= period then person[key .. "Period"], person[key] = period, 0 end
	return person[key] or 0
end

function city.StockOffer(char, id)
	local item = city.catalogue[id]
	if not item or not ix.item.list[id] then return nil end
	if city.state.stock[item.group] < 1 then return nil, "Товар закончился на складе ОРС." end
	if item.group == "medicine" and city.Job(char) ~= "nkz" and (city.Person(char).prescription or 0) <= city.Now() then
		return nil, "Для заказа этого лекарства нужен рецепт НКЗ."
	end
	return city.Price(id, char)
end

function city.StockChoices(char, station)
	local result = {}
	for _, row in ipairs(cfg.catalog) do
		local id, group = row[1], row[2]
		if cfg.stations[station].stocks[group] and ix.item.list[id] then
			local price, reason = city.StockOffer(char, id)
			local label = itemName(id) .. " · " .. (price and ix.currency.Get(price) or reason)
			result[#result + 1] = {id, label}
		end
	end
	return result
end

function city.Order(char, goods)
	local state, who = city.state, city.Person(char)
	if not city.Chip(char) then return false, "Для заказа нужен активный чип." end
	local total, cost, counts, entries = 0, 0, {}, {}
	for id, quantity in pairs(goods) do
		if not integer(quantity, cfg.dailyOrders + 2) then return false, "Некорректное количество товара." end
		local price, err = city.StockOffer(char, id)
		if not price then return false, err or "Для городского заказа выберите позиции из каталога ОРС." end
		local group = city.catalogue[id].group
		counts[group] = (counts[group] or 0) + quantity
		if counts[group] > state.stock[group] then return false, "На складе недостаточно товара." end
		total, cost = total + quantity, city.RoundMoney(cost + price * quantity)
		entries[#entries + 1] = {id = id, left = quantity}
	end
	local max = cfg.dailyOrders + (cfg.roles[city.Job(char)] and 2 or 0)
	local day = city.Day()
	local used = cycle(who, "dailyOrders", day)
	if total < 1 or used + total > max then return false, "Дневной лимит заказа исчерпан." end
	if #state.orders >= cfg.maxPending then return false, "Очередь ОРС заполнена. Заберите готовые заказы." end
	if not paid(char, cost) then return false, "Недостаточно рублей для заказа." end
	for group, quantity in pairs(counts) do state.stock[group] = state.stock[group] - quantity end
	who.dailyOrders = used + total
	local order = {id = city.ID(), owner = char:GetID(), ready = city.Now() + cfg.orderDelay,
		expires = city.Now() + 8 * cfg.day, goods = entries, cost = cost}
	state.orders[#state.orders + 1] = order
	city.PersonLog(char, "Заказ ОРС №" .. order.id .. " · " .. ix.currency.Get(cost))
	city.Journal("Снабжение", "Принят заказ №" .. order.id)
	return true, "Заказ №" .. order.id .. " принят. Получение в ОРС через игровые сутки."
end

city.Action("order", "Заказать товар", "Выберите товар", function(_, char, value, session)
	local id = value:lower()
	local item = city.catalogue[id]
	local stocks = cfg.stations[session.station].stocks
	if not item or not stocks[item.group] then return "Эту позицию оформляют в другом учреждении." end
	local _, message = city.Order(char, {[id] = 1})
	return message
end)

city.Action("claim", "Получить заказ", "Номер заказа", function(_, char, value, session)
	local order, index = findByID(city.state.orders, integer(value))
	if not order or order.owner ~= char:GetID() then return "Ваш заказ с таким номером не найден." end
	if city.Now() < order.ready then return "Заказ ещё комплектуется." end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	local entry = order.goods[1]
	if not entry or not city.Give(char, entry.id) then return "Освободите место в инвентаре." end
	entry.left = entry.left - 1
	if entry.left == 0 then table.remove(order.goods, 1) end
	if #order.goods == 0 then table.remove(city.state.orders, index) end
	city.Journal("Снабжение", "Выдана позиция заказа №" .. order.id)
	city.CompleteQueue(session, turn)
	return "Выдано · " .. itemName(entry.id) .. "."
end)

local function stockPurchase(char, id, group, fee)
	local state = city.state
	if state.stock[group] < 1 then return "Запас исчерпан." end
	if not char:HasMoney(fee) then return "Недостаточно рублей." end
	if not city.Give(char, id) then return "Освободите место в инвентаре." end
	state.stock[group] = state.stock[group] - 1
	paid(char, fee)
	city.SavePerson(char, city.Person(char))
	return "Выдано · " .. itemName(id) .. "."
end

city.Action("ration", "Получить рабочий паёк", nil, function(_, char, _, session)
	if not city.Chip(char) then return "Нужен активный чип." end
	local person, week = city.Person(char), math.floor(city.Now() / cfg.week)
	if person.rationWeek == week then return "Паёк на эту неделю уже получен." end
	if person.shiftWeek ~= week or (person.weekShifts or 0) < 3 then return "Сначала завершите три смены этой недели." end
	if city.state.stock.food < 1 or city.state.budget < 8 then return "Бесплатная выдача приостановлена из-за нехватки запаса." end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	if not city.Give(char, "scav_ration_worker") then return "Освободите место в инвентаре." end
	city.Budget(-8)
	city.state.stock.food = city.state.stock.food - 1
	person.rationWeek = week
	local ledger = city.Ledger(char)
	ledger.rations = (ledger.rations or 0) + 1
	char:SetData("city78Registry", ledger, true)
	city.PersonLog(char, "Рабочий паёк выдан")
	city.Changed()
	city.CompleteQueue(session, turn)
	return "Рабочий паёк выдан."
end)

city.Action("fuel", "Получить уголь по норме", nil, function(_, char, _, session)
	if not city.Chip(char) then return "Нужен активный чип." end
	local person, week = city.Person(char), math.floor(city.Now() / cfg.week)
	local count, level = cycle(person, "coal", week), city.Level(char)
	if count >= (level >= 5 and 3 or level >= 3 and 2 or 1) then return "Недельная норма уже выдана." end
	local state = city.state
	if state.stock.fuel < 1 or state.budget < 9 then return "Выдача приостановлена. Проверьте поставки." end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	if not city.Give(char, "wagtail_coal") then return "Освободите место в инвентаре." end
	state.stock.fuel = state.stock.fuel - 1
	city.Budget(-9)
	person.coal = count + 1
	city.PersonLog(char, "Выдан мешок угля из недельной нормы")
	city.Changed()
	city.CompleteQueue(session, turn)
	return "Мешок угля выдан."
end)

city.Action("deliver", "Принять груз со станции", "Выберите группу снабжения", function(_, char, value, session)
	local state = city.state
	if cfg.stock[value] == nil then return "Выберите группу снабжения." end
	local cargo = state.train and state.train.cargo
	if not cargo or not cargo[value] then return "На станции нет такого груза." end
	state.stock[value] = math.min(cfg.stock[value] * 2, state.stock[value] + cargo[value])
	cargo[value] = nil
	city.Journal("Снабжение", "ОРС принял груз · " .. cfg.cargoNames[value], session.district)
	city.CompleteTask(char, "deliver", session.district)
	return "Груз принят на склад."
end, departments("ors", "gph"))

city.Action("utill", "Сдать утильсырьё", "Выберите материал", function(_, char, id, session)
	local rates = {wagtail_scrap = 2, wagtail_fabric = 1, wagtail_wire = 2}
	if not rates[id] then return "Этот предмет не принимается." end
	local person, state = city.Person(char), city.state
	local used = cycle(person, "salvage", city.Day())
	if used >= 50 then return "Дневная норма 50 единиц уже сдана." end
	local goods = city.FindMaterials(char, {[id] = 1})
	if not goods then return "Предмета нет в инвентаре." end
	if state.budget < rates[id] then return "Пункт приёма временно без наличных." end
	if char:GiveMoney(rates[id]) == false then return "Кошелёк не вмещает выплату." end
	city.UseMaterials(goods)
	person.salvage = used + 1
	city.Budget(-rates[id])
	local area = state.district[session.district]
	area.trash = math.max(0, area.trash - 1)
	city.SavePerson(char, person)
	city.Changed()
	return "Утиль принят, выплачено " .. ix.currency.Get(rates[id]) .. "."
end)

city.Action("shift", "Табель · начать или продолжить смену", nil, function(_, char, _, session)
	if not city.Chip(char) then return "Для отметки смены нужен активный чип." end
	local data = city.Person(char)
	local real = os.time()
	if not data.shift then
		data.shift = {start = real, stage = 0, department = city.Job(char) or "gph"}
		city.SavePerson(char, data)
		return "Смена началась. Три отметки с интервалом по 10 минут."
	end
	local shift = data.shift
	local elapsed = real - shift.start
	local remaining = (shift.lastMark or shift.start) + cfg.shiftSeconds / cfg.shiftSteps - real
	if remaining > 0 then return "Следующая отметка через " .. math.ceil(remaining / 60) .. " мин." end
	if elapsed > cfg.shiftSeconds * 3 then
		data.shift = nil
		city.Points(char, -1, 0, "Незавершённая смена")
		return "Старая смена закрыта как пропуск."
	end
	shift.stage = shift.stage + 1
	shift.lastMark = real
	data.fatigue = math.min(100, data.fatigue + 10)
	if shift.stage < cfg.shiftSteps then
		city.SavePerson(char, data)
		return "Принята отметка " .. shift.stage .. " из " .. cfg.shiftSteps .. "."
	end
	local base = cfg.rates[shift.department] or 40
	local gross = city.RoundMoney(base * (1 + 0.05 * city.Level(char)) * (data.fatigue > 80 and 0.8 or 1))
	local incomeTax = city.RoundMoney(gross * cfg.incomeTax / 100)
	local bioTax = city.Race(char) == "tailed" and city.RoundMoney(gross * cfg.bioTax / 100) or 0
	local tax = city.RoundMoney(incomeTax + bioTax)
	local week = math.floor(city.Now() / cfg.week)
	if (data.finishWeek or week) < week then
		data.availableWages = city.RoundMoney((data.availableWages or 0) + data.pendingWages)
		data.pendingWages = 0
	end
	data.pendingWages = city.RoundMoney((data.pendingWages or 0) + gross - tax)
	if data.shiftWeek ~= week then data.shiftWeek, data.weekShifts = week, 0 end
	data.weekShifts = (data.weekShifts or 0) + 1
	data.finishWeek, data.shift = week, nil
	city.Budget(tax)
	city.RecordWithholding(data, gross, incomeTax, bioTax)
	city.RecordPayroll(data, week, shift.department, base, gross, incomeTax, bioTax)
	city.state.weekStats[shift.department] = (city.state.weekStats[shift.department] or 0) + 1
	local ledger = city.Ledger(char)
	ledger.shifts = (ledger.shifts or 0) + 1
	char:SetData("city78Registry", ledger, true)
	city.Points(char, 1, 0, "Смена · начислено " .. gross .. ", удержано " .. tax)
	local department = ix.staffRoster and ix.staffRoster.departments and ix.staffRoster.departments[shift.department]
	city.Journal("Смена", department and ("Закрыта смена · " .. department.name) or "Закрыта ведомственная смена", session.district)
	return "Смена закрыта. Начислено " .. ix.currency.Get(gross - tax) .. ". Выдача на следующей неделе."
end)

city.Action("wage", "Получить начисления", nil, function(_, char)
	local data = city.Person(char)
	if not city.Chip(char) then return "Нужен активный чип." end
	if (data.finishWeek or 0) < math.floor(city.Now() / cfg.week) and data.pendingWages > 0 then
		data.availableWages = city.RoundMoney((data.availableWages or 0) + data.pendingWages)
		data.pendingWages = 0
	end
	local accrued = data.availableWages or 0
	if accrued <= 0 then return "Доступных начислений пока нет." end
	local debt = math.min(data.debt or 0, city.RoundMoney(accrued * 0.3))
	local netPay = city.RoundMoney(accrued - debt)
	if city.state.budget < netPay then return "В бюджете недостаточно денег для выплаты." end
	data.bank, data.debt, data.availableWages = city.RoundMoney((data.bank or 0) + netPay), city.RoundMoney((data.debt or 0) - debt), 0
	city.RecordPayrollPayout(data, accrued, debt, netPay)
	city.Budget(-netPay)
	city.PersonLog(char, "Оплата смен · зачислено " .. netPay .. ", погашено долга " .. debt)
	city.Changed()
	return "На счёт зачислено " .. ix.currency.Get(netPay) .. "."
end)

city.Action("bank", "Внести наличные", "Сумма в ₽, например 12,50", function(_, char, input)
	local value = moneyAmount(input, 1000)
	if not value or not char:HasMoney(value) then return "Укажите доступную сумму от 0,01 до 1000 ₽." end
	if not city.Chip(char) then return "Безнал требует активного чипа." end
	local data = city.Person(char)
	char:TakeMoney(value)
	data.bank = city.RoundMoney((data.bank or 0) + value)
	city.PersonLog(char, "Внесено " .. ix.currency.Get(value))
	return "Средства зачислены."
end)

city.Action("withdraw", "Снять наличные", "Сумма в ₽, например 12,50", function(_, char, input)
	local value, data = moneyAmount(input, 1000), city.Person(char)
	if not value or value > (data.bank or 0) then return "Укажите доступную сумму от 0,01 до 1000 ₽." end
	if not city.Chip(char) then return "Безнал требует активного чипа." end
	if char:GiveMoney(value) == false then return "Кошелёк не вмещает эту сумму." end
	data.bank = city.RoundMoney(data.bank - value)
	city.PersonLog(char, "Снято " .. ix.currency.Get(value))
	return "Средства выданы."
end)

city.Action("sendMoney", "Перевод по чипу", "Номер личного дела и сумма через пробел", function(_, char, input)
	local id, raw = input:match("^(%d+)%s+([%d.,]+)$")
	local to, receiver = activeCharacter(integer(id))
	local amount = moneyAmount(raw, cfg.accountLimit)
	if not to or to == char or not amount then return "Укажите номер личного дела другого игрока и сумму." end
	if not city.Chip(char) or not city.Chip(to) then return "Оба чипа должны быть активны." end
	local from, dest = city.Person(char), city.Person(to)
	local used = cycle(from, "transfers", city.Day())
	if amount > (from.bank or 0) or city.RoundMoney(used + amount) > cfg.accountLimit then return "Недостаточно средств или исчерпан дневной лимит." end
	from.bank, dest.bank, from.transfers = city.RoundMoney(from.bank - amount), city.RoundMoney((dest.bank or 0) + amount), city.RoundMoney(used + amount)
	city.PersonLog(char, "Перевод №" .. id .. " · " .. ix.currency.Get(amount))
	city.PersonLog(to, "Получен перевод от №" .. char:GetID() .. " · " .. ix.currency.Get(amount))
	receiver:Notify("Вам переведено " .. ix.currency.Get(amount) .. ".")
	return "Перевод выполнен."
end)

local function fine(char, amount, reason)
	local data = city.Person(char)
	local taken = math.min(data.bank or 0, amount)
	data.bank, data.debt = city.RoundMoney((data.bank or 0) - taken), city.RoundMoney((data.debt or 0) + amount - taken)
	city.Budget(taken)
	city.PersonLog(char, "Взыскание · " .. reason .. " · " .. ix.currency.Get(amount))
	city.Changed()
end
city.Fine = fine

city.Action("fine", "Выписать взыскание", "Номер личного дела, сумма и основание через пробел", function(_, char, input, session)
	local id, raw, reason = input:match("^(%d+)%s+([%d.,]+)%s+(.+)$")
	local target, client = activeCharacter(integer(id))
	local amount = moneyAmount(raw, 150)
	if not target or target == char or not amount or #reason < 5 then return "Укажите другого активного персонажа, сумму до 150 ₽ и основание." end
	fine(target, amount, reason)
	city.Points(target, 0, 1, reason)
	client:Notify("Получено взыскание. Основание доступно в личном деле.")
	city.Journal("Взыскание", string.format("№%d выписал взыскание №%d", char:GetID(), target:GetID()), session.district)
	return "Взыскание внесено в досье."
end, court)

city.Action("amnesty", "Утвердить амнистию", "Номер личного дела", function(_, char, input)
	local target = activeCharacter(integer(input))
	if not target or target == char then return "Укажите другого активного персонажа." end
	local person, today = city.Person(target), city.Day()
	if person.amnestyDay and today - person.amnestyDay < 7 or (city.Ledger(target).violation or 0) >= 40 then return "Амнистия по текущему досье недоступна." end
	person.amnestyDay = today
	city.Points(target, 0, -5, "Амнистия")
	city.Journal("Амнистия", "Решение внесено в дело №" .. target:GetID())
	return "Амнистия внесена в журнал."
end, departments("gik", "kvd"))

local requests = {housing = "nkt", permit = "nkt", appeal = "kpgb", complaint = "kpgb", supply = "ors", treatment = "nkz",
	transfer = "gik", payroll = "gik"}
local requestLabels = {housing = "жильё", permit = "пропуск", appeal = "апелляция", complaint = "жалоба",
	supply = "снабжение", treatment = "лечение", transfer = "перевод", payroll = "начисления"}
local requestAliases = {["жилье"] = "housing"}
for key, label in pairs(requestLabels) do requestAliases[label] = key end
function city.RequestLabel(id) return requestLabels[id] or "обращение" end
local function apply(char, kind, message, housing, session)
	local state = city.state
	if not requests[kind] or #message < 4 then return "Укажите тип заявки и описание." end
	local now = city.Now()
	for _, row in ipairs(state.applications) do
		if row.owner == char:GetID() and row.kind == kind and row.status == "waiting" and row.untilTime > now then
			return "Такая заявка уже на рассмотрении."
		end
	end
	if #state.applications >= cfg.maxPending then return "Архив заявок заполнен." end
	if housing and not char:HasMoney(cfg.civic.tariffs.housing) then
		return "Подача заявки стоит " .. ix.currency.Get(cfg.civic.tariffs.housing) .. "."
	end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	if housing then paid(char, cfg.civic.tariffs.housing) end
	local id = city.ID()
	state.applications[#state.applications + 1] = {id = id, owner = char:GetID(), kind = kind, department = requests[kind],
		status = "waiting", detail = message, postedAt = now, housing = housing,
		untilTime = now + (housing and cfg.civic.housing.applicationDays or kind == "appeal" and 7 or 1) * cfg.day}
	city.PersonLog(char, "Отправлена заявка №" .. id)
	city.Changed()
	city.CompleteQueue(session, turn)
	return "Заявка №" .. id .. " отправлена. Ответ можно посмотреть в личном деле."
end
city.SubmitApplication = apply

city.Action("apply", "Подать заявку", "Тип заявки и описание через пробел. Варианты: жильё, пропуск, жалоба, снабжение, лечение, перевод", function(_, char, value, session)
	local kind, detail = value:match("^(%S+)%s+(.+)$")
	kind = requestAliases[kind] or kind
	if kind == "housing" then return city.HousingRequest(char, "flat", detail, session) end
	if kind == "payroll" then return "Откройте расчётный лист нужной недели и нажмите «Оспорить начисление»." end
	return kind and apply(char, kind, detail, nil, session) or "Укажите тип заявки и описание."
end)
city.Action("appeal", "Подать апелляцию", "Опишите взыскание и основание для пересмотра", function(_, char, value, session)
	return apply(char, "appeal", value, nil, session)
end)

city.Action("resolve", "Рассмотреть заявку", "Номер заявки, решение («одобрить» или «отказать») и объяснение", function(client, char, value)
	local idText, status, reason = value:match("^(%d+)%s+(%S+)%s+(.+)$")
	status = status == "одобрить" and "ok" or status == "отказать" and "no" or status
	local row = findByID(city.state.applications, integer(idText))
	if not row or row.owner == char:GetID() or row.status ~= "waiting" or row.untilTime <= city.Now()
		or (status ~= "ok" and status ~= "no") then return "Укажите чужую открытую заявку и решение." end
	if not client:IsAdmin() and city.Job(char) ~= row.department then return "Заявка относится к другому ведомству." end
	local target, holder = activeCharacter(row.owner)
	if status == "ok" and (row.kind == "permit" or row.kind == "appeal") and not target then
		return "Для выдачи допуска или отмены взыскания заявитель должен быть в игре."
	end
	if status == "ok" and row.kind == "housing" then
		local reserved, failure = city.ReserveHousing(row, target)
		if not reserved then return failure end
	end
	row.status, row.answer, row.closedAt = status, reason, city.Now()
	if target then
		local person = city.Person(target)
		if status == "ok" and row.kind == "permit" then person.permitUntil = city.Now() + 7 * cfg.day end
		if status == "ok" and row.kind == "appeal" then city.Points(target, 0, -2, "Апелляция №" .. row.id) end
		city.PersonLog(target, "Решение по заявке №" .. row.id .. " · " .. reason)
		holder:Notify("Есть решение по заявке №" .. row.id .. ".")
	end
	city.Journal("Приёмная", "Обработана заявка №" .. row.id)
	return "Решение сохранено."
end, managers)

city.Action("read", "Отметить приказ прочитанным", "Номер приказа", function(_, char, value)
	local row = findByID(city.state.posts, integer(value))
	if not row or not row.official then return "Такого приказа нет. Действующие записи есть на доске объявлений." end
	local data = city.Person(char)
	data.ack = data.ack or {}
	data.ack[tostring(row.id)] = true
	city.SavePerson(char, data)
	return "Приказ прочитан."
end)

local function publicPost(char, text, official)
	if #text < 6 then return "Введите текст объявления." end
	local person = char and city.Person(char)
	if person and not official and (person.lastPost or 0) > city.Now() - 1800 then return "Новое объявление можно оставить через полчаса игрового времени." end
	local posts = city.state.posts
	local row = {id = city.ID(), text = text, official = official, at = city.Now(), owner = char and char:GetID()}
	posts[#posts + 1] = row
	if #posts > cfg.snapshotRows then table.remove(posts, 1) end
	if person then person.lastPost = row.at city.SavePerson(char, person) end
	city.Changed()
	return "Опубликовано под номером " .. row.id .. "."
end
city.Post = publicPost
city.Action("post", "Оставить объявление", "Текст на доску", function(_, char, input) return publicPost(char, input, false) end)
city.Action("publish", "Выпустить приказ ГИК", "Текст приказа", function(_, char, input, session)
	local out = publicPost(char, input, true)
	if #input >= 6 then
		city.Journal("ГИК", "Опубликован приказ №" .. city.state.posts[#city.state.posts].id, session.district)
		city.CompleteTask(char, "publish", session.district)
	end
	return out
end, departments("gik"))
city.Action("dossier", "Сводка личного дела", nil, function(_, char)
	local person = city.Person(char)
	local log = person.log[#person.log]
	return log and ("Последняя запись · " .. log.detail) or "Личное дело пока пусто."
end)
city.Action("municipal", "Муниципальный баланс", nil, function()
	local state = city.state
	return string.format("Бюджет %s · свет %d%% · вода %d%% · запасы %d/%d/%d/%d.", ix.currency.Get(state.budget),
		math.Round(state.infrastructure.power), math.Round(state.infrastructure.water), state.stock.food, state.stock.fuel, state.stock.medicine, state.stock.utility)
end, admin)
city.Action("event", "Запустить или завершить событие", "Выберите событие или команду завершения", function(_, _, value, session)
	if value == "coldWave" then return city.PlanColdWave() end
	if value == "coldWaveStop" then return city.CancelColdWave() end
	if value == "stop" then city.EndEvent("Завершено администратором") return "Событие завершено." end
	return city.StartEvent(value, session.district) and "Событие запущено." or "Событие уже идёт или недоступно."
end, admin)

local permitLabels = {day = "суточный", week = "недельный", night = "ночной служебный"}
local function permit(char, mode)
	local durations = {day = cfg.day, week = cfg.week, night = cfg.day}
	if not durations[mode] then return "Выберите суточный, недельный или ночной пропуск." end
	if not city.Chip(char) then return "Нужен активный чип." end
	local data = city.Person(char)
	if mode == "night" and not city.Job(char) then return "Ночной пропуск оформляет ведомство." end
	if mode == "night" and (data.nightUntil or 0) > city.Now() or mode ~= "night" and (data.permitUntil or 0) > city.Now() then return "Такой допуск уже действует." end
	local fee = mode == "week" and cfg.civic.tariffs.weekPass or 0
	if not char:HasMoney(fee) then return "Стоимость пропуска · " .. ix.currency.Get(fee) .. "." end
	local ends = city.Now() + durations[mode]
	if not city.Give(char, "wagtail_pass", {owner = char:GetID(), expires = ends, kind = mode, serial = city.ID()}) then return "Освободите место в инвентаре." end
	if mode == "night" then data.nightUntil = ends else data.permitUntil = ends end
	paid(char, fee)
	city.PersonLog(char, "Оформлен пропуск · " .. permitLabels[mode])
	return "Пропуск выдан и внесён в чип."
end
city.Action("permit", "Получить пропуск", "Выберите срок пропуска", function(_, char, value) return permit(char, value) end)
city.Action("cross", "Проверить допуск КПП", nil, function(_, char, _, session)
	if not city.state.districtPower[session.district] then return "Считыватель выключен. Предъявите бумажный пропуск дежурному." end
	if not city.Chip(char) then return "Считывателю нужен активный чип." end
	local date, data = city.Now(), city.Person(char)
	if (data.permitUntil or 0) <= date then return "Пропуск просрочен или отсутствует." end
	if (city.Ledger(char).violation or 0) >= 30 then return "Проверку должен провести дежурный." end
	city.PersonLog(char, "Проход КПП подтверждён")
	return "Допуск подтверждён."
end)

city.Action("inspect", "Сверить документы", "Номер личного дела у поста", function(client, char, name, session)
	local target, holder = activeCharacter(integer(name))
	if not target or target == char or not holder:Alive() or holder:GetPos():DistToSqr(client:GetPos()) > 120 ^ 2 then return "Персонаж должен находиться рядом с постом." end
	local pass = city.Inventory(target):HasItem("wagtail_pass")
	local matches = pass and pass:GetData("owner") == target:GetID() and (pass:GetData("expires", 0) > city.Now())
	local text = "Проверка №" .. target:GetID() .. " · " .. (matches and "пропуск действителен" or "действующий пропуск отсутствует")
	city.PersonLog(target, text)
	city.Journal("КПП", text, session.district)
	city.CompleteTask(char, "inspect", session.district)
	return text
end, departments("ms", "kvd", "bsms"))

function city.ClinicQueueSnapshot(char, district)
	local own, position, waiting = nil, 1, 0
	for _, row in ipairs(city.state.tickets) do
		if row.owner == char:GetID() then own = row end
		if row.district == district then waiting = waiting + 1 end
	end
	if not own then return {status = "Талон НКЗ не взят", waiting = waiting} end
	for _, row in ipairs(city.state.tickets) do
		if row.district == own.district and (row.urgent and not own.urgent or row.urgent == own.urgent and row.id < own.id) then
			local patient, client = activeCharacter(row.owner)
			if patient and client:Alive() then position = position + 1 end
		end
	end
	return {id = own.id, position = position, status = own.urgent and "Неотложный приём" or "Ожидайте вызова врача"}
end

city.Action("queue", "Взять талон НКЗ", nil, function(_, char, _, session)
	local state = city.state
	for _, ticket in ipairs(state.tickets) do if ticket.owner == char:GetID() then return "У вас уже есть талон №" .. ticket.id end end
	if #state.tickets >= cfg.maxPending then return "Очередь заполнена." end
	local med = ix.plugin.Get("scavhud")
	local health = med and med.medical.Get(char)
	local urgent = health and ((health.loss or 0) >= 350 or (health.condition or 100) < 30) or false
	local row = {id = city.ID(), owner = char:GetID(), at = city.Now(), urgent = urgent, district = session.district}
	state.tickets[#state.tickets + 1] = row
	city.Changed()
	return "Выдан талон №" .. row.id .. (urgent and " · неотложный приём." or " · ожидайте вызова.")
end)

city.Action("receive", "Вызвать следующего пациента", nil, function(_, char, _, session)
	local tickets = city.state.tickets
	local chosen
	for index, row in ipairs(tickets) do
		local patient, client = activeCharacter(row.owner)
		if row.district == session.district and patient and client:Alive() and
			(not chosen or row.urgent and not tickets[chosen].urgent) then chosen = index end
	end
	if not chosen then return "В очереди нет ожидающих пациентов." end
	local row = table.remove(tickets, chosen)
	local patient, client = activeCharacter(row.owner)
	city.Person(patient).clinicUntil = city.Now() + 3600
	city.PersonLog(patient, "Талон №" .. row.id .. " вызван")
	client:Notify("НКЗ вызывает талон №" .. row.id .. ".")
	city.CompleteTask(char, "receive", session.district)
	city.Changed()
	return "Вызван талон №" .. row.id .. "."
end, clinic)

city.Action("prescribe", "Выписать рецепт", "Номер личного дела пациента с вызванным талоном", function(_, char, input)
	local patient, client = activeCharacter(integer(input))
	if not patient or patient == char then return "Укажите номер личного дела пациента." end
	local data = city.Person(patient)
	if (data.clinicUntil or 0) < city.Now() then return "Сначала вызовите талон пациента." end
	data.prescription = city.Now() + cfg.day
	city.PersonLog(patient, "НКЗ выписал рецепт")
	client:Notify("Рецепт действует игровые сутки.")
	return "Рецепт выписан."
end, clinic)

city.Action("ward", "Занять койку", nil, function(client, char)
	local data, state = city.Person(char), city.state
	state.ward = state.ward or {}
	if (data.clinicUntil or 0) < city.Now() then return "Для койки сначала получите назначение НКЗ." end
	local now, used = city.Now(), 0
	for id, expires in pairs(state.ward) do if expires <= now then state.ward[id] = nil else used = used + 1 end end
	if used >= 6 then return "Все шесть коек заняты." end
	state.ward[tostring(char:GetID())] = now + 6 * 3600
	if not city.Rest(client, char, "bed") then
		state.ward[tostring(char:GetID())] = nil
		return "Начать отдых сейчас нельзя."
	end
	city.Changed()
	return "Койка закреплена на шесть игровых часов."
end)

city.Action("wash", "Помыться в бане", nil, function(_, char, _, session)
	local closure = city.BathClosure()
	if closure then return closure end
	local data = city.Person(char)
	if data.hygiene >= 99 then return "Вы уже чисты." end
	local tickets = city.FindMaterials(char, {wagtail_bath_voucher = 1})
	if not tickets and not char:HasMoney(2) then return "Вход стоит 2 ₽ или один талон." end
	local turn, wait = city.GetQueueTurn(char, session)
	if wait then return wait end
	if tickets then
		city.UseMaterials(tickets)
	else
		paid(char, 2)
	end
	data.hygiene = 100
	city.PersonLog(char, "Посещение бани")
	city.CompleteQueue(session, turn)
	return "Чистота восстановлена."
end)

city.Action("dorm", "Отдохнуть в общежитии", nil, function(client, char)
	local room = city.HousingRecord(char)
	if not city.Rest(client, char, room and room.expires > city.Now() and "bed" or "dorm") then return "Начать отдых сейчас нельзя." end
	return "Отдых начат. Движение или уход из общежития его прерывают."
end)
city.Action("store", "Убрать в личный шкафчик", "Выберите предмет из сумки", function(_, char, id, session)
	local cold = session.station == "cellar"
	if cold and not cfg.foodShelfHours[id] then return "В погреб принимают продукты со сроком хранения." end
	if not city.catalogue[id] and not cfg.items[id] then return "Шкафчик принимает обычные предметы из городского каталога." end
	local data = city.Person(char)
	local room = city.HousingRecord(char)
	if #data.stock >= (room and room.kind ~= "dorm" and 30 or 10) then return "Шкафчик заполнен." end
	local inv = city.Inventory(char)
	local item = inv and inv:HasItem(id)
	if not item or item:GetData("equip") or item:GetData("cityRental") then return "Предмет должен лежать в инвентаре и не быть арендованным или надетым." end
	city.MarkFood(item)
	data.stock[#data.stock + 1] = {id = id, data = table.Copy(item:GetData(true)), storedAt = cold and city.Now() or nil}
	item:Remove()
	city.SavePerson(char, data)
	return cold and "Продукт в погребе. Для возврата укажите номер записи." or "Предмет в шкафчике. Для возврата укажите номер записи."
end)
city.Action("retrieve", "Забрать из шкафчика", "Номер записи", function(_, char, input, session)
	local data, index = city.Person(char), integer(input, 30)
	local row = data.stock[index]
	if not row or (session.station == "cellar") ~= (row.storedAt ~= nil) then return "Такой записи здесь нет." end
	local properties = row.storedAt and city.CellarData(row) or row.data
	if not city.Give(char, row.id, properties) then return "Освободите место в инвентаре." end
	table.remove(data.stock, index)
	city.SavePerson(char, data)
	return "Предмет возвращён."
end)

city.Action("drawWater", "Набрать воду", nil, function(_, char)
	if city.state.infrastructure.water < 15 then return "Напора нет. Обратитесь в ГПХ." end
	local person = city.Person(char)
	if (person.drawWater or 0) > city.Now() - 1800 then return "Можно набрать одну бутылку за полчаса игрового времени." end
	if not city.Give(char, "scav_dirty_water") then return "Освободите место в инвентаре." end
	person.drawWater = city.Now()
	city.SavePerson(char, person)
	return "Набрана сырая вода. Её можно вскипятить на кухне."
end)

city.Action("boil", "Вскипятить воду", nil, function(client, char)
	return city.Perform(client, char, 60, function(current)
		local items = city.FindMaterials(current, {scav_dirty_water = 1})
		if not items then return "Нужна бутылка сырой воды." end
		if not city.Give(current, "scav_water") then return "Освободите место в инвентаре." end
		city.UseMaterials(items)
		return "Вода вскипячена."
	end, "Кипячу воду…", {scav_dirty_water = 1})
end)

local function recipeSkills(recipe)
	if not recipe.intelligence then return "" end
	return string.format("Интеллект %d · Внимательность %d", recipe.intelligence, recipe.attention)
end

local function craftAccess(char, recipe)
	local inventory = city.Inventory(char)
	if recipe.at == "workbench" and city.Job(char) ~= "gph" and not (inventory and inventory:HasItem("wagtail_blueprint")) then
		return "Нужна профессия ГПХ или чертёж."
	end
	if recipe.intelligence and ix.wagtailTraits then
		local get = ix.wagtailTraits.Get
		if get(char, "intelligence") < recipe.intelligence or get(char, "attention") < recipe.attention then
			return "Не хватает навыка. Требуется " .. recipeSkills(recipe) .. "."
		end
	end
end

function city.RecipeChoices(station)
	local action = station == "workbench" and "craft" or station == "kitchen" and "cook"
	if not action then return end
	local choices = {}
	for id, recipe in pairs(cfg.recipes) do
		if recipe.at == station then
			local skills = recipeSkills(recipe)
			choices[#choices + 1] = {id, itemName(id) .. (skills ~= "" and " · " .. skills or "")}
		end
	end
	table.sort(choices, function(a, b) return a[2] < b[2] end)
	return {[action] = choices}
end

local function craft(client, char, id, session)
	local recipe = cfg.recipes[id]
	if not recipe or recipe.at ~= session.station then return "Рецепт недоступен на этой станции." end
	local denied = craftAccess(char, recipe)
	if denied then return denied end
	return city.Perform(client, char, recipe.at == "workbench" and 60 or 25, function(current)
		local changed = craftAccess(current, recipe)
		if changed then return changed end
		local items = city.FindMaterials(current, recipe.from, recipe.at == "kitchen")
		if not items then return "Не хватает ингредиентов." end
		local quality = city.Person(current).fatigue > 80 and 0 or city.Level(current) >= 3 and 2 or 1
		if not city.Give(current, id, {cityQuality = quality}) then return "Освободите место в инвентаре." end
		city.UseMaterials(items)
		city.PersonLog(current, "Изготовлено · " .. itemName(id))
		return "Готово · " .. itemName(id) .. "."
	end, "Работаю над заказом…", recipe.from)
end
city.Action("cook", "Приготовить блюдо", "Выберите блюдо", craft)
city.Action("craft", "Изготовить на верстаке", "Выберите рецепт", craft)

city.Action("repairwear", "Починить одежду или инструмент", "Выберите вещь для ремонта", function(client, char, id)
	local types = {scav_winter_coat = true, scav_winter_sweater = true, scav_tail_cover = true,
		wagtail_shovel = true, wagtail_heating_tools = true}
	if not types[id] then return "Этот инвентарь здесь не чинят." end
	local material = id:find("scav_", 1, true) and "wagtail_fabric" or "wagtail_scrap"
	return city.Perform(client, char, city.Job(char) == "gph" and 8 or 12, function(current)
		local item = city.Inventory(current):HasItem(id)
		local supplies = city.FindMaterials(current, {[material] = 1})
		if not item or not supplies then return "Нужны предмет и запчасти." end
		if item:GetData("wagtailDurability", 100) >= 100 then return "Предмет уже исправен." end
		if not paid(current, 5) then return "Ремонт стоит 5 ₽." end
		city.UseMaterials(supplies)
		item:SetData("wagtailDurability", 100)
		return "Предмет восстановлен."
	end, "Ремонтирую…", {[material] = 1, [id] = 1})
end)

city.Action("rentTool", "Взять лопату под залог", nil, function(_, char)
	local p = city.Person(char)
	if p.rental then return "Сначала верните прежний инструмент." end
	if not city.Chip(char) or not char:HasMoney(20) then return "Нужны активный чип и залог 20 ₽." end
	local stamp = city.ID()
	if not city.Give(char, "wagtail_shovel", {cityRental = stamp, cityRenter = char:GetID()}) then return "Освободите место в инвентаре." end
	char:TakeMoney(20)
	p.rental = {id = stamp, expires = city.Now() + cfg.day}
	city.PersonLog(char, "Лопата в аренду")
	city.Changed()
	return "Верните инструмент через это меню в течение игровых суток."
end)
city.Action("returnTool", "Вернуть лопату и залог", nil, function(_, char)
	local p = city.Person(char)
	if not p.rental then return "За вами нет аренды." end
	for _, item in pairs(city.Inventory(char):GetItems()) do
		if item.uniqueID == "wagtail_shovel" and item:GetData("cityRental") == p.rental.id and item:GetData("cityRenter") == char:GetID() then
			item:Remove()
			if p.rental.expires >= city.Now() then char:GiveMoney(20) else city.Points(char, 0, 1, "Просроченная аренда") end
			p.rental = nil
			city.PersonLog(char, "Лопата возвращена")
			return "Инструмент возвращён."
		end
	end
	return "В инвентаре нет арендованной лопаты."
end)

local function plot(char, zone) return city.state.plants[zone .. ":" .. char:GetID()] end
city.Action("plant", "Посеять картофель", nil, function(_, char, _, session)
	local data = city.Person(char)
	local room = city.HousingRecord(char)
	if (not room or room.expires <= city.Now()) and (data.permitUntil or 0) <= city.Now() then return "Нужны регистрация жильца или пропуск НКТ." end
	if plot(char, session.district) then return "На вашей делянке уже есть посадка." end
	local seeds = city.FindMaterials(char, {wagtail_seeds = 1})
	if not seeds then return "Нужны семена из совхозмага." end
	city.UseMaterials(seeds)
	city.state.plants[session.district .. ":" .. char:GetID()] = {planted = city.Now(), water = 0, left = 5}
	city.Changed()
	return "Посажено. Полейте грядку в течение трёх игровых дней."
end)
city.Action("irrigate", "Полить грядку", nil, function(_, char, _, session)
	local plant = plot(char, session.district)
	if not plant then return "Сначала посадите семена." end
	if plant.water >= 1 then return "Грядка уже полита." end
	if city.Now() >= plant.planted + 3 * cfg.day then
		city.state.plants[session.district .. ":" .. char:GetID()] = nil
		city.Changed()
		return "Грядка засохла. Можно посадить новые семена."
	end
	local water = city.FindMaterials(char, {scav_dirty_water = 1}) or city.FindMaterials(char, {scav_water = 1})
	if not water then return "Нужна вода." end
	city.UseMaterials(water)
	plant.water = 1
	city.Changed()
	return "Грядка полита."
end)
city.Action("harvest", "Собрать порцию урожая", nil, function(_, char, _, session)
	local plant = plot(char, session.district)
	if not plant or plant.water == 0 or city.Now() < plant.planted + 3 * cfg.day then return "Урожай пока не готов." end
	local state = city.state
	if not city.Give(char, "wagtail_potato") then return "Освободите место в инвентаре." end
	if plant.left == 5 then state.stock.food = math.min(cfg.stock.food * 2, state.stock.food + 1) end
	plant.left = plant.left - 1
	if plant.left <= 0 then state.plants[session.district .. ":" .. char:GetID()] = nil end
	city.Changed()
	return "Порция урожая в инвентаре."
end)

city.Action("feast", "Общая трапеза Слободы", nil, function(_, char, _, session)
	local data, week = city.Person(char), math.floor(city.Now() / cfg.week)
	if data.feastWeek == week then return "Вы уже участвовали на этой неделе." end
	local payment = city.FindMaterials(char, {scav_bread = 1}, true) or city.FindMaterials(char, {wagtail_potato = 1}, true)
	if not payment then return "Принесите годный хлеб или картофель для общего стола." end
	city.UseMaterials(payment)
	local scav = ix.plugin.Get("scavhud")
	if scav then
		local health = scav.medical.Get(char)
		health.food = math.min(100, health.food + 22)
	end
	data.feastWeek = week
	city.state.district[session.district].trust = math.min(100, city.state.district[session.district].trust + 1)
	local social = ix.wagtailSocial
	if social and social.Relieve then social.Relieve(char:GetPlayer(), 15) end
	city.Points(char, 1, 0, "Общая трапеза")
	city.CompleteTask(char, "feast", session.district)
	city.Changed()
	return "Вы приняли участие в общей трапезе."
end)

local function clock(date)
	return string.format("%02d:%02d", math.floor(date / 3600) % 24, math.floor(date / 60) % 60)
end
city.Clock = clock
city.Action("train", "Узнать о поезде", nil, function()
	local train = city.state.train
	if train and train.due then return "Состав ожидается в " .. clock(train.due) .. (train.delay and " · задержан." or ".") end
	return train and train.arrived and "Последний состав прибыл в " .. clock(train.arrived) .. "." or "Состав по расписанию ещё не прибыл."
end)
city.Action("buyTicket", "Купить билет", nil, function(_, char)
	if not char:HasMoney(8) then return "Билет стоит 8 ₽." end
	if not city.Give(char, "wagtail_rail_ticket", {owner = char:GetID(), expires = city.Now() + cfg.day}) then return "Освободите место в инвентаре." end
	paid(char, 8)
	return "Билет выдан."
end)

city.Action("parcel", "Получить посылку", nil, function(_, char)
	local state, id = city.state, tostring(char:GetID())
	local row = state.letters[id]
	if not row then return "На ваше имя ничего не поступало." end
	if not city.Give(char, row.item, {letter = row.text}) then return "Освободите место в инвентаре." end
	state.letters[id] = nil
	city.PersonLog(char, "Получена посылка · " .. row.text)
	city.Changed()
	return row.text
end)
city.Action("lost", "Забрать вещь в бюро находок", "Номер записи", function(_, char, input)
	local row, index = findByID(city.state.lost, integer(input))
	if not row or row.owner ~= char:GetID() then return "Записи на ваше имя нет." end
	if not char:HasMoney(5) then return "Хранение стоит 5 ₽." end
	if not city.Give(char, row.uniqueID, row.data) then return "Освободите место в инвентаре." end
	paid(char, 5)
	table.remove(city.state.lost, index)
	city.Changed()
	return "Вещь возвращена."
end)

city.Action("newspaper", "Взять свежую газету", nil, function(_, char)
	local edition = city.state.gazette
	if not edition.text then return "Следующий выпуск выйдет в начале игровой недели." end
	local person = city.Person(char)
	if person.paperWeek == edition.week then return "Вы уже взяли экземпляр этого выпуска." end
	if not city.Give(char, "wagtail_newspaper", {letter = edition.text}) then return "Освободите место в инвентаре." end
	person.paperWeek = edition.week
	city.SavePerson(char, person)
	return "Газета выдана. Выпуск можно прочитать в инвентаре."
end)
city.Action("trade", "Услуги менялы", "Выберите товар", function(_, char, id)
	local allowed = {scav_bandage = true, scav_antibiotic = true, wagtail_coal = true, wagtail_compass = true}
	if not allowed[id] then return "Такого товара сегодня нет." end
	if city.state.event and city.state.event.id == "raid" then return "Торговец закрыл лавку до отбоя." end
	local offer = city.catalogue[id]
	return stockPurchase(char, id, offer.group, city.Price(id, char) * 2)
end)

local function maxLines(lines) return #lines >= cfg.snapshotRows end
local function listRecent(lines, rows, test, format, limit)
	if maxLines(lines) then return end
	local count = 0
	for i = #rows, 1, -1 do
		local row = rows[i]
		if not test or test(row) then
			lines[#lines + 1] = format(row, i)
			count = count + 1
			if maxLines(lines) or count >= (limit or cfg.snapshotRows) then break end
		end
	end
end

function city.DescribeStation(lines, client, char, station)
	local state, id = city.state, char:GetID()
	local person = city.Person(char)
	local dept = city.Job(char)
	if station == "desk" or not station then
		lines[#lines + 1] = string.format("Счёт %s · долг %s · начисления %s · доверие Стаи %d", ix.currency.Get(person.bank),
			ix.currency.Get(person.debt), ix.currency.Get(person.pendingWages), person.wild)
		listRecent(lines, state.applications, function(row) return row.owner == id or station == "desk" and (client:IsAdmin() or row.department == dept) end,
			function(row) return "Заявка №" .. row.id .. " · " .. city.RequestLabel(row.kind) .. " · " .. (row.answer or row.detail) end, 6)
		listRecent(lines, person.log, nil, function(row) return city.Clock(row.at) .. " · " .. row.detail end, 6)
	end
	if station == "council" or station == "work" then
		if person.shift then lines[#lines + 1] = "Смена · этап " .. person.shift.stage .. " из " .. cfg.shiftSteps end
		listRecent(lines, state.tasks, function(row) return row.action == "cleanup" or row.department == dept end,
			function(row) return "Поручение №" .. row.id .. " · " .. row.title .. " · " .. cfg.districts[row.district].name .. (row.owner and " · взято" or "") end, 7)
		if client:IsAdmin() then
			for code, event in SortedPairs(cfg.events) do lines[#lines + 1] = code .. " · " .. event.name end
		end
	end
	if station == "ward" or station == "clinic" then
		listRecent(lines, state.tickets, function(row) return row.owner == id or clinic(client, char) end,
			function(row) return "Талон №" .. row.id .. (row.urgent and " · неотложный" or " · общий приём") end, 6)
	end
	if station == "warehouse" or station == "food" or station == "clothes" or station == "clinic" then
		if station == "warehouse" then
			local cargo = state.train and state.train.cargo or {}
			lines[#lines + 1] = string.format("Склад · еда %d · топливо %d · лекарства %d · хозяйство %d", state.stock.food, state.stock.fuel, state.stock.medicine, state.stock.utility)
			lines[#lines + 1] = string.format("Груз со станции · food %d · fuel %d · medicine %d · utility %d", cargo.food or 0, cargo.fuel or 0, cargo.medicine or 0, cargo.utility or 0)
			listRecent(lines, state.orders, function(row) return row.owner == id end, function(row)
				local status = row.ready <= city.Now() and "готов к выдаче"
					or "готов через " .. math.ceil((row.ready - city.Now()) / 3600) .. " игр. ч"
				return string.format("Заказ №%d · %s · %s", row.id, itemName(row.goods[1].id), status)
			end, 5)
		else
			lines[#lines + 1] = "Выберите товар в действии «Заказать товар». Выдача через игровые сутки."
		end
	end
	if station == "warehouse" or station == "dorm" or station == "cellar" then
		local cold = station == "cellar"
		listRecent(lines, person.stock, function(row) return cold == (row.storedAt ~= nil) end,
			function(row, i) return (cold and "Погреб " or "Шкафчик ") .. i .. " · " .. itemName(row.id) end, 8)
	end
	if station == "board" or station == "station" then
		listRecent(lines, state.lost, function(row) return row.owner == id end,
			function(row) return "Бюро находок · №" .. row.id .. " · " .. itemName(row.uniqueID) end, 4)
	end
	if not station or station == "board" or station == "radio" or station == "council" then
		listRecent(lines, state.posts, nil, function(row)
			return (row.official and "Приказ " or "Объявление ") .. "№" .. row.id .. " · " .. row.text
		end, 10)
	end
	if station == "council" or not station then
		listRecent(lines, state.journal, function(row)
			return client:IsAdmin() or row.kind == "Событие" or row.kind == "Вокзал" or row.kind == "ГПХ"
		end, function(row) return city.Clock(row.at) .. " · " .. row.kind .. " · " .. row.detail end, 8)
	end
end
