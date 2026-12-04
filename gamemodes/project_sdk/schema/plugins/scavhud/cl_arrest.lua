local med = PLUGIN.medical
local cfg, theme = med.arrest, med.theme
local colors, fonts = theme.colors, theme.fonts
local panel, record, confirm

local function close()
	if IsValid(confirm) then confirm:Remove() end
	if IsValid(panel) then panel:Remove() end
	panel, record, confirm = nil, nil, nil
end
med.CloseArrestUI = close

local function button(parent, key, action)
	local control = parent:Add("DButton")
	control:SetText("")
	local text = L(key)
	local respawn = action == "respawn"
	local accent = respawn and colors.green or action == "destroy" and colors.critical or colors.edge
	function control:Paint(w, h)
		surface.SetDrawColor(self:IsHovered() and colors.navSelected or colors.nav)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(accent)
		surface.DrawOutlinedRect(0, 0, w, h)
		draw.SimpleText(text, fonts.uiBold, w / 2, h / 2, colors.light, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	control.DoClick = function()
		if not record or record.final or IsValid(confirm) then return end
		local id = record.id
		local prompt = L(respawn and "scavArrestRespawnConfirm" or "scavArrestConfirm")
		confirm = Derma_Query(prompt, text, respawn and text or L("scavArrestYes"), function()
			if not record or record.id ~= id or record.final then return end
			net.Start(cfg.request)
			net.WriteUInt(id, 32)
			if not respawn then net.WriteBool(action == "destroy") end
			net.SendToServer()
		end, L("scavArrestNo"))
		if IsValid(confirm) then
			confirm:SetZPos(32001)
			confirm:SetSkin("scavhud")
		end
	end
	return control
end

local function show(data)
	close()
	record = data
	local native = ix.gui.deathScreen
	if IsValid(native) then native:Remove() end
	panel = vgui.Create("EditablePanel")
	panel:SetSize(ScrW(), ScrH())
	panel:SetZPos(32000)
	local respawn, shutdown, destroy
	if not data.final then
		panel:MakePopup()
		panel:SetKeyboardInputEnabled(false)
		respawn = button(panel, "scavArrestRespawnButton", "respawn")
		if data.shutdown then shutdown = button(panel, "scavArrestShutdown", "shutdown") end
		if data.destroy then destroy = button(panel, "scavArrestDestroy", "destroy") end
	else
		panel:SetMouseInputEnabled(false)
	end

	local header = L(data.final and "scavArrestFinal" or data.display == 1 and "scavArrestTitle" or "scavArrestDamaged")
	local progressKey = data.final and "scavArrestRespawn" or "scavArrestWindow"
	local rescue = L("scavArrestRescue")
	local shown, countdown
	function panel:Think()
		local client = LocalPlayer()
		if not IsValid(client) or not client:GetCharacter() then close() return end
		if client:Alive() and not (self.pendingUntil and RealTime() < self.pendingUntil) then close() return end
		if self:GetWide() ~= ScrW() or self:GetTall() ~= ScrH() then self:SetSize(ScrW(), ScrH()) end
	end
	panel.pendingUntil = RealTime() + 1
	function panel:PerformLayout(w, h)
		local width, height = math.min(220, w * 0.23), math.max(36, h * 0.039)
		local x, y = w / 2, h * 0.62
		if IsValid(respawn) then
			respawn:SetSize(width, height)
			respawn:SetPos(x - width / 2, y)
			y = y + height + 8
		end
		if IsValid(shutdown) then
			shutdown:SetSize(width, height)
			shutdown:SetPos(IsValid(destroy) and x - width - 5 or x - width / 2, y)
		end
		if IsValid(destroy) then destroy:SetSize(width, height) destroy:SetPos(x + 5, y) end
	end
	function panel:Paint(w, h)
		surface.SetDrawColor(colors.darkWash)
		surface.DrawRect(0, 0, w, h)
		if data.display == 0 then return end
		local sec = math.max(0, math.ceil(data.deadline - CurTime()))
		if sec ~= shown then shown, countdown = sec, L(progressKey, sec) end
		local width = math.min(520 * med.scale, w * 0.76)
		local x, y, height = (w - width) / 2, h * 0.38, h * 0.20
		theme.DrawPanel(x, y, width, height)
		local tone = data.final and colors.ash or data.display == 2 and colors.amber or colors.critical
		surface.SetDrawColor(tone)
		local lineY = y + height * 0.44
		if data.display == 2 and ix.option.Get("scavhudEffects", true) then
			for i = 0, 7 do
				local from = x + 23 + i * (width - 46) / 8
				local offset = math.sin(RealTime() * 8 + i * 1.7) * 2
				surface.DrawLine(from, lineY + offset, from + (width - 46) / 8 - 7, lineY + offset)
			end
		else
			surface.DrawLine(x + 23, lineY, x + width - 23, lineY)
		end
		draw.SimpleText(header, fonts.uiTitle, w / 2, y + height * 0.25, tone, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(countdown, fonts.ui, w / 2, y + height * (data.rescue and 0.56 or 0.66),
			colors.light, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if data.rescue then
			draw.SimpleText(rescue, fonts.uiSmall, w / 2, y + height * 0.70, colors.green,
				TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
		theme.DrawSegBar(x + 22, y + height * 0.81, width - 44, math.max(4, 7 * med.scale),
			math.Clamp((data.deadline - CurTime()) / (data.final and math.max(1, ix.config.Get("spawnTime", 5)) or cfg.window), 0, 1),
			tone)
	end
end

net.Receive(cfg.update, function()
	local id = net.ReadUInt(32)
	if id == 0 then close() return end
	show({id = id, display = net.ReadUInt(2), final = net.ReadBool(), rescue = net.ReadBool(),
		shutdown = net.ReadBool(), destroy = net.ReadBool(), deadline = net.ReadFloat()})
end)
