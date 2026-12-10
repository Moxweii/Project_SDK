ix.wagtailStation = ix.wagtailStation or {}
local station = ix.wagtailStation

station.model = "models/props_combine/combine_interface001.mdl"
station.width, station.height, station.scale = 600, 362, 0.077
station.lightRange, station.fade = 215, 0.42
station.forward, station.side, station.up = 27, 23, 66
station.tilt, station.wallInset, station.wallHeight = 76, 12, 49
station.login = {x = 160, y = 225, w = 280, h = 40}
station.fallbackNews = "ГОРОДСКАЯ СВОДКА  /  Следите за объявлениями диспетчерской и расписанием выдачи пайков."

function station.Surface(entity)
	local origin, angles = entity:GetPos(), entity:GetAngles()
	local pos = origin + angles:Forward() * station.forward + angles:Right() * station.side + angles:Up() * station.up
	angles:RotateAroundAxis(angles:Up(), 90)
	angles:RotateAroundAxis(angles:Forward(), station.tilt)
	return pos, angles
end

function station.Inside(x, y, box)
	return x and x >= box.x and x < box.x + box.w and y >= box.y and y < box.y + box.h
end

function station.Aim(client, entity, reach, checkWall)
	if client:GetPos():DistToSqr(entity:GetPos()) > reach ^ 2 then return end
	local pos, angles = station.Surface(entity)
	local origin, facing = client:EyePos(), client:EyeAngles():Forward()
	local normal = angles:Up()
	if (origin - pos):Dot(normal) <= 0 or facing:Dot(normal) >= -0.02 then return end
	local hit = util.IntersectRayWithPlane(origin, facing, pos, normal)
	if not hit or origin:DistToSqr(hit) > (reach + 24) ^ 2 then return end
	local point = WorldToLocal(hit, angle_zero, pos, angles)
	local x, y = point.x / station.scale, -point.y / station.scale
	if x < 0 or x >= station.width or y < 0 or y >= station.height then return end
	if checkWall then
		local trace = util.TraceLine({start = origin, endpos = hit, filter = {client, entity}, mask = MASK_SHOT})
		if trace.Hit then return end
	end
	return x, y
end

function station.SpawnPose(client, trace)
	local normal = trace.HitNormal
	if normal.z >= 0.55 then
		return trace.HitPos, Angle(0, (client:GetPos() - trace.HitPos):Angle().y, 0)
	end
	if math.abs(normal.z) <= 0.25 then
		return trace.HitPos + normal * station.wallInset - Vector(0, 0, station.wallHeight), Angle(0, normal:Angle().y, 0)
	end
end
