local registry = ix.cityRegistry
local station = ix.wagtailStation
local c = station.color
local state = registry.states
local session, dismissed
local width, height = registry.width, registry.height
local dark, glass, rowBg = c.base, c.well, c.raised
local text, muted, alert, success = c.text, c.muted, c.locked, c.accent
local headings = {"ОЛ", "ОН", "СМЕНЫ", "ПАЙКИ"}
local sounds = {key = "buttons/button14.wav", denied = "buttons/button10.wav", granted = "buttons/button9.wav",
	close = "buttons/lightswitch2.wav"}
local titleFont, bodyFont, smallFont = station.font.title, station.font.body, station.font.small

local function sound(kind)
	if ix.option.Get("scavhudSounds", true) then surface.PlaySound(sounds[kind]) end
end

function registry.IsFocused()
	local client = LocalPlayer()
	return session ~= nil and IsValid(session.entity) and IsValid(client)
		and station.Aim(client, session.entity, registry.distance) ~= nil
end

local function rect(x, y, w, h, color)
	surface.SetDrawColor(color)
	surface.DrawRect(x, y, w, h)
end

local function label(value, x, y, color, size, align)
	draw.SimpleText(value, size or bodyFont, x, y, color or text, align or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function inside(x, y, left, top, wide, tall)
	return x and x >= left and y >= top and x < left + wide and y < top + tall
end

local function close(notify)
	if not session then return end
	if notify then
		net.Start(registry.input)
		net.WriteUInt(session.id, 32)
		net.SendToServer()
	end
	dismissed, session = session.id, nil
end

function PLUGIN:HUDShouldDraw()
	if registry.IsFocused() then return false end
end

function PLUGIN:HUDPaint()
	if registry.IsFocused() then return true end
end

function PLUGIN:PreDrawViewModel()
	if registry.IsFocused() then return true end
end

function PLUGIN:ShouldPopulateEntityInfo()
	if registry.IsFocused() then return false end
end

local function drawAccess(data)
	rect(23, 76, 555, 240, glass)
	local granted = data.status == state.granted
	local tone = granted and success or alert
	label(granted and "ДОСТУП РАЗРЕШЁН" or "ДОСТУП ЗАКРЫТ", width / 2, 144, tone, titleFont, TEXT_ALIGN_CENTER)
	label(granted and data.name or "Терминал доступен только своей фракции.", width / 2, 189, text, bodyFont, TEXT_ALIGN_CENTER)
	label(data.factionName, width / 2, 224, muted, bodyFont, TEXT_ALIGN_CENTER)
end

local rowsPerPage = 7
local function drawMap(entry, x, y, w, h, accent)
	rect(x, y, w, h, dark)
	surface.SetDrawColor(rowBg)
	for i = 1, 7 do
		local dx = x + w * i / 8
		surface.DrawLine(dx, y, dx, y + h)
	end
	for i = 1, 4 do
		local dy = y + h * i / 5
		surface.DrawLine(x, dy, x + w, dy)
	end
	label("СЕКТОР · 256 ЕД.", x + 7, y + 13, muted, smallFont)
	if not entry or not entry.x then return end
	local px = x + w * (0.50 + math.Clamp(entry.x / 104, -0.46, 0.46))
	local py = y + h * (0.50 - math.Clamp(entry.y / 104, -0.37, 0.37))
	rect(px - 4, py - 4, 8, 8, entry.status <= 2 and accent or alert)
	label(entry.cell, x + w - 7, y + h - 13, text, smallFont, TEXT_ALIGN_RIGHT)
end

local function tab(data, name, key, x, accent)
	local active = data.tab == key
	rect(x, 65, 110, 30, active and rowBg or glass)
	label(name, x + 55, 80, active and accent or text, smallFont, TEXT_ALIGN_CENTER)
	if active then rect(x, 93, 110, 2, accent) end
end

local function drawLog(data, accent, mx, my)
	local rows, conf = data.rows, data.conf
	if conf.signal then tab(data, "СИГНАЛЫ", "signal", 22, accent) end
	if conf.ledger then tab(data, "УЧЁТ", "ledger", conf.signal and 138 or 22, accent) end
	local serviceHovered = inside(mx, my, 454, 65, 123, 30)
	rect(454, 65, 123, 30, serviceHovered and text or accent)
	label("СЛУЖБА ›", 515, 80, dark, smallFont, TEXT_ALIGN_CENTER)
	local first = (data.page - 1) * rowsPerPage
	local selected = data.byID[data.selected]
	for i = 1, rowsPerPage do
		local entry = rows[first + i]
		local y = 104 + (i - 1) * 27
		local hover = entry and (entry.id == data.selected or inside(mx, my, 22, y, 327, 25))
		rect(22, y, 327, 25, hover and rowBg or glass)
		if entry then
			if entry.id == data.selected then rect(22, y, 3, 25, accent) end
			label(entry.short, 31, y + 13, text, smallFont)
			local signal = data.tab == "signal"
			local right = signal and registry.status[entry.status] or entry.mark
			label(right, 342, y + 13, signal and entry.status > 2 and alert or accent, smallFont, TEXT_ALIGN_RIGHT)
		end
	end
	if #rows == 0 then label("НЕТ ЗАПИСЕЙ", 32, 127, muted, smallFont) end
	rect(362, 104, 215, 187, glass)
	if selected then
		label(selected.serial, 372, 122, accent, smallFont)
		if data.tab == "signal" then
			drawMap(selected, 371, 139, 197, 106, accent)
			label(selected.seenText, 563, 265, muted, smallFont, TEXT_ALIGN_RIGHT)
		else
			for i, heading in ipairs(headings) do
				local y = 140 + i * 27
				label(heading, 373, y, muted, smallFont)
				label(selected.values[i], 563, y, text, smallFont, TEXT_ALIGN_RIGHT)
			end
		end
	else
		label("ВЫБЕРИТЕ ЗАПИСЬ", 372, 126, muted, smallFont)
	end
	local backHovered, nextHovered = inside(mx, my, 22, 303, 46, 25), inside(mx, my, 104, 303, 46, 25)
	rect(22, 303, 46, 25, backHovered and accent or rowBg)
	rect(104, 303, 46, 25, nextHovered and accent or rowBg)
	label("‹", 45, 315, backHovered and dark or text, nil, TEXT_ALIGN_CENTER)
	label("›", 127, 315, nextHovered and dark or text, nil, TEXT_ALIGN_CENTER)
	label(tostring(data.page), 85, 315, text, smallFont, TEXT_ALIGN_CENTER)
	label(data.tab == "signal" and data.tally or ("Записей · " .. #rows), 164, 315, muted, smallFont)
end

local exit = {x = 535, y = 16, w = 43, h = 25}

local function paintTerminal(entity, x, y, now)
	local index = registry.Department(entity)
	local conf = index and registry.departments[index]
	if not conf then return end
	local data = session and session.entity == entity and session
	if not data then
		station.Idle(conf.name .. " · " .. conf.caption, x, y, now, "ВЕДОМСТВЕННЫЙ ДОПУСК")
		return
	end
	station.Header(conf.name .. "  /  " .. conf.caption, now, true)
	station.Button(exit, "×", station.Inside(x, y, exit))
	if data.status == state.records then
		drawLog(data, c.accent, x, y)
	else
		drawAccess(data)
	end
	station.Footer(now)
end

function registry.Draw(entity)
	local city = ix.wagtailCity
	if city and city.HasScreenSession and city.HasScreenSession(entity) then
		city.DrawScreen(entity)
		return
	end
	station.Draw(entity, registry.distance, paintTerminal)
end

net.Receive(registry.state, function()
	local status, entity, id, index = net.ReadUInt(4), net.ReadEntity(), net.ReadUInt(32), net.ReadUInt(4)
	if status == state.closed then
		if session and session.id == id then close(false) end
		return
	end
	if id == dismissed then return end
	local conf = registry.departments[index]
	if not conf then return end
	if not session or session.id ~= id then
		if status ~= state.granted and status ~= state.denied then return end
		local faction = ix.faction.Get(conf.faction)
		session = {entity = entity, id = id, conf = conf,
			factionName = faction and faction.name or conf.name, page = 1, tab = conf.signal and "signal" or "ledger"}
		local weapons = ix.plugin and ix.plugin.Get("wepselect")
		if weapons then weapons.alpha, weapons.alphaDelta, weapons.infoAlpha = 0, 0, 0 end
	end
	if registry.IsEntity(entity) then session.entity = entity end
	local data = session
	data.status = status
	if status == state.denied then sound("denied") return end
	if status == state.granted then
		data.name = net.ReadString()
		sound("granted")
		return
	end
	if status ~= state.records then return end
	local list, byID, missing = {}, {}, 0
	for i = 1, net.ReadUInt(6) do
		local entry = {id = net.ReadUInt(32), name = net.ReadString(), mark = net.ReadString()}
		if conf.signal then
			entry.status = net.ReadUInt(3)
			if net.ReadBool() then
				entry.x, entry.y, entry.since = net.ReadInt(16), net.ReadInt(16), net.ReadUInt(16)
				entry.cell = string.format("%+d / %+d", entry.x, entry.y)
				entry.seenText = entry.status <= 2 and "Сигнал получен" or string.format("Последний сигнал · %d с", entry.since)
			else
				entry.seenText = "Нет координат"
			end
			if entry.status > 2 then missing = missing + 1 end
		end
		if conf.ledger then
			entry.values = {}
			for index = 1, 4 do entry.values[index] = tostring(net.ReadUInt(16)) end
		end
		entry.short = entry.name:utf8sub(1, 20)
		entry.serial = string.format("#%d / %s", entry.id, entry.mark)
		list[i], byID[entry.id] = entry, entry
	end
	data.rows, data.byID = list, byID
	data.tally = string.format("Всего · %d / Потеря · %d", #list, missing)
	data.page = math.Clamp(data.page, 1, math.max(1, math.ceil(#list / rowsPerPage)))
	if not byID[data.selected] then data.selected = list[1] and list[1].id end
end)

local function handleRecords(data, x, y)
	if data.conf.signal and inside(x, y, 22, 65, 110, 30) then
		data.tab = "signal"
	elseif data.conf.ledger and inside(x, y, data.conf.signal and 138 or 22, 65, 110, 30) then
		data.tab = "ledger"
	elseif inside(x, y, 22, 303, 46, 25) then
		data.page = math.max(1, data.page - 1)
	elseif inside(x, y, 104, 303, 46, 25) then
		data.page = math.min(math.max(1, math.ceil(#data.rows / rowsPerPage)), data.page + 1)
	elseif inside(x, y, 22, 104, 327, rowsPerPage * 27) then
		local entry = data.rows[(data.page - 1) * rowsPerPage + math.floor((y - 104) / 27) + 1]
		if not entry then return end
		data.selected = entry.id
	else
		return
	end
	sound("key")
	return true
end

local function click(x, y)
	local data = session
	if not data or not inside(x, y, 0, 0, width, height) then return end
	if station.Inside(x, y, exit) then close(true) sound("close") return true end
	if data.status == state.records and inside(x, y, 454, 65, 123, 30) then
		if not data.serviceRequested or RealTime() >= data.serviceRequested then
			data.serviceRequested = RealTime() + 1
			sound("key")
			net.Start(registry.service)
			net.WriteUInt(data.id, 32)
			net.SendToServer()
		end
		return true
	end
	if data.status == state.records then return handleRecords(data, x, y) end
end

function PLUGIN:PlayerBindPress(client, bind, pressed)
	if bind ~= "+use" or not pressed or not session or not IsValid(session.entity) then return end
	local x, y = station.Aim(client, session.entity, registry.distance, true)
	if click(x, y) then return true end
end

function PLUGIN:Think()
	if not session then return end
	local client = LocalPlayer()
	if not IsValid(client) or not client:Alive() or not IsValid(session.entity)
		or input.IsKeyDown(KEY_ESCAPE) or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then close(true) end
end

function PLUGIN:OnUnload()
	close(false)
end
