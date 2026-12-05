local city = ix.wagtailCity
local cfg = city.config
local config = cfg.exploration
local caches = {}
local nextPlacement = 0
local horizon = {Vector(124, 58, 0), Vector(66, -121, 0), Vector(-109, 72, 0), Vector(-117, -79, 0)}
local raised, below = Vector(0, 0, 45), Vector(0, 0, 80)
local hullMin, hullMax = Vector(-12, -12, 0), Vector(12, 12, 22)
util.AddNetworkString(city.emissionWarning)

function city.WarnEmission()
	net.Start(city.emissionWarning)
	net.Broadcast()
end

local function research(char, create)
	local data = city.Person(char)
	local map = game.GetMap()
	if create then
		data.research = data.research or {}
		data.research[map] = data.research[map] or {resolved = {}}
	end
	return data.research and data.research[map]
end

local function active(char)
	local dossier = research(char)
	local entry = dossier and dossier.active
	if entry and (entry.expires > city.Now() or entry.stage == 3) then return entry end
end

local function siteName(site)
	return cfg.stations[site].name
end

local function nextSite(entry, story)
	if entry.stage == 1 then return story.first end
	if entry.stage == 2 then return story.last end
	return "board"
end

local function availableStories()
	local out = {}
	for index, story in ipairs(config.stories) do
		if city.GetStation(story.first) and city.GetStation(story.last) then out[#out + 1] = index end
	end
	return out
end

local function updateRumors(day)
	local exp = city.state.expeditions
	if exp.rumorDay and exp.rumorDay >= day then return end
	local available = availableStories()
	if #available == 0 then return end
	local rows = {}
	for _ = 1, math.min(config.rumorsPerDay, #available) do
		local index = table.remove(available, math.random(#available))
		rows[#rows + 1] = {id = city.ID(), story = index, genuine = math.random(100) <= config.stories[index].chance}
	end
	exp.rumorDay, exp.rumors = day, rows
	city.Changed()
end

function city.RumorChoices(char)
	local day = city.Day()
	updateRumors(day)
	local exp = city.state.expeditions
	local options = {}
	if exp.rumorDay ~= day then return options end
	local dossier = research(char)
	for _, row in ipairs(exp.rumors) do
		if not dossier or not dossier.resolved[tostring(row.id)] then
			options[#options + 1] = {tostring(row.id), config.stories[row.story].title}
		end
	end
	return options
end

local directions = {"север", "северо-восток", "восток", "юго-восток", "юг", "юго-запад", "запад", "северо-запад"}
local atan2 = math.atan2 or math.atan
local function orientation(client, site)
	local target = city.GetStation(site)
	if not target then return end
	local from, to = client:GetPos(), target:GetPos()
	local dx, dy = to.x - from.x, to.y - from.y
	local distance = math.sqrt(dx * dx + dy * dy)
	if distance <= cfg.range then return "Ориентир рядом." end
	local octant = math.floor((atan2(dx, dy) + math.pi / 8) / (math.pi / 4)) % #directions + 1
	return string.format("Компас · %s · около %d м", directions[octant], math.max(1, math.Round(distance * 0.0254)))
end

function city.ExplorationLines(lines, client, char, station)
	if station == "board" or station == "radio" then
		for _, option in ipairs(city.RumorChoices(char)) do
			for _, row in ipairs(city.state.expeditions.rumors) do
				if tostring(row.id) == option[1] then
					local story = config.stories[row.story]
					lines[#lines + 1] = story.title .. " · " .. story.lead
					break
				end
			end
		end
	end
	local entry = active(char)
	if not entry or (station and station ~= "board" and station ~= "radio" and station ~= "lab"
		and station ~= "factory" and station ~= "forest" and station ~= "river" and station ~= "desk") then return end
	local story = config.stories[entry.story]
	local next = nextSite(entry, story)
	lines[#lines + 1] = "Расследование · " .. story.title .. " → " .. siteName(next)
	if city.FindMaterials(char, {wagtail_compass = 1}) then
		local hint = orientation(client, next)
		if hint then lines[#lines + 1] = hint end
	end
	if entry.stage == 2 then lines[#lines + 1] = story.clue end
	if entry.stage == 3 then lines[#lines + 1] = "Материалы собраны. Сдайте их у доски объявлений." end
end

city.Action("takeRumor", "Взять слух на проверку", "Выберите слух", function(_, char, value)
	if active(char) then return "В личном деле уже есть открытое расследование." end
	local exp, day = city.state.expeditions, city.Day()
	updateRumors(day)
	if exp.rumorDay ~= day then return "Сегодня подходящих слухов нет." end
	for _, row in ipairs(exp.rumors) do
		if tostring(row.id) == value then
			local dossier = research(char, true)
			if dossier.resolved[value] then return "Вы уже проверяли этот слух." end
			for id, age in pairs(dossier.resolved) do
				if age < day - config.storyDays then dossier.resolved[id] = nil end
			end
			dossier.active = {id = row.id, story = row.story, genuine = row.genuine, stage = 1,
				expires = (day + config.storyDays) * cfg.day}
			local story = config.stories[row.story]
			city.PersonLog(char, "Начата проверка · " .. story.title)
			return "Начните отсюда · " .. siteName(story.first) .. ". " .. story.lead
		end
	end
	return "Этого слуха нет на сегодняшней доске."
end)

city.Action("rumorClue", "Проверить место по слуху", nil, function(client, char, _, session)
	local entry = active(char)
	local story = entry and config.stories[entry.story]
	if not story or entry.stage >= 3 or nextSite(entry, story) ~= session.station then
		return "Для этого места нет подходящей зацепки."
	end
	local duration = config.searchTime
	if city.Race(char) == "tailed" or city.FindMaterials(char, {wagtail_compass = 1}) then duration = duration - 3 end
	return city.Perform(client, char, duration, function(current)
		if entry ~= active(current) or not city.CanReachStation(client, session.entity, session.station) then
			return "Поиск прерван. Вернитесь к указанному месту."
		end
		entry.stage = entry.stage + 1
		if entry.stage == 2 then
			city.PersonLog(current, "Зацепка · " .. story.clue)
			return story.clue .. " Дальше · " .. siteName(story.last) .. "."
		end
		local conclusion = entry.genuine and story.truth or story.falsehood
		city.PersonLog(current, "Результат вылазки · " .. conclusion)
		return conclusion .. " Отнесите полевые записи к доске объявлений."
	end, "Сверяю следы с полевыми записями…")
end, function(_, char, station)
	local entry = active(char)
	return entry and entry.stage < 3 and nextSite(entry, config.stories[entry.story]) == station
end)

city.Action("archiveRumor", "Сдать материалы вылазки", nil, function(_, char)
	local entry = active(char)
	if not entry or entry.stage ~= 3 then return "Сначала проверьте обе точки." end
	local story = config.stories[entry.story]
	local item = entry.genuine and story.reward or "wagtail_fieldnotes"
	local conclusion = entry.genuine and story.truth or story.falsehood
	if not city.Give(char, item, {letter = story.title .. ". " .. conclusion}) then
		return "Освободите место в инвентаре. Материалы останутся за вами."
	end
	local dossier = research(char)
	dossier.resolved[tostring(entry.id)] = city.Day()
	dossier.active = nil
	local budget = city.state.budget
	local payment = entry.genuine and math.min(budget, config.storyCash) or 0
	if payment > 0 then
		if char:GiveMoney(payment) == false then payment = 0 else city.Budget(-payment) end
	end
	city.PersonLog(char, "Проверка закрыта · " .. story.title .. " · " .. (entry.genuine and "подтвердилось" or "ложный след"))
	return entry.genuine and ("Находка выдана. Выплата " .. ix.currency.Get(payment) .. ".") or "Слух опровергнут. Полевые записи выданы."
end, function(_, char)
	local entry = active(char)
	return entry and entry.stage == 3
end)

function city.ClearFinds()
	for id, entity in pairs(caches) do
		if IsValid(entity) then entity:Remove() end
		caches[id] = nil
	end
	nextPlacement = 0
end

local function findSpot(anchor, offset)
	local origin = anchor:GetPos()
	for step = 0, #horizon - 1 do
		local target = origin + horizon[(offset + step - 1) % #horizon + 1]
		local top = target + raised
		local line = util.TraceLine({start = origin + raised, endpos = top, mask = MASK_SOLID_BRUSHONLY})
		if not line.Hit then
			local floor = util.TraceLine({start = top, endpos = target - below, mask = MASK_SOLID_BRUSHONLY})
			if floor.Hit and floor.HitNormal.z >= 0.65 then
				local point = floor.HitPos + Vector(0, 0, 4)
				local space = util.TraceHull({start = point, endpos = point, mins = hullMin, maxs = hullMax, mask = MASK_SOLID})
				if not space.Hit and not space.StartSolid and util.IsInWorld(point) then return point end
			end
		end
	end
end

local function updateFinds(day)
	local exp = city.state.expeditions
	if not exp.findDay or exp.findDay < day then
		local available = {}
		for index, def in ipairs(config.findSites) do
			if city.GetStation(def.site) then available[#available + 1] = index end
		end
		if #available == 0 then return end
		city.ClearFinds()
		exp.finds, exp.findDay = {}, day
		for _ = 1, math.min(config.findsPerDay, #available) do
			local index = table.remove(available, math.random(#available))
			local def = config.findSites[index]
			local item = def.items[math.random(#def.items)]
			exp.finds[#exp.finds + 1] = {id = city.ID(), site = index, item = item, offset = math.random(#horizon)}
		end
		city.Changed()
	end
	if CurTime() < nextPlacement then return end
	nextPlacement = CurTime() + 15
	for _, row in ipairs(exp.finds) do
		if not row.claimed and not IsValid(caches[row.id]) then
			local def = config.findSites[row.site]
			local anchor = def and city.GetStation(def.site)
			local point = anchor and findSpot(anchor, row.offset)
			if point then
				local entity = ents.Create("wagtail_city_find")
				if IsValid(entity) then
					entity.WagtailFind = row.id
					entity:SetModel(util.IsValidModel(def.model) and def.model or "models/props_lab/box01a.mdl")
					entity:SetPos(point)
					entity:Spawn()
					caches[row.id] = entity
				end
			end
		end
	end
end

function city.TakeFind(client, entity)
	if not IsValid(entity) then return end
	local id = entity.WagtailFind
	local char = city.Actor(client)
	if not char or not id or caches[id] ~= entity or city.state.expeditions.findDay ~= city.Day()
		or client:GetPos():DistToSqr(entity:GetPos()) > cfg.range ^ 2 then return end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	if trace.Hit and trace.Entity ~= entity then return end
	for _, row in ipairs(city.state.expeditions.finds) do
		if row.id == id and not row.claimed then
			local data = row.item == "wagtail_letter" and {letter = "Внизу одна строка: «Если мост занесло, жди у приёмной»."}
			if not city.Give(char, row.item, data or nil) then
				client:Notify("Освободите место в инвентаре. Находка осталась на месте.")
				return
			end
			row.claimed = true
			caches[id] = nil
			entity:Remove()
			local item = ix.item.list[row.item]
			city.PersonLog(char, "Бесхозная находка · " .. item.name)
			city.Changed()
			client:Notify("Найдено · " .. item.name .. ".")
			return
		end
	end
end

local function updateEmission(day, exp)
	if game.GetMap() ~= config.map then return end
	local cycle = math.floor(day / config.emissionDays)
	if not exp.emissionCycle then
		exp.emissionCycle = cycle
		city.Changed()
	elseif cycle > exp.emissionCycle and not city.state.event and #player.GetAll() > 0
		and city.StartEvent("emission", "forest") then
		exp.emissionCycle = cycle
		city.Changed()
	end
end

function city.TickExploration(now)
	local day = city.Day(now)
	updateRumors(day)
	updateFinds(day)
	updateEmission(day, city.state.expeditions)
end

function city.RadiationAt(pos, now)
	if game.GetMap() ~= config.map then return nil, 0 end
	local event = city.state.event
	local emission = event and event.id == "emission" and os.time() >= (event.warningUntil or 0)
	local wave = now / (config.driftHours * 3600) * math.pi * 2
	local strongest, strength = nil, 0
	for _, field in ipairs(config.fields) do
		local phase = field.phase + wave
		local x = field.x + math.sin(phase) * field.drift
		local y = field.y + math.cos(phase) * field.drift * 0.65
		local radius = field.radius * (1 + math.sin(phase * 2) * 0.12) * (emission and config.emissionReach or 1)
		local distance = math.sqrt((pos.x - x) ^ 2 + (pos.y - y) ^ 2)
		local intensity = 1 - distance / radius
		if intensity > strength then strongest, strength = field.site, intensity end
	end
	return strongest, strength, emission
end

function city.MeasureExposure(client, now)
	local zone, strength, emission = city.RadiationAt(client:GetPos(), now)
	if not zone then return nil, 0 end
	return zone, strength * (emission and city.Outside(client) and config.emissionDose or config.normalDose)
end
