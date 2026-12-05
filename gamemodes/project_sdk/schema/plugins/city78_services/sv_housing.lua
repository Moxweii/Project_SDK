local city = ix.wagtailCity
local cfg = city.config
local rules = cfg.civic.housing
local grace = rules.graceWeeks * cfg.week
local money = ix.currency.Get
local tiers = {"dorm", "flat"}

local function dossierID(id) return "char:" .. id end

function city.NormalizeHousingIDs(state)
	-- JSON может превратить строковый ключ с номером персонажа в число.
	for _, field in ipairs({state.homes, state.housing.holds}) do
		local migrated = {}
		for key, row in pairs(field) do
			local number = tonumber(key)
			if number then migrated[key] = row end
		end
		for key, row in pairs(migrated) do
			local id = dossierID(key)
			if not field[id] then field[id] = row end
			field[key] = nil
		end
	end
end

local function address(room, char)
	if room.kind then return rules[room.kind].name .. " · место №" .. room.slot end
	return "Ранее закреплённая комната · дело №" .. char:GetID()
end

function city.HousingRecord(char, now)
	local data = city.Person(char)
	local room = data.room
	if not room then return end
	if room.expires + grace > (now or city.Now()) then return room end
	if not room.map or room.map == game.GetMap() then
		city.state.homes[dossierID(char:GetID())] = nil
		city.Changed()
	end
	data.room = nil
	city.Points(char, 0, 2, "Выселение за просрочку")
end

local function canRequest(char, kind, legacy)
	local tier = rules[kind]
	if not city.IsCityResident(char) then return false, "Жилфонд доступен городским жителям." end
	if city.HousingRecord(char) then return false, "У вас уже зарегистрировано жильё." end
	local level = not legacy and city.Race(char) == "tailed" and tier.tailedLevel or tier.level
	if city.Level(char) < level then return false, "Для этого жилья нужен уровень " .. level .. "." end
	return true
end

local function holdFor(id, now)
	local row = city.state.housing.holds[id]
	return row and row.expires > (now or city.Now()) and row or nil
end

local function freeSlots(kind, now)
	local taken, result = {}, {}
	for _, row in pairs(city.state.homes) do
		if type(row) == "table" and row.kind == kind and row.expires + grace > now then taken[row.slot] = true end
	end
	for _, row in pairs(city.state.housing.holds) do
		if row.kind == kind and row.expires > now then taken[row.slot] = true end
	end
	for number = 1, rules[kind].capacity do
		if not taken[number] then result[#result + 1] = number end
	end
	return result
end

function city.HousingRequest(char, kind, details, session)
	local tier = rules[kind]
	if kind ~= "dorm" and kind ~= "flat" then return "Выберите общежитие или городской жилфонд." end
	local allowed, failure = canRequest(char, kind)
	if not allowed then return failure end
	if city.HasHousingApproval(char) then return "За вами есть одобренное место. Оформите регистрацию." end
	local ledger = city.Ledger(char)
	local score = math.Round((ledger.loyalty or 0) * 10) + math.min(100, (ledger.shifts or 0) * 2) - (ledger.violation or 0) * 5
	local message = tier.name .. (details and (" · " .. details) or " · заявка из гражданского терминала")
	local notice = city.SubmitApplication(char, "housing", message, {kind = kind, score = score}, session)
	return notice
end

city.Action("civicHousing", "Подать заявку на жильё · " .. money(cfg.civic.tariffs.housing), "Выберите вид жилья", function(_, char, value)
	return city.HousingRequest(char, value)
end)

function city.HasHousingApproval(char)
	return holdFor(dossierID(char:GetID())) ~= nil or city.Person(char).housingApproved == true
end

function city.ReserveHousing(row, target)
	local legacy = not row.housing
	local kind = legacy and "flat" or row.housing.kind
	local now = city.Now()
	if (kind ~= "dorm" and kind ~= "flat") or row.status ~= "waiting" or row.untilTime <= now then
		return false, "Заявка на жильё закрыта или просрочена."
	end
	if target then
		local allowed, failure = canRequest(target, kind, legacy)
		if not allowed then return false, failure end
	elseif legacy then
		return false, "Для старой заявки заявитель должен находиться в городе."
	end
	local id = dossierID(row.owner)
	local existing = city.state.homes[id]
	local expires = type(existing) == "table" and existing.expires or tonumber(existing)
	if holdFor(id, now) or expires and expires + grace > now then return false, "Жильё уже выделено." end
	local slot = freeSlots(kind, now)[1]
	if not slot then return false, "Свободных мест нет. Заявка остаётся в очереди." end
	city.state.housing.holds[id] = {kind = kind, slot = slot, request = row.id, expires = now + rules.holdDays * cfg.day, legacy = legacy}
	city.Changed()
	return true
end

function city.ProcessHousing(now)
	local state = city.state
	local ledger = state.housing
	local hour = math.floor(now / 3600)
	if ledger.hour and hour <= ledger.hour then return end
	ledger.hour = hour

	for id, row in pairs(state.homes) do
		local expires = type(row) == "table" and row.expires or tonumber(row)
		if not expires or expires + grace <= now then state.homes[id] = nil end
	end
	for id, row in pairs(ledger.holds) do
		if row.expires <= now then ledger.holds[id] = nil end
	end

	local cycle = math.floor(city.Day(now) / rules.allocationDays)
	local month = ledger.month and cycle > ledger.month
	ledger.month = math.max(ledger.month or cycle, cycle)
	local queue = {}
	for _, row in ipairs(state.applications) do
		if row.housing and row.status == "waiting" and row.untilTime > now
			and ((row.housing.kind == "dorm" and row.postedAt + cfg.day <= now) or (row.housing.kind == "flat" and month)) then
			queue[#queue + 1] = row
		end
	end
	table.sort(queue, function(a, b)
		if a.housing.score ~= b.housing.score then return a.housing.score > b.housing.score end
		return a.id < b.id
	end)

	local flats = 0
	for _, row in ipairs(queue) do
		local target, client = city.ActiveCharacter(row.owner)
		if city.ReserveHousing(row, target) then
			row.status, row.closedAt = "ok", now
			row.answer = row.housing.kind == "flat" and "Место выделено по итогам распределения." or "Выделено место в общежитии."
			flats = flats + (row.housing.kind == "flat" and 1 or 0)
			if IsValid(client) then client:Notify(row.answer .. " Зарегистрируйтесь в гражданском терминале.") end
		end
	end
	if month then
		city.Post(nil, "День распределения · выделено комнат " .. flats .. ". Проверьте личное дело.", false)
	end
	city.Changed()
end

local function saveOccupancy(char, room)
	if not room.map or room.map == game.GetMap() then
		city.state.homes[dossierID(char:GetID())] = {kind = room.kind, slot = room.slot, expires = room.expires}
		city.Changed()
	end
end

city.Action("room", "Зарегистрировать жильё · " .. money(cfg.rent), "Оплата первой недели", function(_, char, source)
	local data, now = city.Person(char), city.Now()
	if city.HousingRecord(char, now) then return "У вас уже зарегистрировано жильё." end
	local id = dossierID(char:GetID())
	local place = holdFor(id, now)
	if not place and data.housingApproved then
		local slot = freeSlots("flat", now)[1]
		if not slot then return "Свободных мест пока нет. Старое одобрение сохранено." end
		place = {kind = "flat", slot = slot, legacy = true}
	end
	if not place then return "Сначала получите решение НКТ или дождитесь распределения." end
	local allowed, failure = canRequest(char, place.kind, place.legacy)
	if not allowed then return failure end
	if place.kind == "flat" and not city.Chip(char) then return "Для регистрации комнаты в жилфонде нужен активный чип." end
	local paid, failure = city.CivicDebit(char, cfg.rent, source)
	if not paid then return failure end

	local room = {kind = place.kind, slot = place.slot, map = game.GetMap(), expires = now + cfg.week, registeredAt = now}
	data.room, data.housingApproved = room, nil
	city.state.housing.holds[id] = nil
	saveOccupancy(char, room)
	for _, row in ipairs(city.state.applications) do
		if row.id == place.request then row.status, row.answer = "registered", "Жильё зарегистрировано." break end
	end
	city.CivicReceipt(char, "Первая неделя аренды · " .. address(room, char), cfg.rent, source)
	return "Зарегистрировано · " .. address(room, char) .. ". Оплачено до " .. city.CivicDate(room.expires) .. "."
end)

city.Action("rent", "Оплатить неделю аренды · " .. money(cfg.rent), "Способ оплаты", function(_, char, source)
	local now = city.Now()
	local room = city.HousingRecord(char, now)
	if not room then return "Жильё не закреплено." end
	if room.map and room.map ~= game.GetMap() then return "Аренду можно продлить в том городе, где оформлена регистрация." end
	local ends = math.max(now, room.expires) + cfg.week
	if ends > now + rules.maxPrepaidWeeks * cfg.week then return "Можно внести плату максимум за три недели вперёд." end
	local paid, failure = city.CivicDebit(char, cfg.rent, source)
	if not paid then return failure end
	room.expires = ends
	saveOccupancy(char, room)
	city.CivicReceipt(char, "Продление аренды · " .. address(room, char), cfg.rent, source)
	return "Аренда оплачена до " .. city.CivicDate(ends) .. "."
end)

city.Action("civicCertificate", "Распечатать выписку о жилье · " .. money(cfg.civic.tariffs.certificate), nil, function(_, char)
	local person = city.Person(char)
	local room = city.HousingRecord(char)
	if not room or room.expires <= city.Now() then return "Для выписки нужна действующая оплаченная регистрация." end
	if person.housingExtract == room.expires then return "Выписка на текущий срок уже выдавалась." end
	local fee = cfg.civic.tariffs.certificate
	if not char:HasMoney(fee) then return "Выписка стоит " .. money(fee) .. " наличными." end
	local location = address(room, char)
	local text = "Зарегистрирован: " .. char:GetName() .. ". " .. location .. ". Аренда оплачена до " .. city.CivicDate(room.expires) .. "."
	if not city.Give(char, "wagtail_housing_extract", {letter = text, resident = char:GetID(), expires = room.expires, address = location}) then
		return "Освободите место в инвентаре."
	end
	city.PayCash(char, fee)
	person.housingExtract = room.expires
	city.PersonLog(char, "Выдана выписка · " .. location)
	return "Выписка выдана."
end)

function city.HousingLines(lines, char)
	local now = city.Now()
	local room = city.HousingRecord(char, now)
	if room then
		local term = room.expires > now and ("оплачено до " .. city.CivicDate(room.expires))
			or ("просрочка · место сохраняется до " .. city.CivicDate(room.expires + grace))
		lines[#lines + 1] = "Регистрация · " .. address(room, char) .. " · " .. term
	else
		local place = holdFor(dossierID(char:GetID()), now)
		if place then
			lines[#lines + 1] = "Выделено · " .. address(place, char) .. " · оформите до " .. city.CivicDate(place.expires)
		elseif city.Person(char).housingApproved then
			lines[#lines + 1] = "Есть прежнее одобрение НКТ. Оформите регистрацию в жилфонде."
		else
			lines[#lines + 1] = "Регистрация жилья отсутствует."
		end
	end
	for _, kind in ipairs(tiers) do
		local tier = rules[kind]
		lines[#lines + 1] = tier.name .. " · свободно " .. #freeSlots(kind, now) .. " из " .. tier.capacity
	end
	lines[#lines + 1] = "Аренда " .. money(cfg.rent) .. " в неделю · подача заявки " .. money(cfg.civic.tariffs.housing)
	local applications = city.state.applications
	for i = #applications, 1, -1 do
		local row = applications[i]
		if row.owner == char:GetID() and row.kind == "housing" then
			local status = row.status == "waiting" and (row.untilTime > now and "на рассмотрении" or "срок истёк")
				or row.answer or "решение внесено"
			lines[#lines + 1] = "Заявка на жильё №" .. row.id .. " · " .. status
			break
		end
	end
end
