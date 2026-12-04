local med = PLUGIN.medical
local game = med.extraction
local colors, fonts = med.colors, med.font
local frame

local function send(action, id, fields)
	net.Start(game.input)
	net.WriteUInt(action, 2)
	if id then net.WriteUInt(id, 32) end
	if fields then fields() end
	net.SendToServer()
end

function med.RequestExtraction(target)
	if not IsValid(target) or IsValid(frame) then return end
	send(game.request, nil, function() net.WriteEntity(target) end)
end

local function close()
	if not IsValid(frame) then return end
	frame.silent = true
	frame:Remove()
	frame = nil
end

med.CloseExtractionUI = close

local function panelFor(id, height)
	close()
	local panel = vgui.Create("DFrame")
	frame = panel
	panel.procedureID = id
	panel:SetSkin("scavhud")
	panel:SetTitle(L("scavExtractTitle"))
	panel:SetSize(math.min(690, ScrW() - 48), height)
	panel:SetDraggable(false)
	panel:DockPadding(16, 36, 16, 14)
	panel:Center()
	panel:MakePopup()
	function panel:OnRemove()
		if frame == self then frame = nil end
		if not self.silent then send(game.abort, id) end
	end
	function panel:OnKeyCodePressed(key)
		if key == KEY_ESCAPE then self:Close() end
	end
	return panel
end

local function button(parent, title, action)
	local control = parent:Add("DButton")
	control:SetText(title)
	control:SetTall(35)
	control:SetFont(fonts.ui)
	control:SetTextColor(colors.light)
	control:Dock(BOTTOM)
	control:DockMargin(0, 5, 0, 0)
	control.DoClick = action
end

local function prompt(id, doctor)
	local panel = panelFor(id, 230)
	button(panel, L("scavExtractDecline"), function() panel:Close() end)
	local accept
	local complication = panel:Add("DCheckBoxLabel")
	complication:SetText(L("scavExtractRisk"))
	complication:SetFont(fonts.ui)
	complication:SetTextColor(colors.light)
	complication:SetValue(0)
	complication:SetTall(26)
	complication:Dock(TOP)
	button(panel, L("scavExtractAccept"), function()
		if accept then return end
		accept = true
		send(game.consent, id, function() net.WriteBool(complication:GetChecked()) end)
	end)
	local text = panel:Add("DLabel")
	text:SetText(L("scavExtractAsk", doctor))
	text:SetFont(fonts.ui)
	text:SetTextColor(colors.light)
	text:SetWrap(true)
	text:Dock(FILL)
end

local function waiting(id, underway)
	local panel = panelFor(id, 132)
	button(panel, L("scavExtractStop"), function() panel:Close() end)
	local text = panel:Add("DLabel")
	text:SetText(L(underway and "scavExtractUnderway" or "scavExtractWaiting"))
	text:SetFont(fonts.ui)
	text:SetTextColor(colors.light)
	text:SetWrap(true)
	text:Dock(FILL)
end

local function cellPosition(cell, w, h)
	local index = cell - 1
	return (index % game.columns + 0.5) * w / game.columns,
		(math.floor(index / game.columns) + 0.5) * h / game.rows
end

local function start(id, seconds, errors, route, telemetry)
	local panel = panelFor(id, math.min(490, ScrH() - 60))
	local data = {step = 1, sequence = 0, errors = errors, deadline = RealTime() + seconds,
		ready = RealTime() + game.minInterval + 0.04, telemetry = telemetry}
	panel.extractionData = data
	button(panel, L("scavExtractStop"), function() panel:Close() end)
	local hint = panel:Add("DLabel")
	hint:SetFont(fonts.ui)
	hint:SetTextColor(colors.light)
	hint:SetText(L("scavExtractHint"))
	hint:SetTall(35)
	hint:SetWrap(true)
	hint:Dock(TOP)
	local status = panel:Add("DLabel")
	status:SetTall(29)
	status:Dock(TOP)
	status:SetFont(fonts.uiBold)
	status:SetTextColor(colors.light)
	local trace = panel:Add("DPanel")
	trace:Dock(BOTTOM)
	trace:SetTall(55)
	trace:DockMargin(0, 6, 0, 0)
	local traceTitle, flatline = L("scavEKG"), L("scavAsystole")
	function trace:Paint(w, h) med.PaintECG(0, 0, w, h, data.telemetry, traceTitle, flatline) end

	local routeIndex, hazards = {}, {}
	for index, cell in ipairs(route) do
		routeIndex[cell] = index
		hazards[cell - game.columns] = true
		hazards[cell + game.columns] = true
	end
	local board = panel:Add("DPanel")
	board:Dock(FILL)
	board:SetMouseInputEnabled(true)
	board:SetCursor("crosshair")
	function board:Paint(w, h)
		med.Frame(0, 0, w, h, false)
		med.Texture(5, 5, w - 10, h - 10, false)
		for cell in pairs(hazards) do
			local x, y = cellPosition(cell, w, h)
			surface.SetDrawColor(colors.damage)
			surface.DrawRect(x - 15, y - 10, 30, 20)
			surface.SetDrawColor(colors.critical)
			surface.DrawOutlinedRect(x - 15, y - 10, 30, 20)
		end
		for i = 1, #route - 1 do
			local x, y = cellPosition(route[i], w, h)
			local xx, yy = cellPosition(route[i + 1], w, h)
			surface.SetDrawColor(i < data.step - 1 and med.Accent() or colors.edge)
			surface.DrawLine(x, y, xx, yy)
		end
		for i, cell in ipairs(route) do
			local x, y = cellPosition(cell, w, h)
			local active = i == data.step
			local size = active and 34 or 26
			surface.SetDrawColor(active and colors.copper or colors.track)
			surface.DrawRect(x - size / 2, y - size / 2, size, size)
			surface.SetDrawColor(i <= data.step and med.Accent() or colors.line)
			surface.DrawOutlinedRect(x - size / 2, y - size / 2, size, size)
			draw.SimpleText(tostring(i), fonts.uiBold, x, y, active and colors.background or colors.light,
				TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
	function board:OnMousePressed(code)
		if code ~= MOUSE_LEFT then return end
		self.held = true
		self.lastCell = nil
		self:MouseCapture(true)
	end
	function board:OnMouseReleased(code)
		if code ~= MOUSE_LEFT then return end
		self.held = false
		self:MouseCapture(false)
	end
	local function sendMove(pending)
		send(game.move, id, function()
			net.WriteUInt(pending.sequence, 8)
			net.WriteUInt(pending.cell, 6)
		end)
		pending.retry = RealTime() + 0.7
	end
	function board:Think()
		local now = RealTime()
		local remaining = math.max(0, math.ceil(data.deadline - now))
		if data.lastSeconds ~= remaining or data.lastErrors ~= data.errors then
			data.lastSeconds, data.lastErrors = remaining, data.errors
			status:SetText(L("scavExtractStatus", remaining, data.errors))
		end
		if remaining == 0 then return end
		if data.pending then
			if now >= data.pending.retry then sendMove(data.pending) end
			return
		end
		if not self.held or now < data.ready then return end
		local x, y = self:LocalCursorPos()
		local w, h = self:GetSize()
		if w <= 0 or h <= 0 then return end
		local col, row = math.floor(x / w * game.columns), math.floor(y / h * game.rows)
		if col < 0 or col >= game.columns or row < 0 or row >= game.rows then return end
		local cell = row * game.columns + col + 1
		local cx, cy = cellPosition(cell, w, h)
		if math.abs(x - cx) > 17 or math.abs(y - cy) > 15 then return end
		if cell == self.lastCell or not hazards[cell] and not routeIndex[cell] then return end
		self.lastCell = cell
		if routeIndex[cell] and routeIndex[cell] < data.step then return end
		data.pending = {sequence = data.sequence + 1, cell = cell}
		sendMove(data.pending)
	end
end

local function indicators()
	local pulse = net.ReadBool() and net.ReadUInt(8) or nil
	return {dead = 0, pulse = pulse, race = med.Race(net.ReadUInt(1)).id}
end

net.Receive(game.output, function()
	local event, id = net.ReadUInt(3), net.ReadUInt(32)
	if event == game.invite then
		prompt(id, net.ReadString())
	elseif event == game.waiting then
		waiting(id, net.ReadBool())
	elseif event == game.start then
		local seconds, errors, route = net.ReadUInt(6), net.ReadUInt(3), {}
		for i = 1, game.columns do route[i] = net.ReadUInt(6) end
		start(id, seconds, errors, route, indicators())
	elseif event == game.progress and IsValid(frame) and frame.procedureID == id and frame.extractionData then
		local data = frame.extractionData
		local sequence, step, errors = net.ReadUInt(8), net.ReadUInt(4), net.ReadUInt(3)
		if not data.pending or sequence ~= data.pending.sequence then return end
		data.telemetry = indicators()
		data.sequence, data.step, data.errors = sequence, step, errors
		data.pending, data.ready = nil, RealTime() + game.minInterval + 0.04
	elseif event == game.result then
		local outcome = game.outcomes[net.ReadUInt(3)]
		local complication = net.ReadBool()
		if IsValid(frame) and frame.procedureID == id then close() end
		if outcome then ix.util.NotifyLocalized(complication and "scavExtractComplication" or outcome) end
	end
end)
