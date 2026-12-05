local city, ui = ix.wagtailCity, ix.wagtailServiceUI
local air, c, font, scale = city.air, ui.color, ui.font, ui.Scale
local led = Material("sprites/light_glow02_add")
local red, amber, green = Color(233, 134, 113), Color(219, 180, 119), Color(158, 221, 193)
local glass = Color(11, 20, 23, 235)
local glow = Color(158, 221, 193, 128)
local clockFont = "WagtailClockFace"
local up = Vector(0, 0, 15)
local clockText, clockRead = "--:--", 0
surface.CreateFont(clockFont, {font = "Lucida Console", size = 42, weight = 600, extended = true})

local function caption(parent, label, face, color, margin)
	local row = ui.Label(parent, label, face, color)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, scale(margin or 6))
	return row
end

local function stateCard(parent, data)
	local color, headline, detail = c.muted, "Между выпусками", "Следующая передача · " .. data.upcoming
	if data.signal == 0 then color, headline = red, "Район обесточен"
	elseif data.signal == 2 then color, headline = amber, "Помехи · магнитная буря"
	elseif data.live then color, headline = green, "В эфире · " .. data.live end
	local panel = parent:Add("DPanel")
	panel:Dock(TOP)
	panel:SetTall(scale(66))
	panel:DockMargin(0, 0, 0, scale(12))
	panel:DockPadding(scale(14), scale(9), scale(14), 0)
	panel.Paint = function(_, w, h)
		ui.Box(w, h, c.raised, color)
		ui.Rect(0, 0, scale(4), h, color)
	end
	caption(panel, headline, font.strong, color, 3)
	caption(panel, detail, font.body, c.text, 0)
end

local function program(parent, slots)
	caption(parent, "Расписание на игровые сутки", font.strong, c.accent, 7)
	for index, row in ipairs(slots) do
		local item = parent:Add("DPanel")
		item:Dock(TOP)
		item:SetTall(scale(29))
		item:DockMargin(0, 0, 0, 1)
		item.Paint = function(_, w, h)
			ui.Rect(0, 0, w, h, index % 2 == 0 and c.raised or c.panel)
			draw.SimpleText(row[1], font.small, scale(11), h / 2, c.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(row[2], font.body, scale(97), h / 2, c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end
end

function city.DrawAir(parent, data, send)
	stateCard(parent, data)
	local toolbar = parent:Add("DPanel")
	toolbar:Dock(TOP)
	toolbar:DockMargin(0, 0, 0, scale(13))
	toolbar:SetTall(scale(36))
	toolbar.Paint = nil
	local refresh = ui.Button(toolbar:Add("DButton"), "Обновить эфир")
	refresh:Dock(LEFT)
	refresh:SetWide(scale(166))
	refresh.DoClick = function() send("airOpen", "", refresh) end
	if data.receiver then
		local replay = ui.Button(toolbar:Add("DButton"), "Прослушать последний выпуск", "primary")
		replay:Dock(FILL)
		replay:DockMargin(scale(7), 0, 0, 0)
		replay:SetEnabled(data.replay == true)
		replay.DoClick = function() send("broadcast", "", replay) end
	else
		local hint = ui.Label(toolbar, "Повтор доступен у радиоприёмника", font.body, c.muted)
		hint:Dock(FILL)
		hint:SetAutoStretchVertical(false)
		hint:DockMargin(scale(12), 0, 0, 0)
	end
	program(parent, data.schedule)
	local cues = caption(parent, data.cue, font.body, c.muted, 14)
	cues:DockMargin(0, scale(7), 0, scale(14))
	caption(parent, "Последние выпуски", font.strong, c.accent, 8)
	if #data.recent == 0 then caption(parent, "Выпуски появятся после первой передачи.", font.body, c.muted) end
	for _, row in ipairs(data.recent) do
		local wrapper = parent:Add("DPanel")
		wrapper:Dock(TOP)
		wrapper:DockMargin(0, 0, 0, scale(6))
		wrapper:DockPadding(scale(11), scale(8), scale(11), 0)
		wrapper:SetTall(scale(56))
		wrapper.Paint = function(_, w, h) ui.Box(w, h, c.panel) end
		local title = caption(wrapper, row.time .. "  ·  " .. row.title .. (row.cut and "  ·  Сигнал прерван" or ""),
			font.small, row.cut and amber or c.accent, 4)
		local line = caption(wrapper, row.text, font.body, c.text, 0)
		line.OnSizeChanged = function(_, _, height) wrapper:SetTall(height + title:GetTall() + scale(21)) end
	end
end

function city.DrawAirDevice(entity, id)
	local state = entity:GetNW2Int(air.signalKey, 0)
	local pos = entity:WorldSpaceCenter() + up
	if pos:DistToSqr(EyePos()) > 520 ^ 2 then return end
	if state > 0 and not led:IsError() then
		local tone = state == 2 and amber or green
		glow.r, glow.g, glow.b = tone.r, tone.g, tone.b
		glow.a = state == 3 and (148 + math.sin(RealTime() * 5) * 28) or 94
		render.SetMaterial(led)
		render.DrawSprite(pos, state == 3 and 11 or 6, state == 3 and 11 or 6, glow)
	end
	if id ~= "clock" then return end
	if RealTime() >= clockRead then
		clockRead = RealTime() + 0.5
		clockText = ix.date.current and ix.date.GetFormatted("%H:%M") or "--:--"
	end
	cam.Start3D2D(pos + Vector(0, 0, 9), Angle(0, EyeAngles().y - 90, 90), 0.15)
		ui.Rect(-85, -28, 170, 56, glass)
		ui.Rect(-85, 25, 170, 3, state == 0 and c.line or green)
		draw.SimpleText(state == 0 and "--:--" or clockText, clockFont, 0, 0, state == 0 and c.off or green,
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	cam.End3D2D()
end

local alertText, lastSecond = "", -1
function PLUGIN:HUDPaint()
	local remaining = math.ceil(GetGlobalFloat(air.shelterKey, 0) - CurTime())
	if remaining <= 0 or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then return end
	if ix.cityRegistry and ix.cityRegistry.IsFocused and ix.cityRegistry.IsFocused() then return end
	local client = LocalPlayer()
	if not IsValid(client) or not client:Alive() or not client:GetCharacter() then return end
	if remaining ~= lastSecond then
		lastSecond = remaining
		alertText = string.format("До выброса %02d:%02d  ·  Укройтесь под крышей", math.floor(remaining / 60), remaining % 60)
	end
	local width, height = scale(486), scale(42)
	local x, y = (ScrW() - width) / 2, scale(48)
	ui.Rect(x, y, width, height, glass)
	ui.Rect(x, y + height - 2, width, 2, amber)
	draw.SimpleText(alertText, font.strong, x + width / 2, y + height / 2, amber, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
