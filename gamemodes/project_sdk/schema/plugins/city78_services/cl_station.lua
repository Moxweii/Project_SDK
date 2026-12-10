local city, screen = ix.wagtailCity, ix.wagtailStation
local c, font = screen.color, screen.font
local page, editor, dismissed
local pageSize = 5
local special = {diaryOpen = "diary", payrollOpen = "payroll", airOpen = "air"}
local secondary = {diaryWrite = true, payrollPrint = true, payrollDispute = true, broadcast = true}
local quick = {
	civic = {"civicHousing", "rent", "civicTax", "permit", "civicPatrol"},
	desk = {"ticketTake", "civicGuideStep", "apply", "permit", "dossier"},
	clinic = {"ticketTake", "receive", "order", "ward"},
	work = {"shift", "wage", "task", "payrollOpen"},
	checkpoint = {"cross", "inspect", "permit"}, station = {"train", "buyTicket", "parcel", "lost"},
	council = {"task", "contract", "read", "publish"}
}

local function rect(x, y, w, h, color)
	surface.SetDrawColor(color)
	surface.DrawRect(x, y, w, h)
end

local function stopEditing()
	if IsValid(editor) then editor:Remove() end
	editor = nil
end

function city.CloseWorldScreen(quiet)
	stopEditing()
	if page then
		dismissed = page.data.id
		if not quiet then
			net.Start(city.closeScreen)
			net.WriteUInt(dismissed, 32)
			net.SendToServer()
		end
	end
	page = nil
end

function city.RevokeWorldScreen(id)
	if page and page.data.id == id then city.CloseWorldScreen(true) end
end

local function navigate(view)
	stopEditing()
	page.view, page.index = view, 1
end

local function send(action, value)
	if page.pending and RealTime() < page.pending then return end
	page.pending = RealTime() + 2.5
	city.SendAction(page.data.id, action, value or "")
end

local function entryText(title, width, face)
	return screen.Fit(title, width, face or font.body)
end

local function selection(entry)
	page.entry, page.choice, page.value = entry, nil, ""
	page.notice = nil
	if special[entry[1]] then
		navigate("special")
		send(entry[1])
	else
		navigate("action")
	end
end

local function typeText()
	if IsValid(editor) then return end
	local diary = page.entry[1] == "diaryWrite"
	local limit = diary and city.config.archive.noteBytes or city.config.maxInput
	editor = vgui.Create("DTextEntry")
	editor:SetSize(1, 1)
	editor:SetPos(-8, -8)
	editor:SetAlpha(0)
	editor:SetMultiline(diary)
	editor:SetUpdateOnType(true)
	editor:SetValue(page.value)
	editor:MakePopup()
	editor:SetMouseInputEnabled(false)
	editor:SetKeyboardInputEnabled(true)
	editor:RequestFocus()
	editor.OnValueChange = function(self, value)
		if #value > limit then
			self:SetValue(page.value)
			return
		end
		page.value = value
	end
	local onKey = editor.OnKeyCodeTyped
	editor.OnKeyCodeTyped = function(self, code)
		local enter = code == KEY_ENTER or code == KEY_PAD_ENTER
		local multiline = diary and (input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT))
		if code == KEY_ESCAPE or enter and not multiline then
			if code == KEY_ESCAPE then page.escapeHeld = true end
			stopEditing()
			return
		end
		if onKey then return onKey(self, code) end
	end
	-- Сохраняем обработчик редактирования стандартного поля, включая раскладку и вставку.
end

local function accept()
	local action, prompt = page.entry[1], page.entry[3]
	local options = page.options[action]
	local value = page.value:Trim()
	if options then
		if not page.choice then return end
		value = page.choice[1]
	elseif prompt and value == "" then return end
	send(action, value)
end

local function returning()
	if page.view == "choices" then navigate("action")
	elseif page.view == "read" then
		page.view, page.index = page.previousView, page.previousIndex
	elseif page.view == "special" or page.view == "action" then
		navigate(page.fromSpecial and "special" or "operations")
		page.fromSpecial = false
	elseif page.view == "operations" and page.data.screenOffice then
		city.CloseWorldScreen()
	else
		navigate("menu")
	end
end

local function inspect(text)
	page.previousView, page.previousIndex = page.view, page.index
	page.readLines = ix.util.WrapText(text, 526, font.body)
	navigate("read")
end

local function options(data)
	local result = data.choices or {}
	if data.stock then result.order = data.stock end
	if data.rumors then result.takeRumor = data.rumors end
	return result
end

function city.OpenWorldScreen(data)
	local client = LocalPlayer()
	local char = IsValid(client) and client:GetCharacter()
	if not char or dismissed == data.id then return end
	if not page or page.data.id ~= data.id then
		stopEditing()
		page = {view = data.screenOffice and "operations" or "menu", index = 1, character = char:GetID(),
			name = entryText(char:GetName(), 173), number = string.format("ЛИЧНОЕ ДЕЛО  №%05d", char:GetID())}
		if ix.option.Get("scavhudSounds", true) then surface.PlaySound("buttons/button9.wav") end
	end
	page.data, page.options = data, options(data)
	page.actions, page.pending = {}, nil
	page.expires = RealTime() + (data.screenTime or city.config.session)
	page.queueEnds = data.queue and data.queue.remaining and RealTime() + data.queue.remaining or nil
	for _, action in ipairs(data.actions or {}) do page.actions[action[1]] = action end
	if page.choice and page.entry and page.options[page.entry[1]] then
		local exists
		for _, option in ipairs(page.options[page.entry[1]]) do if option[1] == page.choice[1] then exists = true break end end
		if not exists then page.choice = nil end
	end
	page.notice = data.notice
	if page.view == "confirm" and data.notice then
		page.readLines = ix.util.WrapText(data.notice, 526, font.body)
		page.view = "answer"
	end
end

function city.HasScreenSession(entity)
	return page ~= nil and page.data.screen == entity and RealTime() < page.expires
end

function city.HasActiveWorldScreen()
	return page ~= nil and RealTime() < page.expires
end

local function button(draw, x, y, w, h, title, action, enabled)
	draw[#draw + 1] = {x = x, y = y, w = w, h = h, title = entryText(title, w - 19), action = action, enabled = enabled ~= false}
end

local function pager(draw, total, size)
	local last = math.max(1, math.ceil(total / size))
	page.index = math.Clamp(page.index, 1, last)
	button(draw, 405, 267, 42, 29, "‹", function() page.index = page.index - 1 end, page.index > 1)
	button(draw, 529, 267, 42, 29, "›", function() page.index = page.index + 1 end, page.index < last)
	screen.Text(string.format("%d / %d", page.index, last), 488, 281, c.muted, font.small, TEXT_ALIGN_CENTER)
	return (page.index - 1) * size
end

local function rows(draw, entries)
	local start = pager(draw, #entries, pageSize)
	if #entries == 0 then screen.Text("Записей пока нет.", 35, 101, c.muted) end
	for i = 1, pageSize do
		local row = entries[start + i]
		if not row then break end
		button(draw, 24, 69 + (i - 1) * 37, 552, 32, row[1], row[2])
	end
end

local function showNotice(now)
	local line = page.notice
	local role = c.news
	if IsValid(editor) then line, role = "Ввод текста · Ввод или выход завершит редактирование", c.accent
	elseif page.pending and now < page.pending then line = "Запрос отправлен…"
	elseif page.pending and not line then line = "Ответ не получен. Проверьте расстояние до терминала." end
	if line and page.view ~= "answer" then
		rect(24, 301, 552, 22, c.well)
		rect(24, 301, 2, 22, role)
		screen.Text(entryText(line, 532, font.small), 34, 312, role, font.small)
	end
end

local function record(draw, items)
	local queue = page.data.queue
	if queue then
		local text = queue.status or "Электронная очередь"
		if queue.id then text = text .. " · Талон №" .. queue.id .. " · Место " .. queue.position end
		if page.queueEnds then text = text .. " · осталось " .. math.max(0, math.ceil(page.queueEnds - RealTime())) .. " сек." end
		items[#items + 1] = {text, function() inspect(text) end}
	end
	if page.data.guide then
		local text = "Первый день · " .. page.data.guide.label
		items[#items + 1] = {text, function() inspect(text) end}
	end
	for _, lines in ipairs({page.data.stats or {}, page.data.lines or {}}) do
		for _, line in ipairs(lines) do items[#items + 1] = {line, function() inspect(line) end} end
	end
	rows(draw, items)
end

local function menu(draw)
	local data, y = page.data, 77
	for _, id in ipairs(quick[data.screenStation] or {}) do
		local entry = page.actions[id]
		if entry then
			button(draw, 24, y, 318, 37, entry[2], function()
				if id == "civicHousing" then navigate("housing")
				elseif id == "civicPatrol" then
					page.selection = {title = entry[2], action = id}
					navigate("confirm")
				else selection(entry) end
			end)
			y = y + 42
		end
	end
	rect(358, 77, 216, 92, c.well)
	rect(358, 77, 216, 1, c.edge)
	screen.Text(page.name, 374, 104)
	screen.Text(page.number, 374, 132, c.muted, font.small)
	if data.funds then button(draw, 365, 181, 211, 30, "Баланс и сборы", function() navigate("balance") end) end
	button(draw, 365, 216, 211, 32, "Все операции", function() navigate("operations") end)
	button(draw, 365, 258, 211, 32, "Завершить сеанс", city.CloseWorldScreen)
	if data.queue then
		local title = data.queue.id and ("Талон №" .. data.queue.id .. "   ·   Место " .. data.queue.position) or data.queue.status
		button(draw, 24, math.min(y + 2, 269), 318, 28, title, function() navigate("records") end)
	end
end

local function operations(draw)
	local items = {{"Сведения, очередь и записи", function() navigate("records") end}}
	for _, entry in ipairs(page.data.actions or {}) do
		if not secondary[entry[1]] then
			items[#items + 1] = {entry[2], function() selection(entry) end}
		end
	end
	rows(draw, items)
end

local function actionForm(draw, now)
	local entry = page.entry
	local available = page.actions[entry[1]] ~= nil
	local options, prompt = page.options[entry[1]], entry[3]
	local canSubmit = available
	if options then
		button(draw, 24, 135, 552, 43, page.choice and page.choice[2] or "Выберите вариант",
			function() navigate("choices") end, #options > 0)
		if #options == 0 then screen.Text("Сейчас нет доступных вариантов.", 32, 113, c.muted) end
		canSubmit = canSubmit and page.choice ~= nil
	elseif prompt then
		local lines = ix.util.WrapText(prompt, 538, font.small)
		for i, line in ipairs(lines) do screen.Text(line, 30, 78 + (i - 1) * 16, c.muted, font.small) end
		button(draw, 24, 135, 552, 50, "Ввести текст", typeText)
		local value = page.value:gsub("\n", " / ")
		screen.Text(entryText(value ~= "" and value or "Поле ввода пустое", 535), 33, 215,
			value ~= "" and c.text or c.muted)
		canSubmit = canSubmit and value:Trim() ~= "" and not IsValid(editor)
	else
		screen.Text("Подтвердите выбранную операцию.", 32, 112, c.muted)
	end
	if not available then screen.Text("Операция недоступна.", 32, 242, c.news) end
	button(draw, 397, 264, 177, 32, "Выполнить", accept, canSubmit and not (page.pending and now < page.pending))
end

local function choose(draw)
	local items = {}
	for _, option in ipairs(page.options[page.entry[1]] or {}) do
		items[#items + 1] = {option[2], function()
			page.choice = option
			navigate("action")
		end}
	end
	rows(draw, items)
end

local function specialPage(draw)
	local view = special[page.entry[1]]
	local archive = page.data.archive
	local air = page.data.air
	local items = {}
	local function line(text) items[#items + 1] = {text, function() inspect(text) end} end
	local function textAction(id, title, prompt)
		if page.actions[id] then items[#items + 1] = {title, function()
			page.specialEntry = page.entry
			page.fromSpecial = true
			selection({id, title, prompt})
		end} end
	end
	local function command(title, name, value)
		if page.actions[name] then items[#items + 1] = {title, function() send(name, value) end} end
	end

	if view == "diary" and archive and archive.view == "diary" then
		textAction("diaryWrite", "Добавить личную запись", "Введите запись. Переход на новую строку — сочетание клавиш верхнего регистра и ввода.")
		for _, filter in ipairs({{"all", "Все записи"}, {"service", "Служебные записи"}, {"personal", "Личные записи"}}) do
			if archive.filter ~= filter[1] then command(filter[2], "diaryOpen", filter[1] .. " 1") end
		end
		if archive.page > 1 then command("Предыдущая страница записей", "diaryOpen", archive.filter .. " " .. (archive.page - 1)) end
		if archive.page < archive.pages then command("Следующая страница записей", "diaryOpen", archive.filter .. " " .. (archive.page + 1)) end
		for _, row in ipairs(archive.items) do line(row.date .. " · " .. row.text) end
	elseif view == "payroll" and archive and archive.view == "payroll" then
		if archive.lines then
			line((archive.period or "") .. " · " .. (archive.status or ""))
			if archive.departments then line(archive.departments) end
			for _, row in ipairs(archive.lines) do line(row[1] .. " · " .. row[2]) end
			if archive.net then line("После налогов · " .. archive.net) end
		end
		if archive.payout then
			local p = archive.payout
			line("Выплата " .. p.date .. " · начислено " .. p.gross .. " · в счёт долга " .. p.debt .. " · зачислено " .. p.paid)
		end
		if archive.canPrint then command("Получить бумажную копию", "payrollPrint", "") end
		if archive.canDispute then textAction("payrollDispute", "Оспорить начисление", "Укажите строку листа и причину обращения.") end
		for _, week in ipairs(archive.weeks) do command(week[2], "payrollOpen", week[1]) end
		if #items == 0 then line(archive.legacy or "Расчётный лист появится после первой закрытой смены.") end
	elseif view == "air" and air then
		line(air.live and ("Сейчас в эфире · " .. air.live) or "Следующая передача · " .. air.upcoming)
		if air.replay then command("Прослушать последний выпуск", "broadcast", "") end
		command("Обновить эфир", "airOpen", "")
		for _, slot in ipairs(air.schedule) do line(slot[1] .. " · " .. slot[2]) end
		for _, row in ipairs(air.recent) do line(row.time .. " · " .. row.title .. " · " .. row.text) end
		line(air.cue)
	else
		command("Загрузить сведения", page.entry[1], "")
	end
	rows(draw, items)
end

local titles = {
	menu = "НАВИГАЦИЯ", operations = "ОПЕРАЦИИ", records = "СВЕДЕНИЯ УЧРЕЖДЕНИЯ",
	housing = "ЗАЯВКА НА ЖИЛЬЁ", confirm = "ПОДТВЕРЖДЕНИЕ", balance = "БАЛАНС И НАЧИСЛЕНИЯ",
	answer = "ОТВЕТ ДИСПЕТЧЕРСКОЙ", read = "ПРОСМОТР ЗАПИСИ", choices = "ВЫБОР"
}

local function paintWorld(entity, x, y, now)
	if not city.HasScreenSession(entity) then
		local id = entity:GetClass():match("^wagtail_city_(%w+)$")
		local def = city.config.stations[id]
		if def then screen.Idle(def.name, x, y, now) end
		return
	end
	local draw, view = {}, page.view
	local heading = view == "menu" and ("УЗЕЛ  /  " .. page.data.title) or titles[view]
	screen.Header(heading or page.entry and page.entry[2] or page.data.title, now, true)
	button(draw, 535, 16, 43, 25, "×", city.CloseWorldScreen)
	if view == "menu" then menu(draw)
	elseif view == "operations" then operations(draw)
	elseif view == "records" then record(draw, {})
	elseif view == "action" then actionForm(draw, now)
	elseif view == "choices" then choose(draw)
	elseif view == "special" then specialPage(draw)
	elseif view == "housing" then
		local entries = page.options.civicHousing or {}
		local tariff = ix.currency.Get(city.config.civic.tariffs.housing)
		screen.Text("ЖИЛФОНД · СБОР ЗА ПОДАЧУ  " .. tariff, 28, 87, c.muted, font.small)
		for i, option in ipairs(entries) do
			button(draw, 24, 108 + (i - 1) * 55, 552, 46, option[2], function()
				page.selection = {title = option[2], action = "civicHousing", value = option[1]}
				navigate("confirm")
			end)
		end
	elseif view == "confirm" then
		local choice = page.selection
		local fee = ix.currency.Get(city.config.civic.tariffs.housing)
		screen.Text(entryText(choice.title, 532, font.title), 300, 127, c.text, font.title, TEXT_ALIGN_CENTER)
		screen.Text(choice.value and "Сбор за подачу · " .. fee or "Запрос поступит дежурному МС.",
			300, 172, c.news, font.body, TEXT_ALIGN_CENTER)
		button(draw, 397, 264, 177, 32, "Подтвердить", function() send(choice.action, choice.value) end,
			not (page.pending and now < page.pending))
	elseif view == "balance" then
		screen.Text("НАЛИЧНЫЕ", 43, 102, c.muted, font.small)
		screen.Text(page.data.funds[1], 43, 135, c.text, font.hero)
		screen.Text("ГОРОДСКОЙ СЧЁТ", 310, 102, c.muted, font.small)
		screen.Text(page.data.funds[2], 310, 135, c.text, font.hero)
		for i, card in ipairs(page.data.cards or {}) do screen.Text(card[1] .. " · " .. card[2], 43, 179 + i * 19, c.news) end
	elseif view == "read" or view == "answer" then
		local start = pager(draw, #page.readLines, 8)
		for i = 1, 8 do
			local line = page.readLines[start + i]
			if line then screen.Text(line, 35, 80 + (i - 1) * 21, view == "answer" and c.news or c.text) end
		end
	end
	if view ~= "menu" then
		local caption = view == "operations" and page.data.screenOffice and "К экрану входа" or "Вернуться"
		button(draw, 24, 264, 151, 32, caption, function()
			if page.fromSpecial and page.view == "action" then
				page.entry = page.specialEntry
			end
			returning()
		end)
	end
	showNotice(now)
	screen.Footer(now)
	for _, item in ipairs(draw) do
		screen.Button(item, item.title, item.enabled and screen.Inside(x, y, item), item.enabled)
	end
	page.buttons = draw
end

function city.DrawScreen(entity)
	screen.Draw(entity, city.ScreenReach(entity), paintWorld)
end

function city.ScreenReach(entity)
	if ix.cityRegistry and ix.cityRegistry.IsEntity(entity) then return ix.cityRegistry.distance end
	return city.config.range
end

function PLUGIN:PlayerBindPress(client, bind, pressed)
	if bind ~= "+use" or not pressed or not page or not IsValid(page.data.screen) or IsValid(editor) then return end
	local entity = page.data.screen
	if not city.HasScreenSession(entity) then return end
	local x, y = screen.Aim(client, entity, city.ScreenReach(entity), true)
	for _, item in ipairs(page.buttons or {}) do
		if screen.Inside(x, y, item) then
			if item.enabled then
				if ix.option.Get("scavhudSounds", true) then surface.PlaySound("buttons/button14.wav") end
				item.action()
				if page then page.buttons = nil end
			end
			return true
		end
	end
end

hook.Add("Think", "WagtailScreenSession", function()
	if not page then return end
	local client, entity = LocalPlayer(), page.data.screen
	local char = IsValid(client) and client:GetCharacter()
	if not char or not client:Alive() or char:GetID() ~= page.character or not IsValid(entity)
		or RealTime() >= page.expires or client:GetPos():DistToSqr(entity:GetPos()) > city.ScreenReach(entity) ^ 2 then
		city.CloseWorldScreen()
		return
	end
	local escape = input.IsKeyDown(KEY_ESCAPE)
	if escape and not page.escapeHeld then
		if IsValid(editor) then stopEditing() else city.CloseWorldScreen() return end
	end
	page.escapeHeld = escape
end)
