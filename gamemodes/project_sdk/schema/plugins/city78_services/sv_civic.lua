local city = ix.wagtailCity
local cfg = city.config
local rules = cfg.civic
local tax = rules.tax
local money = ix.currency.Get

function city.CivicDate(stamp)
	local today = ix.date.Get()
	today:addseconds(stamp - today:spanseconds())
	return ix.date.GetFormatted("%d.%m.%Y %H:%M", today)
end

function city.IsCityResident(char)
	return rules.residents[city.Faction(char)] == true
end

local function account(person)
	if not person.civic then person.civic = {utility = 0, registry = 0, receipts = {}} end
	return person.civic
end

function city.CivicTick(char, now)
	local person = city.Person(char)
	local record = account(person)
	local current, resident = math.floor(now / cfg.week), city.IsCityResident(char)
	local changed = false

	-- Первый вход задаёт начало расчёта. Старые балансы и долги остаются в своих полях.
	if not record.week or record.resident ~= resident then
		record.week, record.resident = math.max(record.week or current, current), resident
		changed = true
	elseif current > record.week then
		local periods = math.min(current - record.week, tax.catchup)
		record.week = current
		if resident then
			record.utility = city.RoundMoney(math.min(tax.limit, record.utility + tax.utilities * periods))
			record.registry = city.RoundMoney(math.min(tax.limit, record.registry + tax.registry * periods))
		end
		changed = true
	end

	if changed then city.SavePerson(char, person) end
	city.HousingRecord(char, now)
	return record
end

function city.RecordWithholding(person, gross, income, bio)
	local record = account(person)
	record.lastWage = {gross = gross, income = income, bio = bio, at = city.Now()}
end

function city.CivicDebit(char, total, source)
	if source == "bank" then
		if not city.Chip(char) then return false, "Для оплаты со счёта нужен активный чип." end
		local person = city.Person(char)
		if (person.bank or 0) < total then return false, "На счёте недостаточно денег." end
		person.bank = city.RoundMoney(person.bank - total)
		city.Budget(total)
		return true
	end
	if source ~= "cash" and source ~= "" and source ~= nil then return false, "Выберите способ оплаты." end
	if not city.PayCash(char, total) then return false, "Недостаточно наличных. К оплате " .. money(total) .. "." end
	return true
end

function city.CivicReceipt(char, title, total, source)
	local rows = account(city.Person(char)).receipts
	local row = {id = city.ID(), title = title, amount = total, source = source == "bank" and "со счёта" or "наличными", at = city.Now()}
	rows[#rows + 1] = row
	if #rows > 10 then table.remove(rows, 1) end
	city.PersonLog(char, title .. " · " .. money(total) .. " · квитанция №" .. row.id)
	return row
end

local function taxDue(record)
	return city.RoundMoney(record.utility + record.registry)
end

local function part(value)
	local source, input = value:match("^(%S+)%s+(.+)$")
	if source == "счёт" or source == "счет" then source = "bank" end
	if source == "наличные" then source = "cash" end
	local amount = (ix.currency.ParseAmount or tonumber)(input or value)
	if not amount or amount <= 0 then return end
	return amount, source or "cash"
end

local function settlement(char, debt, value, partial)
	local record = city.CivicTick(char, city.Now())
	local person = city.Person(char)
	local due = debt and (person.debt or 0) or taxDue(record)
	if due <= 0 then return debt and "Взысканий к оплате нет." or "Начисленные сборы оплачены." end

	local amount, source = due, value
	if partial then
		amount, source = part(value)
		if not amount then return "Введите сумму в рублях. Например 0,50 или счёт 0,50." end
		if amount > due then return "Остаток к оплате " .. money(due) .. "." end
	end
	local paid, failure = city.CivicDebit(char, amount, source)
	if not paid then return failure end
	if debt then
		person.debt = city.RoundMoney(due - amount)
	else
		local utilities = math.min(amount, record.utility)
		record.utility = city.RoundMoney(record.utility - utilities)
		record.registry = city.RoundMoney(record.registry - (amount - utilities))
	end
	local row = city.CivicReceipt(char, debt and "Оплата взысканий" or "Оплата городских сборов", amount, source)
	return "Оплачено " .. money(amount) .. " · квитанция №" .. row.id .. ". Остаток " .. money(due - amount) .. "."
end

city.Action("civicTax", "Оплатить городские сборы целиком", "Способ оплаты", function(_, char, value)
	return settlement(char, false, value, false)
end)
city.Action("civicTaxPart", "Оплатить часть городских сборов", "Введите 0,50 или счёт 0,50", function(_, char, value)
	return settlement(char, false, value, true)
end)
city.Action("civicDebt", "Погасить взыскания целиком", "Способ оплаты", function(_, char, value)
	return settlement(char, true, value, false)
end)
city.Action("civicDebtPart", "Оплатить часть взысканий", "Введите 1,25 или счёт 1,25", function(_, char, value)
	return settlement(char, true, value, true)
end)

city.Action("civicReceipt", "Распечатать квитанцию · " .. money(rules.tariffs.receipt), nil, function(_, char)
	local person = city.Person(char)
	local rows = account(person).receipts
	local row = rows[#rows]
	if not row then return "Оплатите сбор, взыскание или аренду, чтобы получить квитанцию." end
	if row.printed then return "Бумажная копия последней квитанции уже выдана." end
	local fee = rules.tariffs.receipt
	if not char:HasMoney(fee) then return "Печать стоит " .. money(fee) .. " наличными." end
	local text = row.title .. ". Квитанция №" .. row.id .. ". " .. city.CivicDate(row.at) .. ". Плательщик: " .. char:GetName()
		.. ". Внесено " .. money(row.amount) .. " " .. row.source .. "."
	if not city.Give(char, "wagtail_civic_receipt", {letter = text, receipt = row.id, taxpayer = char:GetID()}) then
		return "Освободите место в инвентаре."
	end
	city.PayCash(char, fee)
	row.printed = true
	city.SavePerson(char, person)
	return "Квитанция №" .. row.id .. " выдана."
end)

function city.CivicCanShow(char, id)
	local person = city.Person(char)
	local record = account(person)
	if id == "civicTax" or id == "civicTaxPart" then return taxDue(record) > 0 end
	if id == "civicDebt" or id == "civicDebtPart" then return (person.debt or 0) > 0 end
	if id == "civicReceipt" then return #record.receipts > 0 and not record.receipts[#record.receipts].printed end
	if id == "civicHousing" then return city.IsCityResident(char) and not city.HousingRecord(char) end
	if id == "room" then return not city.HousingRecord(char) and city.HasHousingApproval(char) end
	if id == "rent" or id == "civicCertificate" then return city.HousingRecord(char) ~= nil end
	if id == "civicGuide" then return city.IsCityResident(char) and not (record.guide and record.guide.done) end
	return true
end

local guideStops = {"desk", "warehouse", "work"}
local function guideLocation(guide)
	return cfg.stations[guideStops[guide.step]].name
end

function city.CivicGuideSnapshot(char)
	local data = char:GetData("wagtailCity")
	local guide = data and data.civic and data.civic.guide
	if not guide or guide.done or guide.map ~= game.GetMap() or not city.IsCityResident(char) then return end
	local id = guideStops[guide.step]
	local entity = id and city.GetStation(id)
	if not IsValid(entity) then return end
	return {id = char:GetID(), step = guide.step, total = #guideStops, label = guideLocation(guide), point = entity:GetPos()}
end

function city.CivicSyncGuide(client, char)
	if IsValid(client) then client:SetLocalVar("wagtailGuide", char and city.CivicGuideSnapshot(char) or nil) end
end

city.Action("civicGuide", "Начать памятку «Первый день»", nil, function(client, char)
	if not city.IsCityResident(char) then return "Памятка предназначена для жителей города." end
	local person = city.Person(char)
	local record = account(person)
	local guide = record.guide
	if guide then
		if guide.done then return "Маршрут «Первый день» уже пройден." end
		if guide.map ~= game.GetMap() then return "Маршрут начат на другой карте." end
		city.CivicSyncGuide(client, char)
		return "Следующая точка · " .. guideLocation(guide) .. "."
	end
	for _, id in ipairs(guideStops) do
		if not city.GetStation(id) then return "Одна из городских служб ещё не размещена на карте." end
	end
	record.guide = {step = 1, map = game.GetMap()}
	city.PersonLog(char, "Начат маршрут «Первый день»")
	city.CivicSyncGuide(client, char)
	return "Начните с приёмной НКТ. Дальше маршрут виден в городском меню F1."
end)

local function guidanceAt(_, char, station)
	local guide = account(city.Person(char)).guide
	return city.IsCityResident(char) and guide and not guide.done and guide.map == game.GetMap() and guideStops[guide.step] == station
end

city.Action("civicGuideStep", "Отметиться по памятке «Первый день»", nil, function(client, char, _, session)
	if not guidanceAt(client, char, session.station) then return "Эта точка не входит в текущий этап." end
	local guide = account(city.Person(char)).guide
	if session.station == "desk" then
		guide.step = 2
		city.PersonLog(char, "Памятка · разъяснён порядок прописки и получения пропуска")
		city.CivicSyncGuide(client, char)
		return "НКТ отмечен. Идите в ОРС за талоном на обед."
	elseif session.station == "warehouse" then
		if not city.Give(char, "wagtail_meal_voucher") then return "Освободите место в инвентаре для талона." end
		guide.step = 3
		city.PersonLog(char, "Памятка · получен стартовый талон")
		city.CivicSyncGuide(client, char)
		return "Талон у вас. Его можно обменять здесь на обед. Последняя точка — табельная смен."
	end
	guide.done = true
	city.Points(char, 1, 0, "Пройден маршрут «Первый день»")
	city.CivicSyncGuide(client, char)
	return "Маршрут завершён. Здесь открывают смены и забирают начисления."
end, guidanceAt)

function city.CivicGuidance(lines, char, station)
	local data = city.Person(char).civic
	local guide = data and data.guide
	if not guide or guide.done or guide.map ~= game.GetMap() or not city.IsCityResident(char) then return end
	if not station or station == "civic" or station == guideStops[guide.step] then
		lines[#lines + 1] = "Первый день · следующий пункт — " .. guideLocation(guide) .. "."
	end
end

function city.CivicChoices()
	local payments = {{"cash", "Наличными"}, {"bank", "Со счёта"}}
	return {
		civicTax = payments, civicDebt = payments, room = payments, rent = payments,
		civicHousing = {{"dorm", "Общежитие Слободы · от уровня 1"}, {"flat", "Городской жилфонд · от уровня 3, для хвостатых от 5"}},
		permit = {{"day", "Суточный пропуск · бесплатно"}, {"week", "Недельный · " .. money(rules.tariffs.weekPass)},
			{"night", "Ночной служебный · бесплатно"}}
	}
end

function city.CivicLines(lines, char)
	local person = city.Person(char)
	local record = account(person)
	lines[#lines + 1] = "Начисления · коммунальный сбор " .. money(record.utility) .. " · регистрационный сбор " .. money(record.registry)
	lines[#lines + 1] = "Недельный тариф " .. money(tax.utilities + tax.registry) .. " · счёт " .. money(person.bank or 0)
	if record.lastWage then
		local row = record.lastWage
		lines[#lines + 1] = "Последняя смена · начислено " .. money(row.gross) .. " · подоходный удержан " .. money(row.income)
			.. " · вычет за биоформу " .. money(row.bio)
	end
	city.HousingLines(lines, char)
	local receipt = record.receipts[#record.receipts]
	if receipt then
		lines[#lines + 1] = "Последняя квитанция №" .. receipt.id .. " · " .. receipt.title .. " · " .. money(receipt.amount)
	end
end

function city.CivicCards(char)
	local person = city.Person(char)
	return {{"Городские сборы", money(taxDue(account(person)))}, {"Взыскания", money(person.debt or 0)},
		{"Наличные", money(char:GetMoney())}}
end

function PLUGIN:CharacterVarChanged(character, field, before, after)
	if field == "faction" and before ~= after and character:GetData("wagtailCity") then
		city.CivicTick(character, city.Now())
		if character.GetPlayer then city.CivicSyncGuide(character:GetPlayer(), character) end
	end
end
