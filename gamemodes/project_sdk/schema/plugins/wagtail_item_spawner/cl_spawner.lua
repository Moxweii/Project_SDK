local system = ix.wagtailSpawner
local ui = ix.wagtailServiceUI
local c, font, scale = ui.color, ui.font, ui.Scale
local window

local function caption(parent, label)
	local text = ui.Label(parent, label, font.body, c.muted)
	text:Dock(TOP)
	text:DockMargin(0, scale(8), 0, scale(4))
	return text
end

net.Receive(system.show, function()
	local marker, id, choice = net.ReadEntity(), net.ReadUInt(32), net.ReadString()
	local delay, enabled, note = net.ReadUInt(12), net.ReadBool(), net.ReadString()
	if not IsValid(marker) then return end
	if IsValid(window) then window:Remove() end
	window = ui.Frame("Точка появления предметов", 550, 376)

	caption(window, "Предмет или случайный набор")
	local items = ui.Combo(window:Add("DComboBox"))
	items:Dock(TOP)
	items:SetTall(scale(39))
	for _, id in ipairs({"forest", "industry", "lab", "supplies"}) do
		items:AddChoice(system.presets[id].name, "@" .. id)
	end
	for key, item in SortedPairs(ix.item.list) do
		if not item.isBase then items:AddChoice((item.GetName and item:GetName() or item.name or key) .. " · " .. key, key) end
	end
	local selected = false
	for index, value in ipairs(items.Data or {}) do
		if value == choice then items:ChooseOptionID(index) selected = true break end
	end
	if not selected then items:SetValue("Выберите предмет или набор") end

	caption(window, "Секунд после подбора или удаления")
	local interval = ui.Entry(window:Add("DNumberWang"))
	interval:Dock(TOP)
	interval:SetTall(scale(39))
	interval:SetMinMax(system.min, system.max)
	interval:SetDecimals(0)
	interval:SetValue(delay)
	local on = window:Add("DCheckBoxLabel")
	on:Dock(TOP)
	on:DockMargin(0, scale(14), 0, scale(5))
	on:SetFont(font.body)
	on:SetTextColor(c.text)
	on:SetText("Включить точку")
	on:SetValue(enabled and 1 or 0)
	local status = caption(window, note ~= "" and note or enabled and "Точка активна." or "Точка приостановлена.")
	status:SetTextColor(note ~= "" and c.notice or c.muted)
	local save = ui.Button(window:Add("DButton"), "Сохранить настройки", "primary")
	save:Dock(BOTTOM)
	save:SetTall(scale(42))
	save:SetEnabled(selected)
	items.OnSelect = function(_, _, _, value)
		choice = value
		save:SetEnabled(true)
	end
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
