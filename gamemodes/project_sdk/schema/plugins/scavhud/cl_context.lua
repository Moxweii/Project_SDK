local med = PLUGIN.medical
local theme = med.theme
local colors, fonts, ui = theme.colors, theme.fonts, theme.context
local window

local function label(parent, text)
	local control = parent:Add("DLabel")
	control:SetText(text)
	control:SetFont(fonts.uiSmall)
	control:SetTextColor(colors.muted)
	control:SetTall(ui.label)
	control:Dock(TOP)
	return control
end

local function section(parent, key, icon)
	local box = parent:Add("DPanel")
	box:Dock(TOP)
	box:DockMargin(0, 0, 0, ui.gap)
	box:DockPadding(ui.gap, ui.header, ui.gap, ui.gap)
	box:SetTall(ui.header + ui.gap)
	local title = L(key)
	function box:Paint(w, h)
		theme.DrawPanel(0, 0, w, h, title)
		theme.DrawIcon(icon, w - ui.inset, ui.header / 2, colors.main)
	end
	return box
end

local function addRow(parent, name)
	local row = parent:Add("DButton")
	row:SetText("")
	row:SetTall(ui.row)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, theme.frame.line)
	row.caption = L(name)
	parent:SetTall(parent:GetTall() + ui.row + theme.frame.line)
	function row:Paint(w, h)
		local enabled = self:IsEnabled()
		surface.SetDrawColor(enabled and self:IsHovered() and colors.navHover or colors.nav)
		surface.DrawRect(0, 0, w, h)
		draw.SimpleText(self.caption, fonts.ui, ui.sliderPadding, h / 2,
			enabled and colors.light or colors.off, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		return true
	end
	return row
end

local function toggle(parent, key, value, set, allowed)
	local row = addRow(parent, key)
	local caption = row.caption
	local checked, unchecked = "[X] " .. caption, "[ ] " .. caption
	function row:Think()
		local reason = allowed and allowed()
		self:SetEnabled(not reason)
		self.caption = value() and checked or unchecked
		self:SetTooltip(reason or caption)
	end
	row.DoClick = function() set(not value()) end
	return row
end

local function option(parent, key, setting, default, allowed)
	return toggle(parent, key, function() return ix.option.Get(setting, default) end,
		function(value) ix.option.Set(setting, value) end, allowed)
end

local function slider(parent, key, setting, default, minimum, maximum, step, allowed)
	local row = addRow(parent, key)
	local caption = row.caption
	local paint = row.Paint
	local value, held
	local function set(fraction)
		local nextValue = math.Round((minimum + math.Clamp(fraction, 0, 1) * (maximum - minimum)) / step) * step
		nextValue = math.Clamp(nextValue, minimum, maximum)
		if nextValue ~= value then ix.option.Set(setting, nextValue) end
	end
	function row:Think()
		local reason = allowed and allowed()
		self:SetEnabled(not reason)
		self:SetTooltip(reason or caption)
		local newValue = ix.option.Get(setting, default)
		if newValue ~= value then
			value = newValue
			self.caption = string.format("%s   %g", caption, value)
		end
		if held and not reason then
			local x = self:LocalCursorPos()
			local w = self:GetWide()
			set((x - w * 0.53) / (w * 0.47 - ui.sliderPadding))
		end
	end
	function row:OnMousePressed(code)
		if code ~= MOUSE_LEFT or not self:IsEnabled() then return end
		held = true
		self:MouseCapture(true)
	end
	function row:OnMouseReleased(code)
		if code ~= MOUSE_LEFT then return end
		held = false
		self:MouseCapture(false)
	end
	function row:OnKeyCodePressed(code)
		if not self:IsEnabled() or value == nil then return end
		if code == KEY_LEFT or code == KEY_RIGHT then
			set((value - minimum + (code == KEY_LEFT and -step or step)) / (maximum - minimum))
		end
	end
	function row:Paint(w, h)
		paint(self, w, h)
		local x = w * 0.53
		theme.DrawSegBar(x, (h - ui.slider) / 2, w - x - ui.sliderPadding, ui.slider,
			((value or default) - minimum) / (maximum - minimum), self:IsEnabled() and colors.main or colors.off)
		return true
	end
end

local function camera(parent)
	local panel = section(parent, "scavContextCamera", "camera")
	local reason = label(panel, "")
	panel:SetTall(panel:GetTall() + ui.label)
	local function permission()
		if not ix.config.Get("thirdperson", false) then return L("scavContextCameraLocked") end
		if IsValid(LocalPlayer():GetVehicle()) then return L("scavContextVehicle") end
	end
	function reason:Think() self:SetText(permission() or L("scavContextCameraHint")) end
	option(panel, "scavContextThirdPerson", "thirdpersonEnabled", false, permission)
	slider(panel, "scavContextDistance", "thirdpersonDistance", ui.distanceDefault, 0, ui.distanceMax, 1, permission)
	slider(panel, "scavContextShoulder", "thirdpersonHorizontal", 0, -ui.shoulderMax, ui.shoulderMax, 1, permission)
end

local function money(parent, character)
	local panel = section(parent, "scavContextMoney", "cash")
	local entry = panel:Add("DTextEntry")
	entry:SetTall(ui.row)
	entry:Dock(TOP)
	entry:SetNumeric(true)
	entry:SetFont(fonts.ui)
	entry:SetPlaceholderText(L("scavContextAmount"))
	local hint = label(panel, "")
	panel:SetTall(panel:GetTall() + ui.row + ui.label)
	local drop = addRow(panel, "scavContextDrop")
	local function amount()
		local value = tonumber(entry:GetValue())
		local client = LocalPlayer()
		if not client:Alive() or client:IsRestricted() then return nil, "scavContextHands" end
		if not value or value < ix.config.Get("minMoneyDropAmount", 1) or value % 1 ~= 0 then return nil, "scavContextAmount" end
		if value > character:GetMoney() then return nil, "scavContextFunds" end
		return value
	end
	function drop:Think()
		local value, problem = amount()
		self:SetEnabled(value ~= nil)
		hint:SetText(problem and L(problem) or ix.currency.Get(character:GetMoney()))
	end
	function drop:DoClick()
		local value = amount()
		if not value then return end
		local function confirm()
			if IsValid(window) and LocalPlayer():GetCharacter() == character and amount() == value then
				ix.command.Send("DropMoney", tostring(value))
				entry:SetValue("")
			end
		end
		if value >= ui.confirmCash then
			local dialog = Derma_Query(L("scavContextConfirm", ix.currency.Get(value)), L("scavContextMoney"),
				L("scavContextDrop"), confirm, L("scavContextCancel"))
			if IsValid(dialog) then dialog:SetSkin("scavhud") end
		else
			confirm()
		end
	end
end

local function voice(parent)
	local panel = section(parent, "scavContextVoice", "voice")
	local hint = label(panel, "")
	panel:SetTall(panel:GetTall() + ui.label)
	function hint:Think()
		self:SetText(ix.config.Get("allowVoice", true) and L("scavContextVoiceHint") or L("scavContextVoiceLocked"))
	end
	for index, key in ipairs({"scavContextWhisper", "scavContextNormal", "scavContextYell"}) do
		toggle(panel, key, function() return LocalPlayer():GetLocalVar("scavVoice", 2) == index end, function()
			ix.command.Send("ScavVoice", tostring(index))
		end, function() if not ix.config.Get("allowVoice", true) then return L("scavContextVoiceLocked") end end)
	end
end

local function condition(parent)
	local panel = section(parent, "scavContextCondition", "body")
	local lower = addRow(panel, "scavContextLower")
	local hint = label(panel, "")
	panel:SetTall(panel:GetTall() + ui.label)
	function lower:Think()
		local client = LocalPlayer()
		local weaponRaised = IsValid(client:GetActiveWeapon()) and client:IsWepRaised()
		local enabled = weaponRaised and client:Alive() and not client:IsRestricted()
		self:SetEnabled(enabled)
		hint:SetText(enabled and "" or L(weaponRaised and "scavContextHands" or "scavContextAlreadyLowered"))
	end
	function lower:DoClick() ix.command.Send("ToggleRaise") end
	local exam = addRow(panel, "scavTitle")
	function exam:DoClick()
		if IsValid(window) then window:Remove() end
		med.Open()
	end
end

local function hud(parent)
	local panel = section(parent, "scavContextHud", "hud")
	option(panel, "scavContextHudToggle", "scavhudEnabled", true)
	option(panel, "optScavhudEffects", "scavhudEffects", true)
	option(panel, "optScavhudSounds", "scavhudSounds", true)
	option(panel, "optScavhudShowECG", "scavhudShowECG", true)
	slider(panel, "optScavhudScale", "scavhudScale", 1, ui.minScale, ui.maxScale, 0.05)
	if med.EditHUD then
		option(panel, "optScavhudMinimum", "scavhudMinimum", false)
		option(panel, "optScavhudContrast", "scavhudContrast", false)
		option(panel, "optScavhudHum", "scavhudHum", false)
		slider(panel, "optScavhudOpacity", "scavhudOpacity", 1, 0.4, 1, 0.05)
		addRow(panel, "scavDeviceMove").DoClick = function()
			med.CloseContext()
			med.EditHUD()
		end
	end
end

function med.CloseContext()
	if IsValid(window) then window:Remove() end
end

function med.ContextOpen()
	return IsValid(window)
end

function med.ToggleContext(openOnly)
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter()
	if not character or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) or IsValid(med.window) then return false end
	if IsValid(window) then
		if not openOnly then window:Remove() end
		return true
	end
	local panel = vgui.Create("DFrame")
	window = panel
	panel:SetSize(math.min(ui.width, ScrW() - ui.inset * 2), math.min(ui.height, ScrH() - ui.inset * 2))
	panel:SetSkin("scavhud")
	panel:SetTitle("")
	panel:SetDraggable(false)
	panel:DockPadding(ui.inset, ui.headerTop, ui.inset, ui.inset)
	panel:Center()
	panel:MakePopup()
	local title = L("scavContextTitle")
	function panel:Paint(w, h) theme.DrawPanel(0, 0, w, h, title) end
	function panel:OnKeyCodePressed(code) if code == KEY_ESCAPE then self:Remove() end end
	function panel:Think()
		if LocalPlayer():GetCharacter() ~= character or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then self:Remove() end
	end
	local scroll = panel:Add("DScrollPanel")
	scroll:Dock(FILL)
	local columns = scroll:Add("DPanel")
	columns:Dock(TOP)
	columns:SetPaintBackground(false)
	local left, right = columns:Add("DPanel"), columns:Add("DPanel")
	left:Dock(LEFT)
	left:DockMargin(0, 0, ui.gap, 0)
	right:Dock(FILL)
	left:SetPaintBackground(false)
	right:SetPaintBackground(false)
	camera(left)
	money(left, character)
	voice(left)
	condition(right)
	hud(right)
	function columns:PerformLayout(w)
		left:SetWide(math.floor((w - ui.gap) * ui.column))
		local function height(column)
			local total = 0
			for _, child in ipairs(column:GetChildren()) do total = total + child:GetTall() + ui.gap end
			return total
		end
		self:SetTall(math.max(height(left), height(right)))
	end
	return true
end

function PLUGIN:ContextMenuOpen()
	if med.ToggleContext(true) then return false end
end
