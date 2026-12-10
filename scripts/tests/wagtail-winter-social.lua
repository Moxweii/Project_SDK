-- Чистый Lua. Серверное топливо, снег, согласие и кризисные действия.
local root = "gamemodes/project_sdk/schema/"
local now = 0
local clients, handlers, packets, read = {}, {}, {}, {}
local current
local vec = {}
vec.__index = vec
function Vector(x, y, z) return setmetatable({x = x or 0, y = y or 0, z = z or 0}, vec) end
function vec.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function vec:DistToSqr(b) return (self.x - b.x) ^ 2 + (self.y - b.y) ^ 2 + (self.z - b.z) ^ 2 end
function math.Clamp(x, a, b) return math.max(a, math.min(b, x)) end
function math.Round(x) return math.floor(x + 0.5) end
function IsValid(value) return value and not value.invalid end
function CurTime() return now end
function string:utf8sub(a, b) return self:sub(a, b) end
function table.Copy(value)
	local copy = {}
	for k, v in pairs(value) do copy[k] = v end
	return copy
end
IN_ATTACK, IN_ATTACK2, MAX_EDICT_BITS = 1, 2048, 13
MASK_SOLID_BRUSHONLY, MASK_SHOT = 2, 1
util = {AddNetworkString = function() end, TraceLine = function(data)
	if data.endpos.z > 10000 then return {Hit = true, HitSky = data.start.x < -500} end
	return {Hit = false}
end}
local forecast
local frozen = false
function GetGlobalBool(key, default) if key == "wagtailColdWave" then return frozen end return default end
function SetGlobalInt(_, value) forecast = value end
function GetGlobalInt() return forecast or 0 end
timer = {Create = function() end}
player = {Iterator = function() return ipairs(clients) end}
local function write(v) current.data[#current.data + 1] = v end
local function receive() return table.remove(read, 1) end
net = {
	Add = function() end, Receive = function(name, fn) handlers[name] = fn end,
	Start = function(channel) current = {channel = channel, data = {}} end,
	WriteUInt = write, WriteBool = write, WriteString = write, WriteFloat = write,
	ReadBool = receive, ReadUInt = receive, ReadEntity = receive,
	Send = function(client) current.client = client; packets[#packets + 1] = current end
}
local function request(channel, bits, client, ...)
	read = {...}
	handlers[channel](bits, client)
end
local function last(client)
	for i = #packets, 1, -1 do if packets[i].client == client then return packets[i].data end end
end

Schema = {}
ix = {plugin = {Get = function() end}, staffRoster = {GetAssignment = function(char) return {}, char.role end},
	wagtailWinter = {range = 106, pipeRange = 880, fuelTime = 600, repairTime = 7, warmZone = 0.38, shelterBase = 10, shelterLeak = 0.19,
		heater = {boiler = {range = 260, peak = 38, wearSeconds = 1800}, radiator = {range = 205, peak = 27, wearSeconds = 2400},
			stove = {range = 205, peak = 34, fuel = 420}, fire = {range = 165, peak = 30, fuel = 260}}},
	wagtailSocial = {input = "socialIn", update = "socialOut", range = 88,
		requestTime = 18, rounds = 3, cycle = 3.2, moment = 2, tolerance = 0.62}}
dofile(root .. "sh_weather.lua")
local function newClient(name, department, level)
	local inv, stored = {}, {wagtailStress = level or 15}
	local client = {pos = Vector(0), living = true, vars = {}, name = name}
	local char = {role = {department = department}}
	function char:GetInventory()
		return {GetItems = function() return inv end, HasItem = function(_, id)
			for _, item in pairs(inv) do if item.uniqueID == id then return item end end
		end}
	end
	function char:GetData(key, default) return stored[key] or default end
	function char:SetData(key, value, silent) assert(silent); stored[key] = value end
	function char:GetName() return name end
	function client:IsPlayer() return true end
	function client:Alive() return self.living end
	function client:IsAdmin() return false end
	function client:IsRestricted() return false end
	function client:InVehicle() return false end
	function client:GetCharacter() return char end
	function client:GetPos() return self.pos end
	function client:EyePos() return self.pos + Vector(0, 0, 54) end
	function client:WorldSpaceCenter() return self:EyePos() end
	function client:GetActiveWeapon() return self.weapon end
	function client:SetWepRaised(raised) self.raised = raised end
	function client:SetLocalVar(key, value) self.vars[key] = value end
	function client:SetAction(value) self.action = value end
	function client:Notify(value) self.notice = value end
	local function give(id, class)
		local item = {id = id, uniqueID = class}
		function item:Remove() inv[self.id] = nil; self.removed = true end
		inv[id] = item
		return item
	end
	clients[#clients + 1] = client
	return client, give
end

local function entity(kind, x)
	local result = {WinterKind = kind, pos = Vector(x), depth = 55}
	function result:CallOnRemove() end
	function result:GetPos() return self.pos end
	function result:WorldSpaceCenter() return self.pos + Vector(0, 0, 10) end
	function result:GetSnowDepth() return self.depth end
	function result:SetSnowDepth(v) self.depth = v end
	function result:SetNotSolid(v) self.hidden = v end
	function result:GetHeating() return self.hot == true end
	function result:GetBroken() return self.broken == true end
	function result:SetBroken(v) self.broken = v end
	function result:SetHeating(v) self.hot = v end
	function result:EmitSound() end
	return result
end

PLUGIN = {}
dofile(root .. "plugins/city78_winter/sv_plugin.lua")
local winter, winterPlugin = ix.wagtailWinter, PLUGIN
local boiler, radiator, pile = entity("boiler", 30), entity("radiator", 5), entity("snow", 30)
winter.Track(boiler)
winter.Track(radiator)
winter.Track(pile)
local worker, get = newClient("Механик", "gph")
local stranger, give = newClient("Посетитель", "ms")
local badFuel = give(1, "wagtail_coal")
winter.Use(boiler, stranger)
assert(not badFuel.removed and not boiler.hot)
local fuel = get(2, "wagtail_coal")
winter.Use(boiler, worker)
winterPlugin:Think()
assert(fuel.removed and boiler.hot and radiator.hot)
now = 3
local near = winterPlugin:ScavHUDGetExposure(worker, worker:GetCharacter())
worker.pos = Vector(310)
local ambient = winterPlugin:ScavHUDGetExposure(worker, worker:GetCharacter())
assert(ambient == math.max(3, 10 + Schema:GetLocalForecast()[2] * 0.19))
assert(near > ambient + 12)
worker.pos = Vector()
local shovel = get(3, "wagtail_shovel")
winter.Use(pile, worker)
now = 4
worker.pos = Vector(300)
winterPlugin:Think()
assert(pile.depth == 55 and not winter.IsBusy(worker))
worker.pos = Vector()
winter.Use(pile, worker)
now = 11
winterPlugin:Think()
assert(pile.depth == 0 and pile.hidden and not shovel.removed)
now = 605
pile.pos = Vector(-600)
winterPlugin:Think()
assert(pile.depth > 0 and not boiler.hot and not radiator.hot)
local drift = pile.depth
local remnant = get(4, "wagtail_coal")
winter.Use(boiler, worker)
assert(remnant.removed)
boiler.winterWear = 1 - 0.0001
now = 609
winterPlugin:Think()
assert(boiler:GetBroken() and not boiler:GetHeating() and not radiator:GetHeating())
local repairKit = get(5, "wagtail_heating_tools")
winter.Use(boiler, stranger)
assert(not winter.IsBusy(stranger))
winter.Use(boiler, worker)
assert(winter.IsBusy(worker))
now = 617
winterPlugin:Think()
assert(not boiler:GetBroken() and radiator:GetHeating() and not repairKit.removed and pile.depth >= drift)
local stove, fire = entity("stove", 32), entity("fire", 30)
winter.Track(stove)
winter.Track(fire)
winter.Use(stove, stranger)
local fireFuel = give(7, "wagtail_coal")
winter.Use(fire, stranger)
assert(badFuel.removed and fireFuel.removed and stove:GetHeating() and fire:GetHeating())
assert(stove.fuelUntil - now == 420 and fire.fuelUntil - now == 260)
local lamp = entity("lamp", 35)
function lamp:GetLampPower() return self.power or 0 end
function lamp:SetLampPower(power) self.power = power end
winter.Track(lamp)
ix.wagtailCity = {District = function() return "joint" end,
	state = {districtPower = {joint = true}, infrastructure = {power = 83}}}
local fuelAt, boilerWear = boiler.fuelUntil, boiler.winterWear
frozen, now = true, 620
winterPlugin:Think()
assert(boiler.fuelUntil == fuelAt - 3 and math.abs(boiler.winterWear - boilerWear - 9 / 1800) < 0.00001)
assert(stove.fuelUntil - now == 414 and lamp:GetLampPower() == 0.85)
ix.wagtailCity.state.event = {id = "blackout"}
now = 623
winterPlugin:Think()
assert(lamp:GetLampPower() == 0)
ix.wagtailCity.state.event, ix.wagtailCity.state.districtPower.joint = nil, false
frozen, now = false, 626
winterPlugin:Think()
assert(lamp:GetLampPower() == 0)
print("Winter: heating, snow clearing, cold-wave coal and wear, district lamps and blackout passed.")

-- Расставленные на карте узлы поднимаются по имени, даже если VMF изменил их координаты.
game = {GetMap = function() return "rp_komsomolsk_kotun" end}
assert(Schema:GetWinterWeatherIndex(0) == 1 and Schema:GetWinterWeatherIndex(360) == 2)
assert(Schema:GetWinterWeatherProfiles()[1][4] == "none" and Schema:GetWinterWeatherProfiles()[2][4] == "snow")
local placed, anchors, kinds = {}, {}, {
	wagtail_boiler = "boiler", wagtail_radiator = "radiator", wagtail_snowdrift = "snow"
}
local saved = {
	{anchor = "kotun_winter_m07", class = "wagtail_snowdrift", depth = 0},
	{anchor = "kotun_winter_boiler", class = "wagtail_boiler", fuel = 305},
	{anchor = "kotun_winter_radiator_17", class = "wagtail_radiator", wear = 0.4}
}
winter.definitions = {}
for class in pairs(kinds) do winter.definitions[#winter.definitions + 1] = {class = class} end
for id, x in pairs({kotun_winter_boiler = 2000, kotun_winter_radiator_17 = 5000, kotun_winter_m07 = 15000}) do
	anchors[id] = {GetPos = function() return Vector(x) end, GetAngles = function() return {} end}
end
ents = {FindByName = function(name) return {anchors[name]} end}
function ents.Create(class)
	local result = entity(kinds[class], 0)
	function result:SetPos(pos) self.pos = pos end
	function result:SetAngles(angles) self.angles = angles end
	function result:GetAngles() return self.angles end
	function result:GetClass() return class end
	function result:Spawn()
		if self.winterSavedDepth then self:SetSnowDepth(self.winterSavedDepth) end
		assert(not placed[self.wagtailWinterAnchor])
		placed[self.wagtailWinterAnchor] = self
		winter.Track(self)
	end
	return result
end
function winterPlugin:GetData() return saved end
function winterPlugin:SetData(data) saved = data end
function boiler:GetClass() return "wagtail_boiler" end
function radiator:GetClass() return "wagtail_radiator" end
function pile:GetClass() return "wagtail_snowdrift" end
function stove:GetClass() return "wagtail_stove" end
function fire:GetClass() return "wagtail_campfire" end
function lamp:GetClass() return "wagtail_streetlamp" end
for _, tracked in ipairs({boiler, radiator, pile, stove, fire, lamp}) do
	function tracked:GetAngles() return {} end
end
winterPlugin:LoadData()
winterPlugin:PostLoadData()
winterPlugin:PostLoadData()
assert(placed.kotun_winter_m07:GetSnowDepth() == 0)
now = 629
local systemTime = os.time
os.time = function() return 0 end
winterPlugin:Think()
os.time = systemTime
assert(placed.kotun_winter_radiator_17:GetHeating() and placed.kotun_winter_radiator_17.winterWear == 0.4)
winterPlugin:SaveData()
local actual = {}
for _, record in ipairs(saved) do if record.anchor then actual[record.anchor] = record end end
assert(actual.kotun_winter_m07.depth == 0 and actual.kotun_winter_m07.pos.x == 15000)
assert(actual.kotun_winter_boiler.fuel == 302 and actual.kotun_winter_radiator_17.wear == 0.4)
print("Котунь: два погодных профиля, устойчивая привязка узлов и отопление по группе — OK")

PLUGIN = {}
dofile(root .. "plugins/city78_social/sv_plugin.lua")
local social, mood = ix.wagtailSocial, PLUGIN
local actor = newClient("Саша", "resident", 91)
local target = newClient("Лис", "camp", 58)
actor.weapon = {GetPrimaryAmmoType = function() return 1 end}
mood:Think()
assert(actor.raised == false)
local removed = {}
mood:StartCommand(actor, {RemoveKey = function(_, key) removed[key] = true end})
assert(removed[IN_ATTACK] and removed[IN_ATTACK2])
request(social.input, 16, actor, 0, target, true)
local invitation = last(target)
assert(invitation[1] == 0 and invitation[4])
local beforePet = target.vars.wagtailStress
request(social.input, 23, stranger, 1, invitation[2], true)
assert(target.vars.wagtailStress == beforePet)
request(social.input, 23, target, 1, invitation[2], true)
assert(target.vars.wagtailStress < beforePet)
local supported = target.vars.wagtailStress
request(social.input, 23, target, 1, invitation[2], true)
assert(target.vars.wagtailStress == supported)
social.Begin(actor)
local round = last(actor)
assert(round[1] == 1)
for i = 0, 2 do
	now = round[3] + i * social.cycle + social.moment
	request(social.input, 22, actor, 3, round[2])
	request(social.input, 22, actor, 3, round[2])
end
now = now + 4
mood:Think()
assert(last(actor)[1] == 2 and last(actor)[3] == 3)
local payload = {data = {wagtailStress = 80, name = "Проверка"}}
mood:FilterCharacterSyncData({}, payload)
assert(payload.data.wagtailStress == nil and payload.data.name)
print("Mood: consent, stale and forged replies, weapon lowering, timing, recovery and private state passed.")
