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
print("Wagtail arrest: staged death, rescue and cancel, civilian restrictions, service chip and no-chip cases passed.")

PLUGIN = {SetData = function(self, data) self.data = data end}
function SysTime() return time + 0.00001 end
function isstring(value) return type(value) == "string" end
function istable(value) return type(value) == "table" end
function string:utf8lower() return self == "ОСНКШ" and "оснкш" or self:lower() end
resource = {AddFile = function() end}
ix.staffRoster = {dataKey = "projectSDKAssignment"}
local workerClasses = {nkt = true, nkz = true, ors = true, gph = true}
ix.class.Get = function(role)
	return role and {department = role, faction = workerClasses[role] and 2 or 1}
end
local factionIDs = {gs = 1, gsr = 2, vdk = 3, pack = 4, resident = 5}
ix.faction.GetIndex = function(id) return factionIDs[id] end
ix.type.bool = 4
local spawnable = {}
scripted_ents = {Register = function(spec, class) spawnable[class] = spec end}
ix.util.Include = function(file)
	if file ~= "cl_plugin.lua" then dofile(root .. "city78_registry/" .. file) end
end
dofile(root .. "city78_registry/sh_plugin.lua")
local registry, service, states = ix.cityRegistry, PLUGIN, ix.cityRegistry.states
assert(#registry.departments == 10)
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
local labour = addClient(31, 1, 1, "nkt", 2)
local distro = addClient(32, 1, 1, "ors", 2)
local utility = addClient(33, 1, 1, "gph", 2)
local military = addClient(34, 1, 1, "schop", 1)
local investigator = addClient(35, 1, 1, "kpgb", 1)
local reservist, reservistChar = addClient(36, 1, 1, "bsms", 1)
local keyholder, keyholderChar = addClient(37, 1, 1, "gik", 1)
local cosigner, cosignerChar = addClient(38, 1, 1, "gik", 1)
local vdk, pack = terminal(0, "vdk"), terminal(0, "pack")
local partisan = addClient(39, 1, 1, nil, 3)
local free = addClient(40, 1, 1, nil, 4)
keyholderChar.data.projectSDKAssignment, cosignerChar.data.projectSDKAssignment = {rank = "ОСНКШ"}, {rank = "ОСНКШ"}
record.chip, record.status = 1, 1
patient.pos = Vector(512, -256, 0)
medic.character.chip, medic.character.status, medic.character.faction = 1, 1, 2
workers.character.chip, workers.character.status = 1, 1
guard.character.chip, guard.character.status = 1, 1
agent.character.chip, agent.character.status = 1, 1
local function latest(client) return last(client, registry.state) end
local function lastState(client) return latest(client)[1] end
local function enterPIN(client, value, id)
	request(registry.input, 54, client, 1, id or latest(client)[3], value)
end
local function think(seconds)
	advance(seconds)
	service:Think()
end

console.ix_wagtail_registry_pin(nil, nil, {"kvd", "0042"})
console.ix_wagtail_registry_pin(nil, nil, {"gik", "0043"})
console.ix_wagtail_registry_pin(nil, nil, {"schop", "0099"})
assert(istable(service.data.pins[1]) and service.data.pins[1].salt and service.data.pins[1].hash)

for _, entry in ipairs({{agent,kvd}, {guard,kvd}, {investigator,kvd}, {workers,gsr}, {labour,nkt},
	{medic,nkz}, {distro,ors}, {utility,gph}, {military,node}, {partisan,vdk}, {free,pack}}) do
	entry[1].look = entry[2]
	service:KeyPress(entry[1], IN_USE)
	assert(lastState(entry[1]) == states.reading and latest(entry[1])[4] == registry.Department(entry[2]))
end
local initial = latest(agent)
registry.Open(agent, kvd)
assert(latest(agent) == initial, "engine Use and KeyPress must not reset the same session")
think(1.4)
assert(lastState(agent) == states.reading, "chip must finish its reading window")
think(0.2)
assert(lastState(agent) == states.granted and latest(agent)[9] == true and lastState(labour) == states.granted)
think(2.2)
assert(lastState(agent) == states.records and lastState(workers) == states.records)
assert(#latest(labour) == 5 + latest(labour)[5] * 7, "ledger does not send sectors")
local rowWidth = #latest(medic)
assert(rowWidth < #latest(agent), "a signal-only terminal does not receive ledger fields")
assert(lastState(partisan) == states.records and latest(partisan)[5] == 1 and latest(partisan)[6] == 39)
assert(lastState(free) == states.records and latest(free)[5] == 1 and latest(free)[6] == 40)
registry.Open(partisan, pack)
think(1.6)
assert(lastState(partisan) == states.denied and latest(partisan)[5] == 1)

registry.Open(council, kvd)
assert(lastState(council) == states.pin)
local visitorID = latest(council)[3]
think(1)
enterPIN(council, 42, visitorID - 1)
assert(lastState(council) == states.pin, "stale session IDs must not submit a PIN")
for i = 1, 3 do
	enterPIN(council, 1234)
	assert(lastState(council) == (i == 3 and states.locked or states.deniedPIN))
	think(1.1)
end
assert(guard.notification:find("МС", 1, true))
enterPIN(council, 42)
assert(lastState(council) == states.locked, "the correct PIN must not bypass lockout")
think(61)
enterPIN(council, 42)
assert(lastState(council) == states.granted and latest(council)[9] == false)
think(2.2)
assert(lastState(council) == states.records)

registry.Open(reservist, kvd)
think(1.6)
assert(lastState(reservist) == states.denied and latest(reservist)[5] == 6)
request(registry.input, 34, reservist, 0, latest(reservist)[3])
reservistChar.data.city78RegistryApprovals = {kvd = true}
registry.Open(reservist, kvd)
assert(lastState(reservist) == states.pin)
request(registry.input, 34, guard, 0, latest(guard)[3])
guard.character.status = 2
registry.Open(guard, kvd)
think(1.6)
assert(lastState(guard) == states.denied and latest(guard)[5] == 4)
guard.character.status = 1

registry.Open(keyholder, node)
think(1.05)
enterPIN(keyholder, 99)
assert(lastState(keyholder) == states.waiting)
registry.Open(cosigner, node)
assert(lastState(cosigner) == states.second)
think(1.05)
request(registry.input, 34, cosigner, 2, latest(cosigner)[3])
assert(lastState(keyholder) == states.granted and lastState(cosigner) == states.closed)
think(2.2)
assert(lastState(keyholder) == states.records)

-- После ухода носителя сохраняется его последний сектор, а уход оператора закрывает экран.
patient.removed = true
clients[1] = {GetCharacter = function() end}
think(2.2)
local row = latest(council)
assert(row[1] == states.records and row[6] == 11 and row[9] == 5 and row[11] == 2 and row[12] == -1)
assert(row[14] == 10 and row[17] == 6)
council.pos = Vector(300)
think(2.2)
assert(lastState(council) == states.closed)
print("Wagtail registry: all departments, chip/PIN/approval, lockout, double key, role data and last-known sector passed.")
