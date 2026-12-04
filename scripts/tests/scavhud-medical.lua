-- Lua 5.1+: серверные правила, сетевой формат и повторная проверка лечения.
local root = "gamemodes/project_sdk/schema/plugins/scavhud/"
local clock = 0
local players, sent, handlers, commands, read = {}, {}, {}, {}, {}
local permitted, itemAccess = true, true
local diagnosticOverride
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
	if name == "ScavHUDCanDiagnose" then return diagnosticOverride end
end}
engine = {TickCount = function() return math.floor(clock * 66) end}
game = {GetWorld = function() return {} end, GetMap = function() return "rp_test" end}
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
	WriteBool = write, WriteEntity = write, WriteString = write, WriteFloat = write,
	ReadUInt = function() return table.remove(read, 1) end,
	ReadEntity = function() return table.remove(read, 1) end,
	ReadBool = function() return table.remove(read, 1) end,
	Send = function(client) current.client = client; sent[#sent + 1] = current end
}
ix = {
	lang = {AddTable = function() end}, item = {instances = {}, list = {}},
	config = {Add = function() end, Get = function(_, default) return default end},
	class = {Get = function(id) return id == 1 and {uniqueID = "nkz_doctor"} or nil end},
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

dofile(root .. "sh_races.lua")
dofile(root .. "sh_medical.lua")
dofile(root .. "sh_chips.lua")
dofile(root .. "sh_chip.lua")
dofile(root .. "sh_extraction.lua")
dofile(root .. "sh_terminal.lua")
dofile(root .. "sv_medical.lua")
dofile(root .. "sv_extraction.lua")
dofile(root .. "sv_terminal.lua")
PLUGIN:InitializedPlugins()
local med = PLUGIN.medical
assert(ix.item.list.scav_medscanner and ix.item.list.scav_surgical.functions.scavTreat)
assert(commands.MedSet.adminOnly and commands.MedHeal.adminOnly and commands.MedInfo.adminOnly and commands.ChipSet.adminOnly)

local function addPlayer(id, x)
	local items, saved = {}, {}
	local inv = {GetItems = function() return items end}
	function inv:HasItem(id)
		for _, item in pairs(items) do if item.uniqueID == id then return item end end
	end
	function inv:Add(id, _, data)
		local item = {id = 70, uniqueID = id, data = data}
		function item:GetID() return self.id end
		function item:GetData(key) return self.data[key] end
		items[item.id] = item
		return true
	end
	local client = {hp = 100, x = x}
	local char = {
		GetID = function() return id end, GetName = function() return "Patient" end,
		GetPlayer = function() return client end, GetInventory = function() return inv end,
		GetClass = function() return client.class end,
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
	function client:GetLocalVar(_, default) return default end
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
				local visual, mask, count = values[offset + 3], values[offset + 8], 0
				for k = 0, #med.fields + #med.parts - 1 do
					if bit.band(mask, 2 ^ k) ~= 0 then count = count + 1 end
				end
				if observing then return {id = id, visual = visual, mask = mask, count = count} end
				offset = offset + 9 + count
			end
		end
	end
end

at(0)
assert(#sent == 4 and health.blood < 4500 and health.loss == 900)
at(0.25)
at(0.5)
assert(#sent == 4, "unchanged states must send nothing")

read = {target}
handlers[med.channels.inspect](MAX_EDICT_BITS, doctor)
at(1)
local visual = latestObservation(doctor)
assert(visual and visual.visual and visual.mask % 2 ^ #med.fields == 0 and visual.count == #med.RACE_PROFILES.tailed.parts)

doctor.skill = 35
diagnosticOverride = true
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
diagnosticOverride = nil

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
handlers[med.channels.treat](MAX_EDICT_BITS + 35, doctor)
assert(not doctor.action)
read = {other, item.id, 4}
handlers[med.channels.treat](MAX_EDICT_BITS + 36, doctor)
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

health.blood = 3050
health.parts.l_leg.fracture = true
assert(med.MoveFactor(health) < 0.65)
health.blood = 2200
at(9)
assert(health.conscious == 0 and med.MoveFactor(health) == 0)
health.blood = 1250
at(10)
assert(not target:Alive() and health.dead == 1 and health.pulse == 0)
target:SetHealth(100)
PLUGIN:PlayerSpawn(target)
assert(med.Get(targetChar).blood == 4500 and targetChar:GetData("medical") ~= health)
local function latestChip(character, client)
	for i = #sent, 1, -1 do
		local packet = sent[i]
		if packet.name == med.channels.state and packet.client == client then
			local values = packet.values
			if values[2] == false and values[3] == character:GetID() then
				local mask, cursor = values[10], 11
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
assert(code == 5 and status == med.chipStatus.active, "legacy command must restore the assigned model")
print("ScavHUD: chip issuance, lifecycle and audit, trauma, deltas, privacy, treatment, shock and respawn passed.")

local extraction = med.extraction
local function input(bits, client, ...)
	read = {...}
	handlers[extraction.input](bits, client)
end
local function ask()
	at(clock + 4)
	input(2 + MAX_EDICT_BITS, doctor, extraction.request, target)
	assert(sent[#sent].name == extraction.output and sent[#sent].values[1] == extraction.waiting)
	return sent[#sent].values[2]
end
local function approve(id, risk)
	input(35, target, extraction.consent, id, risk)
	assert(sent[#sent - 1].client == doctor and sent[#sent - 1].values[1] == extraction.start)
	return sent[#sent - 1].values
end
local function step(id, sequence, cell)
	at(clock + 0.3)
	input(48, doctor, extraction.move, id, sequence, cell)
end
doctor.class = 1
local kit = bandage()
kit.uniqueID = "scav_surgical"
input(2 + MAX_EDICT_BITS, doctor, extraction.request, target)
assert(not med.ExtractionBusy(doctor) and doctor.lastNotice == "scavExtractChipDenied", "service chips are excluded")
med.SetChip(doctor, targetChar, "bio", "active")
doctor.class = nil
at(16)
input(2 + MAX_EDICT_BITS, doctor, extraction.request, target)
assert(not med.ExtractionBusy(doctor) and doctor.lastNotice == "scavExtractDoctorDenied")
doctor.class = 1

local id = ask()
local previousPackets = #sent
input(35, doctor, extraction.consent, id, true)
input(48, doctor, extraction.move, id, 1, 1)
assert(#sent == previousPackets, "only the patient may consent and no move may precede consent")
approve(id, true)
commands.ChipAbort.OnRun(nil, target)
assert(not kit.consumed and med.Get(targetChar).parts.head.bleed == 0 and not med.ExtractionBusy(doctor))

id = ask()
local route = approve(id, false)
step(id, 1, route[5])
assert(sent[#sent].values[4] == 2 and sent[#sent].values[5] == 2)
previousPackets = #sent
input(48, doctor, extraction.move, id, 1, route[5])
input(48, doctor, extraction.move, id, 2, route[6])
assert(#sent == previousPackets, "replayed and too-fast moves must not change progress")
for i = 2, extraction.columns do step(id, i, route[4 + i]) end
local _, state = med.ReadChip(targetChar)
assert(kit.consumed and state == med.chipStatus.removed and not med.ExtractionBusy(target))
	assert(inventory[70] and inventory[70]:GetData("module") == "bio", "successful extraction yields one module")

kit = bandage()
kit.uniqueID = "scav_surgical"
med.SetChip(doctor, targetChar, "bio", "active")
for _, consent in ipairs({false, true}) do
	id = ask()
	approve(id, consent)
	for i = 1, 3 do step(id, i, 1) end
	local _, chipState = med.ReadChip(targetChar)
	assert(chipState == med.chipStatus.active and not kit.consumed)
	assert(med.Get(targetChar).parts.head.bleed == (consent and 1 or 0), "complications require explicit consent")
end
id = ask()
approve(id, true)
inventory[kit.id] = nil
at(clock + 1)
assert(not med.ExtractionBusy(target) and not kit.consumed, "losing the tool cancels the scene")
inventory[kit.id] = kit
id = ask()
at(clock + 19)
assert(not med.ExtractionBusy(doctor) and not kit.consumed, "unanswered invitation expires")
assert(chipLog[#chipLog]:find("rp_test", 1, true))
print("ScavHUD extraction: role and kit, civilian targets, consent, cancellation, replay, success, failure and expiry passed.")

local profile
Schema = {}
ix.char = {RegisterVar = function(name, registration)
	assert(name == "sdkBiometrics")
	profile = registration
end}
dofile("gamemodes/project_sdk/schema/sh_profile.lua")
local data = profile:OnValidate({height = 188, weight = 82, age = 38, ignored = 77})
assert(data.height == 188 and data.weight == 82 and data.age == 38 and data.ignored == nil)
assert(profile:OnValidate({height = "188", weight = 82, age = 38}) == false)
assert(profile:OnValidate({height = 188, weight = 82.3, age = 38}) == false)
assert(profile:OnValidate({height = 188, weight = 82, age = 16}) == false)
assert(profile:OnValidate(nil).height == 175)
local payload = {data = {projectSDKSpecies = "tailed"}}
profile:OnAdjust(nil, {sdkBiometrics = data}, data, payload)
assert(payload.data.projectSDKSpecies == "tailed" and payload.data.weight == 82)
for key, value in pairs(payload.data) do targetChar:SetData(key, value, true) end
assert(Schema:GetResidentProfile(targetChar).age == 38 and Schema:GetResidentProfile(targetChar).weight == 82)
assert(Schema:GetResidentProfile(otherChar).height >= 165)
print("Resident profile: validation, initial persistence and existing characters passed.")

local function projected(client, character, when)
	PLUGIN:PlayerLoadedCharacter(client)
	at(when)
	for i = #sent, 1, -1 do
		local packet = sent[i]
		if packet.name == med.channels.state and packet.client == client and packet.values[2] == false then
			local v = packet.values
			assert(v[3] == character:GetID())
			local mask, cursor = v[10], 11
			local result = {signal = v[6], dosimeter = v[7], race = v[8], devices = v[9], parts = {}}
			for index, field in ipairs(med.fields) do
				if bit.band(mask, 2 ^ (index - 1)) ~= 0 then
					result[field[1]], cursor = v[cursor], cursor + 1
				end
			end
			for index, part in ipairs(med.parts) do
				if bit.band(mask, 2 ^ (#med.fields + index - 1)) ~= 0 then
					result.parts[part.id], cursor = v[cursor], cursor + 1
				end
			end
			return result
		end
	end
	error("own telemetry packet not found")
end

local function verifyPrivacy(view)
	for _, field in ipairs({"blood", "loss", "pulse", "sys", "dia", "temp", "spo", "breath", "pain",
		"conscious", "condition", "food", "water", "infection", "toxins"}) do
		assert(view[field] == nil, field .. " must not be sent")
	end
	if not view.dosimeter then assert(view.dose == nil, "dose requires a chip or a dosimeter") end
	assert(view.load == 0 or view.load == 1, "only a rough load band may leave the server")
	assert(view.parts.head % 128 <= 2, "numeric part HP must not be sent")
end

for _, match in ipairs({{doctor, doctorChar, "human"}, {target, targetChar, "tailed"}}) do
	local client, character, race = unpack(match)
	local profile = med.Race(race)
	local health = med.Get(character)
	assert(health.race == race and (health.parts.tail ~= nil) == (race == "tailed"))
	health.parts.head.hp = 42
	health.dose = 123456
	med.SetChip(doctor, character, "default", "ok")
	local view = projected(client, character, clock + 1)
	assert(view.signal == med.signals.ok and view.race == profile.index and view.dose == 123456)
	assert(view.parts.head % 128 == 42 and view.blood and view.temp and view.pulse and view.spo)
	assert(not view.sys and not view.dia and view.devices == 0)
	assert(view.load >= 65536, "normal telemetry includes the numeric carry limit")
	assert((view.parts.tail ~= nil) == (race == "tailed"))

	med.SetChip(doctor, character, "none", "removed")
	view = projected(client, character, clock + 1)
	assert(view.signal == med.signals.none and view.symptoms ~= nil and view.motion ~= nil)
	verifyPrivacy(view)
	local items = character:GetInventory():GetItems()
	items[55] = {uniqueID = "scav_dosimeter"}
	view = projected(client, character, clock + 1)
	assert(view.dosimeter and view.dose == 123456)
	verifyPrivacy(view)
	items[55] = nil

	med.SetChip(doctor, character, "default", "damaged")
	local items = character:GetInventory():GetItems()
	items[56] = {uniqueID = "scav_tonometer"}
	local phase = math.ceil((clock + character:GetID() % 9) / 9) * 9 - character:GetID() % 9 + 3
	view = projected(client, character, phase)
	assert(view.signal == med.signals.damaged and view.pulse and view.sys and view.dia)
	assert(view.blood == nil and view.temp == nil and view.spo == nil and view.dose == nil and view.parts.head % 128 == 1)
	items[56] = nil
	view = projected(client, character, phase + 7)
	assert(view.signal == med.signals.offline)
	verifyPrivacy(view)
end

local sync = {data = {medical = med.Get(doctorChar), name = "owner data"}}
local original = sync.data
PLUGIN:FilterCharacterSyncData(doctorChar, sync)
assert(sync.data.medical == nil and sync.data.name == "owner data" and original.medical,
	"whole character sync must not leak private data or mutate saved data")
print("Telemetry: human and tailed, three chip states, interrupted signal, dosimeter and full-sync privacy passed.")

local terminal = med.terminal
local function terminalInput(length, client, ...)
	read = {...}
	handlers[terminal.request](length, client)
end

med.SetChip(doctor, targetChar, "default", "ok")
inventory[80] = {uniqueID = "scav_medscanner"}
at(clock + 2)
read = {target}
handlers[med.channels.inspect](MAX_EDICT_BITS, doctor)
terminalInput(2 + MAX_EDICT_BITS, doctor, 0, target)
local scan = sent[#sent].values[2]
assert(med.Scanning(doctor) and not med.ScanAuthorized(doctor, target))
terminalInput(34, doctor, 1, scan)
at(clock + 1)
assert(latestObservation(doctor).visual and not med.ScanAuthorized(doctor, target))
terminalInput(34, target, 1, scan)
at(clock + 2)
assert(not med.ScanAuthorized(doctor, target), "progress cannot publish a premature report")
at(clock + terminal.scanTime)
assert(med.ScanAuthorized(doctor, target) and not latestObservation(doctor).visual)
inventory[80] = nil
at(clock + 0.5)
assert(not med.ScanAuthorized(doctor, target) and latestObservation(doctor).visual, "withdrawing the scanner revokes report access")
inventory[80] = {uniqueID = "scav_medscanner"}
terminalInput(2 + MAX_EDICT_BITS, doctor, 0, target)
scan = sent[#sent].values[2]
terminalInput(34, target, 1, scan)
target.x = 300
at(clock + 1)
target.x = 24
assert(not med.Scanning(doctor), "moving out of range cancels")
terminalInput(34, target, 1, scan)
assert(not med.Scanning(doctor), "used IDs cannot restart a cancelled scan")

local values = {data = {scavJournal = targetChar:GetData("scavJournal"), public = "ok"}}
assert(values.data.scavJournal)
PLUGIN:FilterCharacterSyncData(targetChar, values)
assert(values.data.scavJournal == nil and values.data.public == "ok")
handlers[terminal.journal](0, target)
local packet = sent[#sent]
assert(packet.name == terminal.journal and packet.client == target and packet.values[1] == targetChar:GetID())
assert(packet.values[2] > 0 and packet.values[2] <= terminal.journalLimit)

local targetInv = targetChar:GetInventory()
local targetItems = targetInv:GetItems()
assert(not med.ImplantTerminalChip(doctor, inventory[70]), "biological modules cannot be fitted to humans")
med.SetChip(doctor, targetChar, "none", "removed")
targetItems[70] = inventory[70]
inventory[70] = nil
targetItems[71] = {uniqueID = "scav_surgical", Remove = function() targetItems[71] = nil end}
assert(med.ImplantTerminalChip(target, targetItems[70]))
assert(not targetItems[71] and select(2, med.ReadChip(targetChar)) == med.chipStatus.active)
med.TerminalInjury(target, targetChar, "blunt", "head", 35)
assert(select(2, med.ReadChip(targetChar)) == med.chipStatus.damaged)

med.SetChip(doctor, doctorChar, "default", "ok")
inventory[56] = {uniqueID = "scav_tonometer"}
inventory[57] = {uniqueID = "scav_pda"}
local view = projected(doctor, doctorChar, clock + 1)
assert(view.sys and view.dia and med.HasTerminalDevice(view, "pda"))
inventory[56] = nil
view = projected(doctor, doctorChar, clock + 1)
assert(not view.sys and not view.dia and med.HasTerminalDevice(view, "pda"))
print("Terminal: consent, report expiry by distance/equipment, journal privacy, chip module and device gating passed.")
