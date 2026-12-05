local dossiers = {}

local function findButton(panel, phrase)
	local text = L(phrase):utf8upper()

	for _, child in ipairs(panel:GetChildren()) do
		if child.DoClick and child.GetText and child:GetText() == text then
			return child
		end
	end
end

local function card(panel, palette, backdrop)
	local fill = backdrop and Color(10, 14, 22, 185) or palette.panel

	function panel:Paint(width, height)
		surface.SetDrawColor(fill)
		surface.DrawRect(0, 0, width, height)
		surface.SetDrawColor(palette.line)
		surface.DrawOutlinedRect(0, 0, width, height)
		surface.SetDrawColor(palette.accent)
		surface.DrawRect(0, 0, math.min(44, width), 2)
	end
end

local function styleAction(button, palette, paintButton, primary, danger)
	if not IsValid(button) then return end

	button:SetFont("ProjectSDKMenuAction")
	button:SetTextColor(danger and Color(242, 144, 130) or palette.text)
	button:SetTextInset(10, 0)
	button:SetPadding(12, 12, 12, 12)
	button:SizeToContents()

	function button:PaintBackground(width, height)
		local disabled = self:GetDisabled()
		paintButton(width, height, false, primary, disabled, not disabled and self:IsHovered())
	end
end

local function split(page, left, right, title, leftShare, palette, previewOnLeft, back)
	page:SetTitle(title, true, true)
	page.title:Dock(NODOCK)
	page.title:SetFont("ProjectSDKMenuHeading")
	page.title:SetTextColor(palette.accent)
	page.title:SizeToContents()
	left:Dock(NODOCK)
	right:Dock(NODOCK)
	card(left, palette, previewOnLeft)
	card(right, palette, not previewOnLeft)
	if IsValid(back) then back:Dock(NODOCK) end

	function page:PerformLayout(width, height)
		local gutter = math.max(8, math.Round(width * 0.012))
		local top = self.title:GetTall() + gutter * 2
		local bottom = IsValid(back) and back:GetTall() + gutter or 0
		local contentHeight = math.max(0, height - top - bottom - gutter)
		local leftWidth = math.Round((width - gutter) * leftShare)

		self.title:SetPos(0, 0)
		left:SetPos(0, top)
		left:SetSize(leftWidth, contentHeight)
		right:SetPos(leftWidth + gutter, top)
		right:SetSize(width - leftWidth - gutter, contentHeight)
		if self.projectSDKGutter ~= gutter then
			self.projectSDKGutter = gutter
			left:DockPadding(gutter, gutter, gutter, gutter)
			right:DockPadding(gutter, gutter, gutter, gutter)
		end

		if IsValid(back) then
			back:SetPos(0, top + contentHeight + gutter)
		end
	end

	page:InvalidateLayout(true)
end

local function styleInput(control, palette)
	control:SetFont("ProjectSDKMenuBody")
	function control:Paint(width, height)
		surface.SetDrawColor(palette.ink)
		surface.DrawRect(0, 0, width, height)
		surface.SetDrawColor(self:HasFocus() and palette.accent or palette.line)
		surface.DrawOutlinedRect(0, 0, width, height)
		self:DrawTextEntryText(palette.text, palette.accent, palette.text)
	end
end

local function styleFormContent(panel, palette)
	for _, control in ipairs(panel.repopulatePanels) do
		if IsValid(control) then
			local skill = control:GetParent() == panel.attributesPanel
			if skill then
				if not IsValid(panel.wagtailSkillsScroll) then
					panel.wagtailSkillsScroll = ix.wagtailServiceUI.Scroll(panel.attributesPanel:Add("DScrollPanel"))
					panel.wagtailSkillsScroll:Dock(FILL)
					panel.wagtailSkillsScroll:DockMargin(0, 0, 0, 12)
				end
				panel.wagtailSkillsScroll:AddItem(control)
			end
			if control.sdkProfileInputs then
				for _, input in ipairs(control.sdkProfileInputs) do styleInput(input, palette) end
			elseif control.SetUpdateOnType and control.DrawTextEntryText then
				control:SetTall(math.max(control:GetTall(), 34))
				styleInput(control, palette)
			elseif control:GetName() == "DLabel" then
				control:SetFont("ProjectSDKMenuLabel")
				control:SetTextColor(palette.muted)
				control:SizeToContents()
			elseif control:GetName() == "DScrollPanel" and control:GetParent() == panel.descriptionPanel then
				card(control, palette, false)
			elseif skill then
				control.wagtailAccent = palette.accent
				for _, bar in ipairs(control:GetChildren()) do
					if bar:GetName() == "ixAttributeBar" then
						bar:SetColor(palette.accent)
						bar.label:SetFont("ProjectSDKMenuLabel")
						bar.label:SetTextColor(palette.text)
					end
				end
			end
		end
	end
end

local function addSpeciesPage(panel, factionBack, palette, paintButton)
	-- Let Helix position and route input to this step like the other creation pages.
	local page = panel:AddSubpanel("species")
	page:SetMouseInputEnabled(false)
	page:SetKeyboardInputEnabled(false)
	page:SetTitle("ВЫБЕРИТЕ РАСУ", true, true)
	page.title:Dock(NODOCK)
	page.title:SetFont("ProjectSDKMenuHeading")
	page.title:SetTextColor(palette.accent)
	page.title:SizeToContents()

	local back = page:Add("ixMenuButton")
	back:SetText("return")
	styleAction(back, palette, paintButton)
	back.DoClick = function()
		panel:SlideDown()
		panel:GetParent().mainPanel:Undim()
	end

	local proceed = page:Add("ixMenuButton")
	proceed:SetText("Открыть анкету", true)
	proceed:SetContentAlignment(5)
	styleAction(proceed, palette, paintButton, true)

	local selected
	local function showSpecies()
		panel:SetActiveSubpanel("species", 0)
		panel:SetMouseInputEnabled(true)
		panel:SetKeyboardInputEnabled(true)
		page:MoveToFront()
		page:SetMouseInputEnabled(true)
		page:SetKeyboardInputEnabled(true)
		panel.progress:SetVisible(false)
		proceed:SetDisabled(selected == nil)
		page:RequestFocus()
	end

	proceed.DoClick = function()
		if panel:GetActiveSubpanel() ~= page or not selected then return end
		panel:SetPayload("projectSDKSpecies", selected)
		if panel.sdkSetModelSpecies then panel.sdkSetModelSpecies(selected) end
		panel.progress:SetVisible(#panel.progress:GetSegments() > 1)
		panel:SetActiveSubpanel("faction", 0)
		page:SetMouseInputEnabled(false)
		page:SetKeyboardInputEnabled(false)
		panel:GetActiveSubpanel():RequestFocus()
	end

	local function selectSpecies(entry)
		if panel:GetActiveSubpanel() ~= page then return end

		selected = entry.id
		proceed:SetDisabled(false)
		proceed:RequestFocus()
	end

	local function onKeyPressed(control, key)
		if key == KEY_1 or key == KEY_PAD_1 then
			selectSpecies(Schema.characterSpecies[1])
		elseif key == KEY_2 or key == KEY_PAD_2 then
			selectSpecies(Schema.characterSpecies[2])
		elseif key == KEY_ENTER or key == KEY_PAD_ENTER then
			if control == back then back:DoClick() else proceed:DoClick() end
		end
	end

	page.OnKeyCodePressed = onKeyPressed
	back.OnKeyCodePressed = onKeyPressed
	proceed.OnKeyCodePressed = onKeyPressed

	local cards = {}
	for index, entry in ipairs(Schema.characterSpecies) do
		local portrait = Material(entry.portrait, "smooth noclamp")
		local choice = page:Add("DButton")
		choice:SetText("")
		choice:SetTooltip(entry.name)
		choice:SetMouseInputEnabled(true)
		choice:SetKeyboardInputEnabled(true)
		choice.OnKeyCodePressed = onKeyPressed
		cards[index] = choice

		function choice:DoClick()
			selectSpecies(entry)
		end

		-- The native Helix buttons also act on a press. A card does not need mouse capture or hover on release.
		function choice:OnMousePressed(button)
			if button == MOUSE_LEFT then self:DoClick() end
		end

		function choice:Paint(width, height)
			local isSelected = selected == entry.id
			local active = isSelected or self:IsHovered() or self:HasFocus()
			local inset = math.max(10, math.Round(width * 0.036))
			local bodyLines = ix.util.WrapText(entry.description, width - inset * 2, "ProjectSDKMenuLabel")
			local lineHeight = select(2, surface.GetTextSize("А")) + 3
			local captionHeight = inset * 2 + 25 + #bodyLines * lineHeight
			local photoHeight = math.max(1, height - captionHeight)
			surface.SetDrawColor(palette.panel)
			surface.DrawRect(0, 0, width, height)
			surface.SetDrawColor(palette.ink)
			surface.DrawRect(2, 2, width - 4, math.max(0, photoHeight - 2))

			if not portrait:IsError() and photoHeight > inset * 2 then
				local fit = math.min((width - inset * 2) / portrait:Width(), (photoHeight - inset * 2) / portrait:Height())
				local imageWidth, imageHeight = portrait:Width() * fit, portrait:Height() * fit
				surface.SetDrawColor(255, 255, 255, active and 255 or 230)
				surface.SetMaterial(portrait)
				surface.DrawTexturedRect((width - imageWidth) / 2, (photoHeight - imageHeight) / 2, imageWidth, imageHeight)
			end

			surface.SetDrawColor(active and palette.accent or palette.line)
			surface.DrawOutlinedRect(0, 0, width, height, isSelected and 2 or 1)
			surface.DrawRect(inset, photoHeight, width - inset * 2, 1)
			surface.SetDrawColor(palette.ink)
			surface.DrawRect(inset, inset, 24, 24)
			draw.SimpleText(tostring(index), "ProjectSDKMenuAction", inset + 12, inset + 12, palette.text,
				TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			local y = photoHeight + inset
			draw.SimpleText(entry.name, "ProjectSDKMenuHeading", inset, y, isSelected and palette.accent or palette.text)
			if isSelected then
				local x = width - inset
				surface.DrawLine(x - 15, y + 7, x - 10, y + 12)
				surface.DrawLine(x - 10, y + 12, x, y + 2)
			end
			y = y + 25
			for _, line in ipairs(bodyLines) do
				draw.SimpleText(line, "ProjectSDKMenuLabel", inset, y, palette.muted)
				y = y + lineHeight
			end
		end
	end

	function page:PerformLayout(width, height)
		local gutter = math.max(10, math.Round(width * 0.016))
		local cardWidth = math.min(568, math.floor((width - gutter) / #cards))
		local footerHeight = math.max(back:GetTall(), proceed:GetTall())
		local titleHeight = self.title:GetTall()
		local cardHeight = math.min(math.Round(cardWidth * 0.78 + 54), math.max(1, height - titleHeight - footerHeight - gutter * 2))
		local titleY = math.max(0, math.floor((height - titleHeight - cardHeight - footerHeight - gutter * 2) / 2))
		local top = titleY + titleHeight + gutter
		local bottom = top + cardHeight + gutter
		local left = math.floor((width - #cards * cardWidth - gutter * (#cards - 1)) / 2)
		self.title:SetPos(left, titleY)
		for index, choice in ipairs(cards) do
			choice:SetSize(cardWidth, cardHeight)
			choice:SetPos(left + (index - 1) * (cardWidth + gutter), top)
		end
		back:SetPos(left, bottom)
		proceed:SetPos(width - left - proceed:GetWide(), bottom)
	end

	local slideUp = panel.SlideUp
	function panel:SlideUp(...)
		slideUp(self, ...)
		selected = nil
		showSpecies()
	end

	local onSlideDown = panel.OnSlideDown
	function panel:OnSlideDown()
		page:SetMouseInputEnabled(false)
		page:SetKeyboardInputEnabled(false)
		onSlideDown(self)
	end

	if IsValid(factionBack) then
		factionBack.DoClick = function()
			panel.progress:SetProgress(1)
			showSpecies()
		end
	end

	page:InvalidateLayout(true)
end

function dossiers.StyleCreate(panel, palette, paintButton)
	if not IsValid(panel.descriptionPanel) then return end

	local factionPreview = panel.factionModel:GetParent()
	local factionBack = findButton(panel.factionPanel, "return")
	local factionNext = findButton(factionPreview, "proceed")
	styleAction(factionBack, palette, paintButton)
	styleAction(factionNext, palette, paintButton, true)
	split(panel.factionPanel, panel.factionButtonsPanel, factionPreview, "ДОПУСК К РЕГИСТРАЦИИ",
		0.53, palette, false, factionBack)

	for _, step in ipairs({
		{panel.description, panel.descriptionModel, panel.descriptionPanel, "АНКЕТА ЖИТЕЛЯ", "proceed"},
		{panel.attributes, panel.attributesModel, panel.attributesPanel, "ПОДГОТОВКА", "finish"}
	}) do
		local page, model, form, title, nextPhrase = unpack(step)
		local preview = model:GetParent()
		styleAction(findButton(preview, "return"), palette, paintButton)
		styleAction(findButton(form, nextPhrase), palette, paintButton, true)
		split(page, preview, form, title, 0.36, palette, true)
	end

	local populate = panel.Populate
	function panel:Populate(...)
		populate(self, ...)
		styleFormContent(self, palette)
	end

	addSpeciesPage(panel, factionBack, palette, paintButton)
end

function dossiers.StyleLoad(panel, palette, paintButton)
	if not IsValid(panel.characterList) or not IsValid(panel.carousel) then return end

	local list = panel.characterList:GetParent()
	local preview = panel.carousel:GetParent()
	local choose, remove

	for _, child in ipairs(preview:GetChildren()) do
		choose = choose or findButton(child, "choose")
		remove = remove or findButton(child, "delete")
	end

	styleAction(findButton(list, "return"), palette, paintButton)
	styleAction(choose, palette, paintButton, true)
	styleAction(remove, palette, paintButton, false, true)
	if IsValid(choose) then choose:GetParent():SetTall(choose:GetTall()) end
	panel.panel:SetTitle("ЛИЧНЫЕ ДЕЛА", true, true)
	local confirmation = panel.deleteModel:GetParent()
	styleAction(findButton(confirmation, "no"), palette, paintButton)
	styleAction(findButton(confirmation, "yes"), palette, paintButton, false, true)

	local caption = list:Add("DLabel")
	caption:SetText("ВЫБЕРИТЕ ЛИЧНОЕ ДЕЛО")
	caption:SetFont("ProjectSDKMenuLabel")
	caption:SetTextColor(palette.muted)
	caption:SizeToContents()
	caption:Dock(TOP)
	caption:SetZPos(-1)
	caption:DockMargin(0, 0, 0, 8)

	local function refreshActions()
		local selected = panel.character ~= nil
		if IsValid(choose) then choose:SetDisabled(not selected) end
		if IsValid(remove) then remove:SetDisabled(not selected) end
	end

	local selectCharacter = panel.OnCharacterButtonSelected
	function panel:OnCharacterButtonSelected(button)
		selectCharacter(self, button)
		refreshActions()
	end

	local populate = panel.Populate
	function panel:Populate(...)
		populate(self, ...)
		for _, button in ipairs(self.characterList.buttons) do
			local character = button.character
			local faction = ix.faction.indices[character:GetFaction()]
			local species = Schema:GetSpeciesInfo(character)
			local info = string.format("№ %d  ·  %s  ·  %s", character:GetID(), species.name, faction and faction.name or "Горожанин")

			button:SetFont("ProjectSDKMenuBody")
			button:SetText(character:GetName(), true)
			button:SetTextColor(palette.text)
			button:SetContentAlignment(7)
			button:SetTextInset(12, 7)
			button:SetTall(math.max(46, math.Round(ScrH() * 0.062)))
			button:DockMargin(0, 0, 0, 6)

			function button:PaintBackground(width, height)
				local selected = self:GetSelected()
				paintButton(width, height, selected, false, false, self:IsHovered())
				draw.SimpleText(info, "ProjectSDKMenuLabel", 12, height - 8,
					selected and palette.accent or palette.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			end
		end
		refreshActions()
	end

	refreshActions()
end

return dossiers
