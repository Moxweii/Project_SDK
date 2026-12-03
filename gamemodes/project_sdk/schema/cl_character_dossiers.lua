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

local function styleFormContent(panel, palette)
	for _, control in ipairs(panel.repopulatePanels) do
		if IsValid(control) then
			if control.SetUpdateOnType and control.DrawTextEntryText then
				local height = control:GetTall()
				control:SetFont("ProjectSDKMenuBody")
				control:SetTall(math.max(height, 34))

				function control:Paint(width, height)
					surface.SetDrawColor(palette.ink)
					surface.DrawRect(0, 0, width, height)
					surface.SetDrawColor(self:HasFocus() and palette.accent or palette.line)
					surface.DrawOutlinedRect(0, 0, width, height)
					self:DrawTextEntryText(palette.text, palette.accent, palette.text)
				end
			elseif control:GetName() == "DLabel" then
				control:SetFont("ProjectSDKMenuLabel")
				control:SetTextColor(palette.muted)
				control:SizeToContents()
			elseif control:GetName() == "DScrollPanel" and control:GetParent() == panel.descriptionPanel then
				card(control, palette, false)
			elseif control:GetParent() == panel.attributesPanel then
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
	split(panel.panel, list, preview, "ЛИЧНЫЕ ДЕЛА", 0.37, palette, false)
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

	for _, button in pairs({choose, remove}) do
		if IsValid(button) then
			local click = button.DoClick
			function button:DoClick()
				if panel.character and ix.char.loaded[panel.character:GetID()] == panel.character then
					click(self)
				end
			end
		end
	end

	function panel.characterList:SizeToContents()
		self:GetCanvas():Dock(NODOCK)
		self:InvalidateLayout(true)
	end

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
			local info = string.format("№ %d  ·  %s", character:GetID(), faction and faction.name or "Горожанин")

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
