local system, plugin = ix.wagtailSpawner, PLUGIN
local markers, editors = {}, {}
local count, sequence, nextTick = 0, 0, 0
local savedName = "wagtailItemSourceSave"
local unloading, loading = false, false
local height = Vector(0, 0, 20)
local smallMin, smallMax = Vector(-8, -8, 0), Vector(8, 8, 16)

util.AddNetworkString(system.edit)
util.AddNetworkString(system.show)

local function validItem(id)
	local def = ix.item.list[id]
	return def and not def.isBase
end

local function validChoice(choice)
	if #choice > 80 then return false end
	if choice:sub(1, 1) == "@" then return system.presets[choice:sub(2)] ~= nil end
	return validItem(choice)
end

local function canEdit(client, marker)
	if not IsValid(client) or not client:IsPlayer() or not client:IsAdmin() or not client:Alive()
		or client.IsRestricted and client:IsRestricted()
		or not IsValid(marker) or not markers[marker]
		or client:GetPos():DistToSqr(marker:GetPos()) > system.distance ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = marker:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == marker
end

local function changed()
	if not unloading and not loading and not timer.Exists(savedName) then
		timer.Create(savedName, 0.5, 1, function() plugin:SaveData() end)
	end
end

local function deleteDrop(data)
	local drop = data.drop
	data.version = data.version + 1
	data.pending, data.drop = nil, nil
	if IsValid(drop) then drop:Remove() end
end

local function show(client, marker, id, note)
	local data = markers[marker]
	net.Start(system.show)
	net.WriteEntity(marker)
	net.WriteUInt(id, 32)
	net.WriteString(data.choice or "")
	net.WriteUInt(data.interval, 12)
	net.WriteBool(data.enabled)
	net.WriteString(note or "")
	net.Send(client)
end

function system.CanPlace() return count < system.limit end

function system.Track(entity)
	if markers[entity] then return end
	local data = entity.wagtailSource or {interval = 180, enabled = false, due = 0}
	entity.wagtailSource = nil
	data.version = 0
	markers[entity] = data
	count = count + 1
	entity:CallOnRemove("WagtailItemSource", function(marker)
		markers[marker] = nil
		count = count - 1
		deleteDrop(data)
		changed()
	end)
	changed()
end

function system.Open(client, marker)
	if not canEdit(client, marker) then return end
	sequence = sequence % 4294967295 + 1
	editors[client] = {entity = marker, id = sequence, expires = CurTime() + 90}
	show(client, marker, sequence)
end

net.Receive(system.edit, function(bits, client)
	local session = editors[client]
	if not session or bits < 53 or bits > 704 or CurTime() >= session.expires
		or not canEdit(client, session.entity) or net.ReadUInt(32) ~= session.id then return end
	local choice, delay, enabled = net.ReadString(), net.ReadUInt(12), net.ReadBool()
	if CurTime() < (session.next or 0) then return end
	session.next = CurTime() + 0.5
	if not validChoice(choice) or delay < system.min or delay > system.max then
		return show(client, session.entity, session.id, "Выберите предмет или набор и интервал от 30 до 3600 секунд.")
	end
	local data = markers[session.entity]
	if data.choice ~= choice or data.enabled ~= enabled then
		deleteDrop(data)
		data.due = os.time()
	elseif data.interval ~= delay and enabled and not IsValid(data.drop) and not data.pending then
		data.due = os.time() + delay
	end
	data.choice, data.interval, data.enabled = choice, delay, enabled
	session.expires = CurTime() + 90
	changed()
	show(client, session.entity, session.id, "Настройки точки сохранены.")
end)

local function selectItem(choice)
	if validItem(choice) then return choice end
	local preset = system.presets[choice:sub(2)]
	local options = {}
	for _, id in ipairs(preset and preset.items or {}) do
		if validItem(id) then options[#options + 1] = id end
	end
	if #options > 0 then return options[math.random(#options)] end
end

local function spawn(marker, data, now)
	local id = selectItem(data.choice)
	if not id then data.due = now + data.interval return end
	local pos = marker:GetPos() + height
	local trace = util.TraceHull({start = pos, endpos = pos, mins = smallMin, maxs = smallMax, filter = marker, mask = MASK_SOLID})
	if trace.StartSolid or trace.Hit or not util.IsInWorld(pos) then data.due = now + 5 return end
	local version = data.version
	data.pending = CurTime() + 20
	ix.item.Spawn(id, pos, function(item, drop)
		if not IsValid(drop) or markers[marker] ~= data or data.version ~= version or not data.enabled then
			item:Remove()
			return
		end
		data.drop, data.pending = drop, nil
		data.due = os.time() + data.interval
		drop:CallOnRemove("WagtailItemRespawn", function(removed)
			if data.drop ~= removed then return end
			data.drop = nil
			data.due = os.time() + data.interval
			changed()
		end)
		changed()
	end)
end

function PLUGIN:Think()
	local current = CurTime()
	if current < nextTick then return end
	nextTick = current + 1
	local now = os.time()
	for marker, data in pairs(markers) do
		if data.enabled and data.choice and not IsValid(data.drop) and data.due <= now then
			if data.pending and current >= data.pending then
				data.version = data.version + 1
				data.pending = nil
			end
			if not data.pending then spawn(marker, data, now) end
		end
	end
end

function PLUGIN:PlayerDisconnected(client) editors[client] = nil end

function PLUGIN:LoadData()
	loading = true
	for _, row in ipairs(self:GetData({})) do
		if not system.CanPlace() then break end
		local entity = ents.Create(system.class)
		if IsValid(entity) then
			entity:SetPos(row.pos)
			entity:SetAngles(row.angles)
			entity.wagtailSource = {choice = row.choice, interval = math.Clamp(row.interval or 180, system.min, system.max),
				enabled = row.enabled == true, due = row.due or 0}
			entity:Spawn()
		end
	end
	loading = false
end

function PLUGIN:SaveData()
	local rows = {}
	for marker, data in pairs(markers) do
		if IsValid(marker) then
			rows[#rows + 1] = {pos = marker:GetPos(), angles = marker:GetAngles(),
				choice = data.choice, interval = data.interval, enabled = data.enabled, due = data.due}
		end
	end
	self:SetData(rows)
end

function PLUGIN:OnUnload()
	unloading = true
	timer.Remove(savedName)
	for entity in pairs(markers) do if IsValid(entity) then entity:Remove() end end
end
