ix.wagtailStation = ix.wagtailStation or {}
local station = ix.wagtailStation
local inventory = ix.wagtailInventoryTheme
local steel = inventory.colors
local c = {
	base = inventory.matte, raised = steel.tile, well = steel.nav, hover = steel.navSelected,
	edge = steel.slotEdge, accent = steel.green, text = steel.light, muted = steel.muted,
	news = steel.copper, locked = Color(218, 121, 104)
}
local font = {hero = "WagtailScreenHero", title = "WagtailScreenTitle", body = "WagtailScreenBody", small = "WagtailScreenSmall"}
station.color, station.font = c, font
local mono = file.Exists("resource/fonts/IBMPlexMono-Medium.ttf", "GAME") and "IBM Plex Mono Medium" or "Lucida Console"
surface.CreateFont(font.hero, {font = "Roboto", size = 33, weight = 700, extended = true})
surface.CreateFont(font.title, {font = "Roboto", size = 20, weight = 700, extended = true})
surface.CreateFont(font.body, {font = "Roboto", size = 16, weight = 600, extended = true})
surface.CreateFont(font.small, {font = mono, size = 14, weight = 500, extended = true})

local serial, clock, nextClock
local function rect(x, y, w, h, color)
	surface.SetDrawColor(color)
	surface.DrawRect(x, y, w, h)
end

function station.Text(value, x, y, color, size, align)
	draw.SimpleText(value, size or font.body, x, y, color or c.text, align or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function station.Fit(value, width, face)
	surface.SetFont(face)
	if surface.GetTextSize(value) <= width then return value end
	local length = utf8.len(value) or 0
	for i = length - 1, 1, -1 do
		local shortened = value:utf8sub(1, i) .. "…"
		if surface.GetTextSize(shortened) <= width then return shortened end
	end
	return "…"
end

function station.Button(box, label, hover, enabled)
	rect(box.x, box.y, box.w, box.h, hover and c.hover or c.raised)
	surface.SetDrawColor(hover and c.accent or c.edge)
	surface.DrawOutlinedRect(box.x, box.y, box.w, box.h)
	rect(box.x + 2, box.y + 2, hover and 19 or 11, 2, enabled == false and c.edge or c.accent)
	station.Text(label, box.x + box.w / 2, box.y + box.h / 2, enabled == false and c.muted or c.text, font.body, TEXT_ALIGN_CENTER)
end

local function timeCode(now)
	if not nextClock or now >= nextClock then
		nextClock = now + 0.4
		clock = ix.date and ix.date.current and ix.date.GetFormatted("%H:%M") or "--:--"
		serial = string.format("КАНАЛ %04d", math.floor(now / 11) % 10000)
	end
	return clock, serial
end

function station.SurfaceFrame(w, h)
	inventory.Surface(w, h, true)
	rect(4, 4, math.floor(w * 0.14), 2, c.accent)
	surface.SetDrawColor(c.edge)
	surface.DrawOutlinedRect(5, 5, w - 10, h - 10)
end

local function mark(x, y)
	surface.SetDrawColor(c.accent)
	surface.DrawOutlinedRect(x - 25, y - 25, 50, 50)
	surface.DrawLine(x - 16, y + 11, x - 7, y - 10)
	surface.DrawLine(x - 7, y - 10, x, y + 4)
	surface.DrawLine(x, y + 4, x + 7, y - 10)
	surface.DrawLine(x + 7, y - 10, x + 16, y + 11)
	rect(x - 5, y + 13, 10, 2, c.news)
end

local newsID, newsText, newsLength, glyph, newsAt
local tickerCache = {}
function station.Ticker(x, y, w, h, now)
	local value = GetGlobalString("wagtailStationNews", "")
	if value == "" then value = station.fallbackNews end
	if newsID ~= value then
		newsID, newsText, newsAt = value, "СВОДКА  /  " .. value .. "     ++     ", now
		newsLength = utf8.len(newsText) or 1
		surface.SetFont(font.small)
		local measured = surface.GetTextSize("0")
		glyph = math.max(1, measured)
		table.Empty(tickerCache)
	end
	rect(x, y, w, h, c.well)
	rect(x, y, w, 1, c.edge)
	rect(x, y, 3, h, c.news)
	local inset = 9
	local distance = (now - newsAt) * 55 % (newsLength * glyph)
	local offset = math.floor(distance / glyph)
	local start = (offset + 1) % newsLength + 1
	local left = glyph - distance % glyph
	local count = math.max(0, math.floor((w - inset * 2 - left) / glyph))
	local cached = tickerCache[w]
	if not cached or cached.start ~= start or cached.count ~= count then
		local visible, remaining, position = "", count, start
		while remaining > 0 do
			local n = math.min(remaining, newsLength - position + 1)
			visible = visible .. newsText:utf8sub(position, position + n - 1)
			remaining, position = remaining - n, 1
		end
		cached = {start = start, count = count, text = visible}
		tickerCache[w] = cached
	end
	station.Text(cached.text, x + inset + left, y + h / 2, c.news, font.small)
end

local headerTitles = {{}, {}}
function station.Header(title, now, hasExit)
	station.SurfaceFrame(station.width, station.height)
	local _, code = timeCode(now)
	local mode = ix.wagtailServiceUI and ix.wagtailServiceUI.CityMode()
	local right = station.width - (hasExit and 78 or 22)
	local status = mode and mode.label or code
	local key = mode and mode.label or ""
	local cache = headerTitles[hasExit and 2 or 1]
	local variants = cache[title]
	if not variants then variants = {} cache[title] = variants end
	if not variants[key] then
		surface.SetFont(font.small)
		local statusWidth = surface.GetTextSize(status)
		variants[key] = station.Fit(title, right - statusWidth - 37, font.title)
	end
	station.Text(variants[key], 23, 29, c.text, font.title)
	station.Text(status, right, 29,
		mode and mode.color or c.muted, font.small, TEXT_ALIGN_RIGHT)
	rect(20, 51, station.width - 40, 1, c.edge)
end

function station.Footer(now)
	station.Ticker(13, 329, station.width - 92, 22, now)
	station.Text(timeCode(now), station.width - 19, 340, c.news, font.small, TEXT_ALIGN_RIGHT)
end

function station.Idle(name, x, y, now, member)
	station.Header("ГОРОДСКАЯ СЕТЬ  /  ВХОД", now)
	mark(station.width / 2, 112)
	station.Text(name, station.width / 2, 163, c.text, font.hero, TEXT_ALIGN_CENTER)
	station.Text(member or "ОБСЛУЖИВАНИЕ ЖИТЕЛЕЙ", station.width / 2, 198, c.muted, font.small, TEXT_ALIGN_CENTER)
	station.Button(station.login, "E   ·   ПОДКЛЮЧИТЬСЯ", station.Inside(x, y, station.login))
	station.Footer(now)
end

function station.Draw(entity, reach, paint)
	local client = LocalPlayer()
	if not IsValid(client) then return end
	local now = RealTime()
	local lightTime = entity.wagtailScreenTime or now
	local near = client:GetPos():DistToSqr(entity:GetPos()) <= station.lightRange ^ 2
	local light = math.Approach(entity.wagtailScreenFade or 0, near and 1 or 0, math.Clamp(now - lightTime, 0, 0.12) / station.fade)
	entity.wagtailScreenTime, entity.wagtailScreenFade = now, light
	if light <= 0.005 then return end
	local pos, angles = station.Surface(entity)
	if (EyePos() - pos):Dot(angles:Up()) <= 0 then return end
	local x, y = station.Aim(client, entity, reach)
	cam.Start3D2D(pos, angles, station.scale)
	local alpha = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
	surface.SetAlphaMultiplier(alpha * light)
	paint(entity, x, y, now)
	surface.SetAlphaMultiplier(alpha)
	cam.End3D2D()
end
