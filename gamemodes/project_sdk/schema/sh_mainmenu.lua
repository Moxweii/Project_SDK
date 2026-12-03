local backgrounds = {
	{id = "factory", name = "Завод"},
	{id = "square", name = "Главная площадь"},
	{id = "forest", name = "Лес"}
}

for _, background in ipairs(backgrounds) do
	background.path = "project_sdk/menu/" .. background.id .. ".jpg"

	if SERVER then
		resource.AddFile("materials/" .. background.path)
	end
end

if SERVER then return end

local option = "projectSDKMenuBackground"
ix.option.Add(option, ix.type.string, "factory", {
	hidden = function() return true end
})

local ivory = Color(244, 234, 219)
local muted = Color(196, 194, 205)
local amber = Color(248, 177, 108)
local ink = Color(14, 14, 24)
local primaryFill = Color(55, 37, 32, 240)
local primaryHover = Color(85, 52, 33, 250)
local transitionTime = 0.28
local fontScale

local function setUpFonts(scale)
	if fontScale == scale then return end
	fontScale = scale

	surface.CreateFont("ProjectSDKMenuTitle", {font = "Roboto", size = math.Round(55 * scale), weight = 900, extended = true})
	surface.CreateFont("ProjectSDKMenuAction", {font = "Roboto", size = math.Round(22 * scale), weight = 700, extended = true})
	surface.CreateFont("ProjectSDKMenuLabel", {font = "Roboto", size = math.max(12, math.Round(16 * scale)), weight = 700, extended = true})
end

local function drawBackground(background, width, height, alpha)
	if not background then
		surface.SetDrawColor(ink.r, ink.g, ink.b, alpha)
		surface.DrawRect(0, 0, width, height)
		return
	end

	local material = background.material
	local sourceWidth, sourceHeight = material:Width(), material:Height()
	local scale = math.max(width / sourceWidth, height / sourceHeight)
	local drawWidth, drawHeight = sourceWidth * scale, sourceHeight * scale

	surface.SetMaterial(material)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawTexturedRect((width - drawWidth) / 2, (height - drawHeight) / 2, drawWidth, drawHeight)
end

local function paintButton(width, height, active, primary, disabled, hovered)
	local highlight = active or hovered
	local border = highlight and amber or muted

	if primary and not disabled then
		surface.SetDrawColor(highlight and primaryHover or primaryFill)
	else
		surface.SetDrawColor(14, 14, 24, highlight and 250 or 220)
	end

	surface.DrawRect(0, 0, width, height)
	surface.SetDrawColor(border.r, border.g, border.b, highlight and 255 or 95)
	surface.DrawOutlinedRect(0, 0, width, height)

	if active or primary then
		surface.SetDrawColor(amber)
		surface.DrawRect(0, 0, 3, height)
	end
end

local function refreshMenuSize(menu)
	if not IsValid(menu) then return end

	timer.Simple(0, function()
		if not IsValid(menu) or ix.gui.characterMenu ~= menu or menu:IsClosing() then return end
		if not menu.mainPanel:IsMouseInputEnabled() then return end
		if menu:GetWide() == ScrW() and menu:GetTall() == ScrH() then return end

		-- Helix sizes its subpanels on creation. Rebuild only from the main screen.
		vgui.Create("ixCharMenu")
	end)
end

hook.Add("ScreenResolutionChanged", "ProjectSDKResizeCharacterMenu", function()
	refreshMenuSize(ix.gui.characterMenu)
end)

function Schema:OnCharacterMenuCreated(menu)
	local main = menu.mainPanel
	if not IsValid(main) or main.projectSDKStyled then return end

	local actions = main.mainButtonList
	local loadButton = main.loadButton
	local returnButton = main.returnButton
	if not IsValid(actions) or not IsValid(loadButton) or not IsValid(returnButton) then return end

	local stockButtons = actions:GetCanvas():GetChildren()
	local createLabel = L("create"):utf8upper()
	local createButton

	for _, button in ipairs(stockButtons) do
		if button ~= loadButton and button ~= returnButton and button:GetText() == createLabel then
			createButton = button
			break
		end
	end

	if not IsValid(createButton) then return end
	main.projectSDKStyled = true

	local originalMainPaint = main.Paint
	local originalMenuPaint = menu.Paint
	local updateReturnButton = main.UpdateReturnButton
	local onUndim = main.OnUndim
	local onCharacterDeleted = menu.OnCharacterDeleted
	local primaryButton
	local backgroundButtons = {}
	local selected
	local previous, changedAt
	local left, controlsLeft, pickerTop, titleTop, scale, actionHeight
	local savedBackground = ix.option.Get(option)

	for _, background in ipairs(backgrounds) do
		if not background.material or background.material:IsError() then
			background.material = Material(background.path, "smooth noclamp")
		end

		if not background.material:IsError() and (not selected or savedBackground == background.id) then
			selected = background
		end
	end

	-- The stock main panel manually paints its children. Remove the old artwork before styling the actions.
	for _, child in ipairs(main:GetChildren()) do
		if child ~= actions then
			child:Remove()
		end
	end

	createButton:SetText("Создать персонажа", true)
	loadButton:SetText("Выбрать персонажа", true)

	local function refreshActions()
		if main:GetUsingCharacter() then
			primaryButton = returnButton
		elseif not loadButton:GetDisabled() then
			primaryButton = loadButton
		else
			primaryButton = createButton
		end

		for index, button in ipairs(stockButtons) do
			button:SetZPos(button == primaryButton and 0 or index)
		end
	end

	function main:UpdateReturnButton(value)
		updateReturnButton(self, value)
		returnButton:SetText(self:GetUsingCharacter() and "Вернуться в игру" or "Отключиться", true)
		if actionHeight then returnButton:SetTall(actionHeight) end
		refreshActions()
	end

	function main:OnUndim()
		onUndim(self)
		refreshMenuSize(menu)
	end

	function menu:OnCharacterDeleted(character)
		onCharacterDeleted(self, character)
		refreshActions()
	end

	main:UpdateReturnButton()

	for _, button in ipairs(stockButtons) do
		button:SetTextColor(ivory)
		button:SetDisabled(button:GetDisabled())
		button.PaintBackground = function(panel, width, height)
			local disabled = panel:GetDisabled()
			paintButton(width, height, false, panel == primaryButton, disabled, not disabled and panel:IsHovered())
		end
	end

	for index, background in ipairs(backgrounds) do
		local button = main:Add("DButton")
		local available = not background.material:IsError()
		button:SetText("")
		button:SetTooltip(available and background.name or (background.name .. " · фон недоступен"))
		button:SetEnabled(available)
		backgroundButtons[index] = button

		function button:DoClick()
			if not available or selected == background then return end

			previous, selected, changedAt = selected, background, RealTime()
			ix.option.Set(option, background.id)
		end

		function button:Paint(width, height)
			local active = selected == background
			paintButton(width, height, active, false, not available, available and (self:IsHovered() or self:HasFocus()))
			draw.SimpleText(background.name, "ProjectSDKMenuLabel", width / 2, height / 2,
				active and amber or (available and ivory or muted), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	function main:PerformLayout(width, height)
		scale = math.Clamp(math.min(width / 1440, height / 900), 0.42, 1.35)
		setUpFonts(scale)

		left = math.Round(width * 0.065)
		local bottom = math.Round(height * 0.08)
		local gap = math.Round(8 * scale)
		actionHeight = math.Round(49 * scale)
		local actionWidth = math.Round(315 * scale)
		local actionListHeight = #stockButtons * (actionHeight + gap)
		local controlsTop = height - bottom - actionListHeight
		titleTop = controlsTop - math.Round(125 * scale)

		actions:Dock(NODOCK)
		actions:SetSize(actionWidth, actionListHeight)
		actions:SetPos(left, controlsTop)

		for _, button in ipairs(stockButtons) do
			button:SetFont("ProjectSDKMenuAction")
			button:SetTextInset(math.Round(16 * scale), 0)
			button:SetTall(actionHeight)
			button:DockMargin(0, 0, 0, gap)
		end

		local widths = {math.max(62, math.Round(94 * scale)), math.max(122, math.Round(176 * scale)), math.max(52, math.Round(74 * scale))}
		local pickerWidth = widths[1] + widths[2] + widths[3] + gap * 2
		local pickerHeight = math.max(28, math.Round(39 * scale))
		controlsLeft = width - left - pickerWidth
		pickerTop = height - bottom - pickerHeight

		if controlsLeft < left + actionWidth + gap then
			controlsLeft = left
			controlsTop = pickerTop - math.Round(43 * scale) - actionListHeight
			titleTop = controlsTop - math.Round(125 * scale)
			actions:SetPos(left, controlsTop)
		end

		local x = controlsLeft
		for index, button in ipairs(backgroundButtons) do
			button:SetSize(widths[index], pickerHeight)
			button:SetPos(x, pickerTop)
			x = x + widths[index] + gap
		end
	end

	function main:Paint(width, height)
		if not scale then return originalMainPaint(self, width, height) end

		if previous then
			local fraction = (RealTime() - changedAt) / transitionTime
			if fraction < 1 then
				drawBackground(previous, width, height, 255)
				drawBackground(selected, width, height, math.Round(fraction * 255))
			else
				previous = nil
			end
		end

		if not previous then
			drawBackground(selected, width, height, 255)
		end

		local stripWidth = width / 32
		for index = 0, 31 do
			local alpha = 32 + 160 * (1 - index / 32) ^ 3
			local start = math.floor(index * stripWidth)
			local finish = math.floor((index + 1) * stripWidth)
			surface.SetDrawColor(ink.r, ink.g, ink.b, math.Round(alpha))
			surface.DrawRect(start, 0, finish - start, height)
		end

		draw.SimpleText("АЛТАЙСКИЙ КРАЙ  /  2014", "ProjectSDKMenuLabel", left, titleTop, amber)
		draw.SimpleText("НИЖНЕЛЕСОГРАВИЙСК", "ProjectSDKMenuTitle", left, titleTop + math.Round(23 * scale), ivory)
		draw.SimpleText("ФОН МЕНЮ", "ProjectSDKMenuLabel", controlsLeft, pickerTop - math.max(20, math.Round(25 * scale)),
			ivory)

		return originalMainPaint(self, width, height)
	end

	function menu:Paint(width, height)
		if not main:IsVisible() or main:GetAlpha() < 255 or not scale then
			return originalMenuPaint(self, width, height)
		end
	end

	main:InvalidateLayout(true)
end
