local pages = {}
local history = {
	{"Наукоград", "Нижнелесогравийск вырос вокруг лабораторий «Радиохима». Наука привела сюда инженеров, а котельная и завод дали работу всему городу. До войны гудок на проходной был самым надёжным способом узнать, который час."},
	{"Разрыв связи", "После войны из Москвы не пришло ни одного подтверждённого сообщения. На проходных теперь считывают чипы. Союзная опека ведёт реестр, а Гражданский союз рабочих распределяет смены и припасы."},
	{"Лесная черта", "Вольные стаи укрывают беженцев за лесной чертой. Даже с чипом хвостатые получают меньше за смену. В городе ждут лекарства, и до утреннего гудка кому-то надо провести груз через лес."}
}

pages.historyCount = #history

local winter = {
	{"Мороз и ясно", -27, "Для долгой смены на улице возьмите тёплую одежду.", "sun"},
	{"Снег", -18, "На заводской дороге может быть скользко. Выходите заранее.", "snow"},
	{"Метель", -32, "В лесу плохая видимость. Договоритесь о встрече у укрытия.", "snow"},
	{"Пасмурно", -13, "Если идёте за периметр, уточните время возвращения.", "clouds"}
}

local summer = {
	{"Ясно", 16, "Перед долгой сменой проверьте запас воды.", "sun"},
	{"Дождь", 9, "На площади скользко. Заложите время на доставку.", "rain"},
	{"Туман", 6, "Договоритесь с получателем, у какого входа встретитесь.", "cloudy"},
	{"Пасмурно", 12, "Сверьте накладную перед выходом со склада.", "clouds"}
}

local function cachedForecast(panel)
	local now = RealTime()
	if panel.forecast and panel.forecastRefresh > now then return panel.forecast end

	local date = ix.date.Get()
	local day, month, year = date:getday(), date:getmonth(), date:getyear()
	local season = (month <= 4 or month >= 10) and winter or summer
	local weather = season[(year + month + day) % #season + 1]

	panel.forecastRefresh = now + 2
	panel.forecast = {
		date = string.format("%02d.%02d.%04d", day, month, year),
		summary = string.format("%s   %d °C", weather[1], weather[2]),
		advice = weather[3],
		icon = Material("icon16/weather_" .. weather[4] .. ".png", "smooth")
	}

	return panel.forecast
end

local function drawParagraph(text, x, y, width, color)
	local font = "ProjectSDKMenuBody"
	local lines = ix.util.WrapText(text, width, font)
	local lineHeight = select(2, surface.GetTextSize("А")) + 2

	for _, line in ipairs(lines) do
		draw.SimpleText(line, font, x, y, color)
		y = y + lineHeight
	end

	return y
end

local function drawMap(x, y, width, height, style)
	local points = {
		{0.20, 0.26, "Площадь"},
		{0.75, 0.20, "Завод"},
		{0.56, 0.70, "Лес"}
	}

	surface.SetDrawColor(style.ink)
	surface.DrawRect(x, y, width, height)
	surface.SetDrawColor(style.line)
	for step = 1, 5 do
		local lineX = x + width * step / 6
		surface.DrawLine(lineX, y, lineX, y + height)
	end
	for step = 1, 2 do
		local lineY = y + height * step / 3
		surface.DrawLine(x, lineY, x + width, lineY)
	end

	surface.SetDrawColor(style.muted)
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		surface.DrawLine(x + width * from[1], y + height * from[2], x + width * to[1], y + height * to[2])
	end

	for _, point in ipairs(points) do
		local mapX, mapY = x + width * point[1], y + height * point[2]
		surface.SetDrawColor(style.accent)
		surface.DrawRect(mapX - 2, mapY - 2, 5, 5)
		draw.SimpleText(point[3], "ProjectSDKMenuLabel", mapX, mapY + 6, style.text, TEXT_ALIGN_CENTER)
	end
end

function pages.Paint(panel, page, x, y, width, height, scale, style, historyIndex)
	if page == "entry" then return end

	local inset = math.max(12, math.Round(22 * scale))
	local innerWidth = width - inset * 2
	surface.SetDrawColor(style.panel)
	surface.DrawRect(x, y, width, height)
	surface.SetDrawColor(style.line)
	surface.DrawOutlinedRect(x, y, width, height)
	surface.SetDrawColor(style.accent)
	surface.DrawRect(x, y, inset * 3, 2)

	local top = y + inset
	x = x + inset

	if page == "history" or page == "intro" then
		local entry = history[historyIndex]
		local section = page == "intro" and "ПЕРЕД ВХОДОМ" or "АРХИВ"
		draw.SimpleText(string.format("%s  %d / %d", section, historyIndex, #history), "ProjectSDKMenuAction", x, top, style.accent)
		local headingY = top + math.max(24, math.Round(40 * scale))
		draw.SimpleText(entry[1], "ProjectSDKMenuHeading", x, headingY, style.text)
		drawParagraph(entry[2], x, headingY + math.max(28, math.Round(43 * scale)), innerWidth, style.text)
	elseif page == "status" then
		local forecast = cachedForecast(panel)
		draw.SimpleText("Сводка сектора", "ProjectSDKMenuHeading", x, top, style.text)
		local lineY = top + math.max(28, math.Round(44 * scale))
		draw.SimpleText(forecast.date, "ProjectSDKMenuLabel", x, lineY, style.muted)
		lineY = lineY + math.max(17, math.Round(25 * scale))
		if not forecast.icon:IsError() then
			local size = math.max(16, math.Round(24 * scale))
			surface.SetDrawColor(255, 255, 255)
			surface.SetMaterial(forecast.icon)
			surface.DrawTexturedRect(x + innerWidth - size, lineY, size, size)
		end
		draw.SimpleText(forecast.summary, "ProjectSDKMenuBody", x, lineY, style.accent)
		drawMap(x, y + height * 0.40, innerWidth, height * 0.33, style)
		drawParagraph(forecast.advice, x, y + height * 0.80, innerWidth, style.text)
	elseif page == "settings" then
		draw.SimpleText("Фон меню", "ProjectSDKMenuHeading", x, top, style.text)
		drawParagraph("Выбор сохранится после переподключения.", x, top + math.max(29, math.Round(46 * scale)),
			innerWidth, style.muted)
	end
end

return pages
