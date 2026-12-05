local system = ix.wagtailSpawner
local window

local function caption(parent, label)
	local text = parent:Add("DLabel")
	text:Dock(TOP)
	text:DockMargin(0, 6, 0, 3)
	text:SetText(label)
	text:SetDark(true)
	return text
end

net.Receive(system.show, function()
	local marker, id, choice = net.ReadEntity(), net.ReadUInt(32), net.ReadString()
	local delay, enabled, note = net.ReadUInt(12), net.ReadBool(), net.ReadString()
	if not IsValid(marker) then return end
	if IsValid(window) then window:Remove() end
	window = vgui.Create("DFrame")
	window:SetTitle("Точка спавна предметов")
	window:SetSize(400, 276)
	window:DockPadding(12, 31, 12, 12)
	window:Center()
	window:MakePopup()

	caption(window, "Предмет или случайный набор")
	local items = window:Add("DComboBox")
	items:Dock(TOP)
	items:SetTall(28)
	for _, id in ipairs({"forest", "industry", "lab", "supplies"}) do
		items:AddChoice(system.presets[id].name, "@" .. id)
	end
	for key, item in SortedPairs(ix.item.list) do
		if not item.isBase then items:AddChoice((item.GetName and item:GetName() or item.name or key) .. " · " .. key, key) end
	end
	for index, value in ipairs(items.Data or {}) do
		if value == choice then items:ChooseOptionID(index) break end
	end
	items.OnSelect = function(_, _, _, value) choice = value end
	if choice == "" then items:SetValue("Выберите предмет или набор") end

	caption(window, "Секунд после подбора или удаления")
	local interval = window:Add("DNumberWang")
	interval:Dock(TOP)
	interval:SetTall(28)
	interval:SetMinMax(system.min, system.max)
	interval:SetDecimals(0)
	interval:SetValue(delay)
	local on = window:Add("DCheckBoxLabel")
	on:Dock(TOP)
	on:DockMargin(0, 9, 0, 0)
	on:SetDark(true)
	on:SetText("Включить точку")
	on:SetValue(enabled and 1 or 0)
	caption(window, note)
	local save = window:Add("DButton")
	save:Dock(BOTTOM)
	save:SetTall(34)
	save:SetText("Сохранить")
	save.DoClick = function()
		net.Start(system.edit)
		net.WriteUInt(id, 32)
		net.WriteString(choice)
		net.WriteUInt(math.Clamp(math.floor(interval:GetValue()), system.min, system.max), 12)
		net.WriteBool(on:GetChecked())
		net.SendToServer()
	end
end)

function PLUGIN:OnUnload()
	if IsValid(window) then window:Remove() end
end
