-- Helix загружает библиотеки схемы перед клиентскими файлами плагинов.
local inventory = ix.wagtailInventoryTheme
local steel = inventory.colors
local ui = {
	color = {
		base = inventory.matte, panel = steel.nav, raised = steel.tile,
		field = Color(18, 22, 24), line = steel.slotEdge, accent = steel.green,
		selected = steel.navSelected, hover = steel.navHover, text = steel.light,
		muted = steel.muted, off = steel.steel, notice = steel.copper,
		paper = Color(255, 255, 255, 50)
	},
	font = {title = "WagtailServiceTitle", body = "WagtailServiceBody", strong = "WagtailServiceStrong",
		small = "WagtailServiceSmall", amount = "WagtailServiceAmount"}
}
ix.wagtailServiceUI = ui
local c, font = ui.color, ui.font
local glass = Material("project_sdk/ui/vignette.png", "smooth")
local mono = file.Exists("resource/fonts/IBMPlexMono-Medium.ttf", "GAME") and "IBM Plex Mono Medium" or "Lucida Console"
local cityModes = {
	{color = Color(188, 195, 199), label = "ПЕРЕБОЙ СЕТИ", pattern = "reserve"},
	{color = Color(241, 150, 143), label = "КРАСНАЯ ТРЕВОГА", pattern = "alert"},
	{color = Color(163, 205, 230), label = "СНЕЖНОЕ ПРЕДУПРЕЖДЕНИЕ", pattern = "snow"},
	{color = Color(219, 201, 140), label = "ПРАЗДНИЧНЫЙ ЭФИР", pattern = "holiday"}
}

function ui.CityMode()
	return GetGlobalInt and cityModes[GetGlobalInt("wagtailCityVisual", 0)]
end

function ui.Scale(value)
	return math.Round(value * math.Clamp(ScrH() / 1080, 0.83, 1.33))
end

local function makeFonts()
	surface.CreateFont(font.title, {font = "Roboto", size = ui.Scale(31), weight = 700, extended = true})
	surface.CreateFont(font.body, {font = "Roboto", size = ui.Scale(17), weight = 450, extended = true})
	surface.CreateFont(font.strong, {font = "Roboto", size = ui.Scale(18), weight = 700, extended = true})
	surface.CreateFont(font.small, {font = mono, size = ui.Scale(14), weight = 500, extended = true})
	surface.CreateFont(font.amount, {font = mono, size = ui.Scale(24), weight = 500, extended = true})
end
makeFonts()
hook.Add("OnScreenSizeChanged", "WagtailServiceFonts", makeFonts)

function ui.Rect(x, y, w, h, color)
	surface.SetDrawColor(color)
	surface.DrawRect(x, y, w, h)
end

function ui.Box(w, h, color, outline)
	ui.Rect(0, 0, w, h, color)
	surface.SetDrawColor(outline or c.line)
	surface.DrawOutlinedRect(0, 0, w, h)
end

function ui.CityMotif(mode, x, y, size)
	surface.SetDrawColor(mode.color)
	local s = size / 2
	if mode.pattern == "snow" then
		surface.DrawLine(x - s, y, x + s, y)
		surface.DrawLine(x - s * 0.55, y - s, x + s * 0.55, y + s)
		surface.DrawLine(x - s * 0.55, y + s, x + s * 0.55, y - s)
	elseif mode.pattern == "holiday" then
		for i = 1, 3 do
			local base = y + s * (i * 0.55 - 0.85)
			surface.DrawLine(x, base - s * 0.69, x - s * i / 3, base)
			surface.DrawLine(x, base - s * 0.69, x + s * i / 3, base)
			surface.DrawLine(x - s * i / 3, base, x + s * i / 3, base)
		end
		surface.DrawLine(x, y + s * 0.8, x, y + s)
	elseif mode.pattern == "alert" then
		surface.DrawLine(x, y - s, x + s, y + s)
		surface.DrawLine(x, y - s, x - s, y + s)
		surface.DrawLine(x - s, y + s, x + s, y + s)
		surface.DrawLine(x, y - s * 0.2, x, y + s * 0.34)
		surface.DrawRect(x, y + s * 0.54, 1, 2)
	else
		surface.DrawOutlinedRect(x - s, y - s * 0.59, size, size * 0.65)
		surface.DrawLine(x - s * 0.56, y + s * 0.72, x + s * 0.56, y - s * 0.72)
	end
end

function ui.Label(parent, value, face, color)
	local label = parent:Add("DLabel")
	label:SetFont(face or font.body)
	label:SetTextColor(color or c.text)
	label:SetText(value)
	label:SetWrap(true)
	label:SetAutoStretchVertical(true)
	return label
end

function ui.Button(button, label, variant)
	button:SetFont(font.strong)
	button:SetText(label)
	button:SetTextInset(ui.Scale(12), 0)
	button:SetContentAlignment(4)
	button.UpdateColours = function(self)
		self:SetTextColor(not self:IsEnabled() and c.off or variant == "primary" and c.base or c.text)
	end
	button.Paint = function(self, w, h)
		local active, hover = self.wagtailActive, self:IsHovered() or self:HasFocus()
		if variant == "primary" and self:IsEnabled() then
			ui.Box(w, h, hover and c.text or c.accent, c.accent)
		else
			ui.Box(w, h, active and c.selected or hover and c.hover or c.raised, active and c.accent or c.line)
			if active then ui.Rect(0, 0, ui.Scale(3), h, c.accent) end
		end
		self:UpdateColours()
	end
	button:UpdateColours()
	return button
end

function ui.Entry(entry)
	entry:SetFont(font.body)
	entry:SetTextColor(c.text)
	entry.Paint = function(self, w, h)
		ui.Box(w, h, c.field, self:HasFocus() and c.accent or c.line)
		local placeholder = self:GetPlaceholderText()
		if placeholder and self:GetText() == "" and not self:HasFocus() then
			draw.SimpleText(placeholder, font.body, ui.Scale(5), h / 2, c.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		self:DrawTextEntryText(c.text, c.selected, c.accent)
		return false
	end
	return entry
end

function ui.Combo(combo)
	ui.Button(combo, "", "field")
	if IsValid(combo.DropButton) then
		combo.DropButton.Paint = function(_, w, h)
			local x, y = math.floor(w / 2), math.floor(h / 2)
			surface.SetDrawColor(c.accent)
			surface.DrawLine(x - 4, y - 2, x, y + 2)
			surface.DrawLine(x, y + 2, x + 4, y - 2)
		end
	end
	combo.OnMenuOpened = function(_, menu)
		menu.Paint = function(_, w, h) ui.Box(w, h, c.panel) end
		for _, option in ipairs(menu:GetCanvas():GetChildren()) do
			if option.GetIsCheckable then
				option:SetFont(font.body)
				option:SetTextColor(c.text)
				option:SetTextInset(ui.Scale(10), 0)
				option.Paint = function(self, w, h)
					ui.Rect(0, 0, w, h, self:IsHovered() and c.hover or c.panel)
					return false
				end
			end
		end
	end
	return combo
end

function ui.Scroll(scroll)
	local bar = scroll:GetVBar()
	bar:SetWide(ui.Scale(7))
	bar.Paint = function(_, w, h) ui.Rect(0, 0, w, h, c.field) end
	if IsValid(bar.btnUp) then bar.btnUp:SetVisible(false) end
	if IsValid(bar.btnDown) then bar.btnDown:SetVisible(false) end
	if IsValid(bar.btnGrip) then
		bar.btnGrip.Paint = function(_, w, h) ui.Rect(1, 0, w - 2, h, c.line) end
	end
	return scroll
end

function ui.Frame(title, width, height, cityWindow)
	local frame = vgui.Create("DFrame")
	frame:SetTitle("")
	frame:ShowCloseButton(false)
	frame:SetSize(math.min(ui.Scale(width), ScrW() - 24), math.min(ui.Scale(height), ScrH() - 24))
	frame:Center()
	frame:DockPadding(ui.Scale(18), ui.Scale(62), ui.Scale(18), ui.Scale(18))
	frame.Paint = function(_, w, h)
		ui.Box(w, h, c.base)
		surface.SetMaterial(glass)
		surface.SetDrawColor(c.paper)
		surface.DrawTexturedRect(1, 1, w - 2, h - 2)
		ui.Rect(1, 1, w - 2, ui.Scale(48), c.panel)
		local mode = cityWindow and ui.CityMode()
		ui.Rect(1, 1, ui.Scale(76), 2, mode and mode.color or c.accent)
		ui.Rect(1, ui.Scale(49), w - 2, 1, mode and mode.color or c.line)
		draw.SimpleText(title, font.strong, ui.Scale(18), ui.Scale(25), c.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if mode then
			ui.CityMotif(mode, w - ui.Scale(60), ui.Scale(25), ui.Scale(16))
			draw.SimpleText(mode.label, font.small, w - ui.Scale(76), ui.Scale(25), mode.color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
	local close = ui.Button(frame:Add("DButton"), "×")
	close:SetTextInset(0, 0)
	close:SetSize(ui.Scale(33), ui.Scale(30))
	close:SetPos(frame:GetWide() - ui.Scale(42), ui.Scale(10))
	close:SetContentAlignment(5)
	close:SetTooltip("Закрыть")
	close.DoClick = function() frame:Close() end
	frame:MakePopup()
	return frame
end
