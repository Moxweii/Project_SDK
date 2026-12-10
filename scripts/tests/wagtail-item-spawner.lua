-- Сетевая настройка, единственный выпавший предмет, кулдаун и удаление точки.
local root = "gamemodes/project_sdk/schema/plugins/wagtail_item_spawner/"
local time, clock, spawned = 0, 100000, 0
local netHandlers, packets, timers, read = {}, {}, {}, {}
local pending, markerSpec, saved
SERVER = true
MASK_SHOT, MASK_SOLID = 1, 2
function CurTime() return time end
os.time = function() return clock end
function IsValid(value) return type(value) == "table" and not value.invalid end
local vec = {}
vec.__index = vec
function Vector(x,y,z) return setmetatable({x=x or 0,y=y or 0,z=z or 0}, vec) end
function vec.__add(a,b) return Vector(a.x+b.x,a.y+b.y,a.z+b.z) end
function vec:DistToSqr(b) return (self.x-b.x)^2+(self.y-b.y)^2+(self.z-b.z)^2 end
function math.Clamp(x,a,b) return math.min(b,math.max(a,x)) end
util = {AddNetworkString = function() end, TraceLine = function() return {} end, TraceHull = function() return {} end,
	IsInWorld = function() return true end}
timer = {Exists = function(id) return timers[id] ~= nil end,
	Create = function(id, _, _, fn) timers[id] = fn end, Remove = function(id) timers[id] = nil end}
local function readOne() return table.remove(read, 1) end
local function writeOne(value) packets[#packets][#packets[#packets]+1] = value end
net = {Receive = function(id,fn) netHandlers[id]=fn end, Start = function(id) packets[#packets+1]={id} end,
	WriteEntity = writeOne, WriteUInt = writeOne, WriteString = writeOne, WriteBool = writeOne, Send = function() end,
	ReadUInt = readOne, ReadString = readOne, ReadBool = readOne}
ix = {util = {Include = function(file) if file ~= "cl_spawner.lua" then dofile(root .. file) end end},
	item = {list = {widget = {}, different = {}, base = {isBase=true}}, Spawn = function(id, pos, callback)
		spawned = spawned + 1
		pending = {id, pos, callback}
	end}}
scripted_ents = {Register = function(spec) markerSpec = spec end}
PLUGIN = {SetData = function(_, data) saved = data end}
dofile(root .. "sh_plugin.lua")
local system = ix.wagtailSpawner
assert(not markerSpec.Spawnable and markerSpec.AdminOnly)
local function entity()
	local ent = {pos = Vector(), calls = {}}
	function ent:GetPos() return self.pos end
	function ent:GetAngles() return {} end
	function ent:WorldSpaceCenter() return self.pos end
	function ent:CallOnRemove(id, cb) self.calls[id] = cb end
	function ent:Remove()
		if self.invalid then return end
		self.invalid = true
		for _, cb in pairs(self.calls) do cb(self) end
	end
	return ent
end
local marker = entity()
local operator = {pos=Vector(), admin=false}
function operator:GetPos() return self.pos end
function operator:EyePos() return self.pos end
function operator:IsAdmin() return self.admin end
function operator:IsPlayer() return true end
function operator:Alive() return true end
local function tick(seconds)
	time, clock = time + seconds, clock + seconds
	PLUGIN:Think()
end
local function save(id, key, delay, on)
	read = {id, key, delay, on}
	netHandlers[system.edit](53 + 8 * #key, operator)
end
system.Track(marker)
system.Open(operator, marker)
tick(10)
assert(#packets == 0 and spawned == 0)
operator.admin = true
system.Open(operator, marker)
local identifier = packets[#packets][3]
save(identifier + 1, "widget", 35, true)
save(identifier, "base", 35, true)
tick(1)
assert(spawned == 0)
save(identifier, "widget", 35, true)
assert(packets[#packets][4] == "widget")
tick(1)
assert(spawned == 1 and pending[1] == "widget")
local first = entity()
pending[3]({Remove = function() error("Первая валидная находка остаётся") end}, first)
tick(36)
assert(spawned == 1)
first:Remove()
tick(34)
assert(spawned == 1)
tick(1)
assert(spawned == 2)
local stale = pending
save(identifier, "different", 45, true)
tick(1)
assert(spawned == 3 and pending[1] == "different")
local aborted = 0
stale[3]({Remove = function() aborted = aborted + 1 end}, entity())
assert(aborted == 1)
local second = entity()
pending[3]({Remove = function() error("Актуальная находка должна остаться") end}, second)
PLUGIN:SaveData()
assert(saved[1].choice == "different" and saved[1].interval == 45 and saved[1].due == clock + 45)
marker:Remove()
assert(second.invalid)
print("Точки спавна: допуск, конвейер одной находки, задержка, сохранение и отмена — OK")
