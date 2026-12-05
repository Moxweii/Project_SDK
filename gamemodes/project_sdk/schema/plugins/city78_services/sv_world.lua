local city = ix.wagtailCity
local cfg = city.config
local jobs, rests = {}, {}
local nextTick, previousTick = 0, nil
local sectors = {"centre", "civil", "sloboda", "joint", "industry"}
local eventIDs = {"blizzard", "blackout", "brokenPipe", "epidemic", "foodShortage", "audit", "raid", "wreck", "festival", "storm", "fire", "cleanup"}

local function activeEvent(id) return city.state.event and city.state.event.id == id end
local function displayMode(now)
	if activeEvent("blackout") then return 1 end
	if activeEvent("raid") then return 2 end
	if activeEvent("blizzard") or city.IsColdWave(now) then return 3 end
	if not ix.date.current then return 0 end
	local date = ix.date.Get()
	local month, day = date:getmonth(), date:getday()
	if month == 12 and day >= 30 or month == 1 and day <= 7 then return 4 end
	return 0
end

local function syncDisplay(now)
	local mode = displayMode(now)
	if GetGlobalInt("wagtailCityVisual", 0) ~= mode then SetGlobalInt("wagtailCityVisual", mode) end
end

local function notify(text) for _, client in player.Iterator() do if client:GetCharacter() then client:Notify(text) end end end
local function medical(character)
	local scav = ix.plugin.Get("scavhud")
	return scav and scav.medical.Get(character)
end

local function available(client, char)
	if jobs[client] or rests[client] then return false end
	local plugin = ix.plugin.Get("scavhud")
	if not plugin then return true end
	local med = plugin.medical
	return med.Get(char).conscious > 0 and not med.HasTreatment(client) and not med.ExtractionBusy(client) and not med.Scanning(client)
end

function city.Busy(client) return jobs[client] ~= nil end

function city.Perform(client, char, duration, finish, message, requirements)
	if not available(client, char) then return "Сначала завершите текущее действие." end
	if requirements and not city.FindMaterials(char, requirements) then return "Не хватает инструментов или материалов." end
	jobs[client] = {character = char, finish = CurTime() + duration, pos = client:GetPos(), work = finish}
	client:SetAction(message, duration)
	return message
end

function city.Rest(client, char, mode)
	if not available(client, char) then return false end
	local fatigue = city.Person(char).fatigue
	if fatigue < 5 then return false end
	rests[client] = {character = char, pos = client:GetPos(), mode = mode, started = city.Now()}
	return true
end

local function stopJob(client)
	jobs[client] = nil
	if IsValid(client) then client:SetAction() end
end

function city.ClearPlayer(client)
	if jobs[client] then stopJob(client) end
	rests[client] = nil
end

local function work(now)
	for client, job in pairs(jobs) do
		local char = city.Actor(client)
		if char ~= job.character or client:GetPos():DistToSqr(job.pos) > 76 ^ 2 then
			stopJob(client)
		elseif now >= job.finish then
			stopJob(client)
			client:Notify(job.work(char))
		end
	end
end

function PLUGIN:PostEntityTakeDamage(client, _, applied)
	if applied then
		city.ClearPlayer(client)
	end
end

local function taskRecord(department, district, action, duration, title)
	local tasks = city.state.tasks
	if #tasks >= cfg.maxPending then return end
	local row = {id = city.ID(), department = department, district = district, action = action, title = title,
		expires = city.Now() + duration, pay = 20}
	tasks[#tasks + 1] = row
	city.Changed()
	return row.id
end

function city.StartEvent(id, area)
	local state, event = city.state, cfg.events[id]
	if state.event or not event then return false end
	if id == "emission" and game.GetMap() ~= cfg.exploration.map then return false end
	local district = cfg.districts[area] and area or "joint"
	local duration = event.hours * 3600
	local warning = id == "emission" and os.time() + 180 or nil
	if warning then duration = duration + math.ceil(180 / math.max(1, ix.date.timeScale or 5)) * 60 end
	state.event = {id = id, district = district, untilTime = city.Now() + duration, warningUntil = warning}
	state.event.task = taskRecord(event.department, district, event.act, duration, event.name)
	state.unrest = math.Clamp(state.unrest + event.unrest, 0, 100)
	if id == "blackout" then state.infrastructure.power = math.min(state.infrastructure.power, 55) end
	if id == "brokenPipe" then state.infrastructure.water = math.min(state.infrastructure.water, 10) end
	if id == "foodShortage" then state.stock.food = math.floor(state.stock.food * 0.6) end
	if id == "blizzard" then SetGlobalBool("wagtailWhiteWall", true) end
	syncDisplay(city.Now())
	city.Post(nil, event.name .. " · " .. cfg.districts[district].name, true)
	city.Journal("Событие", event.name, district)
	notify("Городская сводка · " .. event.name .. ".")
	if warning then
		city.WarnEmission()
		notify("Сирена укрытия. До выброса три минуты. Уйдите с открытого участка.")
	end
	return true
end

function city.EndEvent(reason)
	local state = city.state
	if not state.event then return end
	local event = state.event
	for i = #state.tasks, 1, -1 do
		if state.tasks[i].id == event.task then table.remove(state.tasks, i) break end
	end
	state.event = nil
	SetGlobalBool("wagtailWhiteWall", false)
	syncDisplay(city.Now())
	city.Journal("Событие", cfg.events[event.id].name .. " · " .. reason, event.district)
end

function city.CompleteTask(char, action, district)
	local state = city.state
	for i, row in ipairs(state.tasks) do
		local transferable = action == "deliver" or action == "publish" or action == "receive" or action == "repairpower" or action == "repairwater"
		if row.owner == char:GetID() and row.action == action and city.Now() < row.expires and (row.district == district or transferable) then
			local pay = math.min(state.budget, row.pay)
			if pay > 0 and char:GiveMoney(pay) == false then return false end
			city.Budget(-pay)
			state.order = math.min(100, state.order + 1)
			state.unrest = math.max(0, state.unrest - 1)
			state.weekStats[row.department] = (state.weekStats[row.department] or 0) + 1
			city.Points(char, row.action == "cleanup" and 2 or 1, 0, "Поручение №" .. row.id)
			table.remove(state.tasks, i)
			city.Journal("Поручение", row.title .. " · закрыто", row.district)
			if state.event and state.event.task == row.id and row.action ~= "measure" and row.action ~= "inspect" then city.EndEvent("Задача выполнена") end
			return true
		end
	end
end

city.Action("task", "Поручения района", nil, function(_, char)
	for _, row in ipairs(city.state.tasks) do
		if row.owner == char:GetID() then return "Ваше поручение №" .. row.id .. " · " .. row.title end
	end
	return "Свободные поручения видны в списке. Укажите номер в кнопке «Взять поручение»."
end)
city.Action("contract", "Взять поручение", "Номер поручения", function(_, char, value)
	local id = tonumber(value)
	local department = city.Job(char)
	for _, row in ipairs(city.state.tasks) do
		if row.owner == char:GetID() then return "Сначала завершите уже взятое поручение." end
	end
	for _, row in ipairs(city.state.tasks) do
		if row.id == id and not row.owner and row.expires > city.Now()
			and (row.department == department or row.action == "cleanup") then
			row.owner = char:GetID()
			city.Changed()
			return "Поручение взято · " .. row.title
		end
	end
	return "Поручение занято, просрочено или относится к другому ведомству."
end)

local function engineering(client, char) return client:IsAdmin() or city.Job(char) == "gph" end
city.Action("power", "Состояние подстанции", nil, function(_, _, _, s)
	return string.format("Подстанция %d%% · район %s.", math.Round(city.state.infrastructure.power), city.state.districtPower[s.district] and "под напряжением" or "отключён")
end)
city.Action("waterStatus", "Состояние воды", nil, function()
	return string.format("Давление в сети %d%%.", math.Round(city.state.infrastructure.water))
end)

local function repair(kind, task)
	return function(client, char, _, session)
		return city.Perform(client, char, 20, function(current)
			if not engineering(client, current) then return "Допуск изменился." end
			local supply = city.FindMaterials(current, {wagtail_wire = 1, wagtail_scrap = 1})
			if not supply then return "Нужны провода и металл." end
			local state = city.state
			if state.infrastructure[kind] >= 100 then return "Оборудование исправно." end
			city.UseMaterials(supply)
			state.infrastructure[kind] = 100
			city.Journal("ГПХ", "Оборудование отремонтировано", session.district)
			city.CompleteTask(current, task, session.district)
			return "Оборудование восстановлено."
		end, "Ремонтирую оборудование…", {wagtail_wire = 1, wagtail_scrap = 1})
	end
end
city.Action("repairpower", "Отремонтировать подстанцию", nil, repair("power", "repairpower"), engineering)
city.Action("repairwater", "Восстановить водоснабжение", nil, repair("water", "repairwater"), engineering)
city.Action("priority", "Приоритет района", "centre / civil / sloboda / joint / industry", function(_, _, id)
	if not cfg.districts[id] or cfg.districts[id].demand == 0 then return "Укажите городской район." end
	city.state.priority = id
	city.Journal("ГПХ", "Приоритет питания · " .. cfg.districts[id].name)
	return "Район исключён из планового графика отключений."
end, engineering)

city.Action("extinguish", "Подать воду на тушение", nil, function(client, char, _, session)
	if not activeEvent("fire") then return "Дежурный не зарегистрировал пожар." end
	return city.Perform(client, char, 20, function(current)
		if not activeEvent("fire") then return "Пожар уже ликвидирован." end
		local water = city.FindMaterials(current, {scav_dirty_water = 1})
		if not water then return "Принесите воду." end
		city.UseMaterials(water)
		city.CompleteTask(current, "extinguish", session.district)
		if activeEvent("fire") then city.EndEvent("Пожар потушен") end
		return "Пожар потушен."
	end, "Готовлю воду для тушения…", {scav_dirty_water = 1})
end)

city.Action("cleanup", "Выйти на уборку района", nil, function(client, char, _, session)
	local district = city.state.district[session.district]
	if district.trash < 1 and not activeEvent("cleanup") then return "Здесь уже убрано." end
	return city.Perform(client, char, 18, function(current)
		district.trash = math.max(0, district.trash - 5)
		district.trust = math.min(100, district.trust + 1)
		city.CompleteTask(current, "cleanup", session.district)
		city.Changed()
		return "Мусор сдан."
	end, "Убираю участок…")
end)

local function electricity(now)
	local state = city.state
	local absoluteHour = math.floor(now / 3600)
	local cycleHour = (now % (cfg.outageHours * 3600)) / 60
	local scheduled = sectors[math.floor(absoluteHour / cfg.outageHours) % #sectors + 1]
	if scheduled == state.priority then scheduled = sectors[math.floor(absoluteHour / cfg.outageHours + 1) % #sectors + 1] end
	local capacity = cfg.powerCapacity * state.infrastructure.power / 100
	local demand = 0
	for _, id in ipairs(sectors) do demand = demand + cfg.districts[id].demand end
	local remaining = capacity
	for _, id in ipairs(sectors) do
		local blocked = id == scheduled and capacity < demand and cycleHour < cfg.outageDuration
		local powered = not blocked and (capacity >= 90 or remaining >= cfg.districts[id].demand)
		if powered then remaining = remaining - cfg.districts[id].demand end
		state.districtPower[id] = powered
	end
	for _, id in ipairs(sectors) do SetGlobalBool("wagtailPower_" .. id, state.districtPower[id]) end
end

function PLUGIN:WagtailRegistryCanUse(_, entity)
	if game.GetMap() ~= "rp_nizhnelesograviysk" then return end
	return city.state.districtPower[city.District(entity:GetPos())]
end

local function train(now)
	local state = city.state
	state.train = state.train or {cargo = {}}
	local rail = state.train
	if not rail.due then
		local day = city.Day(now)
		local first
		for _, hour in ipairs(cfg.trainHours) do
			local point = day * cfg.day + hour * 3600
			if point > now and not first then first = point end
		end
		rail.due = first or (day + 1) * cfg.day + cfg.trainHours[1] * 3600
		if activeEvent("blizzard") then rail.due, rail.delay = rail.due + 7200, true end
	elseif now >= rail.due then
		if activeEvent("wreck") then
			rail.due, rail.delay = now + 3600, true
			return
		end
		rail.arrived, rail.due, rail.delay = now, nil, nil
		for group, amount in pairs(cfg.stock) do rail.cargo[group] = math.min(amount * 2, (rail.cargo[group] or 0) + math.ceil(amount * 0.30)) end
		city.Journal("Вокзал", "Прибыл состав со снабжением", "civil")
		notify("Со станции сообщают о прибытии груза.")
	end
end

local function keepRecent(rows, field, now)
	for i = #rows, 1, -1 do
		local expires = rows[i][field]
		if expires and expires <= now then table.remove(rows, i) end
	end
end

local function foundProperty(now)
	local state = city.state
	if #state.lost >= cfg.maxPending then return end
	for _, entity in ipairs(ents.FindByClass("ix_item")) do
		local item = ix.item.instances[entity.ixItemID]
		if item and entity.ixCharID and item.invID == 0 and not item:GetData("cityRental")
			and (city.catalogue[item.uniqueID] or cfg.items[item.uniqueID]) then
			local dropped = entity.wagtailObservedDrop or now
			entity.wagtailObservedDrop = dropped
			if dropped + cfg.day <= now then
				state.lost[#state.lost + 1] = {id = city.ID(), owner = entity.ixCharID,
					uniqueID = item.uniqueID, data = table.Copy(item:GetData(true)), expires = now + cfg.week}
				item:Remove()
				city.Changed()
				if #state.lost >= cfg.maxPending then break end
			end
		end
	end
end

local function daily(day, now)
	local state = city.state
	city.PruneOfficeMail(now)
	for i = #state.orders, 1, -1 do
		local order = state.orders[i]
		if order.expires <= now then
			for _, row in ipairs(order.goods) do
				local def = city.catalogue[row.id]
				if def then state.stock[def.group] = math.min(cfg.stock[def.group] * 2, state.stock[def.group] + row.left) end
			end
			table.remove(state.orders, i)
		end
	end
	for i = #state.applications, 1, -1 do
		local row = state.applications[i]
		if (row.closedAt or row.untilTime) + cfg.week < now then table.remove(state.applications, i) end
	end
	keepRecent(state.lost, "expires", now)
	for group, stock in pairs(state.stock) do state.stock[group] = math.max(0, stock - (group == "utility" and 1 or 2)) end
	local expense = math.min(15, state.budget)
	city.Budget(-expense)
	if state.stock.food == 0 then state.unrest = math.min(100, state.unrest + 4) end
	if state.budget > 800 and state.stock.food > 6 and math.random(3) == 1 then
		taskRecord("gph", "joint", "cleanup", 6 * 3600, "Дополнительный субботник")
	end
	for _, client in player.Iterator() do
		local char = client:GetCharacter()
		if char then
			local person = city.Person(char)
			if person.lastViolation and day - person.lastViolation >= 7 and (city.Ledger(char).violation or 0) > 0 and not person.amnestyDay then
				person.amnestyDay = day
				city.Points(char, 0, -1, "Семь суток без нарушений")
			end
			if not state.letters[tostring(char:GetID())] and math.random(140) == 1 then
				state.letters[tostring(char:GetID())] = {item = math.random(2) == 1 and "wagtail_letter" or "scav_bread", text = "Передача с вокзала."}
				client:Notify("На вокзал пришла посылка на ваше имя.")
			end
		end
	end
	if not state.event then
		local id = eventIDs[math.random(#eventIDs)]
		if state.unrest > 70 then id = "raid" end
		if state.stock.food < 5 then id = "foodShortage" end
		if math.random() < math.min(1, #player.GetAll() / 4) then city.StartEvent(id, sectors[math.random(#sectors)]) end
	end
	city.Changed()
end

local function weekly(week)
	local state = city.state
	local department, count
	for id, score in pairs(state.weekStats) do
		if not count or score > count then department, count = id, score end
	end
	local headline = string.format("Итоги недели · бюджет %s, порядок %d, недовольство %d%s.", ix.currency.Get(state.budget), state.order, state.unrest,
		department and (", лучшие показатели у " .. department:upper()) or "")
	city.Post(nil, headline, false)
	state.gazette = {text = headline, week = week}
	local eligible = {}
	for _, viewer in player.Iterator() do
		local char = viewer:GetCharacter()
		if char and (city.Ledger(char).violation or 0) == 0 and city.Person(char).weekShifts > 0
			and not state.letters[tostring(char:GetID())] then eligible[#eligible + 1] = char end
	end
	if #eligible > 0 then
		local winner = eligible[math.random(#eligible)]
		state.letters[tostring(winner:GetID())] = {item = "scav_ration_worker", text = "Лотерея «Хлебный билет» · дополнительный паёк."}
		city.Post(nil, "Хлебный билет недели · персонаж №" .. winner:GetID() .. ". Приз на вокзале.", false)
	end
	state.weekStats = {}
	taskRecord("gph", "joint", "cleanup", cfg.day, "Недельный субботник")
end

local function calendar(now)
	local state = city.state
	local hour, day, week = math.floor(now / 3600), city.Day(now), math.floor(now / cfg.week)
	local old = state.calendar
	state.calendar = {hour = hour, day = day, week = week}
	if old and hour ~= old.hour then
		local gameHour = hour % 24
		local winter = ix.wagtailWinter
		local drifts = winter and winter.SnowDistricts and winter.SnowDistricts() or {}
		local snowfall = math.Round(Schema:GetLocalForecast()[7] * 5)
		for id, data in pairs(state.district) do
			if id ~= "forest" then data.trash = math.min(200, data.trash + 2) end
			data.snow = math.min(100, data.snow + snowfall)
			if id ~= "forest" and drifts[id] and data.snow >= 50 and now >= (data.nextSnowTask or 0) then
				local pending = false
				for _, task in ipairs(state.tasks) do
					if task.district == id and task.action == "cleanup" and task.expires > now then pending = true break end
				end
				if not pending and taskRecord("gph", id, "cleanup", cfg.day, "Расчистить сугробы · " .. cfg.districts[id].name) then
					data.nextSnowTask = now + cfg.day / 2
				end
			end
		end
		state.infrastructure.power = math.max(15, state.infrastructure.power - (activeEvent("blackout") and 3 or 0.6))
		local pressure = state.districtPower.joint and not activeEvent("brokenPipe") and 1 or -12
		state.infrastructure.water = math.Clamp(state.infrastructure.water + pressure, 0, 100)
		foundProperty(now)
		if gameHour == 7 or gameHour == 18 then
			city.Post(nil, "Городское радио · " .. Schema:GetLocalForecast()[1] .. ". Проверяйте объявления ведомств.", false)
		elseif gameHour == 12 and not city.IsColdWave(now) then
			city.Post(nil, "Полуденная лекция · хранение топлива и помощь на морозе.", false)
		end
		city.Changed()
	end
	if old and day > old.day then daily(day, now) end
	if old and week > old.week then weekly(week) end
end

local function curfew(client, char, p, district, now)
	if district == "forest" or city.Faction(char) == "pack" or city.Faction(char) == "vdk" then return end
	local job = city.Job(char)
	if job == "nkz" or job == "gph" or (p.nightUntil or 0) > now then return end
	local hour = city.Hour(now)
	local start = activeEvent("raid") and 18 or (city.Race(char) == "tailed" and cfg.curfewTailed or cfg.curfewHuman)
	local day = city.Day(now) - (hour < cfg.curfewEnd and 1 or 0)
	local minute = math.floor(now / 60) % 1440
	if minute >= start * 60 - 15 and minute < start * 60 and p.curfewWarning ~= day and city.Chip(char) then
		p.curfewWarning = day
		client:Notify("До комендантского часа осталось меньше 15 минут.")
	end
	if (hour >= start or hour < cfg.curfewEnd) and p.curfewDay ~= day and city.Outside(client) then
		p.curfewDay = day
		p.curfewCount = (p.curfewCount or 0) + 1
		city.Fine(char, cfg.curfewFine, "Комендантский час")
		city.Points(char, 0, p.curfewCount >= 2 and cfg.curfewRepeat or 1, "Нарушение комендантского часа")
		city.Journal("Комендантский час", "Отмечено нарушение №" .. char:GetID(), district)
		client:Notify("За выход на улицу в комендантский час внесено взыскание.")
	end
end

local function stampTrace(client, char, p, now)
	if not city.Chip(char) then return end
	local pos = client:GetPos()
	local x, y = math.floor(pos.x / 256), math.floor(pos.y / 256)
	local trace = p.trace
	local last = trace[#trace]
	if last and last.x == x and last.y == y and now - last.at < 7200 then return end
	trace[#trace + 1] = {at = now, x = x, y = y}
	while #trace > 64 or trace[1].at + cfg.week < now do table.remove(trace, 1) end
end

local function simulate(client, char, now, delta, sick)
	local p = city.Person(char)
	local district = city.District(client:GetPos())
	local rest = rests[client]
	local hour = now / 3600
	local age = math.max(0, now - (p.lastTick or now))
	local minutes = delta / 60
	if age > 3600 then age = 0 end
	p.lastTick = now
	p.hygiene = math.max(0, p.hygiene - age * 2 / 3600)
	if rest and rest.character == char and client:GetPos():DistToSqr(rest.pos) <= 68 ^ 2 then
		p.fatigue = math.max(0, p.fatigue - age * cfg.sleeps[rest.mode] / (6 * 3600))
		if p.fatigue == 0 then rests[client] = nil client:Notify("Вы отдохнули.") end
	else
		rests[client] = nil
		local running = client:GetVelocity():Length2D() > 190
		if running or p.shift then p.fatigue = math.min(100, p.fatigue + minutes * (running and 2 or 1)) end
	end
	local health = medical(char)
	if health and health.survival then
		local area = city.state.district[district]
		local risk = 0.10 * minutes
		if p.hygiene < 30 then risk = risk + 0.10 * minutes end
		if health.temp < 340 then risk = risk + 0.10 * minutes end
		if area.trash > 100 then risk = risk * 1.2 end
		if health.survival.respiratory < 18 then
			local nearSick = false
			for _, carrier in ipairs(sick) do
				if carrier ~= client and client:GetPos():DistToSqr(carrier:GetPos()) < 80 ^ 2 then nearSick = true break end
			end
			if (nearSick or activeEvent("epidemic") and city.state.event.district == district) and math.random() < risk then
				health.survival.respiratory = 45
				client:Notify("Появились признаки респираторного недомогания.")
			end
		end
		local zone, dose = city.MeasureExposure(client, now)
		if zone then
			health.dose = math.min(20000000, health.dose + delta * dose)
			if p.lastZone ~= zone then
				p.lastZone = zone
				if (p.permitUntil or 0) <= now and (p.anomalyViolation or 0) < city.Day(now) then
					p.anomalyViolation = city.Day(now)
					city.Points(char, 0, 3, "Вход в закрытую зону")
				end
			end
		else p.lastZone = nil end
	end
	if (p.lastWearHour or math.floor(hour)) < math.floor(hour) then
		local worn = char:GetData("scavWinterWear", {})
		if next(worn) then
			local inventory = city.Inventory(char)
			local items = inventory and inventory:GetItems()
			for _, id in pairs(worn) do
				local item = items and items[id]
				if item then
					local wear = math.min(100, math.floor(hour) - p.lastWearHour)
					local durability = item:GetData("wagtailDurability", 100)
					local after = math.max(0, durability - wear)
					if durability ~= after then item:SetData("wagtailDurability", after) end
				end
			end
		end
	end
	p.lastWearHour = math.floor(hour)
	city.CivicTick(char, now)
	local week = math.floor(now / cfg.week)
	if p.debtWeek and p.debtWeek < week and (p.debt or 0) > 0 then p.debt = math.min(1000000, city.RoundMoney(p.debt * 1.10)) end
	p.debtWeek = week
	if game.GetMap() == "rp_nizhnelesograviysk" then
		curfew(client, char, p, district, now)
		stampTrace(client, char, p, now)
	end
	if (p.lastSaveHour or 0) < math.floor(hour) then
		p.lastSaveHour = math.floor(hour)
		city.SavePerson(char, p)
	end
	client:SetLocalVar("wagtailFatigue", math.floor(p.fatigue))
end

function PLUGIN:SetupMove(client, movement)
	local char = client:GetCharacter()
	if not char then return end
	local tired = city.Person(char).fatigue
	if tired >= 80 then
		movement:SetMaxClientSpeed(movement:GetMaxClientSpeed() * 0.84)
		movement:SetMaxSpeed(movement:GetMaxSpeed() * 0.84)
	end
end

function PLUGIN:Think()
	local real = CurTime()
	if real < nextTick then return end
	work(real)
	if not previousTick or real >= previousTick + 5 then
		local delta = math.min(15, real - (previousTick or real))
		previousTick = real
		local now = city.Now()
		local state = city.state
		if state.event and now >= state.event.untilTime then city.EndEvent("Истёк срок") end
		SetGlobalBool("wagtailWhiteWall", activeEvent("blizzard") and true or false)
		city.TickColdWave(now)
		syncDisplay(now)
		city.TickExploration(now)
		city.TickQueues()
		city.ProcessHousing(now)
		calendar(now)
		electricity(now)
		train(now)
		for i = #state.tasks, 1, -1 do
			if now >= state.tasks[i].expires then
				table.remove(state.tasks, i)
				state.unrest = math.min(100, state.unrest + 1)
				city.Changed()
			end
		end
		local sick = {}
		local districts = {}
		for _, client in player.Iterator() do
			local char = city.Actor(client)
			if char then
				local district = city.District(client:GetPos())
				local count = districts[district] or {all = 0, sick = 0}
				count.all = count.all + 1
				local health = medical(char)
				if health and health.survival and health.survival.respiratory >= 18 then
					sick[#sick + 1] = client
					count.sick = count.sick + 1
				end
				districts[district] = count
			end
		end
		for district, count in pairs(districts) do
			state.district[district].illnesses = count.sick
			if not state.event and count.all >= 5 and count.sick / count.all > 0.10 and now >= (state.district[district].nextEpidemic or 0) then
				state.district[district].nextEpidemic = now + 3 * cfg.day
				city.StartEvent("epidemic", district)
			end
		end
		for _, client in player.Iterator() do
			local char = city.Actor(client)
			if char then simulate(client, char, now, delta, sick) end
		end
	end
	nextTick = real + 0.25
end

function PLUGIN:WagtailCitySnowCleared(client, entity, shovel)
	local char = city.Actor(client)
	if not char then return end
	local district = city.District(entity:GetPos())
	local data = city.state.district[district]
	data.snow = math.max(0, data.snow - 5)
	if shovel then shovel:SetData("wagtailDurability", math.max(0, shovel:GetData("wagtailDurability", 100) - 1)) end
	city.CompleteTask(char, "cleanup", district)
	city.Changed()
end

local loot = {"wagtail_scrap", "wagtail_wire", "wagtail_fabric", "wagtail_blueprint", "wagtail_sample"}
city.Action("search", "Осмотреть заброшенный объект", nil, function(client, char, _, session)
	local p, now = city.Person(char), city.Now()
	local field = "salvaged_" .. session.station
	if p[field] == city.Day(now) then return "Этот участок уже осматривали сегодня." end
	return city.Perform(client, char, 18, function(current)
		local reward = loot[math.random(#loot)]
		if not city.Give(current, reward) then return "Освободите место в инвентаре." end
		p[field] = city.Day()
		city.PersonLog(current, "Находка в заброшенной зоне · " .. ix.item.list[reward].name)
		return "Найдено · " .. ix.item.list[reward].name
	end, "Осматриваю остатки оборудования…")
end)

city.Action("measure", "Замерить радиацию", nil, function(client, char, _, session)
	if not city.FindMaterials(char, {scav_dosimeter = 1}) then return "Нужен дозиметр." end
	local now = city.Now()
	local zone, measured = city.MeasureExposure(client, now)
	local rate = math.floor(measured)
	local mark = city.Clock(now) .. " · " .. cfg.stations[session.station].name .. " · " .. rate .. " мкЗв/с"
	city.PersonLog(char, "Последний замер · " .. mark)
	if zone then
		city.CompleteTask(char, "measure", session.district)
		return "Замер сохранён в личном деле. " .. mark .. "."
	end
	return "В этом месте превышения нет. Замер сохранён в личном деле."
end)

city.Action("forage", "Собрать лесные запасы", nil, function(client, char)
	local person, day = city.Person(char), city.Day()
	if person.forageDay == day then return "В этом месте сегодня уже собирали." end
	return city.Perform(client, char, 10, function(current)
		local item = city.state.season == "winter" and "wagtail_lumber" or "wagtail_berries"
		if not city.Give(current, item) then return "Освободите место в инвентаре." end
		person.forageDay = day
		city.SavePerson(current, person)
		return "Найдено · " .. ix.item.list[item].name
	end, "Собираю припасы…")
end)
city.Action("tracks", "Прочесть следы на снегу", nil, function(client, char)
	local inventory = city.Inventory(char)
	if city.Race(char) ~= "tailed" and not (inventory and inventory:HasItem("wagtail_compass")) then
		return "Для чтения следов понадобится компас или знакомство с метками Стаи."
	end
	local winter = ix.wagtailWinter
	return winter and winter.ReadTracks and winter.ReadTracks(client, char) or "Следы сейчас недоступны."
end)
city.Action("fish", "Порыбачить", nil, function(client, char)
	local person, day = city.Person(char), city.Day()
	if person.fishDay == day then return "Сегодня улов уже получен." end
	return city.Perform(client, char, 55, function(current)
		if not city.Give(current, "wagtail_fish") then return "Освободите место в инвентаре." end
		person.fishDay = day
		city.SavePerson(current, person)
		return "Улов получен."
	end, "Рыбачу…")
end)
city.Action("ford", "Оценить переправу", nil, function()
	local weather = Schema:GetLocalForecast()
	return weather[2] <= -10 and "На сильном морозе лёд держится. Следите за полыньями." or "Лёд ненадёжен. Пользуйтесь мостом."
end)
city.Action("packGift", "Передать припасы Стае", "food или medicine", function(_, char, value)
	local items = value == "food" and {scav_bread = 1} or value == "medicine" and {scav_bandage = 1}
	local stock = items and city.FindMaterials(char, items)
	if not stock then return "Понадобится хлеб или бинт." end
	local person = city.Person(char)
	if person.giftDay == city.Day() then return "Сегодня вы уже помогли Стае." end
	city.UseMaterials(stock)
	person.giftDay = city.Day()
	person.wild = math.min(100, person.wild + (value == "food" and 2 or 3))
	city.state.trust = math.min(100, city.state.trust + 1)
	city.PersonLog(char, "Помощь Стае · доверие " .. person.wild)
	city.Changed()
	return "Стая приняла припасы."
end)
city.Action("packTrial", "Отметить испытание Стаи", nil, function(_, char)
	local person = city.Person(char)
	if city.Race(char) ~= "tailed" or person.wild < 30 then return "Испытание доступно хвостатым с доверием Стаи от 30." end
	if city.Hour() >= 6 and city.Hour() < 22 then return "Испытание отмечают ночью." end
	if person.trial then return "Ночная отметка уже в журнале. Покажите её Совету Стаи." end
	person.trial = city.Now()
	city.PersonLog(char, "Ночная отметка для Совета Стаи")
	return "Испытание отмечено."
end)
city.Action("caravan", "Отправить груз по тропе", nil, function(client, char)
	local person = city.Person(char)
	if person.wild < 30 or city.state.trust < 30 or activeEvent("blizzard") then return "Тропа закрыта для вашего каравана." end
	local need = {wagtail_lumber = 1, wagtail_fabric = 1}
	return city.Perform(client, char, 75, function(current)
		local load = city.FindMaterials(current, need)
		if not load then return "Груз утрачен до отправки." end
		if person.caravanDay == city.Day() then return "Караван этого дня уже отправлен." end
		city.UseMaterials(load)
		person.caravanDay = city.Day()
		if math.random() < 0.20 then city.Points(current, 0, 10, "Груз перехвачен") return "Караван остановили; груз конфискован." end
		current:GiveMoney(20)
		city.PersonLog(current, "Доставка каравана подтверждена")
		return "Караван доставлен. Выплачено 20 ₽."
	end, "Готовлю груз для каравана…", need)
end)
city.Action("broadcast", "Настроить городскую волну", nil, function()
	if activeEvent("blackout") or activeEvent("storm") then return "В эфире помехи. Попробуйте позже." end
	local rows = city.state.posts
	return rows[#rows] and rows[#rows].text or ("Погодная сводка · " .. Schema:GetLocalForecast()[1])
end)

local function projectedWeather(accuracy)
	local now, period = os.time(), Schema.wagtailForecastPeriod
	local slot = math.floor(now / period)
	local untilChange = (slot + 1) * period
	local actual = Schema:GetWinterWeatherIndex(untilChange)
	local likelihood = util.SharedRandom("WagtailForecastLikelihood", 0, 100, slot)
	local count = #Schema.wagtailWinter
	if likelihood >= accuracy then
		local offset = math.min(count - 1, math.floor(util.SharedRandom("WagtailForecastOffset", 1, count, slot)))
		actual = (actual + offset - 1) % count + 1
	end
	return actual, math.ceil((untilChange - now) / 60)
end

city.Action("weatherReport", "Прослушать прогноз погоды", nil, function()
	if activeEvent("storm") or activeEvent("blackout") then return "В эфире помехи. Попробуйте позже." end
	if activeEvent("blizzard") then return "Штормовое предупреждение. «Белая стена». Ищите укрытие." end
	local warning = city.ColdWaveNotice()
	if city.IsColdWave() then return warning end
	local index, minutes = projectedWeather(cfg.forecastAccuracy.city)
	local forecast = Schema.wagtailWinter[index]
	return string.format("Прогноз · %s, %d °C. Вероятная смена через %d мин. %s", forecast[1], forecast[2], minutes, forecast[3])
		.. (warning and (" " .. warning) or "")
end)

city.Action("weatherSigns", "Прочесть приметы погоды", nil, function(client, char)
	if not city.Outside(client) then return "Под крышей приметы не прочесть." end
	if activeEvent("blizzard") then return "Снег уже закрывает горизонт. «Белая стена». Ищите укрытие." end
	if city.IsColdWave() then return "Снег сухой и ломкий. На морозе дыхание тут же превращается в пар." end
	local tailed = city.Race(char) == "tailed"
	local role = tailed and city.Job(char)
	local forest = role == "ld" or role == "pa" or role == "sh" or role == "camp"
	local index = projectedWeather(forest and cfg.forecastAccuracy.forest or tailed and cfg.forecastAccuracy.tailed or cfg.forecastAccuracy.city)
	local hint = cfg.weatherSigns[index]
	return tailed and (hint .. " Похоже, скоро придёт " .. Schema.wagtailWinter[index][1] .. ".") or hint
end)

city.Action("lecture", "Прослушать лекцию", nil, function(client, char)
	if city.IsColdWave() then return "Занятия приостановлены на время сильных морозов." end
	local person, day = city.Person(char), city.Day()
	if person.lectureDay == day then return "Лекция за сегодня уже зачтена." end
	return city.Perform(client, char, 600, function(current)
		if city.IsColdWave() then return "Занятия приостановлены из-за мороза." end
		person.lectureDay = day
		city.Points(current, 1, 0, "Городская лекция")
		return "Лекция зачтена."
	end, "Слушаю передачу…")
end)
