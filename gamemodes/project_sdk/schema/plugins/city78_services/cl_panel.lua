local city = ix.wagtailCity
local window

local function send(id, action, input)
	net.Start(city.action)
	net.WriteUInt(id, 32)
	if id ~= 0 then
		net.WriteString(action)
		net.WriteString(input or "")
	end
	net.SendToServer()
end

local function caption(parent, label, font)
	local row = parent:Add("DLabel")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 5)
	row:SetFont(font or "ixSmallFont")
	row:SetText(label)
	row:SetWrap(true)
	row:SetAutoStretchVertical(true)
	return row
end

local function show(data)
	if not IsValid(window) or window.session ~= data.id then
		if IsValid(window) then window:Remove() end
		window = vgui.Create("DFrame")
		window.session = data.id
		window:SetTitle(data.title)
		window:SetSize(math.min(770, ScrW() - 24), math.min(610, ScrH() - 24))
		window:Center()
		window:MakePopup()
		if derma.GetNamedSkin("scavhud") then window:SetSkin("scavhud") end
		window.body = window:Add("DPanel")
		window.body:Dock(FILL)
		window.body:DockPadding(12, 12, 12, 10)
		window.body.Paint = function() end
	end
	local body = window.body
	body:Clear()
	local notice = data.notice or data.event
	local footer = body:Add("DPanel")
	footer:Dock(BOTTOM)
	footer:DockMargin(0, 8, 0, 0)
	footer:SetTall(116)
	footer.Paint = function() end
	local choice, input, submit = footer:Add("DComboBox"), footer:Add("DTextEntry"), footer:Add("DButton")
	choice:Dock(TOP)
	choice:SetTall(31)
	choice:SetValue("Выберите действие")
	input:Dock(TOP)
	input:SetTall(36)
	input:DockMargin(0, 5, 0, 0)
	input:SetEnabled(false)
	input:SetPlaceholderText("Выберите действие из списка")
	local optionsBox = footer:Add("DComboBox")
	optionsBox:Dock(TOP)
	optionsBox:SetTall(36)
	optionsBox:DockMargin(0, 5, 0, 0)
	optionsBox:SetVisible(false)
	submit:Dock(BOTTOM)
	submit:SetTall(35)
	submit:SetText("Выполнить")
	submit:SetEnabled(false)
	for _, entry in ipairs(data.actions or {}) do choice:AddChoice(entry[2], entry) end
	local selected, selectedValue, useOptions, waiting
	local function updateSubmit()
		submit:SetEnabled(selected ~= nil and not waiting and (not useOptions or selectedValue ~= nil))
	end
	optionsBox.OnSelect = function(_, _, _, id)
		selectedValue = id
		updateSubmit()
	end
	choice.OnSelect = function(_, _, _, entry)
		selected = entry
		selectedValue = nil
		local order, rumor = entry[1] == "order", entry[1] == "takeRumor"
		local extra = data.choices and data.choices[entry[1]]
		useOptions = order or rumor or extra ~= nil
		input:SetVisible(not useOptions)
		optionsBox:SetVisible(useOptions)
		optionsBox:Clear()
		local options = extra or order and data.stock or rumor and data.rumors
		if useOptions then
			for _, row in ipairs(options or {}) do optionsBox:AddChoice(row[2], row[1]) end
			optionsBox:SetValue(options and #options > 0 and entry[3] or "Доступных вариантов нет")
			optionsBox:SetEnabled(options and #options > 0 or false)
		end
		input:SetText("")
		input:SetEnabled(entry[3] ~= nil)
		input:SetPlaceholderText(entry[3] or "Достаточно нажать «Выполнить»")
		updateSubmit()
	end
	submit.DoClick = function()
		if selected and not waiting and (not useOptions or selectedValue) then
			waiting = true
			updateSubmit()
			send(data.id, selected[1], selectedValue or input:GetValue():utf8sub(1, city.config.maxInput / 2))
			local button = submit
			timer.Simple(1, function()
				if not IsValid(button) then return end
				waiting = false
				updateSubmit()
			end)
		end
	end
	local title = data.civic and "ГОРОДСКАЯ КАССА И РЕГИСТРАТУРА" or data.district
	caption(body, title .. " · " .. data.date, "ixMediumFont")
	if notice then caption(body, notice, "ixSmallFont") end
	local scroll = body:Add("DScrollPanel")
	scroll:Dock(FILL)
	if not data.civic then
		for _, line in ipairs(data.stats or {}) do caption(scroll, line) end
	end
	for _, line in ipairs(data.lines or {}) do caption(scroll, line) end
end

net.Receive(city.snapshot, function() show(net.ReadTable()) end)

function PLUGIN:CreateMenuButtons(tabs)
	tabs["Городские службы"] = {Create = function(_, container)
		local open = container:Add("DButton")
		open:Dock(TOP)
		open:SetTall(40)
		open:SetText("Открыть городскую сводку и личное дело")
		open.DoClick = function() send(0) end
	end}
end

function PLUGIN:OnUnload()
	if IsValid(window) then window:Remove() end
	city.StopSiren()
end
