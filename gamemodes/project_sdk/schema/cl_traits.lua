local traits, ui = ix.wagtailTraits, ix.wagtailServiceUI
local c, font, scale = ui.color, ui.font, ui.Scale
local function tooltip(text)
	return table.concat(ix.util.WrapText(text, 300, "DermaDefault"), "\n")
end

local function control(parent, sign, hint, change)
	local button = ui.Button(parent:Add("DButton"), sign)
	button:SetContentAlignment(5)
	button:SetTextInset(0, 0)
	button:SetSize(scale(30), scale(28))
	button:SetTooltip(hint)
	button.DoClick = change
	return button
end

function traits.DrawCard(parent, values, onChange)
	local card = parent:Add("DPanel")
	card:Dock(TOP)
	card:DockMargin(0, 0, 0, scale(10))
	card:SetPaintBackground(false)
	local cells, free, status = {}, 0
	local function update()
		free = traits.budget
		for _, field in ipairs(traits.list) do free = free - values[field.key] end
		if IsValid(status) then
			status:SetText(free > 0 and ("СВОБОДНЫЕ ОЧКИ  ·  " .. free)
				or string.format("%d / %d  ·  Снимите очко с одной характеристики, чтобы добавить к другой", traits.budget, traits.budget))
			for _, cell in ipairs(cells) do
				local value = values[cell.key]
				cell.minus:SetEnabled(value > cell.minimum)
				cell.plus:SetEnabled(value < traits.max and free > 0)
			end
		end
	end

	if onChange then
		status = ui.Label(card, "", font.body, c.notice)
		status:SetWrap(true)
		status:SetAutoStretchVertical(false)
	end

	for i, field in ipairs(traits.list) do
		local cell = card:Add("DPanel")
		cells[i] = cell
		cell.key = field.key
		cell.minimum = field.min or traits.min
		local hint = tooltip(field.desc)
		cell:SetMouseInputEnabled(true)
		cell:SetTooltip(hint)
		function cell:Paint(w, h)
			local value = values[self.key]
			local accent = card.wagtailAccent or c.accent
			local hovered = self:IsHovered() or self.minus and (self.minus:IsHovered() or self.plus:IsHovered())
			ui.Box(w, h, hovered and c.hover or c.raised, hovered and accent or c.line)
			draw.SimpleText(field.name, font.strong, scale(10), scale(7), c.text)
			if self.note then draw.SimpleText(self.note, font.small, scale(10), scale(29), c.muted) end
			local display = self.training or value
			draw.SimpleText(display, font.strong, w - scale(onChange and 46 or 12), h - scale(15),
				accent, onChange and TEXT_ALIGN_CENTER or TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			local track = w - scale(onChange and 117 or self.training and 107 or 48)
			local filled = self.filled or value
			for segment = 1, traits.max do
				local x = math.floor(track * (segment - 1) / traits.max)
				local right = math.floor(track * segment / traits.max)
				ui.Rect(scale(10) + x, h - scale(18), math.max(1, right - x - 2), scale(5), segment <= filled and accent or c.line)
			end
		end
		if onChange then
			local function change(delta)
				local value = values[field.key] + delta
				if value < cell.minimum or value > traits.max or (delta > 0 and free <= 0) then return end
				values[field.key] = value
				onChange()
				update()
			end
			cell.minus = control(cell, "−", hint, function() change(-1) end)
			cell.plus = control(cell, "+", hint, function() change(1) end)
			function cell:PerformLayout(w, h)
				self.minus:SetPos(w - scale(88), h - scale(31))
				self.plus:SetPos(w - scale(34), h - scale(31))
			end
		end
	end

	function card:PerformLayout(w)
		local gap, height = scale(7), scale(onChange and 62 or 73)
		local cols = w >= scale(434) and 2 or 1
		local top = IsValid(status) and scale(w >= scale(410) and 37 or 56) or 0
		if IsValid(status) then status:SetSize(w, top - gap) end
		for i, cell in ipairs(cells) do
			local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
			local x = math.floor((w + gap) * col / cols)
			local right = math.floor((w + gap) * (col + 1) / cols) - gap
			cell:SetPos(x, top + row * (height + gap))
			cell:SetSize(math.max(1, right - x), height)
		end
		local tall = top + math.ceil(#cells / cols) * (height + gap) - gap
		if self:GetTall() ~= tall then self:SetTall(tall) end
	end
	if not onChange then
		function card:ShowCharacter(character)
			for _, cell in ipairs(cells) do
				values[cell.key] = traits.Get(character, cell.key)
				if cell.key == "strength" then
					cell.note = string.format("Подготовка %.1f", character:GetAttribute("str", 0))
				elseif cell.key == "agility" then
					cell.note = string.format("Бег %.1f · запас %.1f", character:GetAttribute("stm", 0), character:GetAttribute("end", 0))
				elseif cell.key == "medical" then
					local skill = character:GetAttribute("medical", 0)
					local maximum = ix.attributes.list.medical and ix.attributes.list.medical.maxValue or 100
					cell.training, cell.filled = string.format("%.1f / %d", skill, maximum), math.Round(skill / maximum * traits.max)
				end
			end
		end
	end
	update()
	return card
end

hook.Add("CanCreateCharacterInfo", "WagtailCharacterTraits", function(suppress)
	suppress.attributes = true
end)

hook.Add("CreateCharacterInfoCategory", "WagtailCharacterTraits", function(panel)
	local character = LocalPlayer():GetCharacter()
	if not character then return end
	local heading = ui.Label(panel, L("wagtailTraits"), font.strong, c.accent)
	heading:Dock(TOP)
	heading:DockMargin(0, 7, 0, 5)
	local values = {}
	panel.wagtailTraitsCard = traits.DrawCard(panel, values)
	panel.wagtailTraitsCard:ShowCharacter(character)
end)

hook.Add("UpdateCharacterInfoCategory", "WagtailCharacterTraits", function(panel, character)
	if IsValid(panel.wagtailTraitsCard) then panel.wagtailTraitsCard:ShowCharacter(character) end
end)
