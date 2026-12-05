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
	local stock = footer:Add("DComboBox")
	stock:Dock(TOP)
	stock:SetTall(36)
	stock:DockMargin(0, 5, 0, 0)
	stock:SetVisible(false)
	for _, option in ipairs(data.stock or {}) do stock:AddChoice(option[2], option[1]) end
	submit:Dock(BOTTOM)
	submit:SetTall(35)
	submit:SetText("Выполнить")
	submit:SetEnabled(false)
	for _, entry in ipairs(data.actions or {}) do choice:AddChoice(entry[2], entry) end
	local selected, product
	stock.OnSelect = function(_, _, _, id)
		product = id
		submit:SetEnabled(true)
	end
	choice.OnSelect = function(_, _, _, entry)
		selected = entry
		product = nil
		local order = entry[1] == "order"
		input:SetVisible(not order)
		stock:SetVisible(order)
		stock:SetValue("Выберите товар")
		input:SetText("")
		input:SetEnabled(entry[3] ~= nil)
		input:SetPlaceholderText(entry[3] or "Достаточно нажать «Выполнить»")
		submit:SetEnabled(not order)
	end
	submit.DoClick = function()
		if selected then
			submit:SetEnabled(false)
			send(data.id, selected[1], product or input:GetValue():utf8sub(1, city.config.maxInput / 2))
			local button = submit
			timer.Simple(1, function() if IsValid(button) then button:SetEnabled(true) end end)
		end
	end
	caption(body, data.district .. " · " .. data.date, "ixMediumFont")
	if notice then caption(body, notice, "ixSmallFont") end
	local scroll = body:Add("DScrollPanel")
	scroll:Dock(FILL)
	for _, line in ipairs(data.stats or {}) do caption(scroll, line) end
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
end
