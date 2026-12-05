ix.wagtailStation = ix.wagtailStation or {}
local station = ix.wagtailStation
local c = {
	base = Color(8, 24, 32, 247), raised = Color(15, 44, 52), well = Color(12, 32, 40),
	edge = Color(46, 113, 117), glass = Color(80, 161, 161, 18),
	accent = Color(101, 227, 216), text = Color(221, 246, 244), muted = Color(153, 191, 194),
	news = Color(241, 194, 92), plan = Color(22, 38, 40), scan = Color(0, 4, 8, 37),
	locked = Color(243, 163, 128)
}
local font = {hero = "WagtailScreenHero", title = "WagtailScreenTitle", body = "WagtailScreenBody", small = "WagtailScreenSmall"}
station.color, station.font = c, font
local mono = file.Exists("resource/fonts/IBMPlexMono-Medium.ttf", "GAME") and "IBM Plex Mono Medium" or "Lucida Console"
surface.CreateFont(font.hero, {font = "Roboto", size = 33, weight = 700, extended = true})
surface.CreateFont(font.title, {font = "Roboto", size = 20, weight = 700, extended = true})
surface.CreateFont(font.body, {font = "Roboto", size = 16, weight = 600, extended = true})
surface.CreateFont(font.small, {font = mono, size = 14, weight = 500, extended = true})

local glow = Material("vgui/gradient-u")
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

function station.Button(box, label, hover)
	rect(box.x, box.y, box.w, box.h, hover and c.accent or c.raised)
	surface.SetDrawColor(hover and c.text or c.edge)
	surface.DrawOutlinedRect(box.x, box.y, box.w, box.h)
	rect(box.x, box.y, 3, box.h, c.accent)
	station.Text(label, box.x + box.w / 2, box.y + box.h / 2, hover and c.base or c.text, font.body, TEXT_ALIGN_CENTER)
end

local function timeCode(now)
	if not nextClock or now >= nextClock then
		nextClock = now + 0.4
		clock = ix.date and ix.date.current and ix.date.GetFormatted("%H:%M") or "--:--"
		serial = string.format("ЛИНИЯ %04d / WGT", math.floor(now / 11) % 10000)
	end
	return clock, serial
end

function station.Glass(w, h, now)
	rect(0, 0, w, h, c.base)
	surface.SetDrawColor(c.glass)
	surface.SetMaterial(glow)
	surface.DrawTexturedRect(1, 1, w - 2, math.floor(h * 0.65))
	surface.SetDrawColor(c.edge)
	surface.DrawOutlinedRect(0, 0, w, h)
	surface.DrawOutlinedRect(4, 4, w - 8, h - 8)
	rect(4, 4, math.floor(w * 0.14), 2, c.accent)
	rect(w - math.floor(w * 0.14) - 4, h - 6, math.floor(w * 0.14), 2, c.accent)
	if ix.option.Get("scavhudEffects", true) then
		for y = 7, h - 8, 4 do rect(5, y, w - 10, 1, c.scan) end
		rect(5, 6 + now * 19 % (h - 12), w - 10, 2, c.glass)
	end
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
	rect(x, y, w, h, c.news)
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
	station.Text(cached.text, x + inset + left, y + h / 2, c.plan, font.small)
end

local headerTitles = {{}, {}}
function station.Header(title, now, hasExit)
	station.Glass(station.width, station.height, now)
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
	local flicker = ix.option.Get("scavhudEffects", true) and (0.983 + math.sin(now * 12) * 0.017) or 1
	surface.SetAlphaMultiplier(alpha * light * flicker)
	paint(entity, x, y, now)
	surface.SetAlphaMultiplier(alpha)
	cam.End3D2D()
end
