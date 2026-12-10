local city = ix.wagtailCity
local cfg = city.config
local maxLetters, maxDispatches = 20, 12
local writingDelay, messageLifetime = 15, cfg.week
local common = {"officeSend", "officeRead", "officePost"}
local applications = {nkt = {nkt = true}, gik = {gik = true}, kvd = {kvd = true, kpgb = true, ms = true}, ors = {ors = true}}
local surveySites = {forest = true, river = true, lab = true, factory = true}

local function office(faction, title, dispatch, jobs, actions, anchor)
	for _, id in ipairs(common) do actions[#actions + 1] = id end
	local roles
	if jobs then
		roles = {}
		for _, job in ipairs(jobs) do roles[job] = true end
	end
	return {faction = faction, title = title, roles = roles, actions = actions,
		labels = {officePost = dispatch}, anchor = anchor}
end

city.offices = {
	kvd = office("gs", "КВД · дежурная часть", "Оставить сводку проверки", {"kvd", "ms", "kpgb"},
		{"inspect", "fine", "resolve", "task", "contract"}),
	gik = office("gs", "ГИК · канцелярия", "Передать поручение канцелярии", {"gik"},
		{"municipal", "publish", "resolve", "amnesty", "read"}),
	gsr = office("gsr", "ГСР · табельная", "Оставить объявление о сменах", nil,
		{"shift", "wage", "task", "contract", "dossier"}),
	nkt = office("gsr", "НКТ · приёмная", "Записать решение о жилье", {"nkt"},
		{"apply", "resolve", "permit", "dossier"}),
	nkz = office("gsr", "НКЗ · регистратура", "Оставить сводку дежурного врача", {"nkz"},
		{"queue", "receive", "prescribe"}, "clinic"),
	ors = office("gsr", "ОРС · диспетчерская склада", "Оповестить о выдаче или поставке", {"ors"},
		{"task", "contract", "resolve"}),
	gph = office("gsr", "ГПХ · коммунальный пост", "Передать заявку на ремонт", {"gph"},
		{"power", "waterStatus", "priority", "task", "contract"}),
	schop = office("gs", "СЧОП · узел дежурств", "Внести запись в журнал дежурств", {"schop"},
		{"task", "contract"}),
	vdk = office("vdk", "ВДК · закрытая связь", "Доложить о маршруте", nil, {"officeRoute"}),
	pack = office("pack", "Стая · вести с тропы", "Оставить весть Стае", nil, {"dossier", "packGift"})
}
for id, def in pairs(city.offices) do def.id = id end

function city.OfficeCanAct(char, conf, action)
	if action == "resolve" then
		local roles = applications[conf.id]
		return roles and roles[city.Job(char)] == true
	end
	if action ~= "officePost" then return true end
	return not conf.roles or conf.roles[city.Job(char)] == true
end

local function route()
	local row = city.state.officeOrders.vdk
	return row and row.expires > city.Now() and row
end

local function activeRows(rows, now)
	for i = #rows, 1, -1 do
		if rows[i].expires <= now then table.remove(rows, i) end
	end
	return rows
end

local function inbox(char)
	local id = tostring(char:GetID())
	local rows = city.state.officeMail[id]
	if not rows then return {} end
	activeRows(rows, city.Now())
	if #rows == 0 then city.state.officeMail[id] = nil end
	return rows
end

local function formatId(row)
	return "№" .. row.id .. " · " .. city.Clock(row.at)
end

function city.OfficeLines(lines, char, conf, district)
	local state = city.state
	if conf.id == "ors" then
		local waiting, ready = 0, 0
		for _, order in ipairs(state.orders) do
			if order.ready <= city.Now() then ready = ready + 1 else waiting = waiting + 1 end
		end
		lines[#lines + 1] = string.format("Склад · еда %d · топливо %d · лекарства %d · хозяйство %d",
			state.stock.food, state.stock.fuel, state.stock.medicine, state.stock.utility)
		lines[#lines + 1] = string.format("Заказов в работе %d · к выдаче %d", waiting, ready)
	elseif conf.id == "nkz" then
		local urgent, routine = 0, 0
		for _, ticket in ipairs(state.tickets) do
			if ticket.district == district then
				if ticket.urgent then urgent = urgent + 1 else routine = routine + 1 end
			end
		end
		lines[#lines + 1] = string.format("Талоны района · срочных %d · обычных %d", urgent, routine)
	elseif conf.id == "gph" then
		lines[#lines + 1] = string.format("Подстанция %d%% · давление воды %d%%", math.Round(state.infrastructure.power), math.Round(state.infrastructure.water))
		local stopped = {}
		for _, id in ipairs(cfg.districtOrder) do
			if not state.districtPower[id] then stopped[#stopped + 1] = cfg.districts[id].name end
		end
		lines[#lines + 1] = #stopped > 0 and ("Без света · " .. table.concat(stopped, ", ")) or "Все районы на связи."
	elseif conf.id == "gsr" then
		local record = city.Person(char)
		lines[#lines + 1] = record.shift and ("Смена · этап " .. record.shift.stage .. " из " .. cfg.shiftSteps) or "Табель · незакрытых смен нет."
		lines[#lines + 1] = "Начислено · " .. ix.currency.Get(record.pendingWages or 0)
	elseif conf.id == "gik" then
		lines[#lines + 1] = "Бюджет города · " .. ix.currency.Get(state.budget)
	elseif conf.id == "pack" then
		lines[#lines + 1] = "Ваше доверие Стаи · " .. city.Person(char).wild
	elseif conf.id == "vdk" then
		local order = route()
		if order then
			lines[#lines + 1] = "Маршрут №" .. order.id .. " · " .. cfg.stations[order.site].name
				.. (order.report and (" · обследовал " .. order.report) or " · требуется отметка на месте")
		else
			lines[#lines + 1] = "Открытых разведмаршрутов нет."
		end
	end
	local dept = city.Job(char)
	if dept and applications[conf.id] and applications[conf.id][dept] then
		local listed = 0
		for _, row in ipairs(state.applications) do
			if row.department == dept and row.status == "waiting" and row.untilTime > city.Now() then
				lines[#lines + 1] = "Заявка №" .. row.id .. " · " .. city.RequestLabel(row.kind) .. " · " .. row.detail
				listed = listed + 1
				if listed == 4 then break end
			end
		end
	end
	if dept then
		local listed = 0
		for _, task in ipairs(state.tasks) do
			if task.department == dept and city.Now() < task.expires then
				lines[#lines + 1] = "Поручение №" .. task.id .. " · " .. task.title .. " · " .. cfg.districts[task.district].name
				listed = listed + 1
				if listed >= 4 then break end
			end
		end
	end

	local messages = inbox(char)
	for i = #messages, math.max(1, #messages - 5), -1 do
		local row = messages[i]
		if row.faction == conf.faction then
			lines[#lines + 1] = (row.read and "Письмо " or "Новое письмо ") .. formatId(row) .. " · от " .. row.sender
		end
	end
	local reports = state.officeDispatch[conf.id] or {}
	for i = #reports, math.max(1, #reports - 4), -1 do
		local row = reports[i]
		lines[#lines + 1] = formatId(row) .. " · " .. row.sender .. " · " .. row.text
	end
end

local function throttled(char)
	local data, real = city.Person(char), os.time()
	if (data.officeWrote or 0) > real - writingDelay then return true end
	data.officeWrote = real
	return false
end

city.Action("officePost", "Запись ведомства", "Текст служебной записи", function(_, char, value, session)
	if #value < 4 then return "Введите текст записи." end
	local conf = session.office
	if not conf or not city.OfficeCanAct(char, conf, "officePost") then return "Нет допуска к журналу ведомства." end
	if throttled(char) then return "Подождите 15 секунд перед новой записью." end
	local rows = city.state.officeDispatch[conf.id] or {}
	city.state.officeDispatch[conf.id] = rows
	rows[#rows + 1] = {id = city.ID(), sender = char:GetName(), text = value, at = city.Now()}
	if #rows > maxDispatches then table.remove(rows, 1) end
	city.PersonLog(char, "Запись в журнале · " .. conf.title)
	city.Changed()
	return "Запись внесена."
end)

city.Action("officeSend", "Отправить письмо своей фракции", "Номер личного дела, пробел, текст письма", function(_, char, input, session)
	local raw, message = input:match("^(%d+)%s+(.+)$")
	local id = tonumber(raw)
	local target, client
	if id then target, client = city.ActiveCharacter(id) end
	target = target or id and ix.char and ix.char.loaded and ix.char.loaded[id]
	local conf = session.office
	if not conf or not target or target == char or city.Faction(target) ~= conf.faction then
		return "Укажите известного персонажа своей фракции."
	end
	if not message or #message < 4 then return "Введите текст письма." end
	local rows = inbox(target)
	if #rows >= maxLetters then return "Ящик адресата заполнен." end
	if throttled(char) then return "Подождите 15 секунд перед новым письмом." end
	local now = city.Now()
	rows[#rows + 1] = {id = city.ID(), sender = char:GetName(), text = message, at = now,
		faction = conf.faction, expires = now + messageLifetime}
	city.state.officeMail[tostring(id)] = rows
	city.PersonLog(char, "Отправлено ведомственное письмо №" .. rows[#rows].id)
	city.Changed()
	if IsValid(client) then client:Notify("Есть новое письмо в терминале вашей фракции.") end
	return "Письмо доставлено в ящик персонажа."
end)

city.Action("officeRoute", "Запланировать разведмаршрут", "Выберите ориентир", function(_, char, value)
	if not surveySites[value] or not city.GetStation(value) then return "На карте нет указанного ориентира." end
	local order = route()
	if order and not order.report then return "Сначала обследуйте точку действующего маршрута." end
	if throttled(char) then return "Подождите 15 секунд перед новой записью." end
	city.state.officeOrders.vdk = {id = city.ID(), site = value, expires = city.Now() + cfg.day}
	city.PersonLog(char, "Намечен ведомственный маршрут")
	city.Changed()
	return "Маршрут передан своим. Отметку ставят на месте."
end)

city.Action("officeSurvey", "Отметить разведмаршрут ВДК", nil, function(client, char, _, session)
	local order = route()
	if not order or order.report or order.site ~= session.station or city.Faction(char) ~= "vdk" then
		return "Здесь нет действующего маршрута."
	end
	return city.Perform(client, char, 8, function(current)
		if route() ~= order or order.report or city.Faction(current) ~= "vdk"
			or not city.CanReachStation(client, session.entity, session.station) then return "Маршрут уже закрыт или прерван." end
		order.report = current:GetName()
		city.PersonLog(current, "Разведано · " .. cfg.stations[order.site].name)
		city.Changed()
		return "Отметка появится на закрытом терминале ВДК."
	end, "Сверяю ориентир…")
end, function(_, char, station)
	local order = route()
	return order and not order.report and order.site == station and city.Faction(char) == "vdk"
end)

city.Action("officeRead", "Открыть входящее письмо", "Номер письма", function(_, char, value, session)
	local id, conf = tonumber(value), session.office
	if not id or not conf then return "Укажите номер письма." end
	for _, row in ipairs(inbox(char)) do
		if row.id == id and row.faction == conf.faction then
			row.read = true
			city.Changed()
			return formatId(row) .. " · " .. row.sender .. " · " .. row.text
		end
	end
	return "Письмо в вашем ящике не найдено."
end)

function city.PruneOfficeMail(now)
	for id, rows in pairs(city.state.officeMail) do
		activeRows(rows, now)
		if #rows == 0 then city.state.officeMail[id] = nil end
	end
end
