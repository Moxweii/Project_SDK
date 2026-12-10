local registry, plugin = ix.cityRegistry, PLUGIN
local state = registry.states
local terminals, sessions, records = {}, {}, {}
local serial = 0
local loading, unloading = false, false
local nextTick, nextPoll = 0, 0
local recordFields = {"loyalty", "violation", "shifts", "rations"}
local private = {city78Registry = true, city78RegistryGrade = true, city78RegistryApprovals = true}

util.AddNetworkString(registry.state)
util.AddNetworkString(registry.input)
util.AddNetworkString(registry.service)

ix.log.AddType("wagtailRegistryAccess", function(client, name, entityID, charID, detail)
	return string.format("%s / %s #%d / персонаж #%d / %s.", client:Name(), name, entityID, charID, detail)
end)

local function operator(client)
	if not IsValid(client) or not client:IsPlayer() or not client:Alive() or client:IsRestricted()
		or (client.InVehicle and client:InVehicle()) then return end
	return client:GetCharacter()
end

local function member(character, conf)
	local faction = ix.faction.GetIndex(conf.faction)
	return faction ~= nil and faction > 0 and character:GetFaction() == faction
end

local function nearby(client, entity)
	if client:GetPos():DistToSqr(entity:GetPos()) > registry.distance ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == entity
end

local function valid(client, session)
	local entity = session.entity
	return operator(client) == session.character and registry.Department(entity) == session.department
		and nearby(client, entity)
end

local function beginMessage(session, status)
	net.Start(registry.state)
	net.WriteUInt(status, 4)
	net.WriteEntity(session.entity)
	net.WriteUInt(session.id, 32)
	net.WriteUInt(session.department, 4)
end

local function endSession(client)
	local session = sessions[client]
	sessions[client] = nil
	if session and IsValid(client) then
		beginMessage(session, state.closed)
		net.Send(client)
	end
end

function registry.Open(client, entity)
	local department = registry.Department(entity)
	local conf = department and registry.departments[department]
	local character = operator(client)
	if not conf or not character or not nearby(client, entity) then return end
	if hook.Run("WagtailRegistryCanUse", client, entity) == false then
		return client:Notify("Терминал отключён. Район без питания.")
	end
	local now = CurTime()
	local previous = sessions[client]
	if previous and (previous.entity == entity or now < previous.opened + registry.focusTime) then return end
	if previous then endSession(client) end

	local authorized = member(character, conf)
	serial = (serial % 4294967295) + 1
	local session = {entity = entity, department = department, conf = conf, character = character,
		id = serial, opened = now, authorized = authorized, expires = now + (authorized and 75 or 9), snapshotAt = now + 0.6}
	sessions[client] = session
	ix.log.Add(client, "wagtailRegistryAccess", conf.name, entity:EntIndex(), character:GetID(),
		authorized and "вход по фракции" or "отказ / другая фракция")
	beginMessage(session, authorized and state.granted or state.denied)
	if authorized then net.WriteString(character:GetName():utf8sub(1, 42)) end
	net.Send(client)
end

function PLUGIN:KeyPress(client, key)
	if key ~= IN_USE or not operator(client) then return end
	local target = client:GetEyeTraceNoCursor().Entity
	if registry.Use(client, target) then return end
	for entity in pairs(terminals) do
		if entity ~= target and registry.Use(client, entity) then return end
	end
end

function registry.Use(client, entity)
	if not IsValid(client) or not client:IsPlayer() or not registry.IsEntity(entity) then return end
	local city = ix.wagtailCity
	if city and city.HasTerminalSession and city.HasTerminalSession(client, entity) then return end
	local screen = ix.wagtailStation
	local x, y = screen.Aim(client, entity, registry.distance, true)
	if not screen.Inside(x, y, screen.login) then return end
	registry.Open(client, entity)
	return true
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
				record.faction = char:GetFaction()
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
				online[id], record.status, record.faction = true, 6, char:GetFaction()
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
	local faction = ix.faction.GetIndex(session.conf.faction)
	local rows = {}
	for _, entry in pairs(records) do
		if entry.faction == faction then
			rows[#rows + 1] = entry
		end
	end
	table.sort(rows, function(a, b)
		if session.conf.signal and a.status ~= b.status then return a.status > b.status end
		if session.conf.signal and (a.seen or 0) ~= (b.seen or 0) then return (a.seen or 0) > (b.seen or 0) end
		return a.id < b.id
	end)

	local count = math.min(#rows, registry.entries)
	beginMessage(session, state.records)
	net.WriteUInt(count, 6)
	for i = 1, count do
		local row = rows[i]
		net.WriteUInt(row.id, 32)
		net.WriteString(row.name)
		net.WriteString(row.model)
		if session.conf.signal then
			net.WriteUInt(row.status, 3)
			net.WriteBool(row.seen ~= nil)
			if row.seen then
				net.WriteInt(math.Clamp(row.x, -32768, 32767), 16)
				net.WriteInt(math.Clamp(row.y, -32768, 32767), 16)
				net.WriteUInt(math.min(65535, math.floor(CurTime() - row.seen)), 16)
			end
		end
		if session.conf.ledger then
			for _, key in ipairs(recordFields) do
				net.WriteUInt(math.Clamp(math.floor(tonumber(row.log[key]) or 0), 0, 65535), 16)
			end
		end
	end
	net.Send(client)
end

net.Receive(registry.input, function(length, client)
	local session = sessions[client]
	if length == 32 and session and net.ReadUInt(32) == session.id then endSession(client) end
end)

net.Receive(registry.service, function(length, client)
	local session = sessions[client]
	if length ~= 32 or not session or not session.authorized or CurTime() >= session.expires
		or net.ReadUInt(32) ~= session.id or not valid(client, session) or not member(session.character, session.conf)
		or hook.Run("WagtailRegistryCanUse", client, session.entity) == false then return end

	local city = ix.wagtailCity
	if not city or not city.OpenOffice then return end
	local entity, expected = session.entity, session.department
	local function access(viewer, character)
		return operator(viewer) == character and registry.Department(entity) == expected
			and nearby(viewer, entity) and member(character, session.conf)
			and hook.Run("WagtailRegistryCanUse", viewer, entity) ~= false
	end
	endSession(client)
	city.OpenOffice(client, session.conf.id, entity, access)
end)

function PLUGIN:Think()
	local now = CurTime()
	if now < nextTick then return end
	nextTick = now + 0.15
	local poll = now >= nextPoll
	if poll then
		nextPoll = now + 2
		track()
	end
	for client, session in pairs(sessions) do
		if not valid(client, session) or now >= session.expires or hook.Run("WagtailRegistryCanUse", client, session.entity) == false
			or session.authorized and not member(session.character, session.conf) then
			endSession(client)
		elseif session.authorized and now >= session.snapshotAt and (poll or not session.sent) then
			session.sent = true
			snapshot(client, session)
		end
	end
end

function PLUGIN:StartCommand(client, command)
	if sessions[client] then
		command:ClearMovement()
		command:ClearButtons()
	end
end

function PLUGIN:PlayerDisconnected(client)
	sessions[client] = nil
end

function PLUGIN:CharacterVarChanged(character, field, before, after)
	if field == "faction" and before ~= after then records[character:GetID()] = nil end
end

function PLUGIN:FilterCharacterSyncData(_, payload)
	if not payload.data then return end
	for key in pairs(private) do
		if payload.data[key] ~= nil then
			local filtered = table.Copy(payload.data)
			for hidden in pairs(private) do filtered[hidden] = nil end
			payload.data = filtered
			return
		end
	end
end
function registry.Track(entity)
	if terminals[entity] then return end
	terminals[entity] = true
	entity:CallOnRemove("wagtailRegistryPersistence", function(removed)
		terminals[removed] = nil
		if not unloading then timer.Create("wagtailRegistrySave", 0.5, 1, function() plugin:SaveData() end) end
	end)
	if not loading then timer.Create("wagtailRegistrySave", 0.5, 1, function() plugin:SaveData() end) end
end

local function spawn(department, pos, angles, mapFixture)
	local entity = ents.Create(registry.entity)
	if not IsValid(entity) then return end
	entity.wagtailMapFixture = mapFixture
	entity:SetPos(pos)
	entity:SetAngles(angles)
	entity:SetDepartment(department)
	entity:Spawn()
	return entity
end

function PLUGIN:LoadData()
	local data = self:GetData({})
	loading = true
	for _, terminal in ipairs(data.terminals or {}) do
		if registry.departments[terminal.department] then spawn(terminal.department, terminal.pos, terminal.angles) end
	end
	loading = false
end

function PLUGIN:PostLoadData()
	if game.GetMap() ~= "rp_komsomolsk_kotun" then return end
	local placed = {}
	for entity in pairs(terminals) do
		local department = registry.Department(entity)
		if department then placed[department] = true end
	end
	for index, department in ipairs(registry.departments) do
		local anchor = not placed[index] and ents.FindByName("kotun_registry_" .. department.id)[1]
		if IsValid(anchor) then spawn(index, anchor:GetPos(), anchor:GetAngles(), true) end
	end
end

function PLUGIN:SaveData()
	local data = {}
	for entity in pairs(terminals) do
		local department = registry.Department(entity)
		if department and not entity.wagtailMapFixture then
			data[#data + 1] = {department = department, pos = entity:GetPos(), angles = entity:GetAngles()}
		end
	end
	self:SetData({terminals = data})
end

function PLUGIN:OnUnload()
	unloading = true
	if timer then timer.Remove("wagtailRegistrySave") end
	for client in pairs(sessions) do endSession(client) end
	for entity in pairs(terminals) do if IsValid(entity) then entity:Remove() end end
end

ix.command.Add("RegistryPlace", {
	adminOnly = true, arguments = ix.type.string,
	description = "Поставить ведомственный терминал.",
	OnRun = function(_, client, role)
		local department = registry.byID[role:lower()]
		if not department then return "Укажите kvd, gik, gsr, nkt, nkz, ors, gph, schop, vdk или pack." end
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
		if not registry.IsEntity(target) or not nearby(client, target) then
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
