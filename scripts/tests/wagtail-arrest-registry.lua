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
dofile(root .. "city78_registry/sh_plugin.lua")
local registry, service = ix.cityRegistry, PLUGIN
local function terminal(role)
	return {
		GetDepartment = function() return role end, GetPos = function() return Vector() end,
		WorldSpaceCenter = function() return Vector() end, GetClass = function() return registry.entity end
	}
end
local kvd, gik, gsr = terminal(1), terminal(2), terminal(3)
record.chip, record.status = 1, 1
patient.pos = Vector(512, -256, 0)
console.ix_wagtail_registry_pin(nil, nil, {"kvd", "0042"})
console.ix_wagtail_registry_pin(nil, nil, {"gik", "0043"})
console.ix_wagtail_registry_pin(nil, nil, {"gsr", "0044"})
registry.Open(guard, kvd)
assert(not last(guard, registry.state))
registry.Open(council, kvd)
assert(not last(council, registry.state))
registry.Open(agent, kvd)
registry.Open(council, gik)
registry.Open(workers, gsr)
assert(last(agent, registry.state)[1] == 1 and last(council, registry.state)[1] == 1 and last(workers, registry.state)[1] == 1)
for _ = 1, 3 do
	advance(2)
	request(registry.input, 17, agent, true, 1234)
end
assert(last(agent, registry.state)[1] == 3 and guard.notification:find("МС", 1, true))
request(registry.input, 17, agent, true, 42)
assert(last(agent, registry.state)[1] == 3, "the correct PIN must not bypass lockout")
request(registry.input, 17, council, true, 43)
request(registry.input, 17, workers, true, 44)
assert(last(council, registry.state)[1] == 5 and last(workers, registry.state)[1] == 5)
advance(61)
registry.Open(agent, kvd)
advance(1)
request(registry.input, 17, agent, true, 42)
local row = last(agent, registry.state)
assert(row[1] == 5 and row[3] == 1 and row[4] == 11 and row[7] == 1 and row[9] == 2 and row[10] == -1)
assert(row[12] == 10 and row[15] == 6)
patient.removed = true
clients[1] = {GetCharacter = function() end}
advance(2)
service:Think()
row = last(agent, registry.state)
assert(row[7] == 5 and row[9] == 2 and row[10] == -1 and row[11] >= 2)
agent.pos = Vector(300)
advance(2)
service:Think()
assert(last(agent, registry.state)[1] == 0)
print("Wagtail registry: all departments, role enforcement, PIN/lockout, last-known sector and distance revocation passed.")
