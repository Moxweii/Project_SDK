local city = ix.wagtailCity
local air, cfg = city.air, city.config
local devices, slots = {}, {}
local current, pulse, shelterStamp
local nextTick = 0

for _, slot in ipairs(air.slots) do slots[slot[1]] = slot[2] end

local function eventID()
	local event = city.state.event
	return event and event.id
end

local function power(district)
	return eventID() ~= "blackout" and city.state.districtPower[district] == true
end

local function signalState(district, receiver)
	if not power(district) then return 0 end
	if receiver and eventID() == "storm" then return 2 end
	return 1
end

local function stop(entity, device)
	if device.sound then
		if IsValid(entity) then entity:StopSound(air.Path(device.sound.key)) end
		device.sound = nil
	end
end

local function play(entity, device, key, now)
	stop(entity, device)
	entity:EmitSound(air.Path(key), device.config.level, 100, device.config.volume, CHAN_STATIC)
	device.sound = {key = key, ends = now + air.duration[key] + 0.08}
end

function city.TrackAirDevice(entity, kind)
	if air.devices[kind] then devices[entity] = {kind = kind, config = air.devices[kind]} end
end

function city.UntrackAirDevice(entity)
	local device = devices[entity]
	if not device then return end
	stop(entity, device)
	devices[entity] = nil
end

function city.ResetBroadcast()
	for entity, device in pairs(devices) do
		stop(entity, device)
		device.signal, device.program, device.pulse, device.left, device.display = nil, nil, nil, nil, nil
		if IsValid(entity) then entity:SetNW2Int(air.signalKey, 0) end
	end
	current, pulse, shelterStamp, nextTick = nil, nil, nil, 0
	SetGlobalFloat(air.shelterKey, 0)
end

local function latestOfficial(now)
	local posts = city.state.posts
	for index = #posts, 1, -1 do
		local item = posts[index]
		if item.official and item.at <= now and now - item.at <= air.freshness then return item end
	end
end

local function episode(kind, now)
	if kind == "weather" then
		local forecast = Schema:GetLocalForecast()
		return air.weather[forecast[10]] or "weather_drift", string.format("%s · %d °C. %s", forecast[1], forecast[2], forecast[3])
	elseif kind == "news" then
		local post = latestOfficial(now)
		if post then return "bulletin", "Сводка №" .. post.id .. " · " .. post.text end
		return "quiet", "Срочных сообщений нет. Следующий выпуск по расписанию."
	elseif kind == "music" then
		return "interlude", "Инструментальная запись «После смены»."
	elseif kind == "lesson" then
		return "lesson", "Хранение топлива и помощь на морозе. У радиоприёмника можно прослушать учебную передачу."
	elseif kind == "night" then
		return "night", "Седьмой пост передаёт позывной и сообщает о плановом обходе."
	end
	return "shelter", "Выброс у Лабы. Уйдите с открытых участков и укройтесь под крышей."
end

local function start(kind, now, real, delay)
	local clip, text = episode(kind, now)
	local blocked = eventID() == "blackout" or eventID() == "storm"
	local row = {id = city.ID(), kind = kind, at = now, text = text, clip = clip, cut = blocked}
	local history = city.state.radio.history
	history[#history + 1] = row
	if #history > air.historyRows then table.remove(history, 1) end
	if not blocked then
		local starts = real + (delay or 0)
		current = {row = row, starts = starts, ends = starts + air.duration[clip] + 0.08}
	end
	city.Changed()
end

function city.BroadcastShelter()
	for entity, device in pairs(devices) do if device.config.receiver then stop(entity, device) end end
	start("shelter", city.Now(), CurTime(), 3.6)
end

local function syncShelter(real)
	local event = city.state.event
	local stamp = event and event.id == "emission" and event.warningUntil
	if stamp == shelterStamp then return end
	shelterStamp = stamp
	local remaining = stamp and stamp - os.time() or 0
	SetGlobalFloat(air.shelterKey, remaining > 0 and real + remaining or 0)
end

local function timeSignals(hour, now, real)
	local log = city.state.radio
	if not log.hour or hour < log.hour then
		log.hour = hour
		city.Changed()
		return
	end
	if hour == log.hour then return end
	log.hour = hour
	city.Changed()
	if now % 3600 > air.joinWindow then return end
	local gameHour = hour % 24
	local count = gameHour % 12
	pulse = {hour = hour, clock = count == 0 and 12 or count, horn = air.horn[gameHour], at = real}
	local kind = slots[gameHour]
	if current and current.row.kind == "shelter" and current.ends > real then return end
	if kind and (kind ~= "lesson" or not city.IsColdWave(now)) then start(kind, now, real) end
end

local function receiverTick(entity, device, state, real)
	if state == 2 and device.signal ~= 2 then play(entity, device, "static", real) end
	if not current or real < current.starts or real >= current.ends or device.program == current.row.id then return end
	device.program = current.row.id
	if state == 1 then play(entity, device, current.row.clip, real) end
end

local function pulseTick(entity, device, state, real)
	if not pulse then return end
	if device.pulse ~= pulse.hour then
		device.pulse = pulse.hour
		device.left = nil
		if state ~= 1 or real - pulse.at > 1 then return end
		if device.kind == "horn" and pulse.horn then play(entity, device, "horn", real) end
		if device.kind == "clock" then device.left, device.nextBell = pulse.clock, real end
	end
	if state ~= 1 then device.left = nil return end
	if device.left and device.left > 0 and real >= device.nextBell then
		play(entity, device, "clock", real)
		device.left, device.nextBell = device.left - 1, real + air.duration.clock + 0.12
	end
end

function city.TickBroadcast(now, real)
	if real < nextTick then return end
	nextTick = real + 0.25
	syncShelter(real)
	if current and (eventID() == "blackout" or eventID() == "storm") then
		if real < current.ends then current.row.cut = true city.Changed() end
		current = nil
	elseif current and real >= current.ends then
		current = nil
	end
	timeSignals(math.floor(now / 3600), now, real)
	for entity, device in pairs(devices) do
		if IsValid(entity) then
			local state = signalState(city.District(entity:GetPos()), device.config.receiver)
			if device.sound and real >= device.sound.ends then device.sound = nil end
			if state == 0 or state == 2 and device.signal ~= 2 then stop(entity, device) end
			if device.config.receiver then receiverTick(entity, device, state, real) else pulseTick(entity, device, state, real) end
			device.signal = state
			local display = state == 1 and device.sound and 3 or state
			if display ~= device.display then
				device.display = display
				entity:SetNW2Int(air.signalKey, display)
			end
		else
			devices[entity] = nil
		end
	end
end

local function replayRow(now)
	local history = city.state.radio.history
	for i = #history, 1, -1 do
		local row = history[i]
		if row.kind ~= "shelter" and not row.cut and row.at <= now and now - row.at <= air.freshness
			and air.duration[row.clip] then return row end
	end
end

function city.AirSnapshot(session)
	if not session.airView then return end
	local now, hour = city.Now(), city.Hour()
	local nextSlot, tomorrow = air.slots[1], true
	local schedule = {}
	for _, slot in ipairs(air.slots) do
		schedule[#schedule + 1] = {string.format("%02d:00", slot[1]), air.titles[slot[2]]}
		if tomorrow and slot[1] > hour then nextSlot, tomorrow = slot, false end
	end
	local history, recent = city.state.radio.history, {}
	for i = #history, math.max(1, #history - 4), -1 do
		local row = history[i]
		recent[#recent + 1] = {time = city.CivicDate(row.at), title = air.titles[row.kind], text = row.text, cut = row.cut}
	end
	local state = signalState(session.district, true)
	local live = state == 1 and current
	local receiver = session.station == "radio" and devices[session.entity] ~= nil
	local nextTitle = string.format("%s · %02d:00%s", air.titles[nextSlot[2]], nextSlot[1], tomorrow and " завтра" or "")
	return {
		view = "air", signal = state, live = live and air.titles[live.row.kind] or nil, upcoming = nextTitle,
		cue = "Гудки завода · 08:00 и 18:00. Городские часы бьют каждый час.",
		schedule = schedule, recent = recent, receiver = receiver,
		replay = receiver and state == 1 and replayRow(now) ~= nil
	}
end

city.Action("airOpen", "Городской эфир", nil, function(_, _, _, session)
	session.airView = true
end)

city.Action("broadcast", "Прослушать последний выпуск", nil, function(_, _, _, session)
	session.airView = true
	local entity = session.entity
	local device = devices[entity]
	if session.station ~= "radio" or not device then return "Для прослушивания подойдите к радиоприёмнику." end
	local state = signalState(city.District(entity:GetPos()), true)
	if state == 0 then return "Приёмник обесточен." end
	if state == 2 then return "Магнитная буря забивает частоту." end
	local now = CurTime()
	if current and current.row.kind == "shelter" and current.ends > now then return "По городской сети идёт оповещение." end
	if device.sound then return "Приёмник уже воспроизводит передачу." end
	if now < (device.replayAfter or 0) then return "Приёмник готовится к повтору." end
	local row = replayRow(city.Now())
	if not row then return "Свежих записей эфира пока нет." end
	device.replayAfter = now + air.replayDelay
	play(entity, device, row.clip, now)
	return "Повтор · " .. air.titles[row.kind] .. "."
end)

city.Action("clockRead", "Сверить время", nil, function(_, _, _, session)
	return signalState(session.district, false) == 1 and ("Городские часы · " .. ix.date.GetFormatted("%H:%M") .. ".")
		or "Часы обесточены."
end)
