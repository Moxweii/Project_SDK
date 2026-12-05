local city, ui = ix.wagtailCity, ix.wagtailServiceUI
local c, font, scale = ui.color, ui.font, ui.Scale
local filters = {{"all", "Все записи"}, {"service", "Служебные"}, {"personal", "Личные"}}

local function label(parent, text, face, color, margin)
	local row = ui.Label(parent, text, face, color)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, scale(margin or 6))
	return row
end

local function band(parent, size, spacing)
	local row = parent:Add("DPanel")
	row:SetTall(scale(size))
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, scale(spacing or 9))
	row.Paint = nil
	return row
end

local function button(parent, text, fn, emphasis)
	local choice = ui.Button(parent:Add("DButton"), text, emphasis and "primary" or nil)
	choice.DoClick = fn
	return choice
end

local function entryBox(parent, subtitle, text, personal)
	local row = band(parent, 64, 5)
	row:DockPadding(scale(15), scale(9), scale(11), scale(10))
	row.Paint = function(_, w, h)
		ui.Box(w, h, personal and c.raised or c.panel)
		ui.Rect(0, 1, scale(3), h - 2, personal and c.accent or c.line)
	end
	local date = label(row, subtitle, font.small, personal and c.accent or c.muted, 4)
	local content = label(row, text, font.body, c.text, 0)
	content.OnSizeChanged = function(_, _, height) row:SetTall(scale(23) + date:GetTall() + height) end
	return row
end

local function noteEditor(parent, submit, long)
	local field = ui.Entry(parent:Add("DTextEntry"))
	field:Dock(TOP)
	field:DockMargin(0, 0, 0, scale(6))
	field:SetTall(scale(long and 77 or 38))
	field:SetMultiline(long)
	field:SetUpdateOnType(true)
	field:SetPlaceholderText(long and "Личная запись" or "Строка листа и причина обращения")
	local footer = band(parent, 35, 10)
	local save = button(footer, long and "Записать в дневник" or "Отправить в ГИК", nil, true)
	save:Dock(RIGHT)
	save:SetWide(scale(192))
	local status = ui.Label(footer, "", font.body, c.muted)
	status:Dock(FILL)
	status:SetContentAlignment(4)
	local limit = long and city.config.archive.noteBytes or city.config.maxInput
	local function validate()
		local value = field:GetValue():Trim()
		local length = utf8.len(value) or 0
		local _, breaks = value:gsub("\n", "")
		local valid = #value <= limit and (not long or breaks < city.config.archive.noteLines)
		save:SetEnabled(valid and length >= (long and 3 or 8))
		status:SetText(not valid and "Сократите запись." or "")
		return value
	end
	field.OnValueChange = validate
	save.DoClick = function()
		if not save:IsEnabled() then return end
		local value = validate()
		save:SetEnabled(false)
		submit(value, save)
	end
	validate()
end

local function drawDiary(parent, data, send)
	local tabbar = band(parent, 34, 10)
	for _, entry in ipairs(filters) do
		local filter = entry[1]
		local tab = button(tabbar, entry[2], function() send("diaryOpen", filter .. " 1") end)
		tab:Dock(LEFT)
		tab:DockMargin(0, 0, scale(6), 0)
		tab:SetWide(scale(132))
		tab.wagtailActive = filter == data.filter
	end
	noteEditor(parent, function(value, control) send("diaryWrite", value, control) end, true)
	local paging = band(parent, 32, 7)
	local back = button(paging, "‹", function() send("diaryOpen", data.filter .. " " .. (data.page - 1)) end)
	back:Dock(LEFT)
	back:SetWide(scale(41))
	back:SetEnabled(data.page > 1)
	local forward = button(paging, "›", function() send("diaryOpen", data.filter .. " " .. (data.page + 1)) end)
	forward:Dock(RIGHT)
	forward:SetWide(scale(41))
	forward:SetEnabled(data.page < data.pages)
	local page = ui.Label(paging, string.format("Страница %d из %d", data.page, data.pages), font.small, c.muted)
	page:Dock(FILL)
	page:SetContentAlignment(5)
	if #data.items == 0 then label(parent, "Здесь пока нет записей.", font.body, c.muted) end
	for _, row in ipairs(data.items) do
		entryBox(parent, row.date .. (row.personal and "  ·  Личная запись" or "  ·  Служебная запись"), row.text, row.personal)
	end
end

local function ledgerLine(parent, title, value, total, index)
	local row = band(parent, total and 50 or 32, total and 12 or 1)
	row:DockPadding(scale(12), 0, scale(12), 0)
	row.Paint = function(_, w, h)
		ui.Box(w, h, total and c.selected or index % 2 == 0 and c.raised or c.panel)
		if total then ui.Rect(0, 1, scale(3), h - 2, c.accent) end
	end
	local amount = ui.Label(row, value, total and font.amount or font.strong, total and c.accent or c.text)
	amount:Dock(RIGHT)
	amount:SetAutoStretchVertical(false)
	amount:SetContentAlignment(6)
	amount:SetWide(scale(160))
	local name = ui.Label(row, title, total and font.strong or font.body, c.text)
	name:Dock(FILL)
	name:SetAutoStretchVertical(false)
	name:SetContentAlignment(4)
end

local function drawPayroll(parent, data, send)
	if #data.weeks > 0 then
		local weeks = ui.Combo(parent:Add("DComboBox"))
		weeks:Dock(TOP)
		weeks:DockMargin(0, 0, 0, scale(9))
		weeks:SetTall(scale(37))
		weeks:SetSortItems(false)
		weeks:SetValue(data.period and (data.period .. " · " .. data.status) or "Выберите расчётный период")
		for _, option in ipairs(data.weeks) do weeks:AddChoice(option[2], option[1]) end
		weeks.OnSelect = function(_, _, _, week) send("payrollOpen", week) end
	else
		label(parent, data.legacy or "Расчётный лист появится после первой закрытой смены.", font.body, c.muted)
	end
	if data.lines then
		label(parent, data.departments, font.small, c.muted, 8)
		for index, line in ipairs(data.lines) do ledgerLine(parent, line[1], line[2], false, index) end
		ledgerLine(parent, "После налогов", data.net, true, 0)
		if data.canPrint then
			local toolbar = band(parent, 36, 10)
			local print = button(toolbar, "Получить бумажную копию", function(self) send("payrollPrint", "", self) end)
			print:Dock(FILL)
		elseif data.printed then
			label(parent, "Бумажная копия за эту неделю выдана.", font.body, c.muted, 9)
		end
	end
	if data.payout then
		local payout = data.payout
		entryBox(parent, "Последняя выплата  ·  " .. payout.date,
			"К расчёту " .. payout.gross .. "  ·  В счёт долга " .. payout.debt .. "  ·  Зачислено " .. payout.paid, false)
	end
	if data.canDispute then
		label(parent, "Оспорить начисление", font.strong, c.accent, 6)
		noteEditor(parent, function(value, control) send("payrollDispute", value, control) end, false)
	end
end

function city.DrawArchive(parent, data, send)
	if data.view == "diary" then drawDiary(parent, data, send) else drawPayroll(parent, data, send) end
end
