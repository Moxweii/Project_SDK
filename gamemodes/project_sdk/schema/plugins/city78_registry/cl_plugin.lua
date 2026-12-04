local registry = ix.cityRegistry
local session
local rowsPerPage = 7
local dark, glass, rowBg = Color(8, 15, 17), Color(16, 29, 32), Color(24, 40, 43)
local text, muted, alert = Color(226, 236, 228), Color(150, 178, 179), Color(236, 139, 115)
local scan = Color(0, 0, 0, 40)
local keypad = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "↵"}
local headings = {"01   ОЛ", "02   ОН", "03   СМЕНЫ", "04   ПАЙКИ"}

surface.CreateFont("WagtailRegistryTitle", {font = "Roboto", size = 25, weight = 800, extended = true})
surface.CreateFont("WagtailRegistryBody", {font = "Roboto", size = 18, weight = 600, extended = true})
surface.CreateFont("WagtailRegistrySmall", {font = "Roboto", size = 14, weight = 500, extended = true})

local function rect(x, y, w, h, color)
	surface.SetDrawColor(color)
	surface.DrawRect(x, y, w, h)
end

local function label(value, x, y, color, size, align)
	draw.SimpleText(value, size or "WagtailRegistryBody", x, y, color or text, align or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function inside(x, y, left, top, wide, tall)
	return x and x >= left and y >= top and x < left + wide and y < top + tall
end

local function cursor(entity)
	local pos, angles = registry.Surface(entity)
	local x, y = gui.MousePos()
	local direction = gui.ScreenToVector(x, y)
	local normal = angles:Up()
	if direction:Dot(normal) >= 0 then return end
	local hit = util.IntersectRayWithPlane(EyePos(), direction, pos, normal)
	if not hit then return end
	local point = WorldToLocal(hit, angle_zero, pos, angles)
	return point.x / registry.scale, -point.y / registry.scale
end

local function keypadSlot(n)
	return 21 + ((n - 1) % 3) * 62, 70 + math.floor((n - 1) / 3) * 55, 55, 46
end

local function close(send)
	if not session then return end
	session = nil
	gui.EnableScreenClicker(false)
	if send then
		net.Start(registry.input)
		net.WriteBool(false)
		net.SendToServer()
	end
end

local function drawPin(state, accent, mx, my)
	for n, key in ipairs(keypad) do
		local x, y, w, h = keypadSlot(n)
		local hover = inside(mx, my, x, y, w, h)
		rect(x, y, w, h, hover and accent or rowBg)
		label(key, x + w / 2, y + h / 2, hover and dark or text, nil, TEXT_ALIGN_CENTER)
	end
	rect(226, 70, 312, 211, glass)
	label("ДОПУСК К РЕЕСТРУ", 246, 93, accent, "WagtailRegistrySmall")
	rect(246, 114, 272, 57, dark)
	label(state.dots, 382, 142, text, "WagtailRegistryTitle", TEXT_ALIGN_CENTER)
	local status = state.status
	if status == 3 and RealTime() < state.untilTime then
		label("Блокировка · " .. math.max(0, math.ceil(state.untilTime - RealTime())) .. " сек.", 246, 205, alert)
	elseif status == 4 then
		label("Терминал ждёт назначения PIN.", 246, 205, alert)
	elseif status == 2 then
		label("Доступ отклонён", 246, 205, alert)
	else
		label("Введите четыре цифры", 246, 205, muted)
	end
	label("ЗАПИСЬ ПОПЫТОК ВКЛЮЧЕНА", 246, 249, muted, "WagtailRegistrySmall")
end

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
	label("СЕКТОР · 256 ЕД.", x + 7, y + 13, muted, "WagtailRegistrySmall")
	if not entry or not entry.x then return end
	-- Координаты отсчитываются от начала карты. Отметка вне сетки остаётся у границы.
	local px = x + w * (0.50 + math.Clamp(entry.x / 104, -0.46, 0.46))
	local py = y + h * (0.50 - math.Clamp(entry.y / 104, -0.37, 0.37))
	rect(px - 4, py - 4, 8, 8, entry.status <= 2 and accent or alert)
	label(entry.cell, x + w - 7, y + h - 13, text, "WagtailRegistrySmall", TEXT_ALIGN_RIGHT)
end

local function drawLog(state, accent, mx, my)
	local rows = state.rows
	local first = (state.page - 1) * rowsPerPage
	local selected
	for i = 1, rowsPerPage do
		local entry = rows[first + i]
		local y = 69 + (i - 1) * 28
		local highlighted = entry and (entry.id == state.selected or inside(mx, my, 17, y, 314, 26))
		rect(17, y, 314, 26, highlighted and rowBg or glass)
		if entry then
			if entry.id == state.selected then
				selected = entry
				rect(17, y, 3, 26, accent)
			end
			local tone = entry.status <= 2 and accent or alert
			label(entry.short, 27, y + 13, text, "WagtailRegistrySmall")
			label(registry.status[entry.status], 323, y + 13, tone, "WagtailRegistrySmall", TEXT_ALIGN_RIGHT)
		end
	end
	if #rows == 0 then label("НЕТ ЗАПИСЕЙ О СИГНАЛЕ", 29, 120, muted, "WagtailRegistrySmall") end
	rect(344, 69, 199, 193, glass)
	if selected then
		label(selected.serial, 354, 84, accent, "WagtailRegistrySmall")
		local y = 109
		for i, heading in ipairs(headings) do
			label(heading, 354, y, muted, "WagtailRegistrySmall")
			label(selected.values[i], 532, y, text, "WagtailRegistrySmall", TEXT_ALIGN_RIGHT)
			y = y + 17
		end
		drawMap(selected, 350, 177, 187, 79, accent)
		label(selected.seenText, 538, 276, muted, "WagtailRegistrySmall", TEXT_ALIGN_RIGHT)
	else
		label("ВЫБЕРИТЕ ЗАПИСЬ", 354, 95, muted, "WagtailRegistrySmall")
	end
	rect(20, 280, 46, 25, inside(mx, my, 20, 280, 46, 25) and accent or rowBg)
	rect(103, 280, 46, 25, inside(mx, my, 103, 280, 46, 25) and accent or rowBg)
	label("‹", 43, 292, text, nil, TEXT_ALIGN_CENTER)
	label("›", 126, 292, text, nil, TEXT_ALIGN_CENTER)
	label(tostring(state.page), 84, 292, text, "WagtailRegistrySmall", TEXT_ALIGN_CENTER)
	label(state.tally, 164, 292, muted, "WagtailRegistrySmall")
end

function registry.Draw(entity)
	local department = entity:GetDepartment()
	local title = registry.titles[department]
	if not title then return end
	local accent = registry.colors[department]
	local width, height = registry.width, registry.height
	local state = session and session.entity == entity and session
	local mx, my
	if state then mx, my = cursor(entity) end

	local pos, angles = registry.Surface(entity)
	cam.Start3D2D(pos, angles, registry.scale)
	rect(0, 0, width, height, dark)
	rect(4, 4, width - 8, 49, glass)
	rect(19, 51, width - 38, 2, accent)
	label(title .. " / ВЕДОМСТВЕННЫЙ РЕЕСТР", 20, 28, text, "WagtailRegistryTitle")
	if state then
		rect(508, 14, 33, 26, inside(mx, my, 508, 14, 33, 26) and alert or rowBg)
		label("×", 524, 27, text, nil, TEXT_ALIGN_CENTER)
		if state.status == 5 then drawLog(state, accent, mx, my) else drawPin(state, accent, mx, my) end
		label("E / ESC · ВЫХОД", 20, 320, muted, "WagtailRegistrySmall")
	else
		rect(20, 84, width - 40, height - 122, glass)
		label("АРХИВНЫЙ УЗЕЛ / ОЖИДАНИЕ", width / 2, 154, accent, "WagtailRegistryTitle", TEXT_ALIGN_CENTER)
		label("[E] ВОЙТИ", width / 2, 209, text, nil, TEXT_ALIGN_CENTER)
	end
	for y = 5, height - 5, 5 do rect(5, y, width - 10, 1, scan) end
	cam.End3D2D()
end

net.Receive(registry.state, function()
	local status, entity = net.ReadUInt(3), net.ReadEntity()
	if status == 0 then close(false) return end
	if not IsValid(entity) or entity:GetClass() ~= registry.entity then close(false) return end
	if not session or session.entity ~= entity then
		session = {entity = entity, digits = "", dots = "—", page = 1, nextInput = RealTime()}
		gui.EnableScreenClicker(true)
	end
	session.status, session.lastUpdate = status, RealTime()
	if status == 3 then session.untilTime = RealTime() + net.ReadUInt(7) end
	if status ~= 5 then
		session.digits, session.dots = "", "—"
		return
	end
	local list, known, missing = {}, false, 0
	for i = 1, net.ReadUInt(6) do
		local entry = {id = net.ReadUInt(32), name = net.ReadString(), mark = net.ReadString(), status = net.ReadUInt(3), values = {}}
		if net.ReadBool() then
			entry.x, entry.y, entry.since = net.ReadInt(16), net.ReadInt(16), net.ReadUInt(16)
			entry.cell = string.format("%+d / %+d", entry.x, entry.y)
			entry.seenText = entry.status <= 2 and "Сигнал получен" or string.format("Последний сигнал · %d с", entry.since)
		else
			entry.seenText = "Нет координат"
		end
		for index = 1, 4 do entry.values[index] = tostring(net.ReadUInt(16)) end
		entry.short = entry.name:utf8sub(1, 23)
		entry.serial = string.format("#%d / %s", entry.id, entry.mark)
		known = known or session.selected == entry.id
		if entry.status > 2 then missing = missing + 1 end
		list[i] = entry
	end
	session.rows, session.tally = list, string.format("Всего · %d / Потеря · %d", #list, missing)
	session.page = math.Clamp(session.page, 1, math.max(1, math.ceil(#list / rowsPerPage)))
	if not known then session.selected = list[1] and list[1].id end
end)

function PLUGIN:GUIMousePressed(code)
	if code ~= MOUSE_LEFT or not session or not IsValid(session.entity) then return end
	local x, y = cursor(session.entity)
	if not inside(x, y, 0, 0, registry.width, registry.height) then return end
	if inside(x, y, 508, 14, 33, 26) then close(true) return end
	if session.status == 5 then
		if inside(x, y, 20, 280, 46, 25) then
			session.page = math.max(1, session.page - 1)
		elseif inside(x, y, 103, 280, 46, 25) then
			session.page = math.min(math.max(1, math.ceil(#session.rows / rowsPerPage)), session.page + 1)
		elseif inside(x, y, 17, 69, 314, rowsPerPage * 28) then
			local entry = session.rows[(session.page - 1) * rowsPerPage + math.floor((y - 69) / 28) + 1]
			if entry then session.selected = entry.id end
		end
		return
	end
	if session.status == 4 or (session.status == 3 and RealTime() < session.untilTime) then return end
	for n, key in ipairs(keypad) do
		if inside(x, y, keypadSlot(n)) then
			if n == 10 then
				session.digits = ""
			elseif n == 12 then
				if #session.digits == 4 and RealTime() >= session.nextInput then
					session.nextInput = RealTime() + 1
					net.Start(registry.input)
					net.WriteBool(true)
					net.WriteUInt(tonumber(session.digits), 16)
					net.SendToServer()
					session.digits = ""
				end
			elseif #session.digits < 4 then
				session.digits = session.digits .. key
			end
			session.dots = #session.digits > 0 and string.rep("● ", #session.digits) or "—"
			return
		end
	end
end

function PLUGIN:PlayerBindPress(_, bind, pressed)
	if not session or not pressed then return end
	if bind == "+use" then close(true) return true end
end

function PLUGIN:Think()
	if not session then return end
	local client = LocalPlayer()
	if not IsValid(session.entity) or not IsValid(client) or not client:Alive()
		or RealTime() - session.lastUpdate > (session.status == 5 and 8 or 65)
		or client:GetPos():DistToSqr(session.entity:GetPos()) > registry.distance ^ 2
		or input.IsKeyDown(KEY_ESCAPE) or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then close(true) end
end

function PLUGIN:OnUnload()
	close(false)
end
