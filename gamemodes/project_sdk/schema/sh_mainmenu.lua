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

local pages = ix.util.Include("cl_menu_pages.lua")
local dossiers = ix.util.Include("cl_character_dossiers.lua")
local cinematic = ix.util.Include("cl_entry_cinematic.lua")

if SERVER then
	resource.AddFile("resource/fonts/PressStart2P-Regular.ttf")
	resource.AddFile("sound/project_sdk/entry.mp3")
	return
end

local option = "projectSDKMenuBackground"
ix.option.Add(option, ix.type.string, "factory", {
	hidden = function() return true end
})

local palette = {
	text = Color(248, 243, 230),
	muted = Color(185, 195, 205),
	accent = Color(241, 181, 108),
	ink = Color(12, 16, 23),
	panel = Color(10, 13, 20, 248),
	line = Color(214, 219, 218, 180)
}
local primaryFill = Color(55, 44, 31, 246)
local primaryHover = Color(77, 57, 34, 252)
local menuSkin = "projectSDKTerminal"
local transitionTime = 0.28
local fontScale
local entryCinematicPlayed = false

local function setUpFonts(scale)
	if fontScale == scale then return end
	fontScale = scale

	surface.CreateFont("ProjectSDKMenuTitle", {font = "Press Start 2P", size = math.Round(46 * scale), antialias = false, extended = true})
	surface.CreateFont("ProjectSDKMenuAction", {font = "Press Start 2P", size = math.max(7, math.Round(14 * scale)), antialias = false, extended = true})
	surface.CreateFont("ProjectSDKMenuLabel", {font = "Roboto", size = math.max(12, math.Round(16 * scale)), weight = 700, extended = true})
	surface.CreateFont("ProjectSDKMenuHeading", {font = "Press Start 2P", size = math.max(11, math.Round(20 * scale)), antialias = false, extended = true})
	surface.CreateFont("ProjectSDKMenuBody", {font = "Roboto", size = math.max(13, math.Round(19 * scale)), weight = 400, extended = true})
end

local function drawBackground(background, width, height, alpha)
	if not background then
		surface.SetDrawColor(palette.ink.r, palette.ink.g, palette.ink.b, alpha)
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
	local border = (highlight or primary) and palette.accent or palette.text

	if primary and not disabled then
		surface.SetDrawColor(highlight and primaryHover or primaryFill)
	else
		surface.SetDrawColor(12, 16, 23, highlight and 250 or 220)
	end

	surface.DrawRect(0, 0, width, height)
	surface.SetDrawColor(border.r, border.g, border.b, disabled and 90 or 225)
	surface.DrawOutlinedRect(0, 0, width, height, (highlight or primary) and 2 or 1)
end

local function paintMainAction(width, height, primary, disabled, hovered)
	local color = primary and (hovered and primaryHover or primaryFill) or palette.panel
	surface.SetDrawColor(color)
	surface.DrawRect(0, 0, width, height)
	surface.SetDrawColor(ColorAlpha((primary or hovered) and palette.accent or palette.line, disabled and 30 or 132))
	surface.DrawOutlinedRect(0, 0, width, height)
	if primary or hovered then
		surface.SetDrawColor(palette.accent)
		surface.DrawRect(0, 0, 3, height)
		local x, y = width - height * 0.41, height * 0.5
		local size = math.max(3, height * 0.09)
		surface.DrawLine(x - size, y - size, x, y)
		surface.DrawLine(x, y, x - size, y + size)
	end
end

local function drawDossierBackdrop(panel, width, height, fraction)
	drawBackground(panel.projectSDKBackdrop, width, height, math.Round(255 * fraction))
	surface.SetDrawColor(12, 16, 23, math.Round(221 * fraction))
	surface.DrawRect(0, 0, width, height)
end

local skin = {Base = "helix", Colours = table.Copy(derma.GetNamedSkin("helix").Colours)}
skin.Colours.SegmentedProgress.Bar = palette.accent
if skin.Colours.Button then
	skin.Colours.Button.Normal = palette.text
	skin.Colours.Button.Hover = palette.text
	skin.Colours.Button.Down = palette.accent
end

function skin:PaintComboBox(panel, width, height)
	surface.SetDrawColor(palette.ink)
	surface.DrawRect(0, 0, width, height)
	surface.SetDrawColor(panel:IsHovered() and palette.accent or palette.line)
	surface.DrawOutlinedRect(0, 0, width, height)
end

function skin:PaintComboDownArrow(_, width, height)
	local x, y = width / 2, height / 2
	surface.SetDrawColor(palette.accent)
	surface.DrawLine(x - 4, y - 2, x, y + 2)
	surface.DrawLine(x, y + 2, x + 4, y - 2)
end

function skin:PaintCharacterCreateBackground(panel, width, height)
	drawDossierBackdrop(panel, width, height, 1)
end

function skin:PaintCharacterLoadBackground(panel, width, height)
	drawDossierBackdrop(panel, width, height, panel:GetBackgroundFraction())
end

function skin:PaintMenuBackground(panel, width, height, fraction)
	derma.GetNamedSkin("helix").PaintMenuBackground(self, panel, width, height, fraction)
	surface.SetDrawColor(12, 16, 23, math.Round(175 * (fraction or 1)))
	surface.DrawRect(0, 0, width, height)
end

function skin:DrawImportantBackground(x, y, width, height, color)
	derma.GetNamedSkin("helix").DrawImportantBackground(self, x, y, width, height,
		Color(palette.accent.r, palette.accent.g, palette.accent.b, color and math.Round(color.a * 0.30) or 80))
end

derma.DefineSkin(menuSkin, "Панели городского терминала", skin)

hook.Add("CreateMenuButtons", "ProjectSDKSkinInGameMenu", function()
	local menu = ix.gui.menu
	if IsValid(menu) then menu:SetSkin(menuSkin) end
end)

local function refreshMenuSize(menu)
	if not IsValid(menu) then return end

	timer.Simple(0, function()
		if not IsValid(menu) or ix.gui.characterMenu ~= menu or menu:IsClosing() then return end
		if menu.projectSDKPlayingIntro then return end
		if not menu.mainPanel:IsMouseInputEnabled() then return end
		if menu:GetWide() == ScrW() and menu:GetTall() == ScrH() then return end

		-- Helix sizes its subpanels on creation. Rebuild only from the main screen.
		vgui.Create("ixCharMenu")
	end)
end

hook.Add("ScreenResolutionChanged", "ProjectSDKResizeCharacterMenu", function()
	refreshMenuSize(ix.gui.characterMenu)
end)

function Schema:LoadIntro()
	-- The schema plays its own cinematic when Helix opens the first ready menu.
	return true
end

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
	local originalMainThink = main.Think
	local originalMenuPaint = menu.Paint
	local originalMenuRemove = menu.OnRemove
	local updateReturnButton = main.UpdateReturnButton
	local onUndim = main.OnUndim
	local onCharacterDeleted = menu.OnCharacterDeleted
	local primaryButton
	local backgroundButtons = {}
	local navButtons = {}
	local historyButtons = {}
	local page = "entry"
	local pageBeforeIntro
	local intro = cinematic.New(menu)
	local replay, skipIntro
	local historyIndex = 1
	local selected
	local previous, changedAt
	local left, titleTop, footerHeight, cardX, cardY, cardWidth, cardHeight, scale, actionHeight
	local savedBackground = ix.option.Get(option)

	for _, background in ipairs(backgrounds) do
		if not background.material or background.material:IsError() then
			background.material = Material(background.path, "smooth noclamp")
		end

		if not background.material:IsError() and (not selected or savedBackground == background.id) then
			selected = background
		end
	end

	setUpFonts(math.Clamp(math.min(menu:GetWide() / 1440, menu:GetTall() / 900), 0.42, 1.35))
	local characterPanels = {menu.newCharacterPanel, menu.loadCharacterPanel}
	for _, panel in ipairs(characterPanels) do
		panel:SetSkin(menuSkin)
		panel.projectSDKBackdrop = selected
		for _, subpanel in ipairs(panel.subpanels) do
			if IsValid(subpanel.title) then
				subpanel.title:SetFont("ProjectSDKMenuHeading")
				subpanel.title:SetTextColor(palette.accent)
				subpanel.title:SizeToContents()
			end
		end
	end
	if IsValid(menu.newCharacterPanel.progress) then
		menu.newCharacterPanel.progress:SetBarColor(palette.accent)
	end
	dossiers.StyleCreate(menu.newCharacterPanel, palette, paintButton)
	dossiers.StyleLoad(menu.loadCharacterPanel, palette, paintButton)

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
		button:SetTextColor(palette.text)
		button:SetContentAlignment(4)
		button:SetDisabled(button:GetDisabled())
		button.PaintBackground = function(panel, width, height)
			local disabled = panel:GetDisabled()
			paintMainAction(width, height, panel == primaryButton, disabled, not disabled and (panel:IsHovered() or panel:HasFocus()))
		end
	end

	for index, background in ipairs(backgrounds) do
		local button = main:Add("DButton")
		local available = not background.material:IsError()
		button:SetText("")
		button:SetTooltip(available and background.name or (background.name .. " · фон недоступен"))
		button:SetEnabled(available)
		button:SetVisible(false)
		backgroundButtons[index] = button

		function button:DoClick()
			if page ~= "settings" or not available or selected == background then return end

			previous, selected, changedAt = selected, background, RealTime()
			ix.option.Set(option, background.id)
			for _, panel in ipairs(characterPanels) do panel.projectSDKBackdrop = selected end
		end

		function button:Paint(width, height)
			if page ~= "settings" then return end

			local active = selected == background
			paintButton(width, height, active, false, not available, available and (self:IsHovered() or self:HasFocus()))
			local thumbWidth = math.floor((height - 6) * 16 / 9)

			if available then
				surface.SetMaterial(background.material)
				surface.SetDrawColor(255, 255, 255)
				surface.DrawTexturedRect(3, 3, thumbWidth, height - 6)
			end

			draw.SimpleText(background.name, "ProjectSDKMenuBody", thumbWidth + 14, height / 2,
				active and palette.accent or (available and palette.text or palette.muted), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	end

	local function showPage(id)
		page = id
		local playingIntro = page == "intro"
		actions:SetVisible(not playingIntro)
		for _, button in ipairs(navButtons) do button:SetVisible(not playingIntro) end
		replay:SetVisible(not playingIntro)
		skipIntro:SetVisible(playingIntro)
		for _, backgroundButton in ipairs(backgroundButtons) do
			backgroundButton:SetVisible(page == "settings")
		end
		for _, button in ipairs(historyButtons) do
			button:SetVisible(page == "history")
		end
		main:InvalidateLayout(true)
	end

	local function playIntro()
		if page == "intro" then return end

		pageBeforeIntro = page
		entryCinematicPlayed = true
		menu.projectSDKPlayingIntro = true
		intro:Start()
		showPage("intro")
		skipIntro:RequestFocus()
	end

	local function stopIntro()
		if page ~= "intro" then return end

		intro:Stop()
		menu.projectSDKPlayingIntro = false
		showPage(pageBeforeIntro)
		refreshMenuSize(menu)
	end

	for index, direction in ipairs({-1, 1}) do
		local button = main:Add("DButton")
		button:SetText("")
		button:SetTooltip(direction < 0 and "Назад" or "Дальше")
		button:SetVisible(false)
		historyButtons[index] = button

		function button:DoClick()
			if page ~= "history" then return end

			local nextPage = historyIndex + direction
			if nextPage > pages.historyCount or nextPage < 1 then
				showPage("entry")
			else
				historyIndex = nextPage
			end
		end

		function button:Paint(width, height)
			if page ~= "history" then return end

			local label = direction < 0 and "Назад" or "Дальше"
			local closesHistory = (direction < 0 and historyIndex == 1) or (direction > 0 and historyIndex == pages.historyCount)
			if closesHistory then label = "К меню" end

			paintButton(width, height, false, direction > 0 and not closesHistory, false, self:IsHovered() or self:HasFocus())
			draw.SimpleText(label, "ProjectSDKMenuAction", width / 2, height / 2, palette.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	local tabs = {
		{id = "entry", label = "Меню"},
		{id = "history", label = "Архив"},
		{id = "status", label = "Состояние"},
		{id = "settings", label = "Настройки"}
	}

	for index, tab in ipairs(tabs) do
		local button = main:Add("DButton")
		button:SetText("")
		button:SetTooltip(tab.label)
		navButtons[index] = button

		function button:DoClick()
			showPage(tab.id)
		end

		function button:Paint(width, height)
			local active = page == tab.id
			local highlight = active or self:IsHovered() or self:HasFocus()
			if highlight then
				surface.SetDrawColor(31, 29, 28, 230)
				surface.DrawRect(0, 0, width, height)
				surface.SetDrawColor(palette.accent)
				surface.DrawRect(width * 0.25, height - 2, width * 0.5, 2)
			end
			draw.SimpleText(tab.label, "ProjectSDKMenuAction", width / 2, height / 2,
				highlight and palette.accent or palette.text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	replay = main:Add("DButton")
	replay:SetText("")
	replay:SetTooltip("Заставка")
	replay.DoClick = playIntro
	function replay:Paint(width, height)
		if not scale then return end

		local hovered = self:IsHovered() or self:HasFocus()
		local x, y = math.Round(14 * scale), height / 2
		local size = math.max(3, math.Round(6 * scale))
		local color = hovered and palette.accent or palette.muted
		draw.NoTexture()
		surface.SetDrawColor(color)
		surface.DrawPoly({{x = x, y = y - size}, {x = x + size * 1.5, y = y}, {x = x, y = y + size}})
		draw.SimpleText("Заставка", "ProjectSDKMenuAction", x + size * 2 + 5, y, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	skipIntro = main:Add("DButton")
	skipIntro:SetText("")
	skipIntro:SetTooltip("Пропустить заставку")
	skipIntro.DoClick = stopIntro
	function skipIntro:OnKeyCodePressed(key)
		if key == KEY_SPACE or key == KEY_ENTER then stopIntro() end
	end
	function skipIntro:Paint(width, height)
		if page ~= "intro" then return end

		paintButton(width, height, false, false, false, self:IsHovered() or self:HasFocus())
		draw.SimpleText("Пропустить  [Пробел]", "ProjectSDKMenuLabel", width / 2, height / 2, palette.text,
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	function main:PerformLayout(width, height)
		scale = math.Clamp(math.min(width / 1440, height / 900), 0.42, 1.35)
		setUpFonts(scale)

		left = math.Round(width * 0.065)
		local gap = math.Round(8 * scale)
		footerHeight = math.max(38, math.Round(64 * scale))
		titleTop = math.Round(height * 0.23)
		actionHeight = math.Round(55 * scale)
		local actionWidth = math.Round(350 * scale)
		local actionListHeight = #stockButtons * (actionHeight + gap)

		actions:Dock(NODOCK)
		actions:SetSize(actionWidth, actionListHeight)
		actions:SetPos(page == "intro" and -actionWidth or left,
			math.min(math.Round(height * 0.55), height - footerHeight - math.Round(24 * scale) - actionListHeight))

		for _, button in ipairs(stockButtons) do
			button:SetFont("ProjectSDKMenuAction")
			button:SetTextInset(math.Round(16 * scale), 0)
			button:SetTall(actionHeight)
			button:DockMargin(0, 0, 0, gap)
		end

		cardX = math.Round(width * 0.46)
		cardY = math.Round(height * 0.39)
		cardWidth = width - left - cardX
		cardHeight = math.min(height - cardY - footerHeight - gap * 2, math.max(260, math.Round(440 * scale)))

		local inset = math.max(12, math.Round(22 * scale))
		local choiceHeight = math.max(29, math.Round(44 * scale))
		for index, button in ipairs(backgroundButtons) do
			button:SetSize(cardWidth - inset * 2, choiceHeight)
			button:SetPos(cardX + inset, cardY + math.Round(cardHeight * 0.36) + (index - 1) * (choiceHeight + gap))
		end

		local pagerWidth = math.max(90, math.Round(168 * scale))
		for index, button in ipairs(historyButtons) do
			local x = index == 1 and cardX + inset or cardX + cardWidth - inset - pagerWidth
			button:SetSize(pagerWidth, choiceHeight)
			button:SetPos(x, cardY + cardHeight - inset - choiceHeight)
		end

		local replayWidth = math.max(85, math.Round(164 * scale))
		replay:SetSize(replayWidth, footerHeight - 2)
		replay:SetPos(left - math.Round(14 * scale), height - footerHeight + 1)
		local navWidth = math.min(math.floor((width - left * 2 - replayWidth) / #navButtons), math.max(84, math.Round(152 * scale)))
		local navLeft = width - left - #navButtons * navWidth
		for index, button in ipairs(navButtons) do
			button:SetSize(navWidth, footerHeight - 2)
			button:SetPos(navLeft + (index - 1) * navWidth, height - footerHeight)
		end

		intro:Layout(width, height)
		skipIntro:SetSize(math.max(155, math.Round(224 * scale)), math.min(intro.bar - 6, math.max(28, math.Round(36 * scale))))
		skipIntro:SetPos(width - intro.margin - skipIntro:GetWide(), height - (intro.bar + skipIntro:GetTall()) / 2)
	end

	function main:Paint(width, height)
		if not scale then return originalMainPaint(self, width, height) end
		if page == "intro" then
			intro:Paint(width, height)
			skipIntro:PaintManual()
			return
		end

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
			local alpha = 31 + 205 * (1 - index / 32) ^ 2.4
			local start = math.floor(index * stripWidth)
			local finish = math.floor((index + 1) * stripWidth)
			surface.SetDrawColor(palette.ink.r, palette.ink.g, palette.ink.b, math.Round(alpha))
			surface.DrawRect(start, 0, finish - start, height)
		end

		local headerY = math.Round(height * 0.066)
		draw.SimpleText("Ролевая игра по Half-Life 2", "ProjectSDKMenuAction", left, headerY, palette.accent)
		if selected then
			draw.SimpleText(selected.name, "ProjectSDKMenuLabel", width - left, headerY, palette.text, TEXT_ALIGN_RIGHT)
		end
		surface.SetDrawColor(ColorAlpha(palette.line, 86))
		surface.DrawRect(left, headerY + math.Round(33 * scale), width - left * 2, 1)
		surface.SetDrawColor(palette.accent)
		surface.DrawRect(left, titleTop, math.Round(58 * scale), 2)
		draw.SimpleText("Project: Wagtail", "ProjectSDKMenuTitle", left, titleTop + math.Round(31 * scale), palette.text)
		draw.SimpleText("Нижнелесогравийск · 2014", "ProjectSDKMenuBody", left, titleTop + math.Round(106 * scale), palette.muted)

		pages.Paint(self, page, cardX, cardY, cardWidth, cardHeight, scale, palette, historyIndex)

		surface.SetDrawColor(palette.panel)
		surface.DrawRect(0, height - footerHeight, width, footerHeight)
		surface.SetDrawColor(palette.line)
		surface.DrawRect(0, height - footerHeight, width, 1)
		return originalMainPaint(self, width, height)
	end

	function main:Think()
		if originalMainThink then originalMainThink(self) end
		if page == "intro" and intro:Think() then stopIntro() end
	end

	function menu:OnRemove()
		intro:Stop(true)
		originalMenuRemove(self)
	end

	function menu:Paint(width, height)
		if not main:IsVisible() or main:GetAlpha() < 255 or not scale then
			return originalMenuPaint(self, width, height)
		end
	end

	if not entryCinematicPlayed and not main:GetUsingCharacter() then
		playIntro()
	else
		showPage(page)
	end
end
