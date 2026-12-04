local registry = ix.cityRegistry
local terminals, sessions, attempts, records = {}, {}, {}, {}
local pins = {}
local nextTick = 0
local recordFields = {"loyalty", "violation", "shifts", "rations"}

util.AddNetworkString(registry.state)
util.AddNetworkString(registry.input)

ix.log.AddType("wagtailPINLock", function(client, name)
	return string.format("%s / терминал %s / три неверных PIN.", client:Name(), name)
end)
ix.log.AddType("wagtailRegistryOpen", function(client, name, id)
	return string.format("%s / терминал %s / вход персонажа #%d.", client:Name(), name, id)
end)

local function allows(client, department)
	local char = IsValid(client) and client:IsPlayer() and client:Alive() and client:GetCharacter()
	if not char or client:IsRestricted() then return false end
	if client:IsSuperAdmin() then return true end
	local role = registry.roles[department]
	local class = ix.class.Get(char:GetClass())
	if role == "gsr" then return char:GetFaction() == ix.faction.GetIndex("gsr") end
	return role and class and class.department == role and class.faction == char:GetFaction()
end

local function nearby(client, entity)
	if client:GetPos():DistToSqr(entity:GetPos()) > registry.distance ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == entity
end

local function valid(client, session)
	local entity = session.entity
	return IsValid(client) and IsValid(entity) and entity:GetDepartment() == session.department
		and allows(client, session.department) and client:GetCharacter() == session.character and nearby(client, entity)
end

local function send(client, entity, status, duration)
	net.Start(registry.state)
	net.WriteUInt(status, 3)
	net.WriteEntity(entity or NULL)
	if status == 3 then net.WriteUInt(duration, 7) end
	net.Send(client)
end

local function endSession(client)
	sessions[client] = nil
	if IsValid(client) then send(client, nil, 0) end
end

local function lockKey(client, department)
	return client:SteamID64() .. "/" .. department
end

function registry.Open(client, entity)
	if not IsValid(entity) or entity:GetClass() ~= registry.entity then return end
	local department = entity:GetDepartment()
	if not allows(client, department) or not nearby(client, entity) then
		if IsValid(client) and client:IsPlayer() then client:Notify("Терминал недоступен для вашей должности.") end
		return
	end
	local previous = sessions[client]
	if previous and previous.entity == entity and previous.nextUse > CurTime() then return end
	local session = {entity = entity, department = department, character = client:GetCharacter(),
		nextUse = CurTime() + 0.7, expires = CurTime() + 60}
	sessions[client] = session
	local locked = attempts[lockKey(client, department)]
	if not pins[department] then
		send(client, entity, 4)
	elseif locked and locked.untilTime and locked.untilTime > CurTime() then
		send(client, entity, 3, math.ceil(locked.untilTime - CurTime()))
	else
		send(client, entity, 1)
	end
end

local function track()
	local plugin = ix.plugin.Get("scavhud")
	if not plugin or not plugin.medical then return end
	local med = plugin.medical
	local now = CurTime()
	local online = {}
	for _, client in player.Iterator() do
		local char = client:GetCharacter()
		if char then
			local id = char:GetID()
			local code, status = med.ReadChip(char)
			local record = records[id]
			if status ~= med.chipStatus.removed and med.chips[code] then
				local signal = med.ChipSignal(status, now, id)
				record = record or {id = id}
				records[id], online[id] = record, true
				record.name, record.model = char:GetName():utf8sub(1, 38), med.chips[code].mark
				record.log = char:GetData("city78Registry", {})
				record.goneAt = nil
				if signal == med.signals.ok or signal == med.signals.damaged then
					local pos = client:GetPos()
					if util.IsInWorld(pos) then
						record.seen = now
						record.x, record.y = math.floor(pos.x / 256), math.floor(pos.y / 256)
						record.status = signal == med.signals.ok and 1 or 2
					else
						record.status = 5
					end
				else
					record.status = status == med.chipStatus.locked and 4 or 3
				end
			elseif record then
				online[id], record.status = true, 6
				record.goneAt = record.goneAt or now
			end
		end
	end
	for id, record in pairs(records) do
		if not online[id] then record.status, record.goneAt = 5, record.goneAt or now end
		if record.goneAt and now - record.goneAt >= 900 then records[id] = nil end
	end
end

local function snapshot(client, session)
	local rows = {}
	for _, entry in pairs(records) do rows[#rows + 1] = entry end
	table.sort(rows, function(a, b)
		if a.status ~= b.status then return a.status > b.status end
		if (a.seen or 0) ~= (b.seen or 0) then return (a.seen or 0) > (b.seen or 0) end
		return a.id < b.id
	end)

	local count = math.min(#rows, registry.entries)
	net.Start(registry.state)
	net.WriteUInt(5, 3)
	net.WriteEntity(session.entity)
	net.WriteUInt(count, 6)
	for i = 1, count do
		local row = rows[i]
		net.WriteUInt(row.id, 32)
		net.WriteString(row.name)
		net.WriteString(row.model)
		net.WriteUInt(row.status, 3)
		net.WriteBool(row.seen ~= nil)
		if row.seen then
			net.WriteInt(math.Clamp(row.x, -32768, 32767), 16)
			net.WriteInt(math.Clamp(row.y, -32768, 32767), 16)
			net.WriteUInt(math.min(65535, math.floor(CurTime() - row.seen)), 16)
		end
		for _, key in ipairs(recordFields) do
			net.WriteUInt(math.Clamp(math.floor(tonumber(row.log[key]) or 0), 0, 65535), 16)
		end
	end
	net.Send(client)
end

local function digest(department, pin)
	return util.SHA256("wagtail/registry/" .. game.GetMap() .. "/" .. department .. "/" .. pin)
end

net.Receive(registry.input, function(length, client)
	local session = sessions[client]
	if not session or length < 1 then return end
	if not valid(client, session) or CurTime() >= session.expires then endSession(client) return end
	local submitting = net.ReadBool()
	if not submitting and length == 1 then endSession(client) return end
	if not submitting or length ~= 17 or session.authorized or CurTime() < session.nextUse then return end
	session.nextUse = CurTime() + 1
	local key = lockKey(client, session.department)
	local failure = attempts[key]
	if failure and failure.untilTime and failure.untilTime > CurTime() then
		send(client, session.entity, 3, math.ceil(failure.untilTime - CurTime()))
		return
	end
	local code = net.ReadUInt(16)
	local configured = pins[session.department]
	if not configured then send(client, session.entity, 4) return end
	if code <= 9999 and configured == digest(session.department, string.format("%04d", code)) then
		attempts[key] = nil
		session.authorized, session.expires = true, CurTime() + 75
		ix.log.Add(client, "wagtailRegistryOpen", registry.titles[session.department], session.character:GetID())
		track()
		snapshot(client, session)
	else
		local now = CurTime()
		if not failure or now >= failure.reset then failure = {count = 0, reset = now + 60} end
		attempts[key] = failure
		failure.count = failure.count + 1
		if failure.count >= 3 then
			failure.untilTime = now + 60
			failure.reset = failure.untilTime
			session.expires = failure.untilTime + 20
			ix.log.Add(client, "wagtailPINLock", registry.titles[session.department])
			for _, guard in player.Iterator() do
				local char = guard:GetCharacter()
				local job = char and ix.class.Get(char:GetClass())
				if job and job.department == "ms" then
					guard:Notify("МС / блокировка терминала " .. registry.titles[session.department] .. ".")
				end
			end
			send(client, session.entity, 3, 60)
		else
			send(client, session.entity, 2)
		end
	end
end)

function PLUGIN:Think()
	local now = CurTime()
	if now < nextTick then return end
	nextTick = now + 2
	track()
	for client, session in pairs(sessions) do
		if not valid(client, session) or now >= session.expires then
			endSession(client)
		elseif session.authorized then
			snapshot(client, session)
		end
	end
	for key, entry in pairs(attempts) do
		if now >= entry.reset then attempts[key] = nil end
	end
end

function PLUGIN:PlayerDisconnected(client)
	sessions[client] = nil
end

function PLUGIN:FilterCharacterSyncData(_, payload)
	if not payload.data or not payload.data.city78Registry then return end
	local filtered = table.Copy(payload.data)
	filtered.city78Registry = nil
	payload.data = filtered
end

local function spawn(department, pos, angles)
	local entity = ents.Create(registry.entity)
	if not IsValid(entity) then return end
	entity:SetPos(pos)
	entity:SetAngles(angles)
	entity:SetDepartment(department)
	entity:Spawn()
	terminals[#terminals + 1] = entity
	return entity
end

function PLUGIN:LoadData()
	local data = self:GetData({})
	pins = data.pins or {}
	for _, terminal in ipairs(data.terminals or {}) do
		if registry.roles[terminal.department] then spawn(terminal.department, terminal.pos, terminal.angles) end
	end
end

function PLUGIN:SaveData()
	local data = {}
	for _, entity in ipairs(terminals) do
		if IsValid(entity) then
			data[#data + 1] = {department = entity:GetDepartment(), pos = entity:GetPos(), angles = entity:GetAngles()}
		end
	end
	self:SetData({pins = pins, terminals = data})
end

function PLUGIN:OnUnload()
	for client in pairs(sessions) do endSession(client) end
	for _, entity in ipairs(terminals) do if IsValid(entity) then entity:Remove() end end
end

local function departmentIndex(key)
	for index, department in ipairs(registry.roles) do if key == department then return index end end
end

local plugin = PLUGIN
concommand.Add("ix_wagtail_registry_pin", function(client, _, args)
	if IsValid(client) and not client:IsSuperAdmin() then return end
	local department, pin = departmentIndex((args[1] or ""):lower()), args[2]
	if not department or not pin or not pin:match("^%d%d%d%d$") then
		print("ix_wagtail_registry_pin <kvd|gik|gsr> <четыре цифры>")
		return
	end
	pins[department] = digest(department, pin)
	for viewer, session in pairs(sessions) do
		if session.department == department then endSession(viewer) end
	end
	plugin:SaveData()
	if IsValid(client) then client:Notify("PIN сохранён.") else print("PIN сохранён.") end
end)

ix.command.Add("RegistryPlace", {
	adminOnly = true, arguments = ix.type.string,
	description = "Поставить ведомственный терминал КВД, ГИК или ГСР.",
	OnRun = function(_, client, role)
		local department = departmentIndex(role:lower())
		if not department then return "Укажите kvd, gik или gsr." end
		local trace = client:GetEyeTraceNoCursor()
		if not trace.HitWorld or trace.HitNormal.z < 0.5 or client:GetPos():DistToSqr(trace.HitPos) > 250 ^ 2 then
			return "Наведите прицел на пол рядом с собой."
		end
		local yaw = (client:GetPos() - trace.HitPos):Angle().y
		if not spawn(department, trace.HitPos, Angle(0, yaw, 0)) then return "Терминал не удалось создать." end
		plugin:SaveData()
		return "Терминал установлен."
	end
})

ix.command.Add("RegistryRemove", {
	adminOnly = true, description = "Убрать ведомственный терминал под прицелом.",
	OnRun = function(_, client)
		local target = client:GetEyeTraceNoCursor().Entity
		if not IsValid(target) or target:GetClass() ~= registry.entity or not nearby(client, target) then
			return "Наведите прицел на терминал рядом."
		end
		target:Remove()
		plugin:SaveData()
		return "Терминал убран."
	end
})

ix.command.Add("RegistryRecord", {
	adminOnly = true, arguments = {ix.type.character, ix.type.number, ix.type.number, ix.type.number, ix.type.number},
	description = "Установить записи ОЛ, ОН, смен и выданных пайков.",
	OnRun = function(_, _, character, loyalty, violation, shifts, rations)
		for _, value in ipairs({loyalty, violation, shifts, rations}) do
			if value < 0 or value > 65535 or value % 1 ~= 0 then return "Допустимы целые числа от 0 до 65535." end
		end
		character:SetData("city78Registry", {loyalty = loyalty, violation = violation, shifts = shifts, rations = rations}, true)
		character:Save()
		return "Реестр обновлён."
	end
})
