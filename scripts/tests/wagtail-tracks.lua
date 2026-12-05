-- Следы разных игроков, репликация в радиусе, метель и заметание.
local root = "gamemodes/project_sdk/schema/plugins/city78_winter/"
local now, storm, roof, wall = 0, false, false, false
local sent, callbacks, clients, pending = {}, {}, {}
local vector = {}
vector.__index = vector
function Vector(x, y, z) return setmetatable({x = x or 0, y = y or 0, z = z or 0}, vector) end
function vector.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function vector.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function vector.__mul(a, b) return Vector(a.x * b, a.y * b, a.z * b) end
function vector:DistToSqr(b) return (self.x - b.x)^2 + (self.y - b.y)^2 + (self.z - b.z)^2 end
function vector:Length2D() return (self.x^2 + self.y^2)^0.5 end
function vector:Angle() return {y = 0} end
function Angle() return {Right = function() return Vector(0, -1, 0) end} end
function CurTime() return now end
function IsValid(value) return type(value) == "table" end
MAT_GRASS, MAT_DIRT, MAT_SNOW, MAT_CONCRETE = 1, 2, 3, 4
MASK_SOLID_BRUSHONLY, MOVETYPE_WALK = 1, 2
Schema = {GetLocalForecast = function() return {[5] = storm and 0.9 or 0.36} end}
game = {GetMap = function() return "rp_nizhnelesograviysk" end}
util = {AddNetworkString = function() end, TraceLine = function(data)
	if data.endpos.z < 0 then
		return {HitWorld = true, HitPos = Vector(data.endpos.x, data.endpos.y, 0),
			HitNormal = Vector(0, 0, 1), MatType = MAT_GRASS}
	end
	return {Hit = wall}
end}
timer = {Create = function(name, _, _, fn) callbacks[name] = fn end,
	Remove = function(name) callbacks[name] = nil end}
hook = {Add = function(event, _, fn) callbacks[event] = fn end,
	Remove = function(event) callbacks[event] = nil end}
player = {Iterator = function() return ipairs(clients) end}
local function write(value) pending[#pending + 1] = value end
net = {Start = function(name) assert(name == "wagtailWinterTracks") pending = {} end,
	WriteUInt = write, WriteVector = write, WriteNormal = write, WriteFloat = write, WriteBool = write,
	Send = function(client) sent[client] = pending end}

local function inhabitant(id, x, race)
	local char = {GetID = function() return id end, GetProjectSDKSpecies = function() return race end}
	local client = {pos = Vector(x), living = true, move = MOVETYPE_WALK}
	function client:Alive() return self.living end
	function client:GetMoveType() return self.move end
	function client:WaterLevel() return 0 end
	function client:GetCharacter() return char end
	function client:GetVelocity() return Vector(100, 0, 0) end
	function client:GetPos() return self.pos end
	function client:EyePos() return self.pos + Vector(0, 0, 52) end
	function client:GetEyeTrace() return {HitWorld = true, HitPos = self.pos} end
	function client:Notify(notice) self.notice = notice end
	clients[#clients + 1] = client
	return client, char
end

ix = {wagtailWinter = {OpenToWeather = function() return not roof end}}
PLUGIN = {}
dofile(root .. "sh_tracks.lua")
dofile(root .. "sv_tracks.lua")
local tracks = ix.wagtailWinter
local tick = callbacks.WagtailTrackVisibility
local walker, fox = inhabitant(17, 0, "tailed")
local reader, observer = inhabitant(32, 5000, "human")
PLUGIN:PlayerFootstep(walker, walker.pos, 0)
tick()
assert(sent[walker][1] == 1 and #sent[walker] == 6 and sent[walker][6] == true and not sent[reader])
assert(sent[walker][5] == 300, "записывается время исчезновения, а не идентификатор владельца")
assert(tracks.ReadTracks(walker, fox):find("нет читаемых чужих следов", 1, true))
reader.pos = Vector(25)
now = 1.15
tick()
assert(sent[reader][1] == 1, "новый наблюдатель видит уже существующий след")
assert(tracks.ReadTracks(reader, observer):find("восток", 1, true))
wall = true
assert(tracks.ReadTracks(reader, observer):find("нет читаемых чужих следов", 1, true))

wall, roof, now = false, true, 4
walker.pos = Vector(35)
PLUGIN:PlayerFootstep(walker, walker.pos, 1)
tick()
assert(sent[reader][1] == 1)
roof = false
PLUGIN:PlayerFootstep(walker, walker.pos, 1)
PLUGIN:PlayerFootstep(walker, walker.pos, 1)
tick()
assert(sent[reader][1] == 2, "дубли шага фильтруются")

storm, now = true, 10
tick()
assert(sent[reader][5] == 70 and sent[reader][10] == 70)
ix.wagtailCity = {
	Actor = function(client) return client:GetCharacter() end,
	FindMaterials = function() return true end,
	Perform = function(_, char, _, finish) return finish(char) end
}
tracks.SweepTracks(reader)
assert(reader.notice == "Следы заметены.")
tick()
assert(sent[reader][1] == 0)
walker.pos = Vector(74)
PLUGIN:PlayerFootstep(walker, walker.pos, 0)
tick()
assert(sent[reader][5] == 70)
now = 71
tick()
assert(sent[reader][1] == 0)
tracks.StopTracks()
assert(not callbacks.WagtailTrackVisibility and not callbacks.PlayerDisconnected)
print("Следы на снегу: поверхность, срок, метель, видимость, чтение и заметание — OK")
