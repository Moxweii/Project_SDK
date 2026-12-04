local med = PLUGIN.medical
local cfg = med.arrest
local cases, bodies, pending, treating = {}, {}, {}, {}
local counter = 0

util.AddNetworkString(cfg.update)
util.AddNetworkString(cfg.request)

local function current(case)
	return IsValid(case.client) and not case.client:Alive() and case.client:GetCharacter() == case.character
end

local function report(case)
	if not IsValid(case.client) then return end
	net.Start(cfg.update)
	net.WriteUInt(case.id, 32)
	net.WriteUInt(case.display, 2)
	net.WriteBool(case.final == true)
	net.WriteBool(case.rescuer ~= nil)
	net.WriteBool(case.shutdown == true)
	net.WriteBool(case.destroy == true)
	net.WriteFloat(case.deadline)
	net.Send(case.client)
end

local function removeBody(body)
	if not IsValid(body) then return end
	bodies[body] = nil
	body:Remove()
end

local function stopRescue(case, canceled)
	local rescuer = case.rescuer
	if not rescuer then return end
	treating[rescuer] = nil
	case.rescuer, case.kit, case.finish = nil, nil, nil
	if IsValid(rescuer) then
		rescuer:SetAction()
		if canceled then rescuer:NotifyLocalized("scavArrestAbort") end
	end
end

function med.CloseArrest(client)
	local case = cases[client]
	removeBody(pending[client])
	pending[client] = nil
	if treating[client] then
		local patient = treating[client]
		stopRescue(patient, false)
		report(patient)
	end
	if not case then return end
	cases[client] = nil
	stopRescue(case, true)
	removeBody(case.body)
	if IsValid(client) then
		net.Start(cfg.update)
		net.WriteUInt(0, 32)
		net.Send(client)
	end
end

function med.IsResuscitating(client)
	return treating[client] ~= nil
end

function PLUGIN:ShouldSpawnClientRagdoll(client)
	if not client:GetCharacter() then return end
	removeBody(pending[client])
	local body = client:CreateServerRagdoll(true)
	if not IsValid(body) then return end
	pending[client] = body
	return false
end

function PLUGIN:ShouldUseDefaultDeathScreen(client)
	if client:GetCharacter() then return false end
end

function med.OpenArrest(client, character)
	if not character then return end
	local body = pending[client]
	pending[client] = nil
	med.CloseArrest(client)
	local code, status = med.ReadChip(character)
	local chip = med.chips[code]
	local present = chip and status ~= med.chipStatus.removed
	local online = status == med.chipStatus.active
	local display = present and (online and 1 or 2) or 0
	counter = (counter % 4294967295) + 1
	local recoverable = IsValid(body)
	local now = CurTime()
	local earliestRespawn = now + ix.config.Get("spawnTime", 5)
	local case = {id = counter, client = client, character = character, body = body, display = display,
		final = not recoverable, deadline = recoverable and now + cfg.window or earliestRespawn,
		earliestRespawn = earliestRespawn,
		shutdown = recoverable and present and status ~= med.chipStatus.locked,
		destroy = recoverable and present and online and (chip.id == "s2" or chip.id == "s3")}
	cases[client] = case
	if IsValid(body) then
		bodies[body] = case
		body:SetNW2Bool("wagtailRescueBody", true)
	end
	med.RecordTerminalEvent(character, "arrest")
	report(case)
end

local function finalize(case, respawnAt)
	stopRescue(case, true)
	case.final, case.shutdown, case.destroy = true, false, false
	case.deadline = respawnAt or CurTime() + ix.config.Get("spawnTime", 5)
	if IsValid(case.body) then case.body:SetNW2Bool("wagtailRescueBody", false) end
	report(case)
end

local function canHelp(client, case, kit)
	if not current(case) or case.final or CurTime() >= case.deadline or not IsValid(case.body)
		or not IsValid(client) or not client:Alive() or client:IsRestricted()
		or (med.ExtractionBusy and med.ExtractionBusy(client)) or (med.Scanning and med.Scanning(client))
		or (not kit and med.HasTreatment(client)) or client:GetPos():DistToSqr(case.body:WorldSpaceCenter()) > cfg.range ^ 2 then return end
	local character = client:GetCharacter()
	if not character or med.Get(character).conscious <= 0 then return end
	local permitted = hook.Run("WagtailCanResuscitate", client, case.client)
	local job = ix.class.Get(character:GetClass())
	if permitted == false or (not permitted and not (job and job.department == "nkz")
		and character:GetAttribute("medical", 0) < 35) then return end
	local inventory = character:GetInventory()
	if not inventory then return end
	local available = kit or inventory:HasItem("scav_ai2")
	if not available or available.uniqueID ~= "scav_ai2" or ix.item.instances[available.id] ~= available
		or inventory:GetItems()[available.id] ~= available
		or hook.Run("CanPlayerInteractItem", client, "scavResuscitate", available) == false then return end
	local trace = util.TraceLine({start = client:EyePos(), endpos = case.body:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	if trace.Hit and trace.Entity ~= case.body then return end
	return available
end

function PLUGIN:KeyPress(client, key)
	if key ~= IN_USE or treating[client] or not client:Alive() then return end
	local trace = client:GetEyeTraceNoCursor()
	local case = bodies[trace.Entity]
	if not case or case.final or case.rescuer or CurTime() >= case.deadline then return end
	local kit = canHelp(client, case)
	if not kit then client:NotifyLocalized("scavArrestDenied") return end
	case.rescuer, case.kit, case.finish = client, kit, CurTime() + cfg.rescue
	case.rescuerCharacter = client:GetCharacter()
	treating[client] = case
	client:SetAction("@scavArrestRescue", cfg.rescue)
	client:NotifyLocalized("scavArrestStarted")
	report(case)
end

local spots = {Vector(0, 0, 4), Vector(31, 0, 4), Vector(-31, 0, 4), Vector(0, 31, 4), Vector(0, -31, 4)}
local function revive(case)
	local client, body, rescuer, kit = case.client, case.body, case.rescuer, case.kit
	local base = body:GetPos()
	local mins, maxs = client:GetHull()
	local pos
	for _, offset in ipairs(spots) do
		local point = base + offset
		local ceiling = point + Vector(0, 0, 16)
		local trace = util.TraceHull({start = ceiling, endpos = point, mins = mins, maxs = maxs,
			filter = {client, body}, mask = MASK_PLAYERSOLID})
		if not trace.StartSolid and not trace.AllSolid and util.IsInWorld(trace.HitPos) then pos = trace.HitPos break end
	end
	if not pos then stopRescue(case, true) report(case) return end

	local health = med.Get(case.character)
	stopRescue(case)
	kit:Remove()
	health.dead, health.conscious, health.condition = 0, 45, 28
	health.pulse = med.Race(health.race).pulse
	health.blood = math.max(health.blood, med.Race(health.race).blood * 0.60)
	for _, part in pairs(health.parts) do
		if part.bleed > 0 then part.bleed, part.bandage = 0, true end
	end
	health.loss = 0
	med.RecordTerminalEvent(case.character, "resuscitated")
	med.CloseArrest(client)
	client:Spawn()
	client:SetPos(pos)
	client:SetHealth(math.max(1, math.Round(client:GetMaxHealth() * 0.28)))
	rescuer:NotifyLocalized("scavArrestHelp")
	client:NotifyLocalized("scavArrestHelp")
end

function med.TickArrests(now)
	for client, case in pairs(cases) do
		if not current(case) then
			med.CloseArrest(client)
		elseif not case.final and now >= case.deadline then
			finalize(case)
		elseif case.rescuer then
			if not IsValid(case.rescuer) or case.rescuer:GetCharacter() ~= case.rescuerCharacter
				or not canHelp(case.rescuer, case, case.kit) then
				stopRescue(case, true)
				report(case)
			elseif now >= case.finish then
				revive(case)
			end
		end
	end
end

function PLUGIN:CanPlayerUseCharacter(client)
	local case = cases[client]
	if case and current(case) then return false, "@scavArrestChangeDenied" end
end

function PLUGIN:PlayerDeathThink(client)
	local case = cases[client]
	if not case or not current(case) then return end
	if case.final and CurTime() >= case.deadline then
		med.CloseArrest(client)
		client:Spawn()
	end
	return false
end

net.Receive(cfg.request, function(length, client)
	if length ~= 32 and length ~= 33 then return end
	local id = net.ReadUInt(32)
	local case = cases[client]
	local now = CurTime()
	if not case or case.id ~= id or not current(case) or case.final or now >= case.deadline then return end
	-- Запрос возрождения содержит только ID текущего эпизода.
	if length == 32 then
		finalize(case, math.max(now, case.earliestRespawn))
		return
	end
	local burn = net.ReadBool()
	local code, status = med.ReadChip(case.character)
	local chip = med.chips[code]
	if not chip or status == med.chipStatus.removed or status == med.chipStatus.locked then return end
	if burn then
		if not case.destroy or status ~= med.chipStatus.active or (chip.id ~= "s2" and chip.id ~= "s3") then return end
		if not med.SetChip(client, case.character, "none", "removed") then return end
		if IsValid(case.body) then
			local fx = EffectData()
			fx:SetOrigin(case.body:WorldSpaceCenter())
			util.Effect("cball_explode", fx, true, true)
			case.body:EmitSound("ambient/energy/zap1.wav", 61, 93)
		end
		med.RecordTerminalEvent(case.character, "chipBurn")
	else
		if not case.shutdown or not med.SetChip(client, case.character, chip.id, "locked") then return end
		med.RecordTerminalEvent(case.character, "chipShutdown")
	end
	case.display = 2
	finalize(case)
end)

function med.CloseAllArrests()
	for client in pairs(cases) do med.CloseArrest(client) end
	for client in pairs(pending) do med.CloseArrest(client) end
end
