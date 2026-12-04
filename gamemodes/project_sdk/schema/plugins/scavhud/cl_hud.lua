local med = PLUGIN.medical
local colors, fonts = med.colors, med.font
local fieldCount, maskSize = #med.fields, #med.fields + #med.parts
med.snapshots = {}
local snapshots = med.snapshots
local history, ringSize, cursor = {}, 120, 0
local nextVitals, nextRequest, nextWeight, nextSample = 0, 0, 0, 0
local nextAlarm, nextClick, nextHead = 0, 0, 0
local view = {title = "", ident = "", date = "", ammo = "", bleed = ""}
local blankRows = {
	{"scavCondition", "condition", 100, {"..##.##.", ".#######", ".#######", "..#####.", "...###..", "....#..."}},
	{"scavBlood", "blood", 5000, {"...#....", "..###...", "..###...", ".#####..", ".#####..", "..###..."}},
	{"scavTemp", "temp", 420, {"...##...", "...##...", "...##...", "..####..", "..####..", "...##..."}},
	{"scavFood", "food", 100, {"....##..", "...###..", ".#####..", "######..", "######..", ".####..."}},
	{"scavWater", "water", 100, {"....#...", "...###..", "..#####.", "..##.##.", "...###..", "....#..."}},
	{"scavWeight", "weight", 25, {"...##...", "..#..#..", ".######.", ".######.", "########", "########"}},
	{"scavStamina", "stamina", 100, {"....##..", "...##...", "..####..", "....##..", "...##...", "..##...."}},
	{"scavRadiation", "dose", 700000, {"##....##", ".##..##.", "..####..", "....#...", "...###..", "..#####."}},
	{"scavBreath", "spo", 100, {"..#..#..", ".##..##.", "###..###", "###..###", "###..###", ".##..##."}},
	{"scavPulse", "pulse", 185, {"........", "...#....", "..###.#.", "###.###.", "....#...", "........"}}
}
for _, row in ipairs(blankRows) do
	local points = {}
	for y, line in ipairs(row[4]) do
		for x = 1, #line do
			if line:sub(x, x) == "#" then points[#points + 1] = {x - 1, y - 1} end
		end
	end
	row.points, row.value, row.display = points, 0, 0
end
local keys = {"scavPct","scavLitres","scavDegrees","scavPct","scavPct","scavKilos",
	"scavPct","scavDose","scavBreathValue","scavPulseValue"}
local hidden = {CHudHealth = true, CHudBattery = true, CHudAmmo = true, CHudSecondaryAmmo = true}
local notices, oldNotify, notifyWrapper = {}, nil, nil

local function isActive()
	local client = LocalPlayer()
	return ix.option.Get("scavhudEnabled", true) and IsValid(client) and client:GetCharacter() ~= nil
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
	if not isActive() or ix.option.Get("chatNotices", false) or IsValid(ix.gui.characterMenu) then
		return oldNotify(message)
	end
	local text = L("scavRecord", tostring(message):utf8sub(1, 150))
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
	if ix.util.Notify == notifyWrapper then ix.util.Notify = oldNotify end
	local panel = med.window
	if IsValid(panel) then panel:Remove() end
end

local function writeVitals(client, char, state, now)
	med.UpdateFonts()
	view.title = char:GetName():utf8sub(1, 29)
	view.ident = L("scavIDLine", tonumber(char:GetData("height")) or (165 + char:GetID() % 28),
		tonumber(char:GetData("age")) or (19 + char:GetID() % 24), char:GetID())
	view.unavailable = not state and L("scavUnavailable") or nil
	view.date = ix.date.current and ix.date.GetFormatted("%d.%m.%Y  %H:%M") or ""
	view.ecg = L("scavEKG")
	view.asystole = L("scavAsystole")
	view.look = L("scavLook")
	view.lookTarget = nil
	local target = client:GetEyeTraceNoCursor().Entity
	if IsValid(target) and (target:IsPlayer() or target:GetClass() == "ix_item")
		and client:GetPos():DistToSqr(target:GetPos()) <= 128 ^ 2 then view.lookTarget = target end
	view.ammo = ""
	local weapon = client:GetActiveWeapon()
	if IsValid(weapon) and weapon:GetPrimaryAmmoType() >= 0 then
		local count = client:GetAmmoCount(weapon:GetPrimaryAmmoType())
		local name = language.GetPhrase(weapon:GetPrintName()):utf8sub(1, 26)
		view.ammo = weapon:Clip1() >= 0 and L("scavAmmo", name, weapon:Clip1(), count) or L("scavReserve", name, count)
	end
	if not state then return end
	if view.id ~= state.id then
		view.id = state.id
		table.Empty(history)
		cursor, nextWeight = 0, 0
	end
	if now >= nextWeight then
		nextWeight = now + 1
		view.weight, view.capacity = med.Weight(char)
	end
	local stamina = client:GetLocalVar("stm", 100)
	for i, row in ipairs(blankRows) do
		row.label = L(row[1])
		local value = state[row[2]]
		local format = keys[i]
		row.tone = nil
		if i == 2 then
			row.text = L(format, value / 1000)
			row.tone = value < 2500 and colors.critical or value < 3500 and colors.amber or nil
		elseif i == 3 then
			row.text = L(format, value / 10)
			local difference = math.abs(value - 366)
			row.tone = difference >= 28 and colors.critical or difference >= 12 and colors.amber or nil
		elseif i == 6 then
			value = view.weight
			row[3] = view.capacity
			row.text = L(format, view.weight, view.capacity)
			row.tone = value >= view.capacity and colors.amber or nil
		elseif i == 8 then
			row.text = L(format, math.Round(value))
			row.tone = value >= 240000 and colors.critical or colors.radiation
		elseif i == 9 then
			row.text = L(format, state.breath, value)
			row.tone = value <= 83 and colors.critical or value <= 92 and colors.amber or nil
		elseif i == 10 then
			row.text = L(format, value, state.sys, state.dia)
			row.tone = state.sys < 80 and colors.critical or nil
		else
			if i == 7 then value = stamina end
			row.text = L(format, math.Round(value))
			row.tone = value <= 20 and colors.critical or value <= 35 and colors.amber or nil
		end
		row.value = value
	end
	view.bleed = state.loss > 0 and L("scavBloodLoss", state.loss / 1000) or ""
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
	if now >= nextVitals then
		nextVitals = now + 0.22
		writeVitals(client, char, state, now)
	end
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
	sample(state, now)
	if state.dead == 1 then return end
	if now >= nextAlarm and (state.conscious <= 0 or state.blood < 2700 or state.spo < 83 or state.condition < 20) then
		nextAlarm = now + 5.5
		med.Sound("alarm", 0.18)
		if not view.alarming then
			view.alarming = true
			ix.util.NotifyLocalized("scavAlert")
		end
	elseif state.conscious > 0 and state.blood >= 2700 and state.spo >= 83 and state.condition >= 20 then
		view.alarming = false
	end
	if state.dose >= 65000 and now >= nextClick then
		nextClick = now + math.Clamp(3.2 - state.dose / 400000, 0.35, 3.2)
		med.Sound("tick", 0.08)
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

local function ecg(x, y, w, h, state)
	surface.SetDrawColor(colors.track)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(colors.line.r, colors.line.g, colors.line.b, 90)
	surface.DrawLine(x, y + h * 0.58, x + w, y + h * 0.58)
	surface.SetDrawColor(state.dead == 1 and colors.critical or med.Accent())
	local step = w / (ringSize - 1)
	local lastY = y + h * 0.58
	for i = 0, ringSize - 1 do
		local point = state.dead == 1 and 0 or (history[(cursor + i) % ringSize + 1] or 0)
		local pointY = y + h * 0.58 - point * h * 0.45
		if i > 0 then surface.DrawLine(x + (i - 1) * step, lastY, x + i * step, pointY) end
		lastY = pointY
	end
	draw.SimpleText(state.dead == 1 and view.asystole or view.ecg, fonts.small, x + 5, y + 3,
		state.dead == 1 and colors.critical or colors.muted)
end

function PLUGIN:HUDPaint()
	if not isActive() then return end
	local scale = med.scale
	local state = med.Own()
	local sw, sh = ScrW(), ScrH()
	local w = math.max(math.Round(400 * scale), math.max(8, math.Round(12 * scale)) * 34)
	local pad, rowHeight = math.Round(12 * scale), math.Round(23 * scale)
	local showECG = state and ix.option.Get("scavhudShowECG", true)
	local bleedSpace = state and view.bleed ~= "" and math.Round(13 * scale) or 0
	local h = pad * 2 + math.Round(47 * scale) + (state and #blankRows * rowHeight or rowHeight) + bleedSpace
		+ (showECG and math.Round(56 * scale) or 0)
	local position = ix.option.Get("scavhudPosition", "left")
	local x = position == "right" and sw - w - pad or pad
	local y = position == "top" and pad or sh - h - pad
	local accent = med.Accent()
	med.Frame(x, y, w, h, true, accent)
	local cx, cy = x + pad, y + pad
	med.Header(view.title, cx, cy, w - pad * 2, math.Round(23 * scale))
	draw.SimpleText(view.ident, fonts.small, cx, cy + 29 * scale, colors.muted)
	cy = cy + math.Round(47 * scale)
	if state and view.id == state.id then
		local dt = math.min(FrameTime() * 9, 1)
		local blink = math.floor(RealTime() * 4) % 2 == 0
		local pixel = math.max(1, math.Round(2 * scale))
		for i, row in ipairs(blankRows) do
			row.display = Lerp(dt, row.display, row.value)
			local red = row.tone == colors.critical
			local tone = row.tone or accent
			local iy = cy + rowHeight / 2 - pixel * 3
			surface.SetDrawColor(tone)
			for _, point in ipairs(row.points) do surface.DrawRect(cx + point[1] * pixel, iy + point[2] * pixel, pixel, pixel) end
			draw.SimpleText(row.label, fonts.small, cx + 23 * scale, cy + rowHeight / 2, colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			surface.SetFont(fonts.small)
			local labelWidth = surface.GetTextSize(row.label)
			local valueWidth = surface.GetTextSize(row.text)
			local trackX = cx + math.max(170 * scale, labelWidth + 34 * scale)
			local trackWidth = math.min(100 * scale, x + w - pad - valueWidth - 10 * scale - trackX)
			med.Track(trackX, cy + rowHeight * 0.39, trackWidth, math.max(2, 5 * scale),
				row.display / row[3], tone, false)
			draw.SimpleText(row.text, fonts.small, x + w - pad, cy + rowHeight / 2,
				red and not blink and colors.muted or tone, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			cy = cy + rowHeight
			if i == 2 and bleedSpace > 0 then
				draw.SimpleText(view.bleed, fonts.small, x + w - pad, cy, colors.critical, TEXT_ALIGN_RIGHT)
				cy = cy + bleedSpace
			end
		end
		if showECG then ecg(cx, cy + math.Round(5 * scale), w - pad * 2, math.Round(45 * scale), state) end
	elseif view.unavailable then
		draw.SimpleText(view.unavailable, fonts.small, cx, cy, colors.muted)
	end

	local textMargin = pad * 2
	draw.SimpleText(view.date, fonts.small, sw - textMargin, textMargin, colors.muted, TEXT_ALIGN_RIGHT)
	if view.ammo ~= "" then
		surface.SetFont(fonts.small)
		local width = surface.GetTextSize(view.ammo) + textMargin
		local ax = position == "right" and pad or sw - width - pad
		local ah = math.Round(32 * scale)
		med.Frame(ax, sh - ah - pad, width, ah, false)
		draw.SimpleText(view.ammo, fonts.small, ax + pad, sh - ah / 2 - pad, accent, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	if IsValid(view.lookTarget) then
		draw.SimpleText(view.look, fonts.small, sw / 2, sh / 2 + 35 * scale, accent, TEXT_ALIGN_CENTER)
	end
	local noticeY = textMargin + 24 * scale
	for _, entry in ipairs(notices) do
		for _, text in ipairs(entry.lines) do
			draw.SimpleText(text, fonts.small, sw - textMargin, noticeY, accent, TEXT_ALIGN_RIGHT)
			noticeY = noticeY + math.max(12, 19 * scale)
		end
		noticeY = noticeY + 5 * scale
	end
end
