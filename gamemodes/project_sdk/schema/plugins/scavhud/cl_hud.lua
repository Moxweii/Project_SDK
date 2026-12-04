local med = PLUGIN.medical
local colors, fonts = med.colors, med.font
local fieldCount, maskSize = #med.fields, #med.fields + #med.parts
med.snapshots = {}
local snapshots = med.snapshots
local history, ringSize, cursor = {}, 120, 0
local nextVitals, nextRequest, nextSample = 0, 0, 0
local nextAlarm, nextClick, nextHead = 0, 0, 0
local view = {date = "", ammo = "", symptoms = {}, condition = 0}
local hidden = {CHudHealth = true, CHudBattery = true, CHudAmmo = true, CHudSecondaryAmmo = true}
local notices, oldNotify, notifyWrapper = {}, nil, nil

local function isActive()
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
	local mask = net.ReadUInt(maskSize)
	local state = snapshots[other]
	if not state or state.id ~= id or state.visual ~= visual or state.target ~= target then
		state = med.New()
		state.id, state.visual, state.target = id, visual, target
		snapshots[other] = state
	end
	for i, field in ipairs(med.fields) do
		if bit.band(mask, bit.lshift(1, i - 1)) ~= 0 then state[field[1]] = net.ReadUInt(field[2]) end
	end
	for i, definition in ipairs(med.parts) do
		if bit.band(mask, bit.lshift(1, fieldCount + i - 1)) ~= 0 then
			med.DecodePart(state.parts[definition.id], net.ReadUInt(15), visual)
		end
	end
	state.version = (state.version or 0) + 1
end

net.Receive(med.channels.state, function()
	for i = 1, net.ReadUInt(2) do readDelta() end
end)

function med.Weight(char)
	if not char then return 0, 25 end
	local total = 0
	local inv = char:GetInventory()
	if inv then
		for _, item in pairs(inv:GetItems()) do
			total = total + math.max(0, tonumber(item.GetWeight and item:GetWeight() or item.weight) or 0)
		end
	end
	local configured = hook.Run("ScavHUDGetCarryLimit", char)
	local limit = tonumber(configured) or tonumber(char:GetData("maxCarryWeight")) or 25
	return total, math.max(1, limit)
end

local function catchNotice(message)
	if not isActive() or ix.option.Get("chatNotices", false) or menuOpen() then
		return oldNotify(message)
	end
	local text = tostring(message):utf8sub(1, 150)
	if med.ChipOperational(med.Own()) then text = L("scavRecord", text) end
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
	if med.CloseExtractionUI then med.CloseExtractionUI() end
	if ix.util.Notify == notifyWrapper then ix.util.Notify = oldNotify end
	local panel = med.window
	if IsValid(panel) then panel:Remove() end
end

local function updateSymptoms(client, state)
	local symptoms = view.symptoms
	table.Empty(symptoms)
	if state.dead == 1 then
		symptoms[1] = L("scavFeelDead")
		return
	end
	if state.conscious <= 0 then
		symptoms[1] = L("scavFeelBlackout")
		return
	end

	-- Приоритет по тому, что персонаж замечает без терминала. Чисел здесь нет.
	local parts = state.parts
	local function feel(test, key)
		if test and #symptoms < 3 then symptoms[#symptoms + 1] = L(key) end
	end
	feel(state.blood < 3500, "scavFeelFaint")
	feel(state.loss > 0, "scavFeelBlood")
	feel(state.spo < 92, "scavFeelBreath")
	feel((parts.l_leg.fracture and not parts.l_leg.splint) or (parts.r_leg.fracture and not parts.r_leg.splint), "scavFeelLimp")
	feel(parts.head.hp < 68, "scavFeelHead")
	feel(state.pain > 39, "scavFeelPain")
	feel((parts.l_arm.fracture and not parts.l_arm.splint) or (parts.r_arm.fracture and not parts.r_arm.splint), "scavFeelArm")
	for _, definition in ipairs(med.parts) do
		if parts[definition.id].burn then feel(true, "scavFeelBurn") break end
	end
	feel(state.dose >= 240000 or state.toxins > 24, "scavFeelSick")
	feel(math.abs(state.temp - 366) >= 13 or state.infection >= 36, "scavFeelChills")
	feel(state.condition < 70, "scavFeelWeak")
	feel(state.water < 45, "scavFeelThirst")
	feel(state.food < 40, "scavFeelHunger")
	feel(client:GetLocalVar("stm", 100) < 35, "scavFeelTired")
	if #symptoms == 0 then symptoms[1] = L("scavFeelStill") end
end

function med.ConditionMessage(state)
	if state.dead == 1 then return "scavAsystole", colors.critical end
	if state.conscious <= 0 then return "scavSignalUnconscious", colors.critical end
	if state.loss > 0 then
		return "scavSignalBlood", (state.blood < 3500 or state.loss >= 900) and colors.critical or colors.amber
	end
	if state.condition < 28 or state.spo < 83 or state.blood < 2700 then return "scavSignalCritical", colors.critical end
	if state.dose >= 240000 then return "scavSignalDose", colors.radiation end
	if state.spo <= 92 or math.abs(state.temp - 366) >= 12 or state.pain >= 35 or state.blood < 3500 then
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
	view.lookTarget = nil
	local target = client:GetEyeTraceNoCursor().Entity
	if IsValid(target) and (target:IsPlayer() or target:GetClass() == "ix_item")
		and client:GetPos():DistToSqr(target:GetPos()) <= 128 ^ 2 then view.lookTarget = target end
	if not state then return end

	if view.id ~= state.id then
		view.id = state.id
		table.Empty(history)
		cursor, view.condition = 0, state.condition
	end
	if not med.ChipOperational(state) then
		updateSymptoms(client, state)
		view.notesWidth = math.max(252 * scale, examWidth + 32 * scale)
		surface.SetFont(fonts.field)
		for _, symptom in ipairs(view.symptoms) do
			view.notesWidth = math.max(view.notesWidth, surface.GetTextSize(symptom) + 32 * scale)
		end
		return
	end

	local warning, tone = med.ConditionMessage(state)
	view.status, view.tone = L(warning), tone
	view.tag = L("scavChipTag", med.chips[state.chipType].mark, state.id)
	view.monitorWidth = math.max(278 * scale, surface.GetTextSize(view.tag) + examWidth + 35 * scale,
		surface.GetTextSize(view.status) + 26 * scale)
	view.date = ix.date.current and ix.date.GetFormatted("%d.%m.%Y  %H:%M") or ""
	view.ammo = ""
	local weapon = client:GetActiveWeapon()
	if IsValid(weapon) and weapon.DrawAmmo ~= false and weapon:GetPrimaryAmmoType() >= 0 then
		local count = client:GetAmmoCount(weapon:GetPrimaryAmmoType())
		local name = language.GetPhrase(weapon:GetPrintName()):utf8sub(1, 26)
		view.ammo = weapon:Clip1() >= 0 and L("scavAmmo", name, weapon:Clip1(), count) or L("scavReserve", name, count)
		view.ammoWidth = surface.GetTextSize(view.ammo) + 20 * scale
	end
end

function med.VitalRows(state, client)
	local rows = {
		{"scavCondition", L("scavPct", state.condition)},
		{"scavBlood", L("scavLitres", state.blood / 1000), state.blood < 3500 and colors.amber},
		{"scavBloodRate", L("scavBloodLoss", state.loss / 1000), state.loss > 0 and colors.critical},
		{"scavTemp", L("scavDegrees", state.temp / 10), math.abs(state.temp - 366) >= 12 and colors.amber},
		{"scavBreath", L("scavBreathValue", state.breath, state.spo), state.spo <= 92 and colors.amber},
		{"scavPulse", L("scavPulseValue", state.pulse, state.sys, state.dia)},
		{"scavRadiation", L("scavDose", state.dose), state.dose >= 240000 and colors.critical},
		{"scavFood", L("scavPct", state.food)}, {"scavWater", L("scavPct", state.water)},
		{"scavPain", L("scavPct", state.pain)}, {"scavInfection", L("scavPct", state.infection)},
		{"scavToxins", L("scavPct", state.toxins)}, {"scavConscious", L("scavPct", state.conscious)}
	}
	if client then
		local weight, limit = med.Weight(client:GetCharacter())
		rows[#rows + 1] = {"scavStamina", L("scavPct", math.Round(client:GetLocalVar("stm", 100)))}
		rows[#rows + 1] = {"scavWeight", L("scavKilos", weight, limit)}
	end
	return rows
end

local function pulseWave(phase)
	local p = (phase - 0.14) * 25
	local q = (phase - 0.29) * 55
	local r = (phase - 0.33) * 56
	local s = (phase - 0.375) * 58
	local t = (phase - 0.56) * 12
	return 0.17 * math.exp(-p*p) - 0.21 * math.exp(-q*q) + math.exp(-r*r)
		- 0.29 * math.exp(-s*s) + 0.26 * math.exp(-t*t)
end

local function sample(state, now)
	if now < nextSample then return end
	local period = 1 / 28
	if now - nextSample > 0.2 then nextSample = now end
	while nextSample <= now do
		local time = nextSample
		nextSample = nextSample + period
		local value = 0
		if state.dead == 0 then
			local jitter = state.blood < 2500 and math.sin(time * 3.8) * 0.14 or 0
			value = pulseWave((time * state.pulse / 60 + jitter) % 1) + jitter * 0.2
		end
		cursor = cursor % ringSize + 1
		history[cursor] = value
	end
end

function PLUGIN:Think()
	local now = RealTime()
	local client = LocalPlayer()
	local char = IsValid(client) and client:GetCharacter()
	if not char then return end
	local state = med.Own()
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
	if state and ix.option.Get("scavhudShowECG", true) then sample(state, now) end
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
	if med.ChipOperational(state) then
		local critical = state.conscious <= 0 or state.blood < 2700 or state.spo < 83 or state.condition < 20
		if critical and now >= nextAlarm then
			nextAlarm = now + 5.5
			med.Sound("alarm", 0.14)
		end
		if state.dose >= 65000 and now >= nextClick then
			nextClick = now + math.Clamp(3.2 - state.dose / 400000, 0.35, 3.2)
			med.Sound("tick", 0.08)
		end
	end
	if state.parts.head.hp < 60 and now >= nextHead then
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
	local factor = med.MoveFactor(med.Own())
	if factor < 1 then
		movement:SetMaxClientSpeed(movement:GetMaxClientSpeed() * factor)
		movement:SetMaxSpeed(movement:GetMaxSpeed() * factor)
	end
end

function PLUGIN:HUDPaintBackground()
	if not isActive() then return end
	local state = med.Own()
	if not state or state.dead == 1 then return end
	if state.blood < 3500 then
		surface.SetDrawColor(0, 0, 0, state.conscious <= 0 and 247 or math.Clamp((3500 - state.blood) * 0.07, 0, 150))
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
	if state.pain > 18 then
		med.Vignette(0, 0, ScrW(), ScrH(), colors.critical, state.pain * (1.14 + math.sin(RealTime() * 5) * 0.18))
	end
end

function PLUGIN:RenderScreenspaceEffects()
	if not isActive() or not ix.option.Get("scavhudEffects", true) then return end
	local state = med.Own()
	if not state or state.dead == 1 then return end
	local blur = math.max(0, (72 - state.parts.head.hp) / 110, (state.pain - 65) / 230)
	if blur > 0 then DrawMotionBlur(0.13, math.min(0.29, blur), 0.018) end
end

function med.PaintECG(x, y, w, h, state, title, flatline)
	local center = y + h * 0.61
	surface.SetDrawColor(colors.track)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(colors.line)
	surface.DrawLine(x, center, x + w, center)
	surface.SetDrawColor(state.dead == 1 and colors.critical or med.Accent())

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
				local jitter = state.blood < 2500 and math.sin(time * 3.8) * 0.14 or 0
				point = pulseWave((time * pulse + jitter) % 1) + jitter * 0.2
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
	local x = position == "right" and ScrW() - width - margin or margin
	local y = position == "top" and margin or ScrH() - height - margin
	return x, y
end

local function drawMonitor(state, scale, margin, position)
	local width, height = view.monitorWidth, 72 * scale
	local x, y = panelOrigin(width, height, margin, position)
	local left, right = x + 11 * scale, x + width - 11 * scale
	local accent = med.Accent()
	local tone = view.tone or colors.muted
	surface.SetDrawColor(colors.bezel)
	surface.DrawRect(x, y, width, height)
	surface.SetDrawColor(colors.edge)
	surface.DrawOutlinedRect(x, y, width, height)
	surface.SetDrawColor(tone == colors.muted and accent or tone)
	surface.DrawRect(x, y + 10 * scale, math.max(1, 2 * scale), 15 * scale)
	surface.SetDrawColor(colors.line)
	surface.DrawRect(left, y + 29 * scale, right - left, 1)
	draw.SimpleText(view.tag, fonts.small, left, y + 16 * scale, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	draw.SimpleText(view.exam, fonts.small, right, y + 16 * scale, colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	draw.SimpleText(view.monitor, fonts.small, left, y + 44 * scale, colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	view.condition = Lerp(math.min(FrameTime() * 8, 1), view.condition, state.condition)
	local barX = left + 63 * scale
	med.Track(barX, y + 41 * scale, right - barX, math.max(2, 5 * scale), view.condition / 100,
		tone == colors.muted and accent or tone, true)
	local blinking = tone == colors.critical and ix.option.Get("scavhudEffects", true) and math.floor(RealTime() * 4) % 2 == 1
	draw.SimpleText(view.status, fonts.small, left, y + 61 * scale, blinking and colors.muted or tone, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

local function drawFieldNotes(state, scale, margin, position)
	local rowHeight = math.max(14, 17 * scale)
	local width = view.notesWidth
	local height = 50 * scale + #view.symptoms * rowHeight
	local x, y = panelOrigin(width, height, margin, position)
	local right = x + width - 9 * scale
	local textX = x + 17 * scale
	med.FieldShade(x, y, width, height)
	surface.SetDrawColor(colors.seam)
	surface.DrawLine(x, y + 3 * scale, x, y + height - 4 * scale)
	surface.DrawLine(x, y + 3 * scale, x + 20 * scale, y + 3 * scale)
	draw.SimpleText(view.self, fonts.small, textX, y + 19 * scale, colors.ash, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local tone = (state.conscious <= 0 or state.blood < 3500) and colors.dried or colors.paper
	local nextRow = y + 36 * scale
	for _, symptom in ipairs(view.symptoms) do
		surface.SetDrawColor(colors.seam)
		surface.DrawLine(x + 6 * scale, nextRow, x + 11 * scale, nextRow)
		draw.SimpleText(symptom, fonts.field, textX + 1, nextRow + 1, colors.shadow, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(symptom, fonts.field, textX, nextRow, tone, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		nextRow = nextRow + rowHeight
	end
	draw.SimpleText(view.exam, fonts.small, right, y + height - 12 * scale, colors.ash, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

function PLUGIN:HUDPaint()
	if not isActive() or menuOpen() then return end
	local scale = med.scale
	local state = med.Own()
	local sw, sh = ScrW(), ScrH()
	local margin = math.max(12, 24 * scale)
	local position = ix.option.Get("scavhudPosition", "left")
	local ready = state and view.lastState == state and view.lastVersion == state.version
	local online = ready and med.ChipOperational(state)
	if online then
		drawMonitor(state, scale, margin, position)
		draw.SimpleText(view.date, fonts.small, sw - margin, margin, colors.muted, TEXT_ALIGN_RIGHT)
		if view.ammo ~= "" then
			local width = view.ammoWidth
			local x = position == "right" and margin or sw - width - margin
			surface.SetDrawColor(colors.bezel)
			surface.DrawRect(x, sh - margin - 23 * scale, width, 23 * scale)
			draw.SimpleText(view.ammo, fonts.small, x + 10 * scale, sh - margin - 11 * scale,
				colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end
	elseif ready then
		drawFieldNotes(state, scale, margin, position)
	elseif view.pending then
		local x, y = panelOrigin(view.pendingWidth, 24 * scale, margin, position)
		draw.SimpleText(view.pending, fonts.small, x, y, colors.muted)
	end

	local textTone = online and med.Accent() or colors.paper
	if IsValid(view.lookTarget) then
		draw.SimpleText(view.look, fonts.small, sw / 2, sh / 2 + 35 * scale, textTone, TEXT_ALIGN_CENTER)
	end
	local noticeY = margin + 24 * scale
	for _, entry in ipairs(notices) do
		for _, message in ipairs(entry.lines) do
			draw.SimpleText(message, fonts.small, sw - margin, noticeY, textTone, TEXT_ALIGN_RIGHT)
			noticeY = noticeY + math.max(12, 19 * scale)
		end
		noticeY = noticeY + 5 * scale
	end
end
