local registry = ix.cityRegistry
local state = registry.states
local session, closing, previousView, renderedView, dismissed, panel
local click, keyPress
local width, height = registry.width, registry.height
local paper = Color(7, 20, 26, 230)
local dark, glass, rowBg = Color(6, 15, 20), Color(12, 31, 39), Color(20, 47, 57)
local text, muted, alert, success = Color(229, 239, 233), Color(150, 178, 179), Color(242, 148, 127), Color(144, 226, 170)
local scan, shade = Color(0, 0, 0, 34), Color(0, 0, 0, 115)
local backdrop = Color(4, 10, 13, 184)
local gradient = Material("vgui/gradient-r")
local vignette = Material("project_sdk/ui/vignette.png", "smooth")
local keypad = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "СБРОС", "0", "ВВОД"}
local headings = {"01   ОЛ", "02   ОН", "03   СМЕНЫ", "04   ПАЙКИ"}
local sounds = {key = "buttons/button15.wav", denied = "buttons/button10.wav", granted = "buttons/button9.wav",
	lock = "buttons/button2.wav", scan = "buttons/blip1.wav", close = "buttons/lightswitch2.wav"}
local titleFont, bodyFont, smallFont = "WagtailRegistryTitle", "WagtailRegistryBody", "WagtailRegistrySmall"
local font = file.Exists("resource/fonts/IBMPlexMono-Medium.ttf", "GAME") and "IBM Plex Mono Medium" or "Lucida Console"
surface.CreateFont(titleFont, {font = font, size = 23, weight = 500, extended = true})
surface.CreateFont(bodyFont, {font = font, size = 16, weight = 500, extended = true})
surface.CreateFont(smallFont, {font = font, size = 13, weight = 500, extended = true})

local function sound(kind)
	if ix.option.Get("scavhudSounds", true) then surface.PlaySound(sounds[kind]) end
end

function registry.IsFocused()
	return session ~= nil or closing ~= nil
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

local shape = {}
for i = 1, 8 do shape[i] = {} end
local function cut(x, y, w, h, corner, color, fill)
	local left, right, top, bottom = x + corner, x + w - corner, y + corner, y + h - corner
	shape[1].x, shape[1].y = left, y
	shape[2].x, shape[2].y = right, y
	shape[3].x, shape[3].y = x + w, top
	shape[4].x, shape[4].y = x + w, bottom
	shape[5].x, shape[5].y = right, y + h
	shape[6].x, shape[6].y = left, y + h
	shape[7].x, shape[7].y = x, bottom
	shape[8].x, shape[8].y = x, top
	surface.SetDrawColor(color)
	if fill then
		draw.NoTexture()
		surface.DrawPoly(shape)
	else
		for i, point in ipairs(shape) do
			local nextPoint = shape[i % #shape + 1]
			surface.DrawLine(point.x, point.y, nextPoint.x, nextPoint.y)
		end
	end
end

local function keypadSlot(n)
	return 23 + ((n - 1) % 3) * 67, 76 + math.floor((n - 1) / 3) * 50, 59, 43
end

local function submit(action, code)
	net.Start(registry.input)
	net.WriteUInt(action, 2)
	net.WriteUInt(session.id, 32)
	if action == 1 then net.WriteUInt(code, 20) end
	net.SendToServer()
end

local function close(notify, silent)
	if not session then
		if silent then closing = nil end
		return
	end
	if notify then submit(0) end
	dismissed = session.id
	if not silent and renderedView then
		closing = {start = RealTime(), view = renderedView}
		sound("close")
	end
	if silent then closing = nil end
	session = nil
	if IsValid(panel) then panel:Remove() end
	panel = nil
end

-- Камера показывает корпус терминала. Ввод обрабатывает обычная VGUI-панель.
local function frontView(client, entity)
	local pos, angles = registry.Surface(entity)
	local center = LocalToWorld(Vector(width * registry.scale / 2, -height * registry.scale / 2, 0), angle_zero, pos, angles)
	local normal = angles:Up()
	local distance = 55
	local trace = util.TraceLine({start = center + normal, endpos = center + normal * distance,
		filter = {entity, client}, mask = MASK_SOLID_BRUSHONLY})
	local actualDistance = trace.Hit and math.max(13, distance * trace.Fraction - 4) or distance
	local fov = math.Clamp(math.deg(2 * math.atan(math.tan(math.rad(26)) * distance / actualDistance)), 43, 105)
	return {origin = center + normal * actualDistance, angles = (-normal):AngleEx(-angles:Right()),
		fov = fov, drawviewer = false}
end

function PLUGIN:CalcView(client, origin, angles, fov)
	if not registry.IsFocused() then return end
	local from, to, elapsed
	if session and IsValid(session.entity) then
		from = session.entryView or {origin = origin, angles = angles, fov = fov}
		to, elapsed = frontView(client, session.entity), RealTime() - session.openAt
	elseif closing then
		from = closing.view
		to, elapsed = {origin = origin, angles = angles, fov = fov}, RealTime() - closing.start
	else
		return
	end
	local fraction = math.Clamp(elapsed / registry.focusTime, 0, 1)
	local eased = fraction * fraction * (3 - 2 * fraction)
	renderedView = {origin = LerpVector(eased, from.origin, to.origin), angles = LerpAngle(eased, from.angles, to.angles),
		fov = Lerp(eased, from.fov, to.fov), drawviewer = false}
	return renderedView
end

function PLUGIN:RenderScene(origin, angles, fov)
	if not registry.IsFocused() then
		previousView = previousView or {}
		previousView.origin, previousView.angles, previousView.fov = origin, angles, fov
	end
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

function PLUGIN:InputMouseApply()
	if registry.IsFocused() then return true end
end

local function statusLine(value, tone, x, y, w)
	x, y, w = x or 229, y or 204, w or 349
	cut(x, y, w, 36, 5, dark, true)
	cut(x, y, w, 36, 5, tone, false)
	label(value, x + 16, y + 18, tone)
end

local function drawPin(data, accent, mx, my)
	local now = RealTime()
	local locked = data.status == state.locked and now < data.untilTime
	for n, key in ipairs(keypad) do
		local x, y, w, h = keypadSlot(n)
		local hover = not locked and data.status ~= state.unset and inside(mx, my, x, y, w, h)
		local down = data.clicked == n and now < (data.pressUntil or 0)
		if down then x, y, w, h = x + 2, y + 2, w - 4, h - 4 end
		cut(x, y, w, h, 5, hover and accent or rowBg, true)
		cut(x, y, w, h, 5, accent, false)
		label(key, x + w / 2, y + h / 2, hover and dark or text, smallFont, TEXT_ALIGN_CENTER)
	end
	rect(229, 76, 349, 124, glass)
	label("ДОПУСК К РЕЕСТРУ", 245, 96, accent)
	local shake = 0
	if data.errorAt and ix.option.Get("scavhudEffects", true) then
		local t = now - data.errorAt
		if t < 0.3 then shake = math.sin(t * 85) * (1 - t / 0.3) * 8 end
	end
	rect(245, 116, 316, 64, dark)
	label(data.dots, 403 + shake, 147, text, titleFont, TEXT_ALIGN_CENTER)
	if locked then
		statusLine("БЛОКИРОВКА · " .. math.ceil(data.untilTime - now) .. " С", alert)
	elseif data.status == state.unset then
		statusLine("PIN НЕ НАЗНАЧЕН", alert)
	elseif data.status == state.deniedPIN then
		statusLine("ОТКАЗАНО", alert)
	else
		statusLine("ВВЕДИТЕ PIN", accent)
	end
	if data.status == state.unset then
		label("Попросите администратора назначить PIN.", 245, 269, muted, smallFont)
	else
		label("Цифры или мышь · Enter — подтвердить", 245, 269, muted, smallFont)
	end
end

local function drawAccess(data, accent, mx, my)
	local now = RealTime()
	rect(23, 76, 555, 240, glass)
	if data.status == state.reading then
		label("СЧИТЫВАНИЕ ЧИПА…", width / 2, 148, accent, titleFont, TEXT_ALIGN_CENTER)
		local fraction = math.Clamp(1 - (data.readAt - CurTime()) / registry.scanTime, 0, 1)
		rect(106, 182, 388, 11, dark)
		rect(106, 182, 388 * fraction, 11, accent)
	elseif data.status == state.granted then
		if ix.option.Get("scavhudEffects", true) then
			surface.SetMaterial(gradient)
			surface.SetDrawColor(success.r, success.g, success.b, 54)
			local span = math.Clamp((now - data.phaseAt) / 0.45, 0, 1) * 555
			surface.DrawTexturedRect(23, 76, span, 240)
		end
		label(data.byChip and "ЧИП ПРИНЯТ" or "ДОСТУП РАЗРЕШЁН", width / 2, 119, success, titleFont, TEXT_ALIGN_CENTER)
		label("ОПЕРАТОР: " .. data.name, 50, 163)
		label(data.rank ~= "" and data.rank or data.department, 50, 191, muted)
		label("УРОВЕНЬ ДОПУСКА · " .. data.grade, 50, 219, accent)
		statusLine("ДОСТУП РАЗРЕШЁН", success, 50, 253, 501)
	elseif data.status == state.second then
		label("ПОДТВЕРЖДЕНИЕ ВХОДА", width / 2, 140, accent, titleFont, TEXT_ALIGN_CENTER)
		local hover = inside(mx, my, 177, 174, 246, 44)
		rect(177, 174, 246, 44, hover and accent or rowBg)
		label("ПОДТВЕРДИТЬ ВТОРОЙ КЛЮЧ", width / 2, 196, hover and dark or text, smallFont, TEXT_ALIGN_CENTER)
	elseif data.status == state.waiting then
		label("ОЖИДАНИЕ ВТОРОГО КЛЮЧА", width / 2, 137, accent, titleFont, TEXT_ALIGN_CENTER)
		label(math.max(0, math.ceil(data.readAt - CurTime())) .. " С · ДРУГОЙ СОТРУДНИК ОСНКШ", width / 2, 182, muted,
			bodyFont, TEXT_ALIGN_CENTER)
	else
		label(data.status == state.locked and "ВХОД ЗАБЛОКИРОВАН" or data.reason == 5 and "СИГНАЛ ПОТЕРЯН" or "ДОСТУП ЗАПРЕЩЁН",
			width / 2, 148, alert, titleFont, TEXT_ALIGN_CENTER)
		local message = data.status == state.locked and ("БЛОКИРОВКА · " .. math.max(0, math.ceil(data.untilTime - now)) .. " С")
			or registry.reasons[data.reason or 1]
		statusLine(message, alert, 85, 204, 430)
		local hint = data.status == state.locked and "После отсчёта откройте терминал заново." or registry.hints[data.reason or 1]
		label(hint, width / 2, 272, muted, smallFont, TEXT_ALIGN_CENTER)
	end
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
	rect(22, 303, 46, 25, inside(mx, my, 22, 303, 46, 25) and accent or rowBg)
	rect(104, 303, 46, 25, inside(mx, my, 104, 303, 46, 25) and accent or rowBg)
	label("‹", 45, 315, text, nil, TEXT_ALIGN_CENTER)
	label("›", 127, 315, text, nil, TEXT_ALIGN_CENTER)
	label(tostring(data.page), 85, 315, text, smallFont, TEXT_ALIGN_CENTER)
	label(data.tab == "signal" and data.tally or ("Записей · " .. #rows), 164, 315, muted, smallFont)
end

local function idle(accent)
	rect(23, 76, width - 46, height - 122, glass)
	label("АРХИВНЫЙ УЗЕЛ / ОЖИДАНИЕ", width / 2, 159, accent, titleFont, TEXT_ALIGN_CENTER)
	label("[E] ВОЙТИ", width / 2, 217, text, bodyFont, TEXT_ALIGN_CENTER)
end

local function paintTerminal(conf, data, mx, my)
	local accent = conf.color
	cut(0, 0, width, height, 12, paper, true)
	cut(0, 0, width, height, 12, accent, false)
	rect(7, 9, width - 14, 43, glass)
	surface.SetMaterial(gradient)
	surface.SetDrawColor(accent.r, accent.g, accent.b, 33)
	surface.DrawTexturedRect(8, 10, width - 16, 43)
	rect(20, 53, width - 40, 1, accent)
	label(conf.name .. " / " .. conf.caption, 20, 31, text, titleFont)
	if not data then
		idle(accent)
	else
		rect(550, 16, 30, 26, inside(mx, my, 550, 16, 30, 26) and alert or rowBg)
		label("×", 565, 28, text, bodyFont, TEXT_ALIGN_CENTER)
		if data.status == state.records then
			drawLog(data, accent, mx, my)
		elseif data.status == state.pin or data.status == state.deniedPIN or data.status == state.unset
			or data.status == state.locked and data.pinView then
			drawPin(data, accent, mx, my)
		else
			drawAccess(data, accent, mx, my)
		end
		label("E / Esc · закрыть", 23, 345, muted, smallFont)
	end
	if ix.option.Get("scavhudEffects", true) then
		for y = 10, height - 10, 5 do rect(9, y, width - 18, 1, scan) end
		if not vignette:IsError() then
			surface.SetMaterial(vignette)
			surface.SetDrawColor(shade)
			surface.DrawTexturedRect(10, 9, width - 20, height - 18)
		end
	end
end

function registry.Draw(entity)
	local index = registry.Department(entity)
	local conf = index and registry.departments[index]
	if not conf then return end
	local now = RealTime()
	local dt = math.min(now - (entity.wagtailLightTime or now), 0.1)
	entity.wagtailLightTime = now
	local client = LocalPlayer()
	local near = IsValid(client) and client:GetPos():DistToSqr(entity:GetPos()) <= registry.lightRange ^ 2
	local light = math.Approach(entity.wagtailLight or 0, near and 1 or 0, dt / registry.fadeIn)
	entity.wagtailLight = light
	if light <= 0.005 then return end
	local pos, angles = registry.Surface(entity)
	cam.Start3D2D(pos, angles, registry.scale)
	local alpha = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
	surface.SetAlphaMultiplier(alpha * light)
	paintTerminal(conf)
	surface.SetAlphaMultiplier(alpha)
	cam.End3D2D()
end

local panelMatrix = Matrix()
local function panelLayout(popup)
	local w, h = ScrW(), ScrH()
	if popup:GetWide() ~= w or popup:GetTall() ~= h then popup:SetSize(w, h) end
	local scale = math.min(w * 0.89 / width, h * 0.82 / height, 1.65)
	return (w - width * scale) / 2, (h - height * scale) / 2, scale
end

local function openPanel()
	if IsValid(panel) then return end
	panel = vgui.Create("DPanel")
	panel:SetPos(0, 0)
	panelLayout(panel)
	panel:MakePopup()
	panel:RequestFocus()
	function panel:Paint(w, h)
		local data = session
		if not data then return end
		local x, y, scale = panelLayout(self)
		local mx, my = self:CursorPos()
		local fraction = math.Clamp((RealTime() - data.openAt) / registry.focusTime, 0, 1)
		local alpha = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
		surface.SetAlphaMultiplier(alpha * fraction)
		rect(0, 0, w, h, backdrop)
		panelMatrix:Identity()
		panelMatrix:SetTranslation(Vector(x, y, 0))
		panelMatrix:SetScale(Vector(scale, scale, 1))
		cam.PushModelMatrix(panelMatrix, true)
		paintTerminal(data.conf, data, (mx - x) / scale, (my - y) / scale)
		cam.PopModelMatrix()
		surface.SetAlphaMultiplier(alpha)
	end
	function panel:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		local x, y, scale = panelLayout(self)
		local mx, my = self:CursorPos()
		click((mx - x) / scale, (my - y) / scale)
	end
	function panel:OnKeyCodePressed(code)
		keyPress(code)
	end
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
	local now = RealTime()
	if not session or session.id ~= id then
		session = {entity = entity, id = id, conf = conf, openAt = now, entryView = previousView,
			digits = "", dots = "—", page = 1, tab = conf.signal and "signal" or "ledger",
			nextInput = now + registry.focusTime}
		local bind = input.LookupBinding("+use")
		session.useKey = bind and input.GetKeyCode(bind)
		session.useHeld = session.useKey and input.IsButtonDown(session.useKey)
		closing = nil
		local weapons = ix.plugin and ix.plugin.Get("wepselect")
		if weapons then weapons.alpha, weapons.alphaDelta, weapons.infoAlpha = 0, 0, 0 end
		openPanel()
	end
	if registry.IsEntity(entity) then session.entity = entity end
	local data = session
	data.status, data.phaseAt = status, now
	if status == state.locked then
		data.untilTime = now + net.ReadUInt(10)
		data.pinView = net.ReadBool()
		sound("lock")
	elseif status == state.denied then
		data.reason = net.ReadUInt(4)
		sound("denied")
	elseif status == state.deniedPIN then
		data.errorAt = now
		sound("denied")
	elseif status == state.reading or status == state.waiting then
		data.readAt = net.ReadFloat()
		sound("scan")
	elseif status == state.granted then
		data.name, data.rank, data.department = net.ReadString(), net.ReadString(), net.ReadString()
		data.grade, data.byChip = net.ReadUInt(4), net.ReadBool()
		sound("granted")
	end
	if status ~= state.records then
		data.digits, data.dots = "", "—"
		return
	end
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
end

click = function(x, y)
	local data = session
	if not data then return end
	local now = RealTime()
	if not inside(x, y, 0, 0, width, height) then return end
	if inside(x, y, 550, 16, 30, 26) then close(true) return end
	if now < data.openAt + registry.focusTime then return end
	if data.status == state.records then
		handleRecords(data, x, y)
		return
	end
	if data.status == state.second and inside(x, y, 177, 174, 246, 44) and now >= data.nextInput then
		data.nextInput = now + 1
		submit(2)
		sound("key")
		return
	end
	for n in ipairs(keypad) do
		if inside(x, y, keypadSlot(n)) then keyPress(nil, n) return end
	end
end

keyPress = function(code, number)
	local data = session
	if not data then return end
	if code == KEY_ESCAPE then close(true) return end
	local now = RealTime()
	if now < data.openAt + registry.focusTime then return end
	if data.status ~= state.pin and data.status ~= state.deniedPIN
		and not (data.status == state.locked and data.pinView and now >= data.untilTime) then return end
	if not number then
		if code == KEY_BACKSPACE then
			data.digits = data.digits:sub(1, -2)
			data.dots = #data.digits > 0 and string.rep("● ", #data.digits) or "—"
			return
		elseif code == KEY_ENTER or code == KEY_PAD_ENTER then
			number = 12
		elseif code == KEY_DELETE then
			number = 10
		elseif code and code >= KEY_0 and code <= KEY_9 then
			local digit = code - KEY_0
			number = digit == 0 and 11 or digit
		elseif code and code >= KEY_PAD_0 and code <= KEY_PAD_9 then
			local digit = code - KEY_PAD_0
			number = digit == 0 and 11 or digit
		end
	end
	if not number then return end
	data.clicked, data.pressUntil = number, now + 0.13
	sound("key")
	if number == 10 then
		data.digits = ""
	elseif number == 12 then
		if #data.digits == data.conf.digits and now >= data.nextInput then
			data.nextInput = now + 1
			submit(1, tonumber(data.digits))
			data.digits = ""
		end
	elseif #data.digits < data.conf.digits then
		data.digits = data.digits .. keypad[number]
	end
	data.dots = #data.digits > 0 and string.rep("● ", #data.digits) or "—"
end

function PLUGIN:PlayerBindPress(_, bind, pressed)
	if not registry.IsFocused() or not pressed then return end
	if bind == "+use" then close(true) return true end
	if bind:find("attack", 1, true) or bind:find("slot", 1, true) or bind:find("inv", 1, true)
		or bind == "+menu_context" or bind == "gm_showhelp" or bind == "+showscores" then return true end
end

function PLUGIN:ScoreboardShow()
	if registry.IsFocused() then return true end
end

function PLUGIN:Think()
	if closing and RealTime() - closing.start >= registry.focusTime then closing = nil end
	if not session then return end
	local useDown = session.useKey and input.IsButtonDown(session.useKey)
	if useDown and not session.useHeld then close(true) return end
	session.useHeld = useDown
	local client = LocalPlayer()
	if not IsValid(client) or not client:Alive()
		or input.IsKeyDown(KEY_ESCAPE) or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then close(true) end
end

function PLUGIN:OnUnload()
	close(false, true)
end
