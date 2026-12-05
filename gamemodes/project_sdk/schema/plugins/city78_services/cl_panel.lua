local city, ui = ix.wagtailCity, ix.wagtailServiceUI
local holo = ix.wagtailStation
local c, font, scale = {
	base = holo.color.base, panel = holo.color.well, raised = holo.color.raised,
	text = holo.color.text, muted = holo.color.muted, accent = holo.color.accent, notice = holo.color.news
}, ui.font, ui.Scale
local window, dismissed, projected
local sections = {
	{"Очередь", "ticketTake ticketStatus ticketCancel ticketExchange queue receive"},
	{"Платежи", "civicTax civicTaxPart civicDebt civicDebtPart civicReceipt bank withdraw sendMoney wage"},
	{"Жильё и документы", "civicHousing room rent civicCertificate permit"},
	{"Личный архив", "diaryOpen payrollOpen"},
	{"Приёмная", "apply appeal dossier civicGuide civicGuideStep resolve fine amnesty civicPatrol"},
	{"Снабжение", "order claim ration fuel deliver utill store retrieve buyVoucher voucherMeal trade"},
	{"Здоровье и быт", "wash dorm prescribe ward drawWater boil cook feast"},
	{"Смены и хозяйство", "shift task contract power repairpower priority waterStatus repairwater extinguish cleanup craft rentTool returnTool repairwear plant irrigate harvest"},
	{"Связь и маршруты", "airOpen clockRead officePost officeSend officeRead officeRoute officeSurvey read publish post paperLetter newspaper weatherReport lecture cross inspect train buyTicket parcel lost"},
	{"Вылазки", "takeRumor archiveRumor rumorClue search measure forage tracks fish ford weatherSigns caravan packGift packTrial"}
}
local actionSection = {}
for index, section in ipairs(sections) do
	for id in section[2]:gmatch("%S+") do actionSection[id] = index end
end
sections[#sections + 1] = {"Управление"}
local specialViews = {diaryOpen = "diary", payrollOpen = "payroll", airOpen = "air"}
local specialCommands = {diaryWrite = true, payrollPrint = true, payrollDispute = true, broadcast = true}

local function send(id, action, input)
	net.Start(city.action)
	net.WriteUInt(id, 32)
	if id ~= 0 then
		net.WriteString(action)
		net.WriteString(input or "")
	end
	net.SendToServer()
end

local function caption(parent, label, face, color, margin)
	local row = ui.Label(parent, label, face, color)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, scale(margin or 6))
	return row
end

local function notice(parent, value)
	local box = parent:Add("DPanel")
	box:Dock(TOP)
	box:DockMargin(0, 0, 0, scale(12))
	box:DockPadding(scale(12), scale(9), scale(12), scale(9))
	box:SizeToChildren(false, true)
	box:SetTall(scale(40))
	box.Paint = function(_, w, h)
		ui.Box(w, h, c.raised)
		ui.Rect(0, 0, 2, h, c.notice)
	end
	local row = caption(box, value, font.body, c.notice, 0)
	row.OnSizeChanged = function(_, _, height) box:SetTall(height + scale(18)) end
end

local function cards(parent, entries)
	local row = parent:Add("DPanel")
	row:SetTall(scale(71))
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, scale(12))
	row.Paint = nil
	local cells, gap = {}, scale(8)
	for index, entry in ipairs(entries) do
		local item = row:Add("DPanel")
		cells[index] = item
		item:DockPadding(scale(11), scale(9), scale(11), 0)
		item.Paint = function(_, w, h) ui.Box(w, h, c.panel) end
		caption(item, entry[1], font.body, c.muted, 4)
		caption(item, entry[2], font.amount, c.text, 0)
	end
	row.PerformLayout = function(_, w, h)
		for index, cell in ipairs(cells) do
			local left = math.floor((w + gap) * (index - 1) / #cells)
			local right = math.floor((w + gap) * index / #cells) - gap
			cell:SetPos(left, 0)
			cell:SetSize(right - left, h)
		end
	end
end

local function showQueue(parent, queue)
	local box = parent:Add("DPanel")
	box:Dock(TOP)
	box:SetTall(scale(58))
	box:DockMargin(0, 0, 0, scale(12))
	box:DockPadding(scale(12), scale(8), scale(12), 0)
	box.Paint = function(_, w, h) ui.Box(w, h, c.panel, queue.remaining and c.accent) end
	local title = queue.id and ("Талон №" .. queue.id .. "   ·   Место " .. queue.position)
		or string.format("Электронная очередь   ·   Ожидают: %d", queue.waiting)
	caption(box, title, font.strong, c.text, 3)
	local text = caption(box, queue.status, font.body, c.muted, 0)
	if queue.remaining then
		local deadline, last = RealTime() + queue.remaining, nil
		text.Think = function(self)
			local seconds = math.max(0, math.ceil(deadline - RealTime()))
			if seconds == last then return end
			last = seconds
			self:SetText(seconds > 0 and ("Вас вызывают · осталось " .. seconds .. " сек.")
				or "Время вызова истекло. Обновите талон.")
		end
	elseif queue.estimate then
		text:SetText(queue.status .. " · ориентир " .. math.max(1, math.ceil(queue.estimate / 60)) .. " мин.")
	end
end

local function actionForm(parent, data, entry)
	local form = parent:Add("DListLayout")
	form:Dock(TOP)
	local extra = data.choices and data.choices[entry[1]]
	local source = extra or entry[1] == "order" and data.stock or entry[1] == "takeRumor" and data.rumors
	local useOptions = entry[1] == "order" or entry[1] == "takeRumor" or extra ~= nil
	local label = caption(form, entry[2], font.strong, c.text, 8)
	local field, value, pending
	local submit = ui.Button(form:Add("DButton"), "Выполнить", "primary")
	submit:Dock(TOP)
	submit:SetTall(scale(39))
	submit:DockMargin(0, 0, 0, scale(15))
	label:SetZPos(0)
	submit:SetZPos(2)

	local function canSubmit()
		if pending then return false end
		if useOptions then return value ~= nil end
		return not field or field:GetValue():Trim() ~= ""
	end
	local function submitAction()
		if not canSubmit() then return end
		local answer = value or field and field:GetValue():Trim() or ""
		if #answer > city.config.maxInput then
			label:SetText("Сократите ввод. Лимит: " .. city.config.maxInput .. " байт.")
			return
		end
		pending = true
		submit:SetText("Запрос отправлен")
		submit:SetEnabled(false)
		send(data.id, entry[1], answer)
		timer.Simple(3, function()
			if not IsValid(submit) then return end
			pending = false
			submit:SetText("Повторить запрос")
			label:SetText("Ответ не получен. Если вы отошли от устройства, подойдите и нажмите E.")
			submit:SetEnabled(canSubmit())
		end)
	end

	if useOptions then
		field = ui.Combo(form:Add("DComboBox"))
		field:SetValue(source and #source > 0 and (entry[3] or "Выберите вариант") or "Доступных вариантов нет")
		for _, option in ipairs(source or {}) do field:AddChoice(option[2], option[1]) end
		field:SetEnabled(source and #source > 0 or false)
		field.OnSelect = function(_, _, _, id) value = id submit:SetEnabled(canSubmit()) end
	elseif entry[3] then
		label:SetText(entry[2] .. "\n" .. entry[3])
		field = ui.Entry(form:Add("DTextEntry"))
		field:SetPlaceholderText("Введите данные")
		field:SetUpdateOnType(true)
		field.OnValueChange = function() submit:SetEnabled(canSubmit()) end
		field.OnEnter = submitAction
	end
	if field then
		field:Dock(TOP)
		field:SetZPos(1)
		field:SetTall(scale(38))
		field:DockMargin(0, 0, 0, scale(8))
	end
	submit.DoClick = submitAction
	submit:SetEnabled(canSubmit())
end

local function show(data, initial)
	if dismissed == data.id then return end
	if not IsValid(window) or window.session ~= data.id then
		if IsValid(window) then window:Remove() end
		window = ui.Frame(data.title, 1020, 680, true)
		window.session = data.id
		window.terminal = data.terminal or data.screen
		window.active = initial
		window:DockPadding(scale(18), scale(60), scale(18), scale(43))
		function window:Paint(w, h)
			local now = RealTime()
			holo.SurfaceFrame(w, h)
			ui.Rect(scale(18), scale(48), w - scale(36), 1, holo.color.edge)
			draw.SimpleText(data.title, font.strong, scale(18), scale(25), c.accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local mode = ui.CityMode()
			if mode then
				draw.SimpleText(mode.label, font.small, w - scale(54), scale(25), mode.color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			end
			holo.Ticker(scale(18), h - scale(31), w - scale(36), scale(21), now)
		end
		window.OnClose = function() dismissed = data.id end
		window.body = window:Add("DPanel")
		window.body:Dock(FILL)
		window.body.Paint = nil
	end
	window.archivePending = 0
	local oldNav = window.nav
	local offset = IsValid(oldNav) and oldNav:GetVBar():GetScroll() or 0
	local body = window.body
	body:Clear()

	local page = body:Add("DPanel")
	page:Dock(FILL)
	page.Paint = nil
	local side = body:Add("DPanel")
	side:Dock(LEFT)
	side:SetWide(scale(262))
	side:DockMargin(0, 0, scale(14), 0)
	side:DockPadding(scale(10), scale(10), scale(10), scale(10))
	side.Paint = function(_, w, h) ui.Box(w, h, c.panel) end
	caption(side, "Доступные операции", font.strong, c.muted, 10)
	local nav = ui.Scroll(side:Add("DScrollPanel"))
	nav:Dock(FILL)
	window.nav = nav

	local detail = ui.Scroll(page:Add("DScrollPanel"))
	detail:Dock(FILL)
	local entries, buttons = {}, {}
	for _, entry in ipairs(data.actions or {}) do
		if not specialCommands[entry[1]] then
			local index = actionSection[entry[1]] or #sections
			if not entries[index] then entries[index] = {} end
			entries[index][#entries[index] + 1] = entry
		end
	end

	local function sendArchive(action, value, control)
		if RealTime() < window.archivePending then
			if IsValid(control) then control:SetEnabled(true) end
			return
		end
		window.archivePending = RealTime() + 1.6
		if IsValid(control) then
			control:SetEnabled(false)
			timer.Simple(2, function() if IsValid(control) then control:SetEnabled(true) end end)
		end
		send(data.id, action, value)
	end

	local function specialData(view)
		if view == "air" then return data.air end
		return data.archive
	end

	local function selectEntry(entry, retainNotice)
		detail:Clear()
		detail:GetVBar():SetScroll(0)
		window.active = entry and entry[1] or "overview"
		for id, button in pairs(buttons) do button.wagtailActive = id == window.active end
		caption(detail, data.district .. "  /  " .. data.date, font.small, c.muted, 3)
		local view = specialViews[window.active]
		if view then
			caption(detail, entry[2], font.title, c.text, 12)
			if retainNotice and data.notice then notice(detail, data.notice) end
			local section = specialData(view)
			if section and section.view == view then
				local drawSection = view == "air" and city.DrawAir or city.DrawArchive
				drawSection(detail, section, sendArchive)
			else
				local open = ui.Button(detail:Add("DButton"), "Загрузить страницу", "primary")
				open:Dock(TOP)
				open:SetTall(scale(40))
				open.DoClick = function() sendArchive(entry[1], "", open) end
			end
			return
		end
		caption(detail, data.civic and "Касса и регистрация" or "Сведения учреждения", font.title, c.text, 12)
		if data.cards then cards(detail, data.cards) end
		if data.queue then showQueue(detail, data.queue) end
		local message = retainNotice and data.notice or data.event
		if message then notice(detail, message) end
		if entry then actionForm(detail, data, entry) end
		if not entry and not data.civic then
			for _, line in ipairs(data.stats or {}) do caption(detail, line, font.body, c.muted) end
		end
		if #(data.lines or {}) > 0 then
			caption(detail, "Записи", font.strong, c.accent, 7)
			for index, line in ipairs(data.lines) do
				local record = caption(detail, line, font.body, c.text, 2)
				record:SetTextInset(scale(9), 0)
				record:SetTall(scale(26))
				record.Paint = function(_, w, h) ui.Rect(0, 0, w, h, index % 2 == 0 and c.raised or c.panel) end
			end
		end
	end

	local selected
	local function navButton(title, entry)
		local button = ui.Button(nav:Add("DButton"), title)
		button:Dock(TOP)
		button:DockMargin(0, 0, scale(3), scale(4))
		button:SetTall(scale(43))
		button:SetWrap(true)
		button:SetTooltip(title)
		buttons[entry and entry[1] or "overview"] = button
		button.DoClick = function()
			selectEntry(entry, false)
			local view = entry and specialViews[entry[1]]
			if view then
				local section = specialData(view)
				if not section or section.view ~= view then sendArchive(entry[1], "") end
			end
		end
		if entry and window.active == entry[1] then selected = entry end
	end
	navButton("Сводка")
	for index, section in ipairs(sections) do
		local group = entries[index]
		if group then
			local heading = caption(nav, section[1], font.small, c.accent, 5)
			heading:DockMargin(scale(5), scale(10), 0, scale(5))
			for _, entry in ipairs(group) do navButton(entry[2], entry) end
		end
	end
	selectEntry(selected, true)
	timer.Simple(0, function() if IsValid(nav) then nav:GetVBar():SetScroll(offset) end end)
end

local quickActions = {
	civic = {"civicHousing", "rent", "civicTax", "permit", "civicPatrol"},
	desk = {"ticketTake", "apply", "permit", "dossier"},
	clinic = {"ticketTake", "receive", "order", "ward"},
	work = {"shift", "wage", "task", "payrollOpen"},
	checkpoint = {"cross", "inspect", "permit"},
	station = {"train", "buyTicket", "parcel", "lost"},
	council = {"task", "contract", "read", "publish"}
}

local returnButton = {x = 24, y = 266, w = 151, h = 33, title = "Вернуться", view = "menu"}
local approveButton = {x = 397, y = 266, w = 178, h = 33, title = "Подтвердить", submit = true}

local function project(data)
	local user = LocalPlayer()
	local char = IsValid(user) and user:GetCharacter()
	if not char then return end
	local previous = projected and projected.data.id == data.id and projected
	local access = {}
	for _, entry in ipairs(data.actions or {}) do access[entry[1]] = entry[2] end
	local id = data.screen:GetClass():match("^wagtail_city_(%w+)$")
	local buttons = {}
	for _, action in ipairs(quickActions[id] or {}) do
		local title = access[action]
		if title then
			buttons[#buttons + 1] = {x = 24, y = 81 + #buttons * 47, w = 318, h = 39,
				title = holo.Fit(title, 294, holo.font.body), action = action,
				view = action == "civicHousing" and "housing" or action == "civicPatrol" and "confirm" or nil}
		end
	end
	if data.funds then
		buttons[#buttons + 1] = {x = 365, y = 181, w = 211, h = 30, title = "Баланс и сборы", view = "balance"}
	end
	buttons[#buttons + 1] = {x = 365, y = 216, w = 211, h = 32, title = "Открыть все операции"}
	buttons[#buttons + 1] = {x = 365, y = 258, w = 211, h = 32, title = "Завершить сеанс", exit = true}
	local homes = {}
	for index, option in ipairs(data.choices and data.choices.civicHousing or {}) do
		local name, details = option[2]:match("^(.-) · (.+)$")
		homes[index] = {x = 24, y = 108 + (index - 1) * 55, w = 552, h = 46, view = "confirm",
			title = name or option[2], details = details and holo.Fit(details, 222, holo.font.body),
			action = "civicHousing", value = option[1]}
	end
	local notice = data.notice and ix.util.WrapText(data.notice, 480, holo.font.body)
	projected = {data = data, character = char:GetID(), name = holo.Fit(char:GetName(), 182, holo.font.body),
		card = string.format("КАРТОЧКА  #%05d", char:GetID()),
		buttons = buttons, homes = homes, view = notice and "notice" or "menu", notice = notice,
		expires = RealTime() + city.config.session}
	if data.funds then
		local tariff = ix.currency.Get(city.config.civic.tariffs.housing)
		projected.tariff, projected.confirmFee = tariff, "Сбор за подачу · " .. tariff
		local cards = data.cards
		projected.dues = cards and (cards[1][1] .. " · " .. cards[1][2] .. "     " .. cards[2][1] .. " · " .. cards[2][2]) or ""
	end
	if previous then return end
	if ix.option.Get("scavhudSounds", true) then surface.PlaySound("buttons/button9.wav") end
end

local function projectedFor(entity)
	if projected and projected.data.screen == entity and RealTime() < projected.expires then return projected end
end

function city.IsScreenCovered(entity)
	return IsValid(window) and window:IsVisible() and window.terminal == entity
end

local function paintWorld(entity, x, y, now)
	local id = entity:GetClass():match("^wagtail_city_(%w+)$")
	local def = city.config.stations[id]
	if not def then return end
	local page = projectedFor(entity)
	if not page then
		holo.Idle(def.name, x, y, now)
		return
	end
	if page.view == "menu" then
		holo.Header("НАВИГАЦИЯ  /  " .. def.name, now)
		ui.Rect(365, 81, 211, page.data.funds and 95 or 121, c.panel)
		ui.Rect(365, 81, 211, 1, c.accent)
		holo.Text("СЕАНС ЖИТЕЛЯ", 378, 104, c.accent, holo.font.small)
		holo.Text(page.name, 378, 132, c.text, holo.font.body)
		holo.Text(page.card, 378, 155, c.muted, holo.font.small)
		for _, item in ipairs(page.buttons) do holo.Button(item, item.title, holo.Inside(x, y, item)) end
	else
		local view = page.view
		if view == "housing" then
			holo.Header("ЗАЯВКА НА ЖИЛЬЁ", now)
			holo.Text("ЖИЛФОНД", 37, 87, c.muted, holo.font.small)
			holo.Text("ПОДАЧА", 244, 87, c.muted, holo.font.small)
			holo.Text("ТРЕБОВАНИЯ", 337, 87, c.muted, holo.font.small)
			for _, row in ipairs(page.homes) do
				local hover = holo.Inside(x, y, row)
				local ink = c.text
				ui.Rect(row.x, row.y, row.w, row.h, hover and holo.color.hover or c.raised)
				ui.Rect(row.x, row.y, 3, row.h, c.accent)
				holo.Text(row.title, 37, row.y + 23, ink)
				holo.Text(page.tariff, 244, row.y + 23, ink)
				holo.Text(row.details or "", 337, row.y + 23, ink)
			end
		elseif view == "confirm" then
			holo.Header("ПОДТВЕРЖДЕНИЕ", now)
			holo.Text(page.selection.title, 300, 127, c.text, holo.font.hero, TEXT_ALIGN_CENTER)
			holo.Text(page.selection.value and page.confirmFee or "Заявка поступит дежурному МС.",
				300, 176, c.notice, holo.font.body, TEXT_ALIGN_CENTER)
			local submitting = page.pending and now < page.pending
			holo.Button(approveButton, submitting and "Запрос отправлен…" or approveButton.title,
				not submitting and holo.Inside(x, y, approveButton))
		elseif view == "balance" then
			holo.Header("БАЛАНС И НАЧИСЛЕНИЯ", now)
			holo.Text("НАЛИЧНЫЕ", 43, 101, c.muted, holo.font.small)
			holo.Text(page.data.funds[1], 43, 138, c.text, holo.font.hero)
			holo.Text("ГОРОДСКОЙ СЧЁТ", 310, 101, c.muted, holo.font.small)
			holo.Text(page.data.funds[2], 310, 138, c.text, holo.font.hero)
			holo.Text(page.dues, 43, 202, c.notice, holo.font.body)
		elseif view == "notice" then
			holo.Header("ОТВЕТ ДИСПЕТЧЕРСКОЙ", now)
			ui.Rect(24, 91, 552, 140, c.raised)
			for i, line in ipairs(page.notice) do
				holo.Text(line, 39, 101 + i * 22, c.notice, holo.font.body)
			end
		end
		holo.Button(returnButton, returnButton.title, holo.Inside(x, y, returnButton))
	end
	holo.Footer(now)
end

function city.DrawScreen(entity)
	holo.Draw(entity, city.config.range, paintWorld)
end

net.Receive(city.snapshot, function()
	local data = net.ReadTable()
	if dismissed == data.id then return end
	if IsValid(data.screen) and (not IsValid(window) or window.session ~= data.id) then
		project(data)
		return
	end
	show(data)
end)

function PLUGIN:PlayerBindPress(client, bind, pressed)
	if bind ~= "+use" or not pressed or not projected or not IsValid(projected.data.screen) then return end
	local page = projectedFor(projected.data.screen)
	if not page then return end
	local x, y = holo.Aim(client, page.data.screen, city.config.range, true)
	local items = page.view == "menu" and page.buttons or page.view == "housing" and page.homes or {}
	local function choose(item)
		if ix.option.Get("scavhudSounds", true) then surface.PlaySound("buttons/button14.wav") end
		if item.view then
			page.view = item.view
			if item.view == "confirm" then page.selection = item end
		else
			projected = nil
			if not item.exit then show(page.data, item.action) end
		end
		return true
	end
	if page.view ~= "menu" and holo.Inside(x, y, returnButton) then return choose(returnButton) end
	if page.view == "confirm" and holo.Inside(x, y, approveButton) then
		if not page.pending or RealTime() >= page.pending then
			page.pending = RealTime() + 2.5
			send(page.data.id, page.selection.action, page.selection.value)
		end
		return true
	end
	for _, item in ipairs(items) do
		if holo.Inside(x, y, item) then
			return choose(item)
		end
	end
end

hook.Add("Think", "WagtailScreenSession", function()
	if not projected then return end
	local client, entity = LocalPlayer(), projected.data.screen
	local char = IsValid(client) and client:GetCharacter()
	if not char or not client:Alive() or char:GetID() ~= projected.character or not IsValid(entity)
		or RealTime() >= projected.expires or client:GetPos():DistToSqr(entity:GetPos()) > city.config.range ^ 2
		or input.IsKeyDown(KEY_ESCAPE) then projected = nil end
end)

function PLUGIN:CreateMenuButtons(tabs)
	tabs["Городские службы"] = {Create = function(_, container)
		local open = ui.Button(container:Add("DButton"), "Открыть городскую сводку и личное дело", "primary")
		open:Dock(TOP)
		open:SetTall(scale(42))
		open.DoClick = function() send(0) end
	end}
end

function PLUGIN:OnUnload()
	hook.Remove("Think", "WagtailScreenSession")
	if IsValid(window) then window:Remove() end
	city.StopSiren()
end
