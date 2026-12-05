-- Lua 5.1+: серверные правила, сетевой формат и повторная проверка лечения.
local root = "gamemodes/project_sdk/schema/plugins/scavhud/"
local clock = 0
local players, sent, handlers, commands, read = {}, {}, {}, {}, {}
local permitted, itemAccess = true, true
local testWeather
local diagnosticOverride
local ambient = 19
local chipLog, logTypes = {}, {}

unpack = unpack or table.unpack
PLUGIN = {medical = {}}
SERVER = true
MAX_EDICT_BITS = 13
MASK_SHOT = 1
MOVETYPE_WALK = 2
HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH = 1, 2, 3
HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG = 4, 5, 6, 7
DMG_RADIATION, DMG_FALL, DMG_BLAST, DMG_BURN, DMG_SLOWBURN, DMG_SLASH = 11, 12, 13, 14, 15, 16

function istable(value) return type(value) == "table" end
function isnumber(value) return type(value) == "number" end
function isstring(value) return type(value) == "string" end
function IsValid(value) return value and not value.invalid end
function CurTime() return clock end
function Angle(...) return {...} end
function math.Clamp(n, a, b) return math.max(a, math.min(b, n)) end
function math.Round(n) return math.floor(n + 0.5) end
function math.Approach(n, target, step) return math.Clamp(target, n - step, n + step) end
function math.Rand(a, b) return (a + b) / 2 end
function table.Empty(t) for key in pairs(t) do t[key] = nil end end
local function unsigned(value) return value % 4294967296 end
local function signed(value)
	value = unsigned(value)
	return value >= 2147483648 and value - 4294967296 or value
end
local function band(a, b)
	a, b = unsigned(a), unsigned(b)
	local sum, power = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then sum = sum + power end
		a, b, power = math.floor(a / 2), math.floor(b / 2), power * 2
	end
	return signed(sum)
end
bit = {band = band, bor = function(a,b) return signed(unsigned(a) + unsigned(b) - unsigned(band(a,b))) end,
	lshift = function(a,b) return signed(a * 2 ^ b) end}
local function vec(x)
	return {x = x, y = 0, DistToSqr = function(self, other) return (self.x - other.x) ^ 2 end}
end
Vector = vec
hook = {Run = function(name)
	if name == "CanPlayerInteractEntity" then return permitted end
	if name == "CanPlayerInteractItem" then return itemAccess end
	if name == "ScavHUDCanDiagnose" then return diagnosticOverride end
	if name == "ScavHUDGetExposure" then return ambient, false, testWeather end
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
dofile(root .. "sh_survival.lua")
dofile(root .. "sh_chips.lua")
dofile(root .. "sh_chip.lua")
dofile(root .. "sh_extraction.lua")
dofile(root .. "sh_terminal.lua")
dofile(root .. "sv_medical.lua")
dofile(root .. "sv_survival.lua")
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
		SetData = function(_, key, value, silent) saved[key] = value; assert(silent or key == "scavWinterWear") end,
		Save = function(self) self.saves = (self.saves or 0) + 1 end,
		GetProjectSDKSpecies = function() return saved.projectSDKSpecies or "human" end,
		GetAttribute = function() return client.skill or 0 end,
		UpdateAttrib = function(_, key, delta) assert(key == "medical"); client.skill = (client.skill or 0) + delta end
	}
	function client:IsPlayer() return true end
	function client:IsRestricted() return self.restricted == true end
	function client:InVehicle() return false end
	function client:GetMoveType() return MOVETYPE_WALK end
	function client:OnGround() return true end
	function client:WaterLevel() return self.waterLevel or 0 end
	function client:GetRunSpeed() return 260 end
	function client:GetVelocity() return {Length2D = function() return self.speed or 0 end} end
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

local registration
ix.char.vars = {attributes = {OnValidate = function() error("Two budgets must not be used together") end}}
ix.char.RegisterVar = function(name, entry)
	assert(name == "wagtailTraits")
	registration = entry
end
ix.util = ix.util or {}
ix.util.Include = function() end
dofile("gamemodes/project_sdk/schema/sh_traits.lua")
local traits = ix.wagtailTraits
assert(traits.Get(otherChar, "strength") == 4 and traits.StaminaCapacity(otherChar) == 100)
local build = {strength = 8, agility = 7, intelligence = 2, attention = 2, composure = 2, toughness = 3, bogus = 99}
local checked = registration:OnValidate(build)
assert(checked.strength == 8 and checked.bogus == nil and checked.medical == 0)
local native = ix.char.vars.attributes
assert(not native:ShouldDisplay())
local allocated = registration:OnValidate({strength = 6, agility = 5, intelligence = 3, attention = 3,
	composure = 2, toughness = 2, medical = 3})
local starting = native:OnValidate({medical = 100, str = 100}, {wagtailTraits = allocated})
assert(starting.medical == 3 and starting.str == 4 and starting["end"] == 1 and starting.stm == 1)
assert(native:OnValidate({medical = 100}, {}).medical == 0)
build.agility = 8
assert(registration:OnValidate(build) == false)
build.strength, build.agility = 9, 6
assert(registration:OnValidate(build) == false)
build.strength, build.agility = 8, "7"
assert(registration:OnValidate(build) == false)
build.agility = 7.5
assert(registration:OnValidate(build) == false)
assert(registration:OnValidate(nil).attention == 4)
registration:OnAdjust(nil, {wagtailTraits = checked}, checked, payload)
assert(payload.data.weight == 82 and payload.data.wagtailTraits.strength == 8)
targetChar:SetData("wagtailTraits", checked, true)
assert(traits.StaminaCapacity(targetChar) == 118)
assert(Schema:AdjustStaminaOffset(target, -1) > -1 and Schema:AdjustStaminaOffset(target, 1) > 1)
local mass, carry = med.CarryLoad(targetChar, {{weight = 30}})
assert(mass == 30 and carry == 35)
assert(med.EncodeLoad(targetChar, {{weight = 30}}, med.signals.none) == 1)
targetChar:SetData("wagtailTraits", nil, true)
print("Wagtail characteristics: budget, limits, typed submission, existing profiles, stamina and carrying passed.")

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
local previousCity = ix.wagtailCity
ix.wagtailCity = {CivicDate = function() return "12.03.2015 12:45" end}
targetChar:SetData("wagtailCity", {log = {{detail = "Личная квитанция", at = 10000000}}}, true)
at(clock + 2)
local journalPackets = #sent
handlers[terminal.journal](32, target)
assert(#sent == journalPackets, "client must not request another character's journal")
handlers[terminal.journal](0, target)
local combined = sent[#sent]
assert(combined.client == target and combined.values[3] == "12.03.2015 12:45" and combined.values[4] == true
	and combined.values[5] == "Личная квитанция")
assert(terminal.JournalCategory(terminal.eventIDs.chipDamage) == "chip")
assert(terminal.JournalCategory(terminal.eventIDs.penetrating) == "medical")
handlers[terminal.journal](0, doctor)
for _, value in ipairs(sent[#sent].values) do assert(value ~= "Личная квитанция") end
targetChar:SetData("wagtailCity", nil, true)
ix.wagtailCity = previousCity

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

local function addProvision(id, class)
	local item = {id = id, uniqueID = class, player = doctor, data = {}}
	function item:GetData(key) return self.data[key] end
	function item:SetData(key, value) self.data[key] = value end
	function item:Remove()
		assert(inventory[id] == self and not self.consumed, "a portion can be consumed only once")
		inventory[id], ix.item.instances[id], self.consumed = nil, nil, true
	end
	inventory[id], ix.item.instances[id] = item, item
	return item
end
local function drink(item)
	assert(ix.item.list[item.uniqueID].functions.scavConsume.OnRun(item) == false)
end

local supplies = {}
local starter = {GetData = function() return "tailed" end,
	GetInventory = function() return {Add = function(_, id) supplies[#supplies + 1] = id end} end}
PLUGIN:OnCharacterCreated(doctor, starter)
assert(supplies[1] == "scav_ration_forest" and supplies[2] == "scav_water")
starter.GetData = function() return "human" end
PLUGIN:OnCharacterCreated(doctor, starter)
assert(supplies[3] == "scav_ration_city" and supplies[4] == "scav_water")
assert(ix.item.list.scav_water.price and ix.item.list.scav_dirty_water.noBusiness)

commands.MedHeal.OnRun(nil, doctor, doctorChar)
local wellness = med.Get(doctorChar)
wellness.food, wellness.water = 34, 20
local bottle = addProvision(150, "scav_water")
drink(bottle)
drink(bottle)
assert(doctor.action == "@scavDrinkAction")
at(clock + 2.5)
assert(not bottle.consumed and wellness.water < 21)
at(clock + 0.5)
assert(bottle:GetData("portions") == 1 and not bottle.consumed and wellness.water > 45)
drink(bottle)
doctor.x = doctor.x + 90
at(clock + 0.5)
doctor.x = doctor.x - 90
assert(bottle:GetData("portions") == 1 and not doctor.action)
drink(bottle)
inventory[bottle.id] = nil
at(clock + 3)
assert(not bottle.consumed and bottle:GetData("portions") == 1)
inventory[bottle.id] = bottle
at(clock + 0.5)
drink(bottle)
at(clock + 3)
assert(bottle.consumed and wellness.water > 70)
local ration = addProvision(151, "scav_ration_city")
drink(ration)
at(clock + 4)
assert(ration.consumed and wellness.food > 70)
local dirty = addProvision(152, "scav_dirty_water")
drink(dirty)
at(clock + 3)
assert(dirty.consumed and wellness.survival.stomach >= 32)
at(clock + 1)
assert(doctor.lastNotice == "scavVomit" and wellness.water < 90)

-- Периодический урон нельзя превратить в цикл отмены еды/питья при нулевом запасе.
local applyDamage = doctor.TakeDamage
function doctor:TakeDamage(amount)
	applyDamage(self, amount)
	PLUGIN:PostEntityTakeDamage(self, damage, true)
end
wellness.water = 0
local urgent = addProvision(153, "scav_water")
drink(urgent)
for _ = 1, 3 do at(clock + 1) end
assert(doctor:Alive() and wellness.water > 23 and urgent:GetData("portions") == 1)
doctor.TakeDamage = applyDamage

local restored = med.New({survival = {wet = 52, sweat = 48, stomach = 30, respiratory = 39}}, "tailed")
assert(restored.survival.wet == 52 and restored.survival.respiratory == 39)
assert(med.New({}, "human").survival.wet == 0)
local thermals = med.New(nil, "human")
for i = 1, 150 do
	med.StepSurvival(thermals, 1, 1, 10, false, false)
	med.Step(thermals, 1, i)
end
assert(thermals.survival.sweat >= 65 and thermals.survival.wet > 32 and thermals.water < 90)
local dryPeer = med.New(nil, "human")
for i = 1, 270 do
	med.StepSurvival(thermals, 1, 0, -21, false, false)
	med.Step(thermals, 1, i)
	med.StepSurvival(dryPeer, 1, 0, -21, false, false)
	med.Step(dryPeer, 1, i)
end
assert(thermals.survival.respiratory >= 18 and dryPeer.survival.respiratory == 0)
assert(thermals.survival.cold > dryPeer.survival.cold + 10 and med.MoveFactor(thermals) < 1)
local wetBefore = thermals.survival.wet
med.ApplyProvisions(thermals, med.provisions.scav_cloth)
assert(thermals.survival.wet < wetBefore)
for i = 1, 420 do
	med.StepSurvival(thermals, 1, 0, 19, false, false)
	med.Step(thermals, 1, i)
end
assert(thermals.survival.wet == 0 and thermals.survival.respiratory < 18)
local hot = med.New(nil, "human")
for i = 1, 200 do
	med.StepSurvival(hot, 1, 1, 42, false, false)
	med.Step(hot, 1, i)
end
assert(hot.survival.heat > 53 and hot.temp > 380 and hot.water < 82)

-- Контрольные замеры отсчитываются до первых ограничений движения.
local thermal = med.thermal
local storm = {weather = thermal.weather.storm, shelter = thermal.shelter.wind}
local function chill(race, wet, env)
	local body = med.New({survival = {wet = wet}}, race)
	for second = 1, 2000 do
		med.StepSurvival(body, 1, 0, -30, false, 1, env or storm)
		if body.survival.cold >= thermal.weak then return second end
	end
end
local humanTime, furTime, wetTime = chill("human", 0), chill("tailed", 0), chill("tailed", 100)
assert(humanTime >= 299 and humanTime <= 301)
assert(furTime >= 480 and furTime <= 600 and wetTime >= 222 and wetTime <= 250)
local forestTime = chill("tailed", 0, {weather = storm.weather, shelter = storm.shelter, forest = true})
assert(forestTime > furTime and forestTime <= 600)
local coatTime = chill("human", 0, {weather = storm.weather, shelter = storm.shelter, clothes = 0.5})
assert(coatTime >= 599)
assert(chill("human", 0, {weather = storm.weather, shelter = storm.shelter, night = true}) < humanTime)
local coveredTime = chill("tailed", 0, {weather = storm.weather, shelter = storm.shelter, covered = true})
assert(coveredTime < furTime)
local coldHuman = med.New({survival = {cold = 60, wet = 75}}, "human")
local coldTail = med.New({survival = {cold = 60, wet = 75}}, "tailed")
med.StepSurvival(coldHuman, 25, 0, 27, false, false, {heated = true})
med.StepSurvival(coldTail, 25, 0, 27, false, false, {heated = true})
assert(coldHuman.survival.wet < coldTail.survival.wet and coldTail.survival.cold <= 30)
local colder = med.New({survival = {cold = thermal.faint}}, "tailed")
med.ApplySurvivalVitals(colder)
assert(colder.conscious == 0 and med.MoveFactor(colder) == 0)
local robe = med.New({survival = {cold = 100}}, "human")
med.StepSurvival(robe, 1, 0, -30, false, false, {penal = true, weather = storm.weather, shelter = storm.shelter})
med.ApplySurvivalVitals(robe)
assert(robe.survival.cold < thermal.faint and robe.conscious > 0 and med.MoveFactor(robe) == thermal.deepSlow)
local tea = med.New({survival = {cold = thermal.weak}}, "human")
med.ApplyProvisions(tea, med.provisions.scav_tea)
med.StepSurvival(tea, 100, 0, -30, false, 1, storm)
assert(tea.survival.cold < thermal.weak + 100 * thermal.base * storm.weather * storm.shelter)
local hotTail = med.New(nil, "tailed")
local hotHuman = med.New(nil, "human")
med.StepSurvival(hotTail, 80, 0, 34, false, false)
med.StepSurvival(hotHuman, 80, 0, 34, false, false)
assert(hotTail.survival.heat > hotHuman.survival.heat)
med.Hurt(coldTail, "tail", thermal.frostInjury, "frost")
local frostPart = {}
med.DecodePart(frostPart, med.PartCode(coldTail.parts.tail, true, true), true, true)
assert(frostPart.frost and frostPart.hp == nil and coldTail.parts.tail.hp < 100 and not coldTail.parts.tail.burn)
med.treatments.scav_ai2.apply(coldTail, coldTail.parts.tail)
assert(not coldTail.parts.tail.frost)
print(string.format("Winter balance at onset of weakness: human %ds, dry tailed %ds, wet tailed %ds, forest %ds.", humanTime, furTime, wetTime, forestTime))

local snowClient, snowChar, snowItems = addPlayer(53, 200)
snowChar:SetData("projectSDKSpecies", "tailed", true)
local coat = {id = 810, uniqueID = "scav_winter_coat", player = snowClient}
function coat:GetData(_, fallback) return self.durability or fallback end
snowItems[coat.id] = coat
local useCoat = ix.item.list.scav_winter_coat.functions
assert(useCoat.scavWinterWear.OnCanRun(coat))
useCoat.scavWinterWear.OnRun(coat)
assert(snowChar:GetData(thermal.wearKey).body == coat.id and useCoat.scavWinterRemove.OnCanRun(coat))
local snowState = med.Get(snowChar)
local runtime = {}
ambient, testWeather = -31, {outdoors = true, weather = thermal.weather.storm, shelter = thermal.shelter.wind}
med.TickSurvival(snowClient, runtime, snowState, clock)
assert(snowState.survival.cold > 0 and snowState.survival.cold < thermal.base * storm.weather * storm.shelter * 0.65)
local insulatedLoss = snowState.survival.cold
coat.durability, snowState.survival.cold = 0, 0
med.TickSurvival(snowClient, {}, snowState, clock)
assert(snowState.survival.cold > insulatedLoss)
snowItems[coat.id] = nil
local snowInventory = snowChar:GetInventory()
snowInventory.GetOwner = function() return snowClient end
PLUGIN:InventoryItemRemoved(snowInventory, coat)
assert(snowChar:GetData(thermal.wearKey).body == nil)
snowState.survival.cold = thermal.frostStart
local random = math.random
math.random = function() return 0 end
med.TickSurvival(snowClient, {}, snowState, clock + 1)
math.random = random
assert(snowState.parts.head.frost and snowState.parts.tail.frost)
local robeItem = {id = 811, uniqueID = "scav_penal_robe", player = snowClient}
function robeItem:GetData(_, fallback) return fallback end
snowItems[robeItem.id] = robeItem
med.ToggleWinterWear(robeItem, thermal.wear.scav_penal_robe)
snowState.survival.cold = 93
ix.staffRoster = {GetAssignment = function(char) return {}, char == doctorChar and {department = "nkz"} or nil end}
med.TickSurvival(snowClient, {}, snowState, clock + 2)
assert(snowClient.lastNotice == "scavColdPenal" and doctor.lastNotice == "scavColdCall" and snowState.survival.cold < thermal.faint)
ambient, testWeather = 19, nil

local hydrated = med.Get(targetChar)
hydrated.survival.wet, hydrated.survival.sweat, hydrated.survival.stomach = 67, 55, 27
med.SetChip(doctor, targetChar, "default", "ok")
view = projected(target, targetChar, clock + 1)
local signs, conditions, wet, sweat = med.SurvivalReadout(view.wellbeing)
assert(signs > 0 and conditions > 0 and wet >= 60 and sweat >= 50 and view.parts.tail)
med.SetChip(doctor, targetChar, "none", "removed")
view = projected(target, targetChar, clock + 1)
signs, conditions, wet, sweat = med.SurvivalReadout(view.wellbeing)
assert(signs > 0 and conditions == 0 and wet == 0 and sweat == 0)
verifyPrivacy(view)
print("Survival: first rations, portion safety, illness, warm shelter, heat, 32-bit tailed projection and chip privacy passed.")
