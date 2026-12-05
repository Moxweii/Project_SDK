local med = PLUGIN.medical
local terminal, theme = med.terminal, med.theme
local colors, fonts, device = theme.colors, theme.fonts, theme.device
local display = {hit = {}, journal = {}, lamps = {}}
med.terminalView = display
local editor, scanPanel, scanID, journalPanel
local enabled, disabled, alarm = "+", "–", "!"
local boot = {"scavDeviceBootChip", "scavDeviceBootSensors", "scavDeviceBootPulse"}

function med.ClearTerminal()
	if display.hum then display.hum:Stop() end
	display.hum = nil
	if IsValid(editor) then editor:Remove() end
	if IsValid(scanPanel) then scanPanel:Remove() end
end

function med.TerminalThink(client, state, now, audible)
	local loopWanted = audible and state and state.dead ~= 1 and state.signal == med.signals.ok
		and ix.option.Get("scavhudSounds", true) and ix.option.Get("scavhudHum", false)
	if loopWanted then
		if not display.hum then
			display.hum = CreateSound(client, "project_sdk/scavhud/hum.wav")
			display.nextHum = 0
		end
		if display.hum and now >= display.nextHum then
			display.hum:Stop()
			display.hum:PlayEx(0.055, 100)
			display.nextHum = now + 5.96
		end
	elseif display.hum then
		display.hum:Stop()
		display.hum = nil
	end
	if not state then
		display.id, display.dead, display.condition, display.lastHit = nil, false, nil, nil
		return
	end

	local dead = state.dead == 1
	if display.id ~= state.id or (display.dead and not dead) then
		display.id, display.bootAt, display.deathAt = state.id, now, nil
		display.condition, display.trailing = state.condition, state.condition
		display.nextMessage, display.message = now + math.Rand(100, 160), nil
		display.nextHeartbeat, display.lastHit = now, nil
		table.Empty(display.hit)
	elseif dead and not display.dead then
		display.deathAt = now
	end
	display.dead = dead
	local elapsed = now - display.bootAt
	local step = math.floor(elapsed / device.bootStep) + 1
	local key
	if step <= #boot and not dead then
		key = state.signal == med.signals.ok and boot[step] or
			step == 1 and (state.chipStatus == med.chipStatus.removed and "scavDeviceBootAbsent" or "scavDeviceBootError")
	end
	if now >= display.nextMessage then
		display.nextMessage = now + math.Rand(135, 250)
		if audible and state.signal == med.signals.ok and not dead then
			display.message = L(state.food and state.food < 32 and "scavDeviceEat" or "scavDeviceCheck")
			display.messageUntil = now + 4
		end
	end
	if key ~= display.bootKey then display.bootKey, display.bootText = key, key and L(key) end
	if display.message and now >= display.messageUntil then display.message = nil end

	local value = state.condition
	if value ~= nil and display.condition ~= nil then
		if value < display.condition then display.trailUntil = now + device.trailDelay end
		display.trailing = math.max(value, display.trailing or value)
		if now >= (display.trailUntil or 0) then display.trailing = math.Approach(display.trailing, value, FrameTime() * 38) end
	else
		display.trailing = value
	end
	display.condition = value
	display.shock = med.HasSymptom(state, "scavFeelFaint") or med.HasSymptom(state, "scavFeelBlackout")
	display.alert = display.shock or (value ~= nil and value < 32)
	if audible and not dead and display.alert and now >= display.nextHeartbeat then
		med.Sound("heartbeat", display.shock and 0.18 or 0.11)
		display.nextHeartbeat = now + 0.88
	end

	local pace = math.min(client:GetVelocity():Length2D() / 210, 1)
	display.sway = Lerp(math.min(FrameTime() * 9, 1), display.sway or 0, pace)
end

net.Receive(terminal.hit, function()
	local id, mask = net.ReadUInt(32), net.ReadUInt(8)
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter()
	if not character or character:GetID() ~= id then return end
	local now = RealTime()
	for index = 1, #med.parts do
		if bit.band(mask, bit.lshift(1, index - 1)) ~= 0 then display.hit[index] = now end
	end
	display.lastHit = now
end)

function med.TerminalHit(index)
	return ix.option.Get("scavhudEffects", true) and RealTime() - (display.hit[index] or -10) < device.hitTime
end

local function centered(text, x, y, tone, font)
	draw.SimpleText(text, font or fonts.uiSmall, x, y, tone, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

function med.TerminalPosition(w, h)
	local x, y = ix.option.Get("scavhudAnchorX", -1), ix.option.Get("scavhudAnchorY", -1)
	if x >= 0 and y >= 0 then return x * math.max(0, ScrW() - w), y * math.max(0, ScrH() - h) end
end

function med.EditHUD()
	if IsValid(editor) then return end
	local frame = vgui.Create("DFrame")
	editor = frame
	frame:SetSkin("scavhud")
	frame:SetTitle(L("scavDeviceMove"))
	local w, h = math.max(265, 300 * med.scale), math.max(106, 115 * med.scale)
	frame:SetSize(w, h)
	local x, y = med.TerminalPosition(w, h)
	frame:SetPos(x or 18, y or ScrH() - h - 18)
	frame:SetScreenLock(true)
	frame:MakePopup()
	local help = frame:Add("DLabel")
	help:SetFont(fonts.uiSmall)
	help:SetText(L("scavDeviceMoveHint"))
	help:SetTextColor(colors.light)
	help:Dock(TOP)
	local buttons = frame:Add("DPanel")
	buttons:SetPaintBackground(false)
	buttons:Dock(BOTTOM)
	buttons:SetTall(32)
	local save = buttons:Add("DButton")
	save:SetText(L("scavDeviceSave"))
	save:Dock(RIGHT)
	save:SetWide(w / 2 - 8)
	save.DoClick = function()
		local px, py = frame:GetPos()
		ix.option.Set("scavhudAnchorX", math.Clamp(px / math.max(1, ScrW() - w), 0, 1))
		ix.option.Set("scavhudAnchorY", math.Clamp(py / math.max(1, ScrH() - h), 0, 1))
		frame:Remove()
	end
	local reset = buttons:Add("DButton")
	reset:SetText(L("scavDeviceReset"))
	reset:Dock(FILL)
	reset.DoClick = function()
		ix.option.Set("scavhudAnchorX", -1)
		ix.option.Set("scavhudAnchorY", -1)
		frame:Remove()
	end
end

function med.TerminalBody(state, x, y, scale)
	if not ix.option.Get("scavhudEffects", true) or RealTime() - (display.lastHit or -10) >= device.hitTime then return end
	local profile = med.Race(state.race)
	local miniature = scale * device.hitMiniature
	local dx = x - profile.silhouette.w * miniature
	for index, part in ipairs(profile.parts) do
		surface.SetDrawColor(med.TerminalHit(index) and colors.critical or colors.caseWear)
		surface.DrawRect(dx + part.x * miniature, y + part.y * miniature, math.max(1, part.w * miniature - 1),
			math.max(1, part.h * miniature - 1))
	end
end

-- Кэш корпуса создаётся до HUDPaint, вне активной проекции HUD.
function PLUGIN:PreRender()
	if med.Own() then theme.CacheDevice() end
end

function med.TerminalDraw(state, x, y, w, h, scale, view)
	local now = RealTime()
	local effects = ix.option.Get("scavhudEffects", true)
	local compact = ix.option.Get("scavhudMinimum", false)
	local sway = effects and (display.sway or 0) or 0
	local impact = effects and math.max(0, 1 - (now - (display.lastHit or -10)) / device.hitTime) or 0
	local accent = display.shock and effects and colors.ash or med.Accent(state.race)
	local tone = view.tone == colors.muted and accent or view.tone or accent
	local oldAlpha = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
	surface.SetAlphaMultiplier(oldAlpha * ix.option.Get("scavhudOpacity", 1))
	-- Координаты HUD остаются двумерными, включая покачивание и толчок.
	x = math.Clamp(x + math.sin(now * 12) * sway * scale + math.sin(now * 63) * impact * device.swing * scale,
		0, math.max(0, ScrW() - w))
	y = math.Clamp(y + math.cos(now * 18) * sway * scale, 0, math.max(0, ScrH() - h))
	theme.DrawDevice(x, y, w, h)
	local inset = math.max(12 * scale, w * 0.045)
	local left, right = x + inset, x + w - inset
	local footer = y + math.min(h * 0.91, h - (view.lampHeight or 12) * 0.5 - 1)
	local header = y + math.max(h * 0.075, (view.modelHeight or 14) * 0.5 + 1)
	draw.SimpleText(view.deviceModel, fonts.uiBold, left, header, colors.paper, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if not compact then
		draw.SimpleText(view.deviceMark, fonts.uiSmall, right, header, colors.ash, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end
	for index = 1, 4 do
		local lit = index == 1 and state.dead ~= 1 or index == 2 and state.chipType ~= 0 and state.chipStatus ~= med.chipStatus.removed
			or index == 3 and state.signal == med.signals.ok and state.dead ~= 1 or index == 4 and display.alert and state.dead ~= 1
		local lx = x + w * ((index - 0.5) / 4)
		local lampTone = lit and (index == 4 and colors.critical or accent) or colors.ash
		local lampX = lx - w * 0.105
		local lampSize = math.max(3, h * 0.046)
		surface.SetDrawColor(colors.caseshadow)
		surface.DrawRect(lampX - lampSize / 2 - 1, footer - lampSize / 2 - 1, lampSize + 2, lampSize + 2)
		surface.SetDrawColor(lit and lampTone or colors.caseWearDim)
		surface.DrawRect(lampX - lampSize / 2, footer - lampSize / 2, lampSize, lampSize)
		if ix.option.Get("scavhudContrast", false) then
			centered(lit and (index == 4 and alarm or enabled) or disabled, lampX, footer, lit and colors.shadow or colors.light)
		end
		centered(display.lamps[index], lx + w * 0.014, footer, lampTone)
	end

	local top, screenHeight = y + h * 0.18, h * 0.62
	if state.dead == 1 then
		local fraction = effects and math.max(0, 1 - (now - (display.deathAt or now - device.deathTime)) / device.deathTime) or 0
		if fraction > 0 then
			surface.SetDrawColor(colors.light)
			surface.DrawRect(left + (w - inset * 2) * (1 - fraction) / 2, y + h / 2, (w - inset * 2) * fraction, 2)
		end
	elseif display.bootText then
		centered(display.bootText, x + w / 2, top + screenHeight / 2, accent)
	else
		if effects then
			med.Texture(left, top, w - inset * 2, screenHeight, true)
			surface.SetDrawColor(colors.glassEdge)
			surface.DrawLine(left, top + 2, left, top + screenHeight - 2)
			surface.SetDrawColor(colors.glassBlue)
			surface.DrawLine(right, top + 2, right, top + screenHeight - 2)
		end
		draw.SimpleText(view.tag, fonts.small, left, top + screenHeight * 0.15, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(view.exam, fonts.small, right, top + screenHeight * 0.15, colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		local barWidth = right - left - view.percentWidth
		if effects and (display.trailing or 0) > view.condition then
			local start = barWidth * math.Clamp(view.condition / 100, 0, 1)
			local width = barWidth * math.Clamp(display.trailing / 100, 0, 1) - start
			theme.DrawSegBar(left, top + screenHeight * 0.40, barWidth, math.max(2, 5 * scale), view.condition / 100, tone)
			surface.SetDrawColor(colors.light)
			surface.DrawRect(left + start, top + screenHeight * 0.40, width, math.max(2, 5 * scale))
		else
			theme.DrawSegBar(left, top + screenHeight * 0.40, barWidth, math.max(2, 5 * scale), view.condition / 100, tone)
		end
		draw.SimpleText(view.percent, fonts.small, right, top + screenHeight * 0.44, colors.light, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		if impact > 0 then med.TerminalBody(state, right, top + screenHeight * 0.48, scale) end
		local line = display.message and not compact and not display.alert and display.message or view.status
		draw.SimpleText(line, fonts.small, left, top + screenHeight * 0.69, tone, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		if view.instincts and not compact then
			draw.SimpleText(view.instincts, fonts.small, left, top + screenHeight * 0.93, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
		if effects and (impact > 0 or display.shock) then
			surface.SetDrawColor(colors.ash.r, colors.ash.g, colors.ash.b, display.shock and 54 or 25)
			for index = 1, device.noiseRows do
				local row = (index * 0.187 + now * device.flicker) % 1
				local start = index % 2 == 0 and left or right - barWidth * 0.12
				surface.DrawRect(start, top + screenHeight * row, barWidth * 0.12, 1)
			end
		end
	end
	surface.SetAlphaMultiplier(oldAlpha)
end

local function scanAction(action, id)
	net.Start(terminal.request)
	net.WriteUInt(action, 2)
	net.WriteUInt(id, 32)
	net.SendToServer()
end

function med.RequestScan(target)
	if not IsValid(target) then return end
	net.Start(terminal.request)
	net.WriteUInt(0, 2)
	net.WriteEntity(target)
	net.SendToServer()
end

local function closeScan()
	if IsValid(scanPanel) then scanPanel:Remove() end
	scanPanel = nil
end

local function scanWindow()
	closeScan()
	local frame = vgui.Create("DFrame")
	scanPanel = frame
	frame:SetSkin("scavhud")
	frame:SetTitle(L("scavScanTitle"))
	frame:SetSize(device.scanWidth, device.scanHeight)
	frame:Center()
	frame:MakePopup()
	frame.OnClose = function() if scanID then scanAction(2, scanID) end end
	return frame
end

net.Receive(terminal.update, function()
	local event, id = net.ReadUInt(3), net.ReadUInt(32)
	if event == 0 then
		local doctor = net.ReadEntity()
		if not IsValid(doctor) then return end
		scanID = id
		scanPanel = Derma_Query(L("scavScanConsent", doctor:GetCharacter() and doctor:GetCharacter():GetName() or doctor:Name()), L("scavScanTitle"),
			L("scavScanAccept"), function() scanAction(1, id) end,
			L("scavScanCancel"), function() scanAction(2, id) end)
		if IsValid(scanPanel) then scanPanel:SetSkin("scavhud") end
	elseif event == 1 then
		scanID = id
		local frame = scanWindow()
		local label = frame:Add("DLabel")
		label:Dock(FILL)
		label:SetContentAlignment(5)
		label:SetText(L("scavScanWait"))
		label:SetFont(fonts.ui)
		label:SetTextColor(colors.light)
	elseif scanID == id then
		if event == 2 then
			local finish = net.ReadFloat()
			local frame = scanWindow()
			local bar = frame:Add("DPanel")
			bar:Dock(FILL)
			local previous, status
			function bar:Paint(w, h)
				local fraction = math.Clamp(1 - (finish - CurTime()) / terminal.scanTime, 0, 1)
				local percent = math.floor(fraction * 100)
				if previous ~= percent then previous, status = percent, L("scavScanRunning", percent) end
				centered(status, w / 2, h * 0.35, colors.light, fonts.uiBold)
				theme.DrawSegBar(w * 0.12, h * 0.62, w * 0.76, 8, fraction, med.Accent())
			end
		else
			scanID = nil
			closeScan()
			LocalPlayer():NotifyLocalized(event == 3 and "scavScanReady" or event == 5 and "scavScanPatientDone" or "scavScanEnded")
		end
	end
end)

local journalFilters = {
	{"all", "scavJournalAll"}, {"civic", "scavJournalCity", colors.copper},
	{"medical", "scavJournalMedical", colors.green}, {"chip", "scavJournalChip", colors.steel}
}
local journalCategories = {}
for _, pair in ipairs(journalFilters) do journalCategories[pair[1]] = pair end

local function populateJournal(panel)
	local list, ui = panel.records, ix.wagtailServiceUI
	local oldScroll = list:GetVBar():GetScroll()
	list:Clear()
	local char = LocalPlayer():GetCharacter()
	local shown = 0
	for _, row in ipairs(char and display.journalID == char:GetID() and display.journal or {}) do
		if panel.filter == "all" or panel.filter == row.category then
			shown = shown + 1
			local category = journalCategories[row.category]
			local box = list:Add("DPanel")
			box:Dock(TOP)
			box:DockPadding(ui.Scale(12), ui.Scale(7), ui.Scale(10), ui.Scale(8))
			box:DockMargin(0, 0, 0, 3)
			box:SetTall(ui.Scale(56))
			local fill = shown % 2 == 0 and colors.tile or colors.tray
			function box:Paint(w, h)
				ui.Box(w, h, fill, colors.slotEdge)
				ui.Rect(0, 0, 2, h, category[3])
			end
			local header = ui.Label(box, L(category[2]) .. "  /  " .. row.date, fonts.uiSmall, category[3])
			header:Dock(TOP)
			header:SetTall(ui.Scale(19))
			local text = ui.Label(box, row.text, fonts.ui, colors.light)
			text:Dock(TOP)
			function text:OnSizeChanged(_, height)
				box:SetTall(ui.Scale(34) + height)
			end
		end
	end
	if shown == 0 then
		local label = ui.Label(list, L("scavJournalEmpty"), fonts.ui, colors.muted)
		label:Dock(TOP)
		label:DockMargin(ui.Scale(12), ui.Scale(8), 0, 0)
	end
	list:InvalidateLayout(true)
	list:GetVBar():SetScroll(oldScroll)
end

function med.BuildJournal(parent)
	local ui = ix.wagtailServiceUI
	local panel = parent:Add("DPanel")
	panel:Dock(FILL)
	panel:SetPaintBackground(false)
	panel.filter = "all"
	journalPanel = panel
	local tabs, buttons = panel:Add("DPanel"), {}
	tabs:Dock(TOP)
	tabs:DockMargin(0, 0, 0, ui.Scale(8))
	tabs:SetTall(ui.Scale(35))
	tabs:SetPaintBackground(false)
	panel.records = ui.Scroll(panel:Add("DScrollPanel"))
	panel.records:Dock(FILL)
	for _, filter in ipairs(journalFilters) do
		local button = ui.Button(tabs:Add("DButton"), L(filter[2]))
		button:DockMargin(0, 0, ui.Scale(5), 0)
		button:Dock(LEFT)
		button:SizeToContentsX(ui.Scale(28))
		button.wagtailActive = panel.filter == filter[1]
		buttons[filter[1]] = button
		function button:DoClick()
			panel.filter = filter[1]
			for key, item in pairs(buttons) do item.wagtailActive = key == panel.filter end
			panel.records:GetVBar():SetScroll(0)
			populateJournal(panel)
		end
	end
	populateJournal(panel)
	function panel:Think()
		if not self:IsVisible() then return end
		local char = LocalPlayer():GetCharacter()
		local id = char and char:GetID()
		if self.characterID ~= id then
			self.characterID, self.nextPull = id, 0
			populateJournal(self)
		end
		if not id or RealTime() < (self.nextPull or 0) then return end
		self.nextPull = RealTime() + 5
		net.Start(terminal.journal)
		net.SendToServer()
	end
end

net.Receive(terminal.journal, function()
	local id, count = net.ReadUInt(32), net.ReadUInt(6)
	local char = LocalPlayer():GetCharacter()
	if not char or id ~= char:GetID() then return end
	local rows = {}
	for index = 1, count do
		local date = net.ReadString()
		if net.ReadBool() then
			rows[#rows + 1] = {date = date, category = "civic", text = net.ReadString()}
		else
			local event, part = net.ReadUInt(5), net.ReadUInt(4)
			local label = terminal.eventLabels[event]
			if label then
				local text = L(label) .. (med.parts[part] and " / " .. L(med.parts[part].label) or "")
				rows[#rows + 1] = {date = date, category = terminal.JournalCategory(event), text = text}
			end
		end
	end
	local changed = display.journalID ~= id or #rows ~= #display.journal
	if not changed then
		for i, row in ipairs(rows) do
			local previous = display.journal[i]
			if row.date ~= previous.date or row.category ~= previous.category or row.text ~= previous.text then changed = true break end
		end
	end
	display.journalID, display.journal = id, rows
	if changed and IsValid(journalPanel) then populateJournal(journalPanel) end
end)
