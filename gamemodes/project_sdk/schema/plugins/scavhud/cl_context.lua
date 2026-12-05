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

local function control(parent, name)
	local row = parent:Add("DButton")
	row:SetText("")
	row.caption = L(name)
	function row:Paint(w, h)
		local enabled = self:IsEnabled()
		surface.SetDrawColor(self.selected and colors.navSelected or enabled and self:IsHovered() and colors.navHover or colors.nav)
		surface.DrawRect(0, 0, w, h)
		if self.selected then
			surface.SetDrawColor(colors.copper)
			surface.DrawRect(0, h - 2, w, 2)
		end
		draw.SimpleText(self.caption, self.centered and fonts.uiBold or fonts.uiSmall, self.centered and w / 2 or ui.sliderPadding,
			h / 2, enabled and colors.light or colors.muted, self.centered and TEXT_ALIGN_CENTER or TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		return true
	end
	return row
end

local function addRow(parent, name)
	local row = control(parent, name)
	row:SetTall(ui.row)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, theme.frame.line)
	parent:SetTall(parent:GetTall() + ui.row + theme.frame.line)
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
	local function cursorValue()
		local x = row:LocalCursorPos()
		local w = row:GetWide()
		return (x - w * 0.53) / math.max(1, w * 0.47 - ui.sliderPadding)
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
		if held and not reason then set(cursorValue()) end
	end
	function row:OnMousePressed(code)
		if code ~= MOUSE_LEFT or not self:IsEnabled() then return end
		held = true
		self:RequestFocus()
		self:MouseCapture(true)
		set(cursorValue())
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

local function camera(panel)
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

local function money(panel, character)
	local entry = panel:Add("DTextEntry")
	entry:SetTall(ui.row)
	entry:Dock(TOP)
	entry:SetNumeric(not ix.currency.ParseAmount)
	entry:SetFont(fonts.uiSmall)
	entry:SetPlaceholderText(L("scavContextAmount"))
	local hint = label(panel, "")
	panel:SetTall(panel:GetTall() + ui.row + ui.label)
	local drop = addRow(panel, "scavContextDrop")
	local function amount()
		local value = (ix.currency.ParseAmount or tonumber)(entry:GetValue())
		local client = LocalPlayer()
		if not client:Alive() or client:IsRestricted() then return nil, "scavContextHands" end
		if not value or value <= 0 or value < ix.config.Get("minMoneyDropAmount", 1)
			or ix.currency.cashLimit and value > ix.currency.cashLimit then return nil, "scavContextAmount" end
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

local function voice(panel)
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

local function condition(panel)
	local lower = control(panel, "scavContextLower")
	lower:Dock(LEFT)
	function panel:PerformLayout(w) lower:SetWide(math.floor((w - ui.gap) / 2)) end
	lower:DockMargin(0, 0, ui.gap, 0)
	function lower:Think()
		local client = LocalPlayer()
		local weaponRaised = IsValid(client:GetActiveWeapon()) and client:IsWepRaised()
		local enabled = weaponRaised and client:Alive() and not client:IsRestricted()
		self:SetEnabled(enabled)
		self:SetTooltip(enabled and self.caption or L(weaponRaised and "scavContextHands" or "scavContextAlreadyLowered"))
	end
	function lower:DoClick() ix.command.Send("ToggleRaise") end
	local exam = control(panel, "scavContextExam")
	exam:Dock(FILL)
	function exam:DoClick()
		if IsValid(window) then window:Remove() end
		med.Open()
	end
end

local function hud(panel)
	if ix.wagtailSocial and ix.wagtailSocial.Open then
		addRow(panel, "scavContextStress").DoClick = function()
			med.CloseContext()
			ix.wagtailSocial.Open()
		end
	end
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
	if ix.cityRegistry and ix.cityRegistry.IsFocused and ix.cityRegistry.IsFocused() then return false end
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter()
	if not character or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) or IsValid(med.window) then return false end
	if IsValid(window) then
		if not openOnly then window:Remove() end
		return true
	end
	local panel = vgui.Create("DFrame")
	window = panel
	panel:SetSkin("scavhud")
	panel:SetTitle("")
	panel:SetDraggable(false)
	panel:ShowCloseButton(false)
	panel:DockPadding(ui.inset, ui.header + ui.gap, ui.inset, ui.inset)
	panel:MakePopup()

	local title = L("scavContextTitle")
	function panel:Paint(w, h)
		med.Frame(0, 0, w, h, false)
		med.Header(title, ui.inset, theme.frame.cut, w - ui.inset * 2, ui.header - theme.frame.cut, fonts.uiBold)
	end
	local close = control(panel, "scavContextCloseSymbol")
	close.centered = true
	close:SetSize(ui.close, ui.header - 10)
	close:SetTooltip(L("close"))
	close.DoClick = function() panel:Remove() end

	local nav = panel:Add("DPanel")
	nav:SetPaintBackground(false)
	nav:Dock(TOP)
	nav:SetTall(ui.nav)
	nav:DockMargin(0, 0, 0, ui.gap)

	local footer = panel:Add("DPanel")
	footer:SetPaintBackground(false)
	footer:Dock(BOTTOM)
	footer:SetTall(ui.footer)
	footer:DockMargin(0, ui.gap, 0, 0)
	condition(footer)

	local body = panel:Add("DPanel")
	body:SetPaintBackground(false)
	body:Dock(FILL)
	local pages, tabs, active = {}, {}, nil
	local function layout()
		local w = math.min(ui.width, ScrW() - ui.margin * 2)
		local chrome = ui.header + ui.nav + ui.footer + ui.inset + ui.gap * 3
		local h = math.min(pages[active].content:GetTall(), ui.maxPage, ScrH() - ui.margin * 2 - chrome) + chrome
		panel:SetSize(w, h)
		panel:SetPos(ScrW() - w - ui.margin, math.min(math.floor(ScrH() * ui.screenY), ScrH() - h - ui.margin))
		close:SetPos(w - ui.inset - ui.close, theme.frame.cut + 1)
		local available = w - ui.inset * 2
		for i, tab in ipairs(tabs) do
			local left, right = math.floor((i - 1) * available / #tabs), math.floor(i * available / #tabs)
			tab:SetSize(right - left - 2, ui.nav)
			tab:SetPos(left, 0)
		end
	end

	local function selectPage(index)
		for i, page in ipairs(pages) do
			page:SetVisible(i == index)
			tabs[i].selected = i == index
		end
		active = index
		layout()
	end

	local function addPage(key, build)
		local page = body:Add("DScrollPanel")
		page:Dock(FILL)
		local bar = page:GetVBar()
		bar:SetWide(ui.scroll)
		function bar:Paint(w, h)
			surface.SetDrawColor(colors.track)
			surface.DrawRect(0, 0, w, h)
		end
		bar.btnUp.Paint, bar.btnDown.Paint = bar.Paint, bar.Paint
		function bar.btnGrip:Paint(w, h)
			surface.SetDrawColor(self:IsHovered() and colors.copper or colors.green)
			surface.DrawRect(1, 0, w - 2, h)
		end
		local content = page:Add("DPanel")
		content:Dock(TOP)
		content:SetTall(0)
		content:SetPaintBackground(false)
		build(content, character)
		page.content = content
		local index = #pages + 1
		pages[index] = page
		local tab = control(nav, key)
		tab.centered = true
		tab.DoClick = function() selectPage(index) end
		tabs[index] = tab
	end

	addPage("scavContextCamera", camera)
	addPage("scavContextMoney", money)
	addPage("scavContextVoice", voice)
	addPage("scavContextHudTab", hud)
	selectPage(1)

	local screenW, screenH = ScrW(), ScrH()
	function panel:OnKeyCodePressed(code) if code == KEY_ESCAPE then self:Remove() end end
	-- С привязкой C меню закрывается и тогда, когда VGUI забирает клавиатуру.
	local binding = input.LookupBinding("+menu_context")
	local key = binding and input.GetKeyCode(binding)
	local held = key and input.IsButtonDown(key)
	function panel:Think()
		if LocalPlayer():GetCharacter() ~= character or IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) then
			self:Remove()
			return
		end
		if screenW ~= ScrW() or screenH ~= ScrH() then
			screenW, screenH = ScrW(), ScrH()
			layout()
		end
		local down = key and input.IsButtonDown(key)
		if down and not held then self:Remove() end
		held = down
	end
	return true
end

function PLUGIN:ContextMenuOpen()
	if med.ToggleContext(true) then return false end
end
