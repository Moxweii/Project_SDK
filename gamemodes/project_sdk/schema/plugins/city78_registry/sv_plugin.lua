local registry, plugin = ix.cityRegistry, PLUGIN
local state = registry.states
local terminals, sessions, attempts, records = {}, {}, {}, {}
local pins, serial = {}, 0
local loading, unloading = false, false
local nextTick, nextPoll = 0, 0
local recordFields = {"loyalty", "violation", "shifts", "rations"}
local private = {city78Registry = true, city78RegistryGrade = true, city78RegistryApprovals = true}

util.AddNetworkString(registry.state)
util.AddNetworkString(registry.input)

ix.log.AddType("wagtailRegistryAccess", function(client, name, entityID, charID, detail)
	return string.format("%s / %s #%d / персонаж #%d / %s.", client:Name(), name, entityID, charID, detail)
end)

local function medical()
	local pluginData = ix.plugin.Get("scavhud")
	return pluginData and pluginData.medical
end

local function operator(client)
	if not IsValid(client) or not client:IsPlayer() or not client:Alive() or client:IsRestricted()
		or (client.InVehicle and client:InVehicle()) then return end
	local char = client:GetCharacter()
	if not char then return end
	local faction = char:GetFaction()
	local roster = ix.staffRoster
	local class = ix.class.Get(char:GetClass())
	if roster and roster.GetAssignment then
		local _, assigned = roster.GetAssignment(char)
		class = assigned
	end
	local department = class and class.faction == faction and class.department
	local assignment = ix.staffRoster and char:GetData(ix.staffRoster.dataKey, {}) or {}
	local rank = istable(assignment) and isstring(assignment.rank) and assignment.rank or ""
	local grade = math.Clamp(math.floor(tonumber(char:GetData("city78RegistryGrade")) or 0), 0, 9)
	return char, department, faction == ix.faction.GetIndex("gsr"), rank, grade,
		department and faction == ix.faction.GetIndex("gs") and rank:utf8lower() == "оснкш"
end

local function route(client, conf)
	local char, department, gsr, rank, grade, osnksh = operator(client)
	if not char then return end
	local direct = conf.chip[department] or gsr and conf.chip.gsr
		or conf.cohort and char:GetFaction() == ix.faction.GetIndex(conf.cohort)
	local guest = conf.pin[department] or gsr and conf.pin.gsr or osnksh and conf.pin.osnksh
	if not direct and not guest then return "denied", 1 end
	if grade < conf.grade then return "denied", 7 end
	if direct then return "chip" end
	if conf.approval and conf.approval[department] then
		local approvals = char:GetData("city78RegistryApprovals", {})
		if not istable(approvals) or not approvals[conf.id] then return "denied", 6 end
	end
	return "pin"
end

local function chipProblem(character)
	local med = medical()
	if not med then return 2 end
	local code, status = med.ReadChip(character)
	if not med.chips[code] or status == med.chipStatus.removed then return 2 end
	if status == med.chipStatus.jammed then return 5 end
	if status == med.chipStatus.locked then return 4 end
	if status ~= med.chipStatus.active then return 3 end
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

local function send(client, session, status, value)
	beginMessage(session, status)
	if status == state.locked then
		net.WriteUInt(value, 10)
		net.WriteBool(session.mode == "pin" and not session.cosign)
	end
	if status == state.denied then net.WriteUInt(value, 4) end
	if status == state.reading or status == state.waiting then net.WriteFloat(value) end
	net.Send(client)
end

local function endSession(client)
	local session = sessions[client]
	sessions[client] = nil
	if session and IsValid(client) then send(client, session, state.closed) end
end

local function lockKey(client, session)
	return client:SteamID64() .. "/" .. session.conf.id
end

local function audit(client, session, detail)
	ix.log.Add(client, "wagtailRegistryAccess", session.conf.name, session.entity:EntIndex(), session.character:GetID(), detail)
end

local function denied(client, session, reason, pin)
	local now, key = CurTime(), lockKey(client, session)
	local failure = attempts[key]
	if failure and failure.locked and failure.untilTime > now then
		send(client, session, state.locked, math.ceil(failure.untilTime - now))
		return
	end
	if not failure or now >= failure.untilTime then failure = {count = 0, untilTime = now + 60} end
	attempts[key] = failure
	failure.count = failure.count + 1
	audit(client, session, pin and "отказ / неверный PIN" or "отказ / " .. registry.reasons[reason])
	if failure.count == 3 then
		failure.untilTime, failure.locked = now + session.conf.lock, true
		session.expires = failure.untilTime + 20
		audit(client, session, "вход заблокирован")
		for _, guard in player.Iterator() do
			local _, department = operator(guard)
			if department == "ms" then guard:Notify("МС / блокировка терминала " .. session.conf.name .. ".") end
		end
		send(client, session, state.locked, session.conf.lock)
	else
		send(client, session, pin and state.deniedPIN or state.denied, reason)
	end
end

local function pending(client, session)
	for requester, current in pairs(sessions) do
		if requester ~= client and current.entity == session.entity and current.secondUntil
			and CurTime() < current.secondUntil and valid(requester, current)
			and requester:SteamID64() ~= client:SteamID64()
			and route(requester, current.conf) == "pin" then return requester, current end
	end
end

function registry.Open(client, entity)
	if not registry.IsEntity(entity) then return end
	local department = registry.Department(entity)
	local conf = registry.departments[department]
	local character, _, _, _, _, secondKey = operator(client)
	if not character then return end
	local now = CurTime()
	local previous = sessions[client]
	if previous and (previous.entity == entity or now < previous.nextUse) then return end
	if not conf then return client:Notify("Терминал не настроен. Обратитесь к администратору.") end
	if not nearby(client, entity) then return client:Notify("Подойдите к терминалу и нажмите E.") end
	if previous then endSession(client) end
	local mode, reason = route(client, conf)
	serial = (serial % 4294967295) + 1
	local session = {entity = entity, department = department, conf = conf, character = character,
		id = serial, mode = mode, nextUse = now + registry.focusTime, expires = now + 65}
	sessions[client] = session
	local locked = attempts[lockKey(client, session)]
	if locked and locked.locked and locked.untilTime > now then
		session.expires = locked.untilTime + 20
		send(client, session, state.locked, math.ceil(locked.untilTime - now))
	elseif secondKey and conf.cosign == "osnksh" and mode ~= "denied" and pending(client, session) then
		session.cosign = true
		send(client, session, state.second)
	elseif mode == "pin" then
		send(client, session, pins[department] and state.pin or state.unset)
	else
		session.readAt, session.reason = now + registry.scanTime, reason
		send(client, session, state.reading, session.readAt)
	end
end

function PLUGIN:KeyPress(client, key)
	if key ~= IN_USE or not operator(client) then return end
	local trace = client:GetEyeTraceNoCursor()
	if registry.IsEntity(trace.Entity) and nearby(client, trace.Entity) then
		registry.Open(client, trace.Entity)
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
	for _, entry in pairs(records) do
		if not session.conf.cohort or entry.faction == ix.faction.GetIndex(session.conf.cohort) then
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

local function grant(client, session, detail)
	local char, department, gsr, rank, grade, osnksh = operator(client)
	if not char then return end
	attempts[lockKey(client, session)] = nil
	session.authorized, session.secondUntil = true, nil
	session.expires, session.snapshotAt = CurTime() + 75, CurTime() + 1.15
	audit(client, session, detail)
	beginMessage(session, state.granted)
	net.WriteString(char:GetName():utf8sub(1, 42))
	net.WriteString(rank:utf8sub(1, 42))
	net.WriteString(osnksh and "ОСНКШ" or department and department:upper() or gsr and "ГСР" or "")
	net.WriteUInt(grade, 4)
	net.WriteBool(session.mode == "chip")
	net.Send(client)
end

local function digest(department, pin, salt)
	local prefix = "wagtail/registry/" .. game.GetMap() .. "/" .. department .. "/"
	return util.SHA256(prefix .. (salt and salt .. "/" or "") .. pin)
end

local function storePin(department, pin)
	local salt = util.SHA256(string.format("%s/%.10f/%d/%d", game.GetMap(), SysTime(), os.time(), math.random(1, 1000000000)))
	pins[department] = {salt = salt, hash = digest(department, pin, salt)}
	plugin:SaveData()
end

net.Receive(registry.input, function(length, client)
	local session = sessions[client]
	if not session or length < 34 then return end
	local action, serialID = net.ReadUInt(2), net.ReadUInt(32)
	if serialID ~= session.id then return end
	local now = CurTime()
	if not valid(client, session) or now >= session.expires then endSession(client) return end
	if action == 0 and length == 34 then endSession(client) return end
	if session.authorized or now < session.nextUse or route(client, session.conf) ~= session.mode then return end
	session.nextUse = now + 1
	local failure = attempts[lockKey(client, session)]
	if failure and failure.locked and failure.untilTime > now then
		send(client, session, state.locked, math.ceil(failure.untilTime - now))
		return
	end

	if action == 2 and length == 34 and session.cosign then
		local requester, target = pending(client, session)
		if not requester then denied(client, session, 8) return end
		local problem = chipProblem(session.character)
		if problem then denied(client, session, problem) return end
		audit(client, session, "подтверждён второй ключ")
		endSession(client)
		grant(requester, target, "вход по двум ключам")
		return
	end

	if action ~= 1 or length ~= 54 or session.mode ~= "pin" or session.cosign or session.secondUntil then return end
	local code = net.ReadUInt(20)
	local configured, digits = pins[session.department], session.conf.digits
	if not configured then send(client, session, state.unset) return end
	local pin = string.format("%0" .. digits .. "d", code)
	local clean = #pin == digits
	local accepted = clean and (istable(configured) and digest(session.department, pin, configured.salt) == configured.hash
		or isstring(configured) and digest(session.department, pin) == configured)
	if not accepted then denied(client, session, nil, true) return end
	if isstring(configured) then storePin(session.department, pin) end

	if session.conf.cosign then
		session.secondUntil, session.expires = now + registry.confirmTime, now + registry.confirmTime + 4
		audit(client, session, "принят PIN / ожидание второго ключа")
		send(client, session, state.waiting, session.secondUntil)
	else
		grant(client, session, "вход по PIN")
	end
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
		if not valid(client, session) or now >= session.expires then
			endSession(client)
		elseif session.readAt and now >= session.readAt then
			session.readAt = nil
			local mode, reason = route(client, session.conf)
			local problem = mode == "chip" and chipProblem(session.character) or reason
			if mode == "chip" and not problem and session.mode == "chip" then
				grant(client, session, "вход по чипу")
			else
				denied(client, session, problem or 1)
			end
		elseif session.secondUntil and now >= session.secondUntil then
			session.secondUntil = nil
			denied(client, session, 8)
		elseif session.authorized then
			if route(client, session.conf) ~= session.mode or session.mode == "chip" and chipProblem(session.character) then
				endSession(client)
			elseif now >= session.snapshotAt and (poll or not session.sent) then
				session.sent = true
				snapshot(client, session)
			end
		end
	end
	if poll then
		for key, entry in pairs(attempts) do
			if now >= entry.untilTime then attempts[key] = nil end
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

local function spawn(department, pos, angles)
	local entity = ents.Create(registry.entity)
	if not IsValid(entity) then return end
	entity:SetPos(pos)
	entity:SetAngles(angles)
	entity:SetDepartment(department)
	entity:Spawn()
	return entity
end

function PLUGIN:LoadData()
	local data = self:GetData({})
	pins = data.pins or {}
	loading = true
	for _, terminal in ipairs(data.terminals or {}) do
		if registry.departments[terminal.department] then spawn(terminal.department, terminal.pos, terminal.angles) end
	end
	loading = false
end

function PLUGIN:SaveData()
	local data = {}
	for entity in pairs(terminals) do
		local department = registry.Department(entity)
		if department then
			data[#data + 1] = {department = department, pos = entity:GetPos(), angles = entity:GetAngles()}
		end
	end
	self:SetData({pins = pins, terminals = data})
end

function PLUGIN:OnUnload()
	unloading = true
	if timer then timer.Remove("wagtailRegistrySave") end
	for client in pairs(sessions) do endSession(client) end
	for entity in pairs(terminals) do if IsValid(entity) then entity:Remove() end end
end

concommand.Add("ix_wagtail_registry_pin", function(client, _, args)
	if IsValid(client) and not client:IsSuperAdmin() then return end
	local department = registry.byID[(args[1] or ""):lower()]
	local pin = args[2]
	local conf = department and registry.departments[department]
	if not conf or not pin or #pin ~= conf.digits or not pin:match("^%d+$") then
		print(conf and ("Для " .. conf.name .. " нужен PIN из " .. conf.digits .. " цифр.")
			or "ix_wagtail_registry_pin <kvd|gik|gsr|nkt|nkz|ors|gph|schop> <PIN>")
		return
	end
	storePin(department, pin)
	for viewer, session in pairs(sessions) do
		if session.department == department then endSession(viewer) end
	end
	if IsValid(client) then client:Notify("PIN сохранён.") else print("PIN сохранён.") end
end)

ix.command.Add("RegistryPlace", {
	adminOnly = true, arguments = ix.type.string,
	description = "Поставить ведомственный терминал.",
	OnRun = function(_, client, role)
		local department = registry.byID[role:lower()]
		if not department then return "Укажите kvd, gik, gsr, nkt, nkz, ors, gph или schop." end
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

ix.command.Add("RegistryGrade", {
	adminOnly = true, arguments = {ix.type.character, ix.type.number}, description = "Установить уровень допуска в реестр.",
	OnRun = function(_, _, character, grade)
		if grade < 0 or grade > 9 or grade % 1 ~= 0 then return "Допуск — целое число от 0 до 9." end
		character:SetData("city78RegistryGrade", grade, true)
		character:Save()
		return "Уровень допуска обновлён."
	end
})

ix.command.Add("RegistryApproval", {
	adminOnly = true, arguments = {ix.type.character, ix.type.string, ix.type.bool},
	description = "Подтвердить или отозвать заявку на гостевой доступ.",
	OnRun = function(_, _, character, terminal, approved)
		local id = terminal:lower()
		if not registry.byID[id] then return "Терминал не найден." end
		local approvals = character:GetData("city78RegistryApprovals", {})
		approvals[id] = approved and true or nil
		character:SetData("city78RegistryApprovals", approvals, true)
		character:Save()
		return approved and "Заявка подтверждена." or "Заявка отозвана."
	end
})
