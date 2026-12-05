-- Чистый Lua. Проверяет серверное окно реанимации и областной доступ к реестру.
local root = "gamemodes/project_sdk/schema/plugins/"
local time, clients, packets, receivers, commands, console, audit = 0, {}, {}, {}, {}, {}, {}
local currentPacket, incoming
SERVER = true
IN_USE, MASK_SHOT, MASK_PLAYERSOLID = 32, 1, 2
NULL = {removed = true}
function CurTime() return time end
function IsValid(value) return value and not value.removed end
function Color(...) return {...} end
local vector = {}
vector.__index = vector
function Vector(x, y, z) return setmetatable({x = x or 0, y = y or 0, z = z or 0}, vector) end
function vector.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function vector:DistToSqr(b) return (self.x - b.x) ^ 2 + (self.y - b.y) ^ 2 + (self.z - b.z) ^ 2 end
function math.Clamp(x, a, b) return math.max(a, math.min(b, x)) end
function math.Round(x) return math.floor(x + 0.5) end
function EffectData() return {SetOrigin = function() end} end

local function emit(value)
	currentPacket.values[#currentPacket.values + 1] = value
end
net = {
	Start = function(channel) currentPacket = {channel = channel, values = {}} end,
	Send = function(client) currentPacket.client = client; packets[#packets + 1] = currentPacket end,
	Receive = function(channel, callback) receivers[channel] = callback end,
	WriteUInt = emit, WriteInt = emit, WriteBool = emit, WriteFloat = emit, WriteEntity = emit, WriteString = emit,
	ReadUInt = function() return table.remove(incoming, 1) end,
	ReadBool = function() return table.remove(incoming, 1) end
}
local function request(channel, bits, client, ...)
	incoming = {...}
	receivers[channel](bits, client)
end
local function last(client, channel)
	for i = #packets, 1, -1 do
		local packet = packets[i]
		if packet.client == client and packet.channel == channel then return packet.values end
	end
end

util = {
	AddNetworkString = function() end, Effect = function() end, SHA256 = function(s) return "hash/" .. s end,
	IsInWorld = function(v) return math.abs(v.x) < 16000 end,
	TraceLine = function() return {Hit = false} end,
	TraceHull = function(t) return {HitPos = t.endpos} end
}
hook = {Run = function() end}
game = {GetMap = function() return "rp_test" end}
concommand = {Add = function(name, fn) console[name] = fn end}
player = {Iterator = function() return ipairs(clients) end}
local medicine = {
	chips = {{id = "g1", mark = "G1"}, {id = "s2", mark = "S2"}},
	chipStatus = {removed = 0, active = 1, locked = 2, damaged = 4},
	signals = {ok = 1, damaged = 2, offline = 3},
	ReadChip = function(char) return char.chip or 0, char.status or 0 end,
	ChipSignal = function(status) return status == 1 and 1 or status == 4 and 2 or 3 end,
	SetChip = function(_, char, id, status)
		char.status = status == "removed" and 0 or 2
		return true
	end,
	RecordTerminalEvent = function(char, key) audit[#audit + 1] = {char.id, key} end,
	Get = function(char) return char.health end,
	HasTreatment = function() return false end,
	Race = function() return {blood = 5000, pulse = 78} end
}
local function addClient(id, code, status, role, faction)
	local character = {id = id, chip = code, status = status, role = role, faction = faction or 1,
		data = {city78Registry = {loyalty = 10, violation = 2, shifts = 4, rations = 6}},
		health = {parts = {{bleed = 2}}, dead = 1, blood = 1500, loss = 900, race = "human", conscious = 100}}
	local client = {id = id, character = character, pos = Vector(0), alive = true}
	local inventory = {}
	local kit = {id = id + 100, uniqueID = "scav_ai2", Remove = function(self) inventory[self.id] = nil; self.removed = true end}
	inventory[kit.id] = kit
	ix.item.instances[kit.id] = kit
	function character:GetID() return self.id end
	function character:GetName() return "Resident " .. id end
	function character:GetFaction() return self.faction end
	function character:GetClass() return self.role end
	function character:GetAttribute() return 0 end
	function character:GetData(key, default) return self.data[key] or default end
	function character:GetInventory()
		return {HasItem = function() return inventory[kit.id] end, GetItems = function() return inventory end}
	end
	function client:IsPlayer() return true end
	function client:IsRestricted() return false end
	function client:IsSuperAdmin() return self.admin == true end
	function client:Alive() return self.alive end
	function client:GetCharacter() return self.character end
	function client:GetPos() return self.pos end
	client.EyePos = client.GetPos
	function client:SetPos(pos) self.pos = pos end
	function client:SteamID64() return tostring(self.id) end
	function client:Notify(message) self.notification = message end
	client.NotifyLocalized = client.Notify
	function client:SetAction(action) self.action = action end
	function client:Spawn() self.alive = true end
	function client:SetHealth(health) self.hp = health end
	function client:GetMaxHealth() return 100 end
	function client:GetHull() return Vector(-16, -16), Vector(16, 16, 72) end
	function client:CreateServerRagdoll()
		local body = {pos = self.pos}
		function body:SetNW2Bool(_, active) self.active = active end
		function body:Remove() self.removed = true end
		function body:GetPos() return self.pos end
		function body:EmitSound() end
		body.WorldSpaceCenter = body.GetPos
		self.body = body
		return body
	end
	function client:GetEyeTraceNoCursor() return {Entity = self.look} end
	clients[#clients + 1] = client
	return client, character, kit
end

ix = {lang = {AddTable = function() end}, config = {Get = function(_, default) return default end},
	class = {Get = function(role) return role and {department = role, faction = 1} end},
	faction = {GetIndex = function() return 2 end},
	item = {instances = {}}, plugin = {Get = function() return {medical = medicine} end},
	util = {Include = function(file) if file == "sv_plugin.lua" then dofile(root .. "city78_registry/" .. file) end end},
	log = {AddType = function() end, Add = function(_, key) audit[#audit + 1] = key end},
	command = {Add = function(name, data) commands[name] = data end},
	type = {character = 1, number = 2, string = 3}
}
function string:utf8sub(a, b) return self:sub(a, b) end
local patient, record = addClient(11, 1, 1)
local medic, _, kit = addClient(12, 0, 0, "nkz")
local agent = addClient(13, 0, 0, "kvd")
local guard = addClient(14, 0, 0, "ms")
local council = addClient(15, 0, 0, "gik")
local workers = addClient(16, 0, 0, nil, 2)
local function advance(n) time = time + n end

PLUGIN = {medical = medicine}
dofile(root .. "scavhud/sh_arrest.lua")
dofile(root .. "scavhud/sv_arrest.lua")
local arrest, labels = PLUGIN, medicine.arrest
local function collapse()
	assert(arrest:ShouldSpawnClientRagdoll(patient) == false)
	patient.alive = false
	medicine.OpenArrest(patient, record)
	return last(patient, labels.update)[1]
end

local deathID = collapse()
local state = last(patient, labels.update)
assert(state[2] == 1 and not state[3] and state[5] and not state[6])
assert(arrest:PlayerDeathThink(patient) == false and arrest:CanPlayerUseCharacter(patient) == false)
request(labels.request, 33, patient, deathID, true)
assert(record.status == 1, "civilian chips have no charge")
request(labels.request, 33, agent, deathID, false)
assert(record.status == 1 and patient.body.active)
medic.look = patient.body
arrest:KeyPress(medic, IN_USE)
advance(1)
medic.pos = Vector(300)
medicine.TickArrests(time)
assert(not kit.removed and not medicine.IsResuscitating(medic))
medic.pos = Vector()
arrest:KeyPress(medic, IN_USE)
advance(labels.rescue)
medicine.TickArrests(time)
assert(kit.removed and patient:Alive() and patient.hp == 28 and record.health.blood == 3000)
assert(record.health.parts[1].bandage and record.health.parts[1].bleed == 0 and patient.body.removed)

local lockedID = collapse()
request(labels.request, 33, patient, deathID, false)
assert(record.status == 1, "a previous episode cannot control the next")
request(labels.request, 33, patient, lockedID, false)
assert(record.status == 2 and last(patient, labels.update)[3])
advance(6)
arrest:PlayerDeathThink(patient)
assert(patient:Alive())
record.chip, record.status = 2, 1
local serviceID = collapse()
assert(last(patient, labels.update)[6])
request(labels.request, 33, patient, serviceID, true)
assert(record.status == 0 and last(patient, labels.update)[3] and medic:Alive())
advance(6)
arrest:PlayerDeathThink(patient)
collapse()
assert(last(patient, labels.update)[2] == 0 and not last(patient, labels.update)[5])
advance(labels.window)
medicine.TickArrests(time)
assert(last(patient, labels.update)[3])
advance(6)
arrest:PlayerDeathThink(patient)
assert(patient:Alive())

local earlyID, startedAt = collapse(), time
request(labels.request, 32, agent, earlyID)
request(labels.request, 32, patient, deathID)
assert(patient.body.active and not last(patient, labels.update)[3], "only the current patient's episode can be ended")
request(labels.request, 32, patient, earlyID)
local scheduled = last(patient, labels.update)
assert(scheduled[3] and scheduled[7] == startedAt + 5 and not patient.body.active and record.status == 0)
advance(4)
request(labels.request, 32, patient, earlyID)
arrest:PlayerDeathThink(patient)
assert(not patient:Alive() and last(patient, labels.update) == scheduled, "the native delay must be respected and not restarted")
advance(1)
arrest:PlayerDeathThink(patient)
assert(patient:Alive() and patient.body.removed and last(patient, labels.update)[1] == 0)

record.chip, record.status = 2, 1
local rescueID = collapse()
local secondMedic, _, secondKit = addClient(19, 0, 0, "nkz")
secondMedic.look = patient.body
advance(7)
arrest:KeyPress(secondMedic, IN_USE)
assert(medicine.IsResuscitating(secondMedic))
request(labels.request, 32, patient, rescueID)
arrest:PlayerDeathThink(patient)
assert(patient:Alive() and patient.body.removed and record.status == 1)
assert(not medicine.IsResuscitating(secondMedic) and not secondKit.removed and secondMedic.action == nil)
print("Wagtail arrest: rescue, chip actions, fast respawn with and without a chip, delay and rescue cancellation passed.")

PLUGIN = {SetData = function(self, data) self.data = data end}
resource = {AddFile = function() end}
local factionIDs = {gs = 1, gsr = 2, vdk = 3, pack = 4, resident = 5}
ix.faction.GetIndex = function(id) return factionIDs[id] end
local spawnable = {}
scripted_ents = {Register = function(spec, class) spawnable[class] = spec end}
ix.util.Include = function(file)
	if file ~= "cl_plugin.lua" then dofile(root .. "city78_registry/" .. file) end
end
dofile("gamemodes/project_sdk/schema/libs/sh_station_screen.lua")
local screen = ix.wagtailStation
function screen.Aim(client, entity)
	if client.look == entity then return screen.login.x + 1, screen.login.y + 1 end
end
dofile(root .. "city78_registry/sh_plugin.lua")
local registry, service, states = ix.cityRegistry, PLUGIN, ix.cityRegistry.states
assert(#registry.departments == 10 and not console.ix_wagtail_registry_pin and not commands.RegistryApproval)
for index, department in ipairs(registry.departments) do
	local spec = spawnable[registry.entity .. "_" .. department.id]
	assert(spec.Base == registry.entity and spec.WagtailDepartment == index and spec.Spawnable and spec.AdminOnly)
end
local function terminal(role, suffix)
	return {
		GetDepartment = function() return role end, GetPos = function() return Vector() end,
		WorldSpaceCenter = function() return Vector() end,
		GetClass = function() return suffix and registry.entity .. "_" .. suffix or registry.entity end,
		EntIndex = function() return role + 100 end
	}
end
local kvd, gik, gsr = terminal(1), terminal(2), terminal(3)
local nkt, nkz, ors, gph, node = terminal(4), terminal(5), terminal(6), terminal(7), terminal(8)
local vdk, pack = terminal(0, "vdk"), terminal(0, "pack")
local labour = addClient(31, 1, 1, "nkt", 2)
local distro = addClient(32, 1, 1, "ors", 2)
local utility = addClient(33, 1, 1, "gph", 2)
local military = addClient(34, 1, 1, "schop", 1)
local partisan = addClient(39, 1, 1, nil, 3)
local free = addClient(40, 1, 1, nil, 4)
local outsider = addClient(41, 1, 1, "gik", 5)
local noChip = addClient(42, 0, 0, nil, 1)
outsider.admin = true
record.chip, record.status = 1, 1
patient.pos = Vector(512, -256, 0)
medic.character.chip, medic.character.status, medic.character.faction = 1, 1, 2
workers.character.chip, workers.character.status = 1, 1
guard.character.chip, guard.character.status = 1, 1
agent.character.chip, agent.character.status = 1, 1
local function latest(client) return last(client, registry.state) end
local function lastState(client) return latest(client)[1] end
local function close(client) request(registry.input, 32, client, latest(client)[3]) end
local function think(seconds)
	advance(seconds)
	service:Think()
end

for _, entry in ipairs({{agent,kvd}, {guard,gik}, {workers,gsr}, {labour,nkt},
	{medic,nkz}, {distro,ors}, {utility,gph}, {military,node}, {partisan,vdk}, {free,pack}, {noChip,node}}) do
	entry[1].look = entry[2]
	service:KeyPress(entry[1], IN_USE)
	assert(lastState(entry[1]) == states.granted and latest(entry[1])[4] == registry.Department(entry[2]))
end
local initial = latest(agent)
registry.Open(agent, kvd)
assert(latest(agent) == initial, "engine Use and KeyPress must not reset the same session")
registry.Open(outsider, kvd)
assert(lastState(outsider) == states.denied and #latest(outsider) == 4)
request(registry.input, 54, outsider, 1, latest(outsider)[3], 42)
think(0.7)
assert(lastState(outsider) == states.denied, "legacy packets cannot promote a session")
assert(lastState(agent) == states.records and lastState(workers) == states.records)
assert(#latest(labour) == 5 + latest(labour)[5] * 7, "ledger does not send sectors")
assert(lastState(partisan) == states.records and latest(partisan)[5] == 1 and latest(partisan)[6] == 39)
assert(lastState(free) == states.records and latest(free)[5] == 1 and latest(free)[6] == 40)
assert(lastState(noChip) == states.records, "membership alone is sufficient")
close(partisan)
registry.Open(partisan, pack)
assert(lastState(partisan) == states.denied)
close(outsider)
registry.Open(outsider, gsr)
assert(lastState(outsider) == states.denied, "administrators also need a member character")

-- Перевод во время сеанса лишает доступа и исключает старые координаты из реестра.
free.character.faction = 3
service:CharacterVarChanged(free.character, "faction", 4, 3)
think(0.2)
assert(lastState(free) == states.closed)
registry.Open(free, vdk)
think(2.2)
assert(lastState(free) == states.records and latest(free)[5] == 2)

-- При отключении носителя сохраняется сектор, а уход оператора закрывает экран.
patient.removed = true
clients[1] = {GetCharacter = function() end}
think(2.2)
local row = latest(agent)
assert(row[1] == states.records and row[6] == 11 and row[9] == 5 and row[11] == 2 and row[12] == -1)
assert(row[14] == 10 and row[17] == 6)
agent.pos = Vector(300)
think(2.2)
assert(lastState(agent) == states.closed)
local opened = {}
ix.wagtailCity = {OpenOffice = function(client, id, entity, access)
	opened[#opened + 1] = {client = client, id = id, entity = entity, access = access}
end}
request(registry.service, 32, outsider, latest(outsider)[3])
assert(#opened == 0)
local officeID = latest(utility)[3]
request(registry.service, 32, utility, officeID + 1)
assert(#opened == 0)
request(registry.service, 32, utility, officeID)
request(registry.service, 32, utility, officeID)
assert(#opened == 1 and opened[1].id == "gph" and opened[1].entity == gph and lastState(utility) == states.closed)
assert(opened[1].access(utility, utility.character))
local previousRun = hook.Run
hook.Run = function(name, ...)
	if name == "WagtailRegistryCanUse" then return false end
	return previousRun(name, ...)
end
assert(not opened[1].access(utility, utility.character))
hook.Run = previousRun
utility.character.faction = 5
assert(not opened[1].access(utility, utility.character))
service:SaveData()
assert(service.data.terminals and service.data.pins == nil)
print("Wagtail registry: all ten terminals, membership with or without a chip, isolated records, transfer revocation, last-known sector and PIN removal passed.")
