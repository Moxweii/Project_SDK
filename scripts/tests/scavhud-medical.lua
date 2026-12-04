-- Lua 5.1+: серверные правила, сетевой формат и повторная проверка лечения.
local root = "gamemodes/project_sdk/schema/plugins/scavhud/"
local clock = 0
local players, sent, handlers, commands, read = {}, {}, {}, {}, {}
local permitted, itemAccess = true, true
local chipLog, logTypes = {}, {}

unpack = unpack or table.unpack
PLUGIN = {medical = {}}
SERVER = true
MAX_EDICT_BITS = 13
MASK_SHOT = 1
HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH = 1, 2, 3
HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG = 4, 5, 6, 7
DMG_RADIATION, DMG_FALL, DMG_BLAST, DMG_BURN, DMG_SLOWBURN, DMG_SLASH = 11, 12, 13, 14, 15, 16

function istable(value) return type(value) == "table" end
function isstring(value) return type(value) == "string" end
function IsValid(value) return value and not value.invalid end
function CurTime() return clock end
function Angle(...) return {...} end
function math.Clamp(n, a, b) return math.max(a, math.min(b, n)) end
function math.Round(n) return math.floor(n + 0.5) end
function math.Approach(n, target, step) return math.Clamp(target, n - step, n + step) end
function math.Rand(a, b) return (a + b) / 2 end
function table.Empty(t) for key in pairs(t) do t[key] = nil end end
local function band(a, b)
	local sum, power = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then sum = sum + power end
		a, b, power = math.floor(a / 2), math.floor(b / 2), power * 2
	end
	return sum
end
bit = {band = band, bor = function(a,b) return a + b - band(a,b) end, lshift = function(a,b) return a * 2 ^ b end}
local function vec(x)
	return {x = x, DistToSqr = function(self, other) return (self.x - other.x) ^ 2 end}
end
hook = {Run = function(name)
	if name == "CanPlayerInteractEntity" then return permitted end
	if name == "CanPlayerInteractItem" then return itemAccess end
end}
engine = {TickCount = function() return math.floor(clock * 66) end}
game = {GetWorld = function() return {} end}
util = {AddNetworkString = function() end, TraceLine = function() return {Hit = false} end}
player = {Iterator = function() return ipairs(players) end}
local current
local function write(value) current.values[#current.values + 1] = value end
net = {
	Receive = function(name, fn) handlers[name] = fn end,
	Start = function(name) current = {name = name, values = {}} end,
	WriteUInt = function(value, bits)
		assert(value == math.floor(value) and value >= 0 and value < 2 ^ bits)
		write(value)
	end,
	WriteBool = write, WriteEntity = write,
	ReadUInt = function() return table.remove(read, 1) end,
	ReadEntity = function() return table.remove(read, 1) end,
	Send = function(client) current.client = client; sent[#sent + 1] = current end
}
ix = {
	lang = {AddTable = function() end}, item = {instances = {}, list = {}},
	type = {character = 1, string = 2, number = 3, optional = 16},
	command = {Add = function(name, data) commands[name] = data end},
	log = {AddType = function(name, callback) logTypes[name] = callback end,
		Add = function(client, name, ...) chipLog[#chipLog + 1] = logTypes[name](client, ...) end}
}
function ix.item.Register(id)
	local def = {functions = {}}
	ix.item.list[id] = def
	return def
end

dofile(root .. "sh_medical.lua")
dofile(root .. "sh_chips.lua")
dofile(root .. "sv_medical.lua")
PLUGIN:InitializedPlugins()
local med = PLUGIN.medical
assert(ix.item.list.scav_medscanner and ix.item.list.scav_surgical.functions.scavTreat)
assert(commands.MedSet.adminOnly and commands.MedHeal.adminOnly and commands.MedInfo.adminOnly and commands.ChipSet.adminOnly)

local function addPlayer(id, x)
	local items, saved = {}, {}
	local inv = {GetItems = function() return items end, HasItem = function() return false end}
	local client = {hp = 100, x = x}
	local char = {
		GetID = function() return id end, GetName = function() return "Patient" end,
		GetPlayer = function() return client end, GetInventory = function() return inv end,
		GetData = function(_, key, default) local value = saved[key]; if value == nil then return default end; return value end,
		SetData = function(_, key, value, silent) saved[key] = value; assert(silent) end,
		Save = function(self) self.saves = (self.saves or 0) + 1 end,
		GetProjectSDKSpecies = function() return saved.projectSDKSpecies or "human" end,
		GetAttribute = function() return client.skill or 0 end,
		UpdateAttrib = function(_, key, delta) assert(key == "medical"); client.skill = (client.skill or 0) + delta end
	}
	function client:IsPlayer() return true end
	function client:Name() return "Admin" end
	function client:Alive() return self.hp > 0 end
	function client:Health() return self.hp end
	function client:SetHealth(hp) self.hp = hp end
	function client:GetMaxHealth() return 100 end
	function client:GetCharacter() return self.overrideCharacter or char end
	function client:GetPos() return vec(self.x) end
	client.EyePos, client.WorldSpaceCenter = client.GetPos, client.GetPos
	function client:SetAction(title) self.action = title end
	function client:NotifyLocalized(phrase) self.lastNotice = phrase end
	function client:ViewPunch() end
	function client:TakeDamage(amount) self.hp = self.hp - amount end
	function client:Kill() self.hp = 0; PLUGIN:PlayerDeath(self) end
	players[#players + 1] = client
	return client, char, items
end

local doctor, doctorChar, inventory = addPlayer(11, 0)
local target, targetChar = addPlayer(12, 24)
local other, otherChar = addPlayer(13, 999)
local humanPayload = {data = {projectSDKSpecies = "human", sdkSex = "male"}}
local tailedPayload = {data = {projectSDKSpecies = "tailed", sdkSex = "female"}}
PLUGIN:AdjustCreationPayload(doctor, {projectSDKSpecies = "tailed"}, humanPayload)
PLUGIN:AdjustCreationPayload(target, {projectSDKSpecies = "human"}, tailedPayload)
assert(humanPayload.data.scavChip.id == "g1" and humanPayload.data.sdkSex == "male")
assert(tailedPayload.data.scavChip.id == "bio" and tailedPayload.data.sdkSex == "female")
doctorChar:SetData("scavChip", humanPayload.data.scavChip, true)
targetChar:SetData("projectSDKSpecies", "tailed", true)
targetChar:SetData("scavChip", tailedPayload.data.scavChip, true)
assert(med.ReadChip(otherChar) == 0, "preexisting characters retain their current chip status")
otherChar:SetData("medicalChip", true, true)
assert(med.ReadChip(otherChar) == 1, "legacy true grants the original starter type")
commands.ChipSet.OnRun(nil, doctor, otherChar, "none")
local removedCode, removedStatus = med.ReadChip(otherChar)
assert(removedCode == 1 and removedStatus == med.chipStatus.removed and otherChar.saves == 1,
	"removal overrides the legacy flag")
assert(#chipLog == 1 and chipLog[1]:find("#13", 1, true))
commands.ChipSet.OnRun(nil, doctor, otherChar, "bad_code")
assert(#chipLog == 1 and otherChar.saves == 1, "invalid codes must not change the chip")
local health = med.Get(targetChar)
assert(targetChar:GetData("medical") == health and health.parts.chest.hp == 100)
local damage = {
	GetAttacker = function() return doctor end, GetDamage = function() return 32 end,
	IsBulletDamage = function() return true end, IsDamageType = function() return false end
}
PLUGIN:ScalePlayerDamage(target, HITGROUP_LEFTARM, damage)
PLUGIN:PostEntityTakeDamage(target, damage, true)
assert(health.parts.l_arm.bleed == 2 and health.parts.chest.bleed == 0)
local part = {}
med.DecodePart(part, med.PartCode(health.parts.l_arm, true), true)
assert(part.hp == nil and part.bleed == 2)
med.DecodePart(part, med.PartCode(health.parts.l_arm, false), false)
assert(part.hp == health.parts.l_arm.hp and part.bleed == 2)

local function at(seconds)
	clock = seconds
	PLUGIN:Think()
end

local function latestObservation(client)
	for i = #sent, 1, -1 do
		local packet = sent[i]
		if packet.client == client and packet.name == med.channels.state then
			local values, offset = packet.values, 2
			for j = 1, values[1] do
				local observing, id = values[offset], values[offset + 1]
				if id == 0 then return {id = id} end
				local visual, mask, count = values[offset + 3], values[offset + 4], 0
				for k = 0, #med.fields + #med.parts - 1 do
					if bit.band(mask, 2 ^ k) ~= 0 then count = count + 1 end
				end
				if observing then return {id = id, visual = visual, mask = mask, count = count} end
				offset = offset + 5 + count
			end
		end
	end
end

at(0)
assert(#sent == 3 and health.blood < 5000 and health.loss == 900)
at(0.25)
at(0.5)
assert(#sent == 3, "unchanged states must send nothing")

read = {target}
handlers[med.channels.inspect](MAX_EDICT_BITS, doctor)
at(1)
local visual = latestObservation(doctor)
assert(visual and visual.visual and visual.mask % 2 ^ #med.fields == 0 and visual.count == #med.parts)

doctor.skill = 35
med.Get(doctorChar).pain = 4
local before = #sent
at(1.5)
local diagnostic = latestObservation(doctor)
assert(diagnostic and not diagnostic.visual and diagnostic.mask % 2 ^ #med.fields > 0)
local doctorPackets = 0
for i = before + 1, #sent do
	if sent[i].client == doctor then doctorPackets = doctorPackets + 1 end
end
assert(doctorPackets == 1 and sent[#sent].client == doctor and sent[#sent].values[1] == 2)
permitted = false
at(2)
assert(latestObservation(doctor).id == 0)
permitted = true

local function bandage()
	local item = {id = 41, uniqueID = "scav_bandage", consumed = false}
	function item:Remove()
		assert(not self.consumed, "duplicate consumption")
		self.consumed = true
		ix.item.instances[self.id], inventory[self.id] = nil, nil
	end
	ix.item.instances[item.id], inventory[item.id] = item, item
	return item
end
local item = bandage()
read = {target, item.id, 4}
handlers[med.channels.treat](MAX_EDICT_BITS + 34, doctor)
assert(not doctor.action)
read = {other, item.id, 4}
handlers[med.channels.treat](MAX_EDICT_BITS + 35, doctor)
assert(not doctor.action and not item.consumed and otherChar:GetData("medical"))
at(2.5)
itemAccess = false
med.BeginTreatment(doctor, target, item, 4)
assert(not doctor.action and not item.consumed)
itemAccess = true

at(3)
med.BeginTreatment(doctor, target, item, 4)
assert(doctor.action == "@scavAction" and not item.consumed)
doctor.x = 55
at(3.5)
assert(not doctor.action and not item.consumed and doctor.lastNotice == "scavCancel")
doctor.x = 0
at(4)
med.BeginTreatment(doctor, target, item, 4)
inventory[item.id] = nil
at(4.5)
assert(not doctor.action and not item.consumed)
inventory[item.id] = item
at(5)
med.BeginTreatment(doctor, target, item, 4)
med.BeginTreatment(doctor, target, item, 4)
at(7.5)
assert(not item.consumed and health.parts.l_arm.bleed == 2)
at(8)
assert(item.consumed and health.parts.l_arm.bleed == 1 and health.parts.l_arm.bandage)
assert(doctor.skill == 35.25)

health.blood = 3250
health.parts.l_leg.fracture = true
assert(med.MoveFactor(health) < 0.65)
health.blood = 2300
at(9)
assert(health.conscious == 0 and med.MoveFactor(health) == 0)
health.blood = 1450
at(10)
assert(not target:Alive() and health.dead == 1 and health.pulse == 0)
target:SetHealth(100)
PLUGIN:PlayerSpawn(target)
assert(med.Get(targetChar).blood == 5000 and targetChar:GetData("medical") ~= health)
local function latestChip(character, client)
	for i = #sent, 1, -1 do
		local packet = sent[i]
		if packet.name == med.channels.state and packet.client == client then
			local values = packet.values
			if values[2] == false and values[3] == character:GetID() then
				local mask, cursor = values[6], 7
				local code, status
				for index, field in ipairs(med.fields) do
					if bit.band(mask, 2 ^ (index - 1)) ~= 0 then
						if field[1] == "chipType" then code = values[cursor] end
						if field[1] == "chipStatus" then status = values[cursor] end
						cursor = cursor + 1
					end
				end
				return code, status
			end
		end
	end
end
at(10.5)
local bioCode, active = med.ReadChip(targetChar)
assert(bioCode == 3 and active == med.chipStatus.active, "death and respawn must preserve the starter chip")
commands.ChipSet.OnRun(nil, doctor, targetChar, "s2", "jammed")
at(11)
local code, status = latestChip(targetChar, target)
assert(code == 5 and status == med.chipStatus.jammed and not med.ChipOperational({chipType = code, chipStatus = status}))
commands.ChipSet.OnRun(nil, doctor, targetChar, "s2", "locked")
at(11.5)
code, status = latestChip(targetChar, target)
assert(code == nil and status == med.chipStatus.locked, "a status-only change must send a compact delta")
commands.MedSet.OnRun(nil, doctor, targetChar, "chip", 0)
commands.MedHeal.OnRun(nil, doctor, targetChar)
PLUGIN:PlayerLoadedCharacter(target)
at(12)
code, status = latestChip(targetChar, target)
assert(code == 5 and status == med.chipStatus.removed, "healing and character reload must not reissue a chip")
commands.MedSet.OnRun(nil, doctor, targetChar, "chip", 1)
at(12.5)
code, status = latestChip(targetChar, target)
assert(code == nil and status == med.chipStatus.active, "legacy command must restore the assigned model")
print("ScavHUD: chip issuance, lifecycle and audit, trauma, deltas, privacy, treatment, shock and respawn passed.")
