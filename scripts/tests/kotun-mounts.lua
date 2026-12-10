local script = "lua/autorun/server/sv_wagtail_kotun_mounts.lua"
local vector = {}
vector.__index = vector
function Vector(x, y, z) return setmetatable({x = x, y = y, z = z}, vector) end
function vector.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function vector.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function vector.__mul(a, b) return Vector(a.x * b, a.y * b, a.z * b) end
function isvector(value) return getmetatable(value) == vector end
function IsValid(value) return value ~= nil end
function string.StartWith(value, prefix) return value:sub(1, #prefix) == prefix end

local map, hooks, commands = "gm_flatgrass", {}, {}
game = {GetMap = function() return map end}
hook = {Add = function(event, _, fn) hooks[event] = fn end}
concommand = {Add = function(name, fn) commands[name] = fn end}
MASK_SOLID_BRUSHONLY = 1
dofile(script)
assert(next(hooks) == nil)
map = "rp_komsomolsk_kotun"
dofile(script)

local entities = {}
local function prop(name, source, low, high, angle, scale)
	local entity = {name = name, pos = source, lower = low, upper = high}
	function entity:GetName() return self.name end
	function entity:GetModel() return self.name .. ".mdl" end
	function entity:GetModelScale() return scale or 1 end
	function entity:GetModelBounds() return self.lower, self.upper end
	function entity:GetPos() return self.pos end
	function entity:SetPos(pos) self.pos = pos end
	function entity:LocalToWorld(at)
		local c, s = math.cos(angle or 0), math.sin(angle or 0)
		return Vector(c * at.x - s * at.y, s * at.x + c * at.y, at.z) + self.pos
	end
	entities[#entities + 1] = entity
	return entity
end

local cabinet = prop("kotun_mount_floor_05_f01_p01", Vector(0, 0, 120), Vector(-8, -8, -16), Vector(8, 8, 52))
local upstairs = prop("kotun_mount_floor_05_f02_p01", Vector(0, 0, 240), Vector(-8, -8, -16), Vector(8, 8, 52))
local tableProp = prop("kotun_mount_floor_11_f01_p01", Vector(45, 80, 120), Vector(-22, -14, -4), Vector(22, 14, 28))
local register = prop("kotun_mount_surface_11_f01_p02__11_f01_p01", Vector(45, 80, 120), Vector(-5, -4, -2), Vector(5, 4, 8))
local container = prop("kotun_mount_floor_rad_yard_f01_pad1", Vector(700, 200, 30),
	Vector(-30, -10, -5), Vector(30, 10, 30), math.pi / 2, 2)
local outside = prop("kotun_horizon", Vector(700, 200, 220), Vector(-30, -10, -5), Vector(30, 10, 30))
local traces, report, saved = {}, nil, nil
ents = {FindByClass = function(class) assert(class == "prop_dynamic_override") return entities end}
util = {
	TraceLine = function(data)
		local points = traces[data.filter] or {}
		traces[data.filter] = points
		points[#points + 1] = data.start
		assert(data.start.z - data.endpos.z == 10)
		return {Hit = true, HitPos = data.start - Vector(0, 0, 5)}
	end,
	TableToJSON = function(rows) report = rows return "<report>" end
}
file = {Write = function(path, data) saved = data assert(path == "wagtail_kotun_placement.json") end}
hooks.InitPostEntity()
assert(cabinet.pos.z == 136 and upstairs.pos.z == 256)
assert(tableProp.pos.z == 124 and register.pos.z == 154)
assert(container.pos.z == 40 and #traces[container] == 5)
assert(math.abs(traces[container][2].x - 720) < .001 and math.abs(traces[container][2].y - 140) < .001)
assert(outside.pos.z == 220 and traces[outside] == nil)
hooks.PostCleanupMap()
assert(cabinet.pos.z == 136 and container.pos.z == 40 and register.pos.z == 154)
commands.wagtail_kotun_placement_report({IsAdmin = function() return false end})
assert(not saved)
commands.wagtail_kotun_placement_report(nil)
assert(saved == "<report>" and #report == 5)
assert(report[1].lowerZ == 120 and report[2].lowerZ == 240)
print("Котунь R1: отрицательный pivot, этажи, столешница, поворот, масштаб и повторная привязка — OK")
