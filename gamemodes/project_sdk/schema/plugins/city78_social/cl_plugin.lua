local social = ix.wagtailSocial
local active

function PLUGIN:GetPlayerEntityMenu(target, options)
	if target == LocalPlayer() or not target:Alive() then return end
	for i, name in ipairs(social.names) do
		options[name] = function()
			net.Start(social.input)
			net.WriteUInt(0, 2)
			net.WriteEntity(target)
			net.WriteBool(i == 2)
			net.SendToServer()
		end
	end
end

function social.Open()
	net.Start(social.input)
	net.WriteUInt(2, 2)
	net.SendToServer()
end

local function panelFor(handle, start)
	if IsValid(active) then active:Remove() end
	local frame = vgui.Create("DFrame")
	active = frame
	frame.handle = handle
	frame:SetTitle("Самообладание")
	frame:SetSkin(derma.GetNamedSkin("scavhud") and "scavhud" or "helix")
	frame:SetSize(math.min(460, ScrW() - 24), 210)
	frame:Center()
	frame:MakePopup()
	local status = frame:Add("DLabel")
	status:Dock(TOP)
	status:SetTall(32)
	status:SetContentAlignment(5)
	status:SetText("Нажмите в отмеченный момент каждого из трёх циклов")
	local bar = frame:Add("DPanel")
	bar:Dock(TOP)
	bar:SetTall(53)
	function bar:Paint(w, h)
		local elapsed = CurTime() - start
		local fraction = elapsed >= 0 and (elapsed % social.cycle) / social.cycle or 0
		draw.RoundedBox(3, 10, 14, w - 20, 20, Color(28, 38, 40))
		draw.RoundedBox(2, 10 + (w - 20) * (social.moment - social.tolerance) / social.cycle, 14,
			(w - 20) * social.tolerance * 2 / social.cycle, 20, Color(73, 118, 101))
		draw.RoundedBox(1, 10 + (w - 20) * fraction - 2, 10, 4, 28, Color(228, 223, 190))
	end
	local push = frame:Add("DButton")
	push:SetText("Ровный выдох")
	push:Dock(BOTTOM)
	push:SetTall(35)
	local previous
	function push:Think()
		local step = math.floor((CurTime() - start) / social.cycle)
		self:SetEnabled(step >= 0 and step < social.rounds and step ~= previous)
	end
	function push:DoClick()
		if not self:IsEnabled() then return end
		previous = math.floor((CurTime() - start) / social.cycle)
		net.Start(social.input)
		net.WriteUInt(3, 2)
		net.WriteUInt(handle, 20)
		net.SendToServer()
	end
	frame.result = status
end

net.Receive(social.update, function()
	local event, handle = net.ReadUInt(2), net.ReadUInt(20)
	if event == 0 then
		local name, pet = net.ReadString(), net.ReadBool()
		local function respond(yes)
			net.Start(social.input)
			net.WriteUInt(1, 2)
			net.WriteUInt(handle, 20)
			net.WriteBool(yes)
			net.SendToServer()
		end
		Derma_Query(name .. (pet and " хочет вас погладить." or " хочет вас обнять."), "Запрос поддержки",
			"Согласиться", function() respond(true) end, "Отказаться", function() respond(false) end)
	elseif event == 1 then
		panelFor(handle, net.ReadFloat())
	elseif event == 2 then
		local hits = net.ReadUInt(2)
		if IsValid(active) and active.handle == handle then
			active.result:SetText("Упражнение окончено · " .. hits .. " из " .. social.rounds)
			local done = active
			timer.Simple(2.4, function() if IsValid(done) then done:Remove() end end)
		end
	end
end)

function PLUGIN:OnUnload()
	if IsValid(active) then active:Remove() end
end
