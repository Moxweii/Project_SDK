local med = PLUGIN.medical
local theme = med.theme
local colors, fonts, ui = theme.colors, theme.fonts, theme.menu
local tabTitles = {inv = "scavInventory", you = "scavFile", scoreboard = "players", scavMedical = "scavTitle"}
local function line(parent, phrase, height)
	local label = parent:Add("DLabel")
	label:Dock(TOP)
	label:SetTall(height)
	label:SetFont(fonts.ui)
	label:SetTextColor(colors.light)
	label:SetText(phrase)
	return label
end

local function heading(parent, key)
	local label = line(parent, "", math.max(ui.capMin, math.Round(ui.cap * med.scale)))
	label:DockMargin(0, 0, 0, ui.capGap)
	local text = L(key)
	function label:Paint(w, h) med.Header(text, 0, 0, w, h) end
	return label
end

local function button(parent, text, callback)
	local control = parent:Add("DButton")
	control:SetText(text)
	control:SetFont(fonts.ui)
	control:SetTextColor(colors.light)
	control:SetTall(math.max(ui.buttonMin, math.Round(ui.button * med.scale)))
	control.DoClick = callback
	return control
end

local function scanOpening(panel, started)
	if not ix.option.Get("scavhudEffects", true) or ix.option.Get("disableAnimations", false) then return end
	local progress = math.Clamp((RealTime() - started) / theme.effects.openDuration, 0, 1)
	if progress >= 1 then return end
	local w, h = panel:GetSize()
	local open = math.max(1, h * progress * progress * 0.5)
	surface.SetDrawColor(colors.background)
	surface.DrawRect(0, 0, w, h / 2 - open)
	surface.DrawRect(0, h / 2 + open, w, h / 2 - open)
	surface.SetDrawColor(med.Accent())
	surface.DrawRect(0, h / 2 - open, w, 1)
	surface.DrawRect(0, h / 2 + open, w, 1)
end

local function dataFor(target)
	if not target then return med.Own() end
	local state = med.snapshots[true]
	if state and state.target == target and IsValid(target) then return state end
end

local function apply(target, id, index)
	net.Start(med.channels.treat)
	net.WriteEntity(target or LocalPlayer())
	net.WriteUInt(id, 32)
	net.WriteUInt(index, 4)
	net.SendToServer()
end

local function buildExam(parent, target)
	local exam = parent:Add("DPanel")
	exam:Dock(FILL)
	exam:SetPaintBackground(false)
	local footer = line(exam, L("scavUnavailable"), ui.footer)
	footer:Dock(BOTTOM)
	footer:DockMargin(8, 8, 8, 0)

	local left = exam:Add("DPanel")
	left:Dock(LEFT)
	left:DockPadding(ui.padding, ui.padding, ui.padding, ui.padding)
	local right = exam:Add("DPanel")
	right:Dock(RIGHT)
	right:DockPadding(ui.padding, ui.padding, ui.padding, ui.padding)
	local center = exam:Add("DPanel")
	center:Dock(FILL)
	center:DockMargin(ui.panelGap, 0, ui.panelGap, 0)
	function left:Paint(w, h) med.Frame(0, 0, w, h, false) end
	right.Paint = left.Paint
	function center:Paint(w, h) med.Frame(0, 0, w, h, true) end

	heading(left, "scavBody")
	heading(right, "scavApply")
	if IsValid(target) and med.RequestScan then
		local inventory = LocalPlayer():GetCharacter():GetInventory()
		if inventory and inventory:HasItem("scav_medscanner") then
			local scan = button(right, L("scavScan"), function() med.RequestScan(target) end)
			scan:Dock(TOP)
			scan:DockMargin(0, 0, 0, 8)
		end
	end
	if IsValid(target) and med.RequestExtraction and med.CanExtractChip(LocalPlayer(), LocalPlayer():GetCharacter()) then
		local extract = button(right, L("scavExtractTitle"), function() med.RequestExtraction(target) end)
		extract:Dock(TOP)
		extract:DockMargin(0, 0, 0, 8)
	end
	local detailsScroll = left:Add("DScrollPanel")
	detailsScroll:Dock(FILL)
	local details = line(detailsScroll, "", ui.detailMin)
	details:SetWrap(true)
	details:SetAutoStretchVertical(true)
	details:SetContentAlignment(7)
	details:DockMargin(0, 0, 0, ui.detailGap)
	local monitor = detailsScroll:Add("DPanel")
	monitor:Dock(TOP)
	monitor:SetPaintBackground(false)
	heading(monitor, "scavVitals")
	local trace = monitor:Add("DPanel")
	trace:Dock(TOP)
	trace:DockMargin(0, 0, 0, ui.traceGap)
	local traceTitle, flatline = L("scavEKG"), L("scavAsystole")
	function trace:Paint(w, h)
		if self.patient then med.PaintECG(0, 0, w, h, self.patient, traceTitle, flatline) end
	end
	local readout = monitor:Add("DPanel")
	readout:Dock(FILL)
	function readout:Paint(w)
		if not self.rows then return end
		local rowHeight = self.rowHeight
		for i, entry in ipairs(self.rows) do
			local y = (i - 1) * rowHeight
			surface.SetDrawColor(i % 2 == 0 and colors.rowAlt or colors.row)
			surface.DrawRect(0, y, w, rowHeight - 1)
			local labelY = w < entry.width and y + rowHeight * 0.26 or y + rowHeight / 2
			local valueY = w < entry.width and y + rowHeight * 0.73 or labelY
			draw.SimpleText(entry.label, fonts.uiSmall, ui.statsPad, labelY, colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			local drift = entry.tone == colors.critical and entry.value == readout.error
				and ix.option.Get("scavhudEffects", true) and math.sin(RealTime() * theme.effects.errorFrequency)
				* theme.effects.errorDrift or 0
			draw.SimpleText(entry.value, fonts.uiSmall, w - ui.statsPad + drift, valueY, entry.tone or colors.light,
				TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
	end
	local list = right:Add("DScrollPanel")
	list:Dock(FILL)

	local parts, selected, state = {}, 2
	local profile = med.Race(target and "human" or med.CharacterRace(LocalPlayer():GetCharacter()).id)
	local nextUpdate, oldSignature = 0, nil
	for i, definition in ipairs(med.parts) do
		local interactive = center:Add("DButton")
		interactive:SetText("")
		interactive:SetTooltip(L(definition.label))
		interactive.DoClick = function() selected, nextUpdate = i, 0 end
		function interactive:Paint(w, h)
			local part = state and state.parts[definition.id]
			local warning = part and (part.bleed > 0 or part.fracture or part.burn or part.bruise or part.frost
				or (part.hp and part.hp < 90) or (part.severity or 0) > 0)
			local flash = not IsValid(target) and med.TerminalHit and med.TerminalHit(i)
			local critical = flash or part and (part.bleed == 2 or (part.hp and part.hp < 30) or part.severity == 2)
			local tone = critical and colors.critical or warning and colors.amber or state and med.Accent(state.race) or colors.muted
			local active = selected == i or self:IsHovered()
			med.BodyPart(w, h, critical and colors.damage or warning and colors.bruised or colors.track, tone, active, definition.silhouette)
			if not part then return end
			if part.bleed > 0 then
				theme.DrawIcon("warning", w / 2, h * 0.26, colors.critical)
			end
			if part.fracture then
				theme.DrawIcon("fracture", w / 2, h * 0.50, colors.amber)
			end
			if part.burn then
				theme.DrawIcon("burn", w / 2, h * 0.75, colors.amber)
			end
			if part.frost then
				theme.DrawIcon("warning", w / 2, h * 0.76, colors.light)
			end
		end
		interactive:SetVisible(i <= #profile.parts)
		parts[i] = interactive
	end

	function exam:PerformLayout(w)
		left:SetWide(math.floor(w * ui.left))
		right:SetWide(math.floor(w * ui.right))
	end
	function center:PerformLayout(w, h)
		local centralWidth, centralHeight = profile.silhouette.w, profile.silhouette.h
		local size = math.max(0.1, math.min((w - ui.bodyGap) / centralWidth, (h - ui.bodyGap) / centralHeight))
		local x, y = (w - centralWidth * size) / 2, (h - centralHeight * size) / 2
		for i, definition in ipairs(med.parts) do
			local control = parts[i]
			control:SetVisible(i <= #profile.parts)
			control:SetPos(math.Round(x + definition.x * size), math.Round(y + definition.y * size))
			control:SetSize(math.Round(definition.w * size), math.Round(definition.h * size))
		end
	end

	local function updateDetails(definition, part)
		monitor:SetVisible(state ~= nil and not state.visual)
		if not state or not part then
			trace.patient = nil
			details:SetText(L("scavUnavailable"))
			footer:SetText(L("scavUnavailable"))
			return
		end
		local labels = {}
		local char = not target and LocalPlayer():GetCharacter()
		if char then
			labels[1] = char:GetName()
			local profile = Schema:GetResidentProfile(char)
			labels[2] = L("scavIDLine", profile.height, profile.weight, profile.age, char:GetID())
			labels[3] = ""
		end
		labels[#labels + 1] = L(definition.label)
		local noWounds = true
		if part.bleed > 0 then
			labels[#labels + 1] = L(part.bleed == 2 and "scavHeavy" or "scavBleed")
			noWounds = false
		end
		for _, flag in ipairs(med.flags) do
			if part[flag[1]] then
				local wound = flag[1] == "frost" and (definition.id == "head" and "scavFrostEars" or "scavFrostTail") or flag[2]
				labels[#labels + 1], noWounds = L(wound), false
			end
		end
		if noWounds then labels[#labels + 1] = L("scavNoWounds") end
		if not state.visual then
			labels[#labels + 1] = ""
			if part.hp ~= nil then
				labels[#labels + 1] = L("scavPartHealth", part.hp)
			elseif part.severity ~= nil then
				labels[#labels + 1] = L(part.severity == 2 and "scavPartCritical" or part.severity == 1 and "scavPartHurt" or "scavPartStable")
			end
			if state.instinct ~= nil then
				local instinct = state.instinct == 2 and "scavInstinctStress" or state.instinct == 1 and "scavInstinctAlert" or "scavInstinctCalm"
				labels[#labels + 1] = L("scavInstincts") .. " · " .. L(instinct)
			end
			if not target and state.signal ~= med.signals.ok then
				local count = 0
				for _, key in ipairs(med.symptoms) do
					if med.HasSymptom(state, key) then
						labels[#labels + 1], count = L(key), count + 1
						if count == 3 then break end
					end
				end
			end
			local showTrace = ix.option.Get("scavhudShowECG", true)
			trace.patient = showTrace and state or nil
			trace:SetVisible(showTrace)
			trace:SetTall(math.max(ui.traceMin, math.Round(ui.trace * med.scale)))
			readout.rows = med.VitalRows(state, not target and LocalPlayer())
			readout.error = L("scavTelemetryError")
			surface.SetFont(fonts.uiSmall)
			local _, textHeight = surface.GetTextSize("А")
			local rowHeight = math.max(textHeight + 4, math.Round(ui.statsMax * med.scale))
			for _, entry in ipairs(readout.rows) do
				entry.label, entry.value, entry.tone = L(entry[1]), entry[2], entry[3]
				entry.width = surface.GetTextSize(entry.label) + surface.GetTextSize(entry.value) + ui.readoutGap
				if readout:GetWide() > 0 and readout:GetWide() < entry.width then
					rowHeight = math.max(rowHeight, textHeight * 2 + 3)
				end
			end
			readout.rowHeight = rowHeight
			monitor:SetTall(math.max(ui.capMin, math.Round(ui.cap * med.scale)) + ui.capGap
				+ (showTrace and trace:GetTall() + ui.traceGap or 0) + #readout.rows * readout.rowHeight)
		else
			trace.patient = nil
		end
		details:SetText(table.concat(labels, "\n"))
		footer:SetText(state.visual and L("scavObserve") or (target and L("scavDiagnostic") or med.ChipLabel(state)))
	end

	local function updateSupplies(definition, part)
		local char = LocalPlayer():GetCharacter()
		local inventory = char and char:GetInventory()
		local candidates, ids = {}, {tostring(selected)}
		if state and part and inventory then
			for id, item in SortedPairs(inventory:GetItems()) do
				local treatment = med.treatments[item.uniqueID]
				if treatment and (not state.visual or not treatment.systemic)
					and treatment.can(state, part, definition.id) then
					candidates[#candidates + 1] = {id, treatment.name}
					ids[#ids + 1] = tostring(id)
				end
			end
		end
		local signature = table.concat(ids, ":")
		if signature == oldSignature then return end
		oldSignature = signature
		list:Clear()
		for _, candidate in ipairs(candidates) do
			local itemID, label = unpack(candidate)
			local slot = button(list, L(label), function() apply(target, itemID, selected) end)
			slot:Dock(TOP)
			slot:DockMargin(0, 0, 0, 5)
		end
		if #candidates == 0 then
			local hint = line(list, L("scavNoSupplies"), 42)
			hint:SetWrap(true)
		end
	end

	function exam:Think()
		local now = RealTime()
		if now < nextUpdate then return end
		nextUpdate = now + 0.35
		state = dataFor(target)
		local race = state and med.Race(state.race) or profile
		if race ~= profile then
			profile = race
			if not profile.parts[selected] then selected = 2 end
			center:InvalidateLayout(true)
		end
		local definition = profile.parts[selected] or profile.parts[2]
		local part = state and state.parts[definition.id]
		updateDetails(definition, part)
		updateSupplies(definition, part)
	end
	return exam
end

function med.Open(target)
	local client = LocalPlayer()
	if not IsValid(client) or not client:GetCharacter() or IsValid(ix.gui.characterMenu) then return end
	if med.CloseContext then med.CloseContext() end
	if IsValid(med.window) then
		local current = med.window.target
		med.window:Close()
		if current == target then return end
	end
	local frame = vgui.Create("DFrame")
	med.window = frame
	frame.target = target
	frame:SetSkin("scavhud")
	frame:SetTitle("")
	frame:SetDraggable(false)
	frame:SetSize(math.min(ScrW() * 0.92, ui.frameWidth * math.max(0.6, ScrH() / 1080)), math.min(ScrH() * 0.83, ui.frameHeight * math.max(0.6, ScrH() / 1080)))
	frame:Center()
	frame:DockPadding(ui.frameMarginLeft, ui.frameMarginTop, ui.frameMarginLeft, ui.frameMargin)
	frame:MakePopup()
	function frame:Paint(w, h) med.Frame(0, 0, w, h, true) end
	local start = RealTime()
	function frame:PaintOver() scanOpening(self, start) end
	function frame:OnKeyCodePressed(key)
		if key == med.Key() or key == KEY_ESCAPE then self:Close() end
	end
	heading(frame, "scavTitle")
	buildExam(frame, target)
	if target then
		med.snapshots[true] = nil
		net.Start(med.channels.inspect)
		net.WriteEntity(target)
		net.SendToServer()
		function frame:OnRemove()
			med.snapshots[true] = nil
			net.Start(med.channels.inspect)
			net.WriteEntity(NULL)
			net.SendToServer()
		end
	end
	med.Sound("open")
end

function PLUGIN:PlayerButtonDown(client, key)
	if client == LocalPlayer() and key == med.Key() and IsFirstTimePredicted() and not gui.IsGameUIVisible()
		and not IsValid(ix.gui.menu) then
		med.Open()
	end
end

function PLUGIN:GetPlayerEntityMenu(target, options)
	if target ~= LocalPlayer() and target:Alive() then
		options[L("scavInspect")] = function() med.Open(target) end
	end
end

function PLUGIN:CreateItemInteractionMenu(_, menu)
	menu:SetSkin("scavhud")
end

function PLUGIN:PlayerBindPress(client, bind, pressed)
	if ix.cityRegistry and ix.cityRegistry.IsFocused and ix.cityRegistry.IsFocused() then return end
	if not IsValid(client) then return end
	if bind == "+menu_context" or bind == "menu_context" then
		if pressed and med.ToggleContext and med.ToggleContext() then return true end
		return
	end
	if bind ~= "gm_showhelp" or not pressed or not client:GetCharacter() or IsValid(ix.gui.characterMenu) then return end
	if IsValid(ix.gui.menu) then ix.gui.menu:Remove() else vgui.Create("ixMenu") end
	return true
end

local function stylesForMenu(menu)
	menu:SetSkin("scavhud")
	local function styleTab(control, fallback)
		if control.scavStyled then return end
		control.scavStyled = true
		local label = control:GetText()
		if not label or label == "" then
			label = L(fallback or control.name or "return")
			control:SetText(label, true)
		end
		control:SetFont(fonts.uiBold)
		if not control.sectionParent then control:SetTall(math.max(ui.navMin, math.Round(ui.navTall * med.scale))) end
		control:SetTextColor(colors.light)
		control.OnCursorEntered = function() med.Sound("hover", 0.055) end
		control.OnCursorExited = function() end
		-- Рисуем заголовок вместе с кнопкой. Helix выводит навигацию через PaintManual.
		function control:Paint(w, h)
			local selected = self.GetSelected and self:GetSelected()
			local hovered = self:IsHovered()
			local accent = colors.copper
			surface.SetDrawColor(selected and colors.navSelected or hovered and colors.navHover or colors.nav)
			surface.DrawRect(0, 0, w, h - 2)
			surface.SetDrawColor(selected and accent or colors.line)
			surface.DrawRect(0, h - 2, w, 1)
			if selected then
				surface.DrawRect(0, 0, ui.navMarker, h - 2)
				surface.DrawLine(13, h / 2 - 3, 17, h / 2)
				surface.DrawLine(17, h / 2, 13, h / 2 + 3)
			end
			local x = self.sectionParent and ui.navSectionText or ui.navText
			local title = self:GetText()
			draw.SimpleText(title and title ~= "" and title or label, fonts.uiBold, x, h / 2,
				self:GetDisabled() and colors.muted or colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			return true
		end
	end
	local footer = 0
	for _, control in ipairs(menu.buttons:GetChildren()) do
		if control.PaintBackground and control.DoClick then
			footer = footer + 1
			styleTab(control, footer == 1 and "return" or "characters")
		end
	end
	for _, control in ipairs(menu.tabs.buttons) do styleTab(control) end
	local started, paint = RealTime(), menu.PaintOver
	function menu:PaintOver(w, h)
		if paint then paint(self, w, h) end
		scanOpening(self, started)
	end
	med.Sound("tape", 0.14)
	med.Sound("open")
end

function PLUGIN:CreateMenuButtons(tabs)
	tabs.scavMedical = {Create = function(_, container) buildExam(container) end}
	if med.BuildJournal then tabs.scavJournal = {Create = function(_, container) med.BuildJournal(container) end} end
	local menu = ix.gui.menu
	timer.Simple(0.01, function()
		if IsValid(menu) and ix.gui.menu == menu and IsValid(menu.tabs) then stylesForMenu(menu) end
	end)
end

local function styleDirectory(container)
	for _, control in ipairs(container:GetChildren()) do
		if control:GetName() == "DTextEntry" then
			control:SetFont(fonts.ui)
			control:SetPlaceholderText(L("scavSearch"))
		elseif control:GetName() == "DListView" then
			control:SetDataHeight(math.max(ui.rosterRowMin, math.Round(ui.rosterRow * med.scale)))
			control:SetHeaderHeight(math.max(ui.rosterHeaderMin, math.Round(ui.rosterHeader * med.scale)))
			local titles = {"scavPlayer", "scavDepartment", "scavJob", "scavPing"}
			for i, column in ipairs(control.Columns) do
				if titles[i] then
					local title = L(titles[i])
					column.Header:SetText(title)
					function column.Header:Paint(w, h)
						med.Header(title, 0, 0, w - 1, h, fonts.uiSmall)
						return true
					end
				end
			end
			local add = control.AddLine
			function control:AddLine(...)
				local row = add(self, ...)
				for _, label in ipairs(row.Columns) do label:SetTextColor(colors.light); label:SetFont(fonts.uiSmall) end
				local _, _, _, ping = ...
				if #row.Columns >= 4 then row:SetSortValue(4, tonumber(ping) or 0) end
				function row:Paint(w, h) derma.SkinHook("Paint", "ListViewLine", self, w, h) end
				return row
			end
		elseif control:GetName() == "DLabel" then
			control:SetFont(fonts.ui)
			control:SetTextColor(colors.light)
		end
	end
end

local function styleCharacter(container)
	local info = container.infoPanel
	if not IsValid(info) then return end
	info:DockMargin(8, 4, 0, 0)
	info:SetWide(container:GetWide() * 0.59)
	local holder = container
	if theme.DrawDossier then
		local device = theme.device
		holder = container:Add("DPanel")
		holder:Dock(FILL)
		holder:DockPadding(device.dossierInset, device.dossierTop, device.dossierInset, device.dossierBottom)
		local character = LocalPlayer():GetCharacter()
		local form, serial, stamp = L("scavDeviceForm"), L("scavDeviceSerial", character:GetID()), L("scavDeviceStamp")
		local label, frequency = L("scavDeviceFile"), L("scavDevice50Hz")
		function holder:Paint(w, h)
			theme.DrawDossier(w, h, form, serial, stamp)
			draw.SimpleText(label, fonts.uiSmall, device.dossierInset, 32, colors.paperInk)
			draw.SimpleText(frequency, fonts.uiSmall, device.dossierInset, h - 24, colors.paperInk)
		end
	end
	local model = holder:Add("DModelPanel")
	model:Dock(FILL)
	model:DockMargin(0, 0, 4, 0)
	model:SetFOV(33)
	model:SetModel(LocalPlayer():GetModel())
	model:SetCamPos(Vector(123, 0, 55))
	model:SetLookAt(Vector(0, 0, 40))
	model:SetMouseInputEnabled(false)
	function model:LayoutEntity(entity) entity:SetAngles(Angle(0, math.sin(RealTime() * 0.48) * 23, 0)) end

	local select = container.info.OnSelected
	container.info.OnSelected = function(tab, panel)
		if select then select(tab, panel) end
		if IsValid(ix.gui.menu) then ix.gui.menu:SetCharacterOverview(false) end
		local path = LocalPlayer():GetModel()
		if model:GetModel() ~= path then model:SetModel(path) end
		local live, preview = LocalPlayer(), model:GetEntity()
		if IsValid(preview) then
			preview:SetSkin(live:GetSkin())
			for i = 0, live:GetNumBodyGroups() - 1 do preview:SetBodygroup(i, live:GetBodygroup(i)) end
		end
	end

	if IsValid(info.name) then info.name:SetFont(fonts.uiTitle) end
	if IsValid(info.description) then info.description:SetFont(fonts.ui) end
	if IsValid(info.characterInfo) then
		for _, row in ipairs(info.characterInfo:GetChildren()) do
			for _, label in ipairs(row:GetChildren()) do
				if label.SetFont then label:SetFont(fonts.ui) end
			end
		end
	end
	if IsValid(info.attributes) then
		for _, bar in ipairs(info.attributes:GetChildren()) do
			if bar.bar and bar.GetMax then
				bar.bar.Paint = function(_, w, h) med.Track(0, 0, w, h, bar:GetValue() / math.max(1, bar:GetMax()), med.Accent(), true) end
				bar.label:SetFont(fonts.ui)
				bar.label:SetTextColor(colors.light)
			end
		end
	end
	heading(info, "scavMedical")
	local chipStatus = line(info, L("scavUnavailable"), 53)
	chipStatus:SetWrap(true)
	chipStatus:SetContentAlignment(7)
	function chipStatus:Think()
		if RealTime() < (self.nextFormat or 0) then return end
		self.nextFormat = RealTime() + 0.5
		local state = med.Own()
		if IsValid(info.time) then
			info.time:SetVisible(state ~= nil and med.DisplayMode(state.signal, "time") == "numeric"
				and (not med.terminal or med.HasTerminalDevice(state, "pda")))
		end
		if state then self:SetText(med.ChipLabel(state)) end
	end
end

function PLUGIN:MenuSubpanelCreated(name, container)
	local title = L(tabTitles[name] or name)
	local paint = container.Paint
	function container:Paint(w, h)
		if paint then paint(self, w, h) end
		theme.DrawPanel(0, 0, w, h, title)
	end
	container:DockPadding(ui.layoutInset, math.max(ui.layoutTopMin, math.Round(ui.layoutTop * med.scale)), ui.layoutInset, ui.layoutInset)
	if name == "scoreboard" then
		styleDirectory(container)
	elseif name == "you" then
		styleCharacter(container)
	end
end
