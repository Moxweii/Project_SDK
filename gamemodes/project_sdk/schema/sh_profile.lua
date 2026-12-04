local fields = {
	{key = "height", label = "Рост, см", min = 130, max = 215, default = 175},
	{key = "weight", label = "Вес, кг", min = 35, max = 160, default = 72},
	{key = "age", label = "Возраст, лет", min = 18, max = 85, default = 30}
}

local function valid(value, field)
	return type(value) == "number" and value >= field.min and value <= field.max and value % 1 == 0
end

local function defaults()
	local result = {}
	for _, field in ipairs(fields) do result[field.key] = field.default end
	return result
end

function Schema:GetResidentProfile(character)
	local id = character:GetID()
	local result = {height = 165 + id % 28, weight = 59 + id % 27, age = 19 + id % 24}
	for _, field in ipairs(fields) do
		local value = tonumber(character:GetData(field.key))
		if valid(value, field) then result[field.key] = value end
	end
	return result
end

ix.lang.AddTable("russian", {sdkBiometrics = "Физические данные"})
ix.lang.AddTable("english", {sdkBiometrics = "Physical details"})

ix.char.RegisterVar("sdkBiometrics", {
	index = 10, bNoNetworking = true, bNotModifiable = true,
	OnValidate = function(_, value)
		if value == nil then return defaults() end
		if type(value) ~= "table" then return false, "Заполните физические данные." end
		local result = {}
		for _, field in ipairs(fields) do
			local number = value[field.key]
			if not valid(number, field) then
				return false, string.format("%s — целое число от %d до %d.", field.label, field.min, field.max)
			end
			result[field.key] = number
		end
		return result
	end,
	OnAdjust = function(_, _, payload, _, adjusted)
		adjusted.data = adjusted.data or {}
		for _, field in ipairs(fields) do adjusted.data[field.key] = payload.sdkBiometrics[field.key] end
	end,
	OnDisplay = function(_, container, payload)
		local row = container:Add("DPanel")
		row:SetPaintBackground(false)
		row:Dock(TOP)
		row:SetTall(70)
		local values = payload.sdkBiometrics or defaults()
		payload:Set("sdkBiometrics", values)
		row.sdkProfileInputs = {}
		local columns = {}
		for i, field in ipairs(fields) do
			local cell = row:Add("DPanel")
			cell:SetPaintBackground(false)
			columns[i] = cell
			local caption = cell:Add("DLabel")
			caption:Dock(TOP)
			caption:SetFont("ProjectSDKMenuLabel")
			caption:SetText(field.label)
			caption:SetTall(19)
			local input = cell:Add("DTextEntry")
			input:Dock(FILL)
			input:SetNumeric(true)
			input:SetUpdateOnType(true)
			input:SetValue(tostring(values[field.key] or ""))
			input:SetTooltip(string.format("%d–%d", field.min, field.max))
			row.sdkProfileInputs[i] = input
			function input:OnValueChange(text)
				values[field.key] = tonumber(text) or false
				payload:Set("sdkBiometrics", values)
			end
		end
		function row:PerformLayout(w, h)
			local gap = math.min(10, math.floor(w / 8))
			local size = math.max(1, math.floor((w - gap * 2) / 3))
			for i, cell in ipairs(columns) do
				cell:SetPos((i - 1) * (size + gap), 0)
				cell:SetSize(size, h - 4)
			end
		end
		return row
	end
})

if not CLIENT then return end

function Schema:CreateCharacterInfo(panel)
	panel.sdkBodyRow = panel:Add("ixListRow")
	panel.sdkBodyRow:SetList(panel.list)
	panel.sdkBodyRow:SetLabelText("Физические данные")
	panel.sdkBodyRow:Dock(TOP)
end

function Schema:UpdateCharacterInfo(panel, character)
	if not IsValid(panel.sdkBodyRow) then return end
	local profile = self:GetResidentProfile(character)
	panel.sdkBodyRow:SetText(string.format("%d см · %d кг · %d лет", profile.height, profile.weight, profile.age))
	panel.sdkBodyRow:SizeToContents()
end
