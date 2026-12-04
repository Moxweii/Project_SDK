local med = PLUGIN.medical
local theme = med.theme
local colors, fonts, ui, fx = theme.colors, theme.fonts, theme.hud, theme.effects
local fieldCount, maskSize = #med.fields, #med.fields + #med.parts
med.snapshots = {}
local snapshots = med.snapshots
local history, ringSize, cursor = {}, 120, 0
local nextVitals, nextRequest, nextSample = 0, 0, 0
local nextAlarm, nextClick, nextHead = 0, 0, 0
local nextColdBreath = 0
local view = {date = "", ammo = "", symptoms = {}, condition = 0}
local hidden = {CHudHealth = true, CHudBattery = true, CHudAmmo = true, CHudSecondaryAmmo = true}
local notices, oldNotify, notifyWrapper = {}, nil, nil

local function isActive()
	if ix.cityRegistry and ix.cityRegistry.IsFocused and ix.cityRegistry.IsFocused() then return false end
	local client = LocalPlayer()
	return ix.option.Get("scavhudEnabled", true) and IsValid(client) and client:GetCharacter() ~= nil
end

local function menuOpen()
	return IsValid(ix.gui.characterMenu) or IsValid(ix.gui.menu) or IsValid(med.window)
end

function med.Own()
	local client = LocalPlayer()
	local char = IsValid(client) and client:GetCharacter()
	local state = snapshots[false]
	if char and state and state.id == char:GetID() then return state end
end

local function readDelta()
	local other = net.ReadBool()
	local id = net.ReadUInt(32)
	if id == 0 then snapshots[other] = nil return end
	local target = net.ReadEntity()
	local visual = net.ReadBool()
	local signal = net.ReadUInt(2)
	local dosimeter = net.ReadBool()
	local race = med.Race(net.ReadUInt(1)).id
	local devices = med.terminal and net.ReadUInt(2) or 0
	local mask = net.ReadUInt(maskSize)
	local state = snapshots[other]
	if not state or state.id ~= id or state.visual ~= visual or state.target ~= target or state.signal ~= signal
		or state.dosimeter ~= dosimeter or state.race ~= race or state.devices ~= devices then
		state = {parts = {}, id = id, visual = visual, target = target, signal = signal, dosimeter = dosimeter, devices = devices, race = race}
		snapshots[other] = state
	end
	for i, field in ipairs(med.fields) do
		if bit.band(mask, bit.lshift(1, i - 1)) ~= 0 then state[field[1]] = net.ReadUInt(field[2]) end
	end
	local showHP = not visual and med.DisplayMode(signal, "hp") == "numeric"
	for i, definition in ipairs(med.Race(race).parts) do
		if bit.band(mask, bit.lshift(1, fieldCount + i - 1)) ~= 0 then
			local part = state.parts[definition.id] or {}
			state.parts[definition.id] = part
			med.DecodePart(part, net.ReadUInt(med.partBits), not showHP, not visual and not showHP)
		end
	end
	state.version = (state.version or 0) + 1
end

net.Receive(med.channels.state, function()
	for i = 1, net.ReadUInt(2) do readDelta() end
end)

local function catchNotice(message)
	if not isActive() or ix.option.Get("chatNotices", false) or menuOpen() then
		return oldNotify(message)
	end
	local text = tostring(message):utf8sub(1, 150)
	local state = med.Own()
	if state and med.DisplayMode(state.signal, "prefix") ~= "hidden" then text = L("scavRecord", text) end
	table.insert(notices, 1, {text = text, start = RealTime(), count = 0, lines = {}})
	if #notices > 3 then table.remove(notices) end
end

function PLUGIN:OnLoaded()
	oldNotify = ix.util.Notify == self.scavNotify and self.scavNotifyBase or ix.util.Notify
	notifyWrapper = catchNotice
	self.scavNotify, self.scavNotifyBase = notifyWrapper, oldNotify
	ix.util.Notify = notifyWrapper
end

function PLUGIN:OnUnload()
	if med.CloseArrestUI then med.CloseArrestUI() end
	if med.ClearTerminal then med.ClearTerminal() end
	if med.CloseContext then med.CloseContext() end
	if med.CloseExtractionUI then med.CloseExtractionUI() end
	if ix.util.Notify == notifyWrapper then ix.util.Notify = oldNotify end
	local panel = med.window
	if IsValid(panel) then panel:Remove() end
end

local function updateSymptoms(state)
	local symptoms = view.symptoms
	table.Empty(symptoms)
	for _, key in ipairs(med.symptoms) do
		if med.HasSymptom(state, key) then symptoms[#symptoms + 1] = L(key) end
		if #symptoms == 3 then break end
	end
	if med.SurvivalReadout and #symptoms < 3 then
		local signs = med.SurvivalReadout(state.wellbeing)
		for index, key in ipairs(med.survivalSigns) do
			if bit.band(signs, bit.lshift(1, index - 1)) ~= 0 then symptoms[#symptoms + 1] = L(key) end
			if #symptoms == 3 then break end
		end
	end
	if #symptoms == 0 then symptoms[1] = L("scavFeelStill") end
end

function med.ConditionMessage(state)
	local profile = med.Race(state.race)
	if state.dead == 1 then return "scavAsystole", colors.critical end
	if state.conscious <= 0 then return "scavSignalUnconscious", colors.critical end
	if state.loss > 0 then
		return "scavSignalBlood", (state.blood < profile.blood * 0.7 or state.loss >= 900) and colors.critical or colors.amber
	end
	if state.condition < 28 or state.spo < 83 or state.blood < profile.blood * 0.54 then return "scavSignalCritical", colors.critical end
	if state.dose and state.dose >= profile.rad.warn then return "scavSignalDose", colors.radiation end
	if state.water and state.water <= 27 then return "scavSurvivalDrink", colors.amber end
	if state.food and state.food <= 22 then return "scavSurvivalEat", colors.amber end
	if med.SurvivalReadout then
		local _, conditions = med.SurvivalReadout(state.wellbeing)
		for index, label in ipairs(med.survivalConditions) do
			if bit.band(conditions, bit.lshift(1, index - 1)) ~= 0 then return label, colors.amber end
		end
	end
	if state.spo <= 92 or math.abs(state.temp - profile.temp) >= 12 or state.pain >= 35 or state.blood < profile.blood * 0.7 then
		return "scavSignalVitals", colors.amber
	end
	return "scavSignalOK", colors.muted
end

local function writeHUD(client, state)
	med.UpdateFonts()
	local key = input.GetKeyName(med.Key())
	view.exam = L("scavExamKey", key and key:upper() or "H")
	view.pending = L("scavChipWait")
	view.self = L("scavSelf")
	view.monitor = L("scavChipLine")
	local scale = med.scale
	surface.SetFont(fonts.small)
	local examWidth = surface.GetTextSize(view.exam)
	view.pendingWidth = surface.GetTextSize(view.pending)
	view.look = L("scavLook")
	if med.terminalView then
		local device = med.terminalView
		view.deviceMark, view.deviceModel = L("scavDeviceMark"), L("scavDeviceModel")
		device.lamps[1], device.lamps[2] = L("scavLampPower"), L("scavLampChip")
		device.lamps[3], device.lamps[4] = L("scavLampLink"), L("scavLampAlert")
		surface.SetFont(fonts.uiSmall)
		local _, lampHeight = surface.GetTextSize(device.lamps[1])
		view.lampHeight = lampHeight
		surface.SetFont(fonts.uiBold)
		local modelWidth, modelHeight = surface.GetTextSize(view.deviceModel)
		view.modelHeight = modelHeight
		surface.SetFont(fonts.uiSmall)
		view.hardwareWidth = 0
		for _, label in ipairs(device.lamps) do
			local width = surface.GetTextSize(label) + theme.device.lampGap * scale
			view.hardwareWidth = math.max(view.hardwareWidth, width * 4)
		end
		view.hardwareWidth = math.max(view.hardwareWidth,
			surface.GetTextSize(view.deviceMark) + modelWidth + 35 * scale)
		surface.SetFont(fonts.small)
	end
	view.ammo = ""
	local weapon = client:GetActiveWeapon()
	if client:Alive() and IsValid(weapon) and weapon.DrawAmmo ~= false and weapon:GetPrimaryAmmoType() >= 0 then
		local count = client:GetAmmoCount(weapon:GetPrimaryAmmoType())
		local name = language.GetPhrase(weapon:GetPrintName()):utf8sub(1, 26)
		view.ammo = weapon:Clip1() >= 0 and L("scavAmmo", name, weapon:Clip1(), count) or L("scavReserve", name, count)
		view.ammoWidth = surface.GetTextSize(view.ammo) + 20 * scale
	end
	view.lookTarget = nil
	local target = client:GetEyeTraceNoCursor().Entity
	if IsValid(target) and client:GetPos():DistToSqr(target:GetPos()) <= 128 ^ 2 then
		local registry = ix.cityRegistry
		local department = registry and registry.Department and registry.Department(target)
		if med.arrest and target:GetNW2Bool("wagtailRescueBody", false) then
			view.lookTarget, view.look = target, L("scavArrestInteract")
		elseif department then
			local useKey = input.LookupBinding("+use")
			view.lookTarget, view.look = target, L("scavLookRegistry", useKey and useKey:upper() or "E",
				registry.departments[department].name)
		elseif target:IsPlayer() or target:GetClass() == "ix_item" then
			view.lookTarget = target
		end
	end
	if not state then return end

	if view.id ~= state.id or view.signal ~= state.signal then
		view.id, view.signal = state.id, state.signal
		table.Empty(history)
		cursor, view.condition = 0, state.condition or 0
	end
	view.instincts = state.instinct ~= nil and L("scavInstincts") .. " · " ..
		L(state.instinct == 2 and "scavInstinctStress" or state.instinct == 1 and "scavInstinctAlert" or "scavInstinctCalm") or nil
	view.dose = state.dose ~= nil and L("scavDose", state.dose) or nil
	view.chipLine = L(state.chipStatus == med.chipStatus.removed and "scavChipAbsent"
		or state.chipStatus == med.chipStatus.damaged and "scavChipDamaged"
		or state.chipStatus == med.chipStatus.locked and "scavHudChipLocked"
		or state.chipStatus == med.chipStatus.jammed and "scavHudChipJammed" or "scavChipOffline")
	if state.signal ~= med.signals.ok then
		updateSymptoms(state)
		view.notesWidth = math.max(ui.noteWidth * scale, examWidth + surface.GetTextSize(view.self) + ui.noteInset * 2 * scale)
		surface.SetFont(fonts.field)
		for _, symptom in ipairs(view.symptoms) do
			view.notesWidth = math.max(view.notesWidth, surface.GetTextSize(symptom) + 32 * scale)
		end
		surface.SetFont(fonts.small)
		view.notesWidth = math.max(view.notesWidth, surface.GetTextSize(view.chipLine) + 32 * scale,
			view.instincts and surface.GetTextSize(view.instincts) + 31 * scale or 0)
		return
	end

	local warning, tone = med.ConditionMessage(state)
	view.status, view.tone = L(warning), tone
	local chip = med.chips[state.chipType]
	view.tag = L("scavChipTag", chip and chip.mark or view.monitor, state.id)
	view.percent = L("scavPct", state.condition)
	view.percentWidth = surface.GetTextSize("100%") + 7 * scale
	view.monitorWidth = math.max(ui.monitorWidth * scale, view.hardwareWidth or 0, view.instincts and surface.GetTextSize(view.instincts) + 29 * scale or 0,
		surface.GetTextSize(view.tag) + examWidth + 35 * scale,
		surface.GetTextSize(view.status) + 26 * scale)
	view.date = (not med.terminal or med.HasTerminalDevice(state, "pda"))
		and ix.date.current and ix.date.GetFormatted("%d.%m.%Y  %H:%M") or ""
end

function med.VitalRows(state, client)
	local profile = med.Race(state.race)
	local rows = {}
	local function row(key, group, value, tone, description)
		local mode = med.DisplayMode(state.signal, group, state.dosimeter)
		if mode == "numeric" and value then
			rows[#rows + 1] = {key, value, tone}
		elseif mode == "descriptive" and state.signal == med.signals.damaged then
			rows[#rows + 1] = {key, L("scavTelemetryError"), colors.critical}
		elseif mode == "descriptive" and description then
			rows[#rows + 1] = {key, L(description), colors.muted}
		end
	end
	row("scavCondition", "vitals", state.condition and L("scavPct", state.condition))
	row("scavBlood", "blood", state.blood and L("scavLitres", state.blood / 1000),
		state.blood and state.blood < profile.blood * 0.7 and colors.amber,
		med.HasSymptom(state, "scavFeelFaint") and "scavFeelFaint"
			or med.HasSymptom(state, "scavFeelBlood") and "scavFeelBlood" or "scavFeelBloodNormal")
	row("scavBloodRate", "blood", state.loss and L("scavBloodLoss", state.loss / 1000),
		state.loss and state.loss > 0 and colors.critical)
	row("scavTemp", "temperature", state.temp and L("scavDegrees", state.temp / 10),
		state.temp and math.abs(state.temp - profile.temp) >= 12 and colors.amber,
		med.HasSymptom(state, "scavFeelChills") and "scavFeelChills" or "scavFeelTempNormal")
	row("scavBreath", "saturation", state.spo and L("scavBreathValue", state.breath, state.spo),
		state.spo and state.spo <= 92 and colors.amber,
		med.HasSymptom(state, "scavFeelBreath") and "scavFeelBreath" or "scavFeelBreathNormal")
	row("scavPulse", "pulse", state.pulse and L("scavPulseOnly", state.pulse), nil,
		state.dead == 1 and "scavFeelDead" or "scavFeelPulseNormal")
	if med.terminal and state.signal == med.signals.ok then
		rows[#rows + 1] = {"scavTonometer", state.sys and state.dia and L("scavPressureValue", state.sys, state.dia)
			or L("scavTonometerMissing"), state.sys and colors.light or colors.muted}
	end
	row(state.dosimeter and med.terminal and "scavDosimeterChannel" or "scavRadiation", "radiation", state.dose and L("scavDose", state.dose),
		state.dose and state.dose >= profile.rad.warn and colors.critical)
	row("scavFood", "vitals", state.food and L("scavPct", state.food), state.food and state.food <= 22 and colors.amber,
		med.SurvivalReadout and (med.HasSymptom(state, "scavFeelHunger") and "scavFeelHunger" or "scavNoHunger"))
	row("scavWater", "vitals", state.water and L("scavPct", state.water), state.water and state.water <= 27 and colors.amber,
		med.SurvivalReadout and (med.HasSymptom(state, "scavFeelThirst") and "scavFeelThirst" or "scavNoThirst"))
	row("scavPain", "vitals", state.pain and L("scavPct", state.pain))
	row("scavInfection", "vitals", state.infection and L("scavPct", state.infection))
	row("scavToxins", "vitals", state.toxins and L("scavPct", state.toxins))
	row("scavConscious", "vitals", state.conscious and L("scavPct", state.conscious))
	if med.SurvivalReadout then
		local signs, conditions, wet, sweat = med.SurvivalReadout(state.wellbeing)
		if state.signal == med.signals.ok then
			rows[#rows + 1] = {"scavWet", L("scavPct", wet), wet >= 40 and colors.amber}
			rows[#rows + 1] = {"scavSweat", L("scavPct", sweat), sweat >= 55 and colors.amber}
			for index, key in ipairs(med.survivalConditions) do
				if bit.band(conditions, bit.lshift(1, index - 1)) ~= 0 then
					rows[#rows + 1] = {"scavDiagnosis", L(key), colors.amber}
				end
			end
		end
		for index, key in ipairs(med.survivalSigns) do
			if bit.band(signs, bit.lshift(1, index - 1)) ~= 0 then
				rows[#rows + 1] = {"scavSelfSigns", L(key), colors.muted}
			end
		end
	end
	if client then
		local ambient = client:GetLocalVar("wagtailAmbient")
		if ambient ~= nil then rows[#rows + 1] = {"scavAmbient", L("scavDegrees", ambient), ambient <= 5 and colors.amber} end
		local stress = client:GetLocalVar("wagtailStress")
		if stress ~= nil then
			rows[#rows + 1] = {"scavStress", L(stress >= 80 and "scavStressCritical" or stress >= 40 and "scavStressConcern" or "scavStressCalm"),
				stress >= 80 and colors.amber}
		end
		row("scavStamina", "vitals", L("scavPct", math.Round(client:GetLocalVar("stm", 100))))
		local load, overloaded = med.LoadLabel(state)
		rows[#rows + 1] = {"scavWeight", load, overloaded and colors.critical}
	end
	return rows
end

local function pulseWave(phase, profile)
	local value = 0
	for _, wave in ipairs(profile.ecg) do
		local offset = (phase - wave[1]) * wave[2]
		value = value + wave[3] * math.exp(-offset * offset)
	end
	return value
end

local function sample(state, now)
	if now < nextSample then return end
	local period = 1 / 28
	if now - nextSample > 0.2 then nextSample = now end
	while nextSample <= now do
		local time = nextSample
		nextSample = nextSample + period
		local value = 0
		if state.dead == 0 and state.pulse then
			local jitter = med.HasSymptom(state, "scavFeelFaint") and math.sin(time * 3.8) * 0.14 or 0
			value = pulseWave((time * state.pulse / 60 + jitter) % 1, med.Race(state.race)) + jitter * 0.2
		end
		cursor = cursor % ringSize + 1
		history[cursor] = value
	end
end

function PLUGIN:Think()
	local now = RealTime()
	local client = LocalPlayer()
	local char = IsValid(client) and client:GetCharacter()
	if not char then
		if med.TerminalThink then med.TerminalThink(client, nil, now, false) end
		return
	end
	local state = med.Own()
	if med.TerminalThink then med.TerminalThink(client, state, now, isActive() and not menuOpen()) end
	if not state and now >= nextRequest then
		nextRequest = now + 2
		net.Start(med.channels.resync)
		net.SendToServer()
	end
	if now >= nextVitals or view.lastState ~= state or (state and view.lastVersion ~= state.version) then
		nextVitals = now + 0.22
		view.lastState, view.lastVersion = state, state and state.version
		writeHUD(client, state)
	end
	if state and state.pulse and ix.option.Get("scavhudShowECG", true) then sample(state, now) end
	if not isActive() then return end
	for i = #notices, 1, -1 do
		local entry = notices[i]
		if now - entry.start > 7 then
			table.remove(notices, i)
		else
			local count = math.floor((now - entry.start) * 42)
			if count ~= entry.count then
				entry.count = count
				entry.lines = ix.util.WrapText(entry.text:utf8sub(1, count), ScrW() * 0.53, fonts.small)
			end
		end
	end
	if not state then return end
	if state.dead == 1 then return end
	if med.IsChilled and med.IsChilled(state) and now >= nextColdBreath then
		nextColdBreath = now + 14
		med.Sound("coldBreath", 0.13)
	end
	if state.signal == med.signals.ok then
		local critical = med.HasSymptom(state, "scavFeelBlackout") or state.spo < 83 or state.condition < 20
		if critical and now >= nextAlarm then
			nextAlarm = now + 5.5
			med.Sound("alarm", 0.14)
		end
		if state.dose and state.dose >= 65000 and now >= nextClick then
			nextClick = now + math.Clamp(3.2 - state.dose / 400000, 0.35, 3.2)
			med.Sound("tick", 0.08)
		end
	end
	if med.HasSymptom(state, "scavFeelHead") and now >= nextHead then
		nextHead = now + 18
		med.Sound("head", 0.035)
	end
end

function PLUGIN:ShouldHideBars()
	if isActive() then return true end
end

function PLUGIN:HUDShouldDraw(name)
	if hidden[name] and isActive() then return false end
end

function PLUGIN:CanDrawAmmoHUD()
	-- Helix рисует собственный счётчик отдельно от стандартного CHudAmmo.
	if isActive() then return false end
end

function PLUGIN:SetupMove(client, movement)
	if client ~= LocalPlayer() then return end
	local state = med.Own()
	local factor = (state and state.motion or 100) / 100
	if factor < 1 then
		movement:SetMaxClientSpeed(movement:GetMaxClientSpeed() * factor)
		movement:SetMaxSpeed(movement:GetMaxSpeed() * factor)
	end
end

function PLUGIN:HUDPaintBackground()
	if not isActive() then return end
	local state = med.Own()
	if not state or state.dead == 1 then return end
	local blackout = med.HasSymptom(state, "scavFeelBlackout")
	if blackout or med.HasSymptom(state, "scavFeelFaint") then
		surface.SetDrawColor(blackout and colors.blackout or colors.faint)
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
	if med.HasSymptom(state, "scavFeelPain") then
		med.Vignette(0, 0, ScrW(), ScrH(), colors.critical, fx.painBase + math.sin(RealTime() * fx.painFrequency) * fx.painSwing)
	end
end

function PLUGIN:RenderScreenspaceEffects()
	if not isActive() or not ix.option.Get("scavhudEffects", true) then return end
	local state = med.Own()
	if not state or state.dead == 1 then return end
	if med.HasSymptom(state, "scavFeelHead") or med.IsChilled and med.IsChilled(state) then
		DrawMotionBlur(fx.blurAdd, fx.blurAmount, fx.blurFrame)
	end
end

function med.PaintECG(x, y, w, h, state, title, flatline)
	local center = y + h * 0.61
	if not state.pulse then
		draw.SimpleText(L("scavNoSignal"), fonts.small, x + w / 2, center, colors.muted, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		return
	end
	local profile = med.Race(state.race)
	surface.SetDrawColor(colors.track)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(colors.line)
	surface.DrawLine(x, center, x + w, center)
	surface.SetDrawColor(state.dead == 1 and colors.critical or med.Accent(state.race))

	local step, last = w / (ringSize - 1), center
	local own = state == med.Own()
	local elapsed, pulse = RealTime(), state.pulse / 60
	for i = 0, ringSize - 1 do
		local point = 0
		if state.dead == 0 then
			if own then
				point = history[(cursor + i) % ringSize + 1] or 0
			else
				local time = elapsed - (ringSize - i - 1) / 28
				local jitter = med.HasSymptom(state, "scavFeelFaint") and math.sin(time * 3.8) * 0.14 or 0
				point = pulseWave((time * pulse + jitter) % 1, profile) + jitter * 0.2
			end
		end
		local yPoint = center - point * h * 0.37
		if i > 0 then surface.DrawLine(x + (i - 1) * step, last, x + i * step, yPoint) end
		last = yPoint
	end
	draw.SimpleText(state.dead == 1 and flatline or title, fonts.small, x + 7, y + 5,
		state.dead == 1 and colors.critical or colors.muted)
end

local function panelOrigin(width, height, margin, position)
	if med.TerminalPosition then
		local customX, customY = med.TerminalPosition(width, height)
		if customX then return customX, customY end
	end
	local x = position == "right" and ScrW() - width - margin or margin
	local y = position == "top" and margin or ScrH() - height - margin
	return x, y
end

local function drawMonitor(state, scale, margin, position)
	local width, height = view.monitorWidth, (view.instincts and ui.instinctTall or ui.monitorTall) * scale
	if med.TerminalDraw then
		local device = theme.device
		height = math.max(height + (device.header + device.footer) * scale,
			(view.instincts and 108 or 94) * scale)
		local compact = ix.option.Get("scavhudMinimum", false)
		height = compact and math.max(height * device.minimum, device.minCompactHeight)
			or math.max(height, device.minHeight)
		local x, y = panelOrigin(width, height, margin, position)
		view.condition = Lerp(math.min(FrameTime() * 8, 1), view.condition, state.condition or 0)
		med.TerminalDraw(state, x, y, width, height, scale, view)
		return
	end
	local x, y = panelOrigin(width, height, margin, position)
	local left, right = x + ui.inset * scale, x + width - ui.inset * scale
	local accent = med.Accent(state.race)
	local tone = view.tone or colors.muted
	surface.SetDrawColor(colors.bezel)
	surface.DrawRect(x, y, width, height)
	surface.SetDrawColor(colors.edge)
	surface.DrawOutlinedRect(x, y, width, height)
	surface.SetDrawColor(tone == colors.muted and accent or tone)
	surface.DrawRect(x, y + 10 * scale, math.max(1, 2 * scale), 15 * scale)
	surface.SetDrawColor(colors.line)
	surface.DrawRect(left, y + ui.ruleY * scale, right - left, 1)
	draw.SimpleText(view.tag, fonts.small, left, y + ui.tagY * scale, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(view.exam, fonts.small, right, y + ui.tagY * scale, colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	draw.SimpleText(view.monitor, fonts.small, left, y + ui.barLabelY * scale, colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	view.condition = Lerp(math.min(FrameTime() * 8, 1), view.condition, state.condition)
	local barX = left + ui.barX * scale
	theme.DrawSegBar(barX, y + ui.barY * scale, right - barX - view.percentWidth, math.max(2, 5 * scale), view.condition / 100,
		tone == colors.muted and accent or tone)
	draw.SimpleText(view.percent, fonts.small, right, y + ui.barLabelY * scale, colors.light, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	local blinking = tone == colors.critical and ix.option.Get("scavhudEffects", true) and math.floor(RealTime() * 4) % 2 == 1
	draw.SimpleText(view.status, fonts.small, left, y + ui.warningY * scale, blinking and colors.muted or tone, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	if view.instincts then draw.SimpleText(view.instincts, fonts.small, left, y + ui.instinctY * scale, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
end

local function drawFieldNotes(state, scale, margin, position)
	local rowHeight = math.max(ui.minRow, ui.row * scale)
	local width = view.notesWidth
	local compact = ix.option.Get("scavhudMinimum", false)
	local symptomCount = compact and math.min(2, #view.symptoms) or #view.symptoms
	local height = ui.noteTall * scale + (symptomCount + (view.dose and 1 or 0) + (view.instincts and not compact and 1 or 0)) * rowHeight
	local x, y = panelOrigin(width, height, margin, position)
	local right = x + width - 9 * scale
	local textX = x + ui.noteInset * scale
	local previous = surface.GetAlphaMultiplier and surface.GetAlphaMultiplier() or 1
	if surface.SetAlphaMultiplier then surface.SetAlphaMultiplier(previous * ix.option.Get("scavhudOpacity", 1)) end
	med.FieldShade(x, y, width, height)
	surface.SetDrawColor(colors.seam)
	surface.DrawLine(x, y + 3 * scale, x, y + height - 4 * scale)
	surface.DrawLine(x, y + 3 * scale, x + 20 * scale, y + 3 * scale)
	draw.SimpleText(view.self, fonts.small, textX, y + ui.noteHeader * scale, colors.ash, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local tone = (med.HasSymptom(state, "scavFeelBlackout") or med.HasSymptom(state, "scavFeelFaint")) and colors.dried or colors.paper
	local nextRow = y + ui.noteStart * scale
	for index = 1, symptomCount do
		local symptom = view.symptoms[index]
		surface.SetDrawColor(colors.seam)
		surface.DrawLine(x + 6 * scale, nextRow, x + 11 * scale, nextRow)
		draw.SimpleText(symptom, fonts.field, textX + 1, nextRow + 1, colors.shadow, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(symptom, fonts.field, textX, nextRow, tone, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		nextRow = nextRow + rowHeight
	end
	if view.dose then
		draw.SimpleText(view.dose, fonts.small, textX, nextRow, colors.radiation, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		nextRow = nextRow + rowHeight
	end
	if view.instincts and not compact then
		draw.SimpleText(view.instincts, fonts.small, textX, nextRow, med.Accent(state.race), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		nextRow = nextRow + rowHeight
	end
	if state.signal == med.signals.damaged then
		local drift = ix.option.Get("scavhudEffects", true) and math.sin(RealTime() * fx.errorFrequency) * fx.errorDrift or 0
		draw.SimpleText(L("scavTelemetryError"), fonts.small, textX + drift, nextRow, colors.critical, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	local blink = ix.option.Get("scavhudEffects", true) and math.floor(RealTime() * 3) % 2 == 0
	draw.SimpleText(view.chipLine, fonts.small, textX, y + height - 12 * scale, blink and colors.dried or colors.critical,
		TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(view.exam, fonts.small, right, y + ui.noteHeader * scale, colors.ash, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	if med.TerminalBody then med.TerminalBody(state, right, y + 29 * scale, scale) end
	if med.terminalView and med.terminalView.bootText then
		draw.SimpleText(med.terminalView.bootText, fonts.uiSmall, textX, y - 10 * scale, colors.ash, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	if surface.SetAlphaMultiplier then surface.SetAlphaMultiplier(previous) end
end

function PLUGIN:HUDPaint()
	if not isActive() or menuOpen() then return end
	local scale = med.scale
	local state = med.Own()
	local sw, sh = ScrW(), ScrH()
	local margin = math.max(ui.minMargin, ui.margin * scale)
	local position = ix.option.Get("scavhudPosition", "left")
	local ready = state and view.lastState == state and view.lastVersion == state.version
	local online = ready and state.signal == med.signals.ok
	if online then
		drawMonitor(state, scale, margin, position)
		draw.SimpleText(view.date, fonts.small, sw - margin, margin, colors.muted, TEXT_ALIGN_RIGHT)
	elseif ready then
		drawFieldNotes(state, scale, margin, position)
	elseif view.pending then
		local x, y = panelOrigin(view.pendingWidth, 24 * scale, margin, position)
		draw.SimpleText(view.pending, fonts.small, x, y, colors.muted)
	end

	if view.ammo ~= "" and LocalPlayer():Alive() then
		local width = view.ammoWidth
		local anchor = ix.option.Get("scavhudAnchorX", -1)
		local rightSide = anchor >= 0 and anchor > 0.5 or anchor < 0 and position == "right"
		local x = rightSide and margin or sw - width - margin
		surface.SetDrawColor(colors.bezel)
		surface.DrawRect(x, sh - margin - ui.marker * scale, width, ui.marker * scale)
		draw.SimpleText(view.ammo, fonts.small, x + 10 * scale, sh - margin - 11 * scale,
			colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	local textTone = online and med.Accent() or colors.paper
	if IsValid(view.lookTarget) then
		draw.SimpleText(view.look, fonts.small, sw / 2, sh / 2 + 35 * scale, textTone, TEXT_ALIGN_CENTER)
	end
	local noticeY = margin + ui.toastGap * scale
	for _, entry in ipairs(notices) do
		for _, message in ipairs(entry.lines) do
			draw.SimpleText(message, fonts.small, sw - margin, noticeY, textTone, TEXT_ALIGN_RIGHT)
			noticeY = noticeY + math.max(ui.minMargin, ui.toastRow * scale)
		end
		noticeY = noticeY + 5 * scale
	end
end
