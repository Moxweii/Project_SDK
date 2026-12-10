if game.GetMap() ~= "rp_komsomolsk_kotun" then return end

local authored = setmetatable({}, {__mode = "k"})
local report = {}
local floorPrefix = "kotun_mount_floor_"
local surfacePrefix = "kotun_mount_surface_"
local up = Vector(0, 0, 1)

local function modelBounds(entity)
	local lower, upper = entity:GetModelBounds()
	if not isvector(lower) or not isvector(upper) or lower == upper then return end
	local scale = entity:GetModelScale()
	return lower * scale, upper * scale
end

local function verticalOffsets(entity, lower, upper)
	local origin = entity:GetPos()
	local bottom, top = math.huge, -math.huge
	for _, x in ipairs({lower.x, upper.x}) do
		for _, y in ipairs({lower.y, upper.y}) do
			for _, z in ipairs({lower.z, upper.z}) do
				local height = entity:LocalToWorld(Vector(x, y, z)).z - origin.z
				bottom, top = math.min(bottom, height), math.max(top, height)
			end
		end
	end
	return bottom, top
end

local function moveToSupport(entity, id, basis, parent, usesSurface)
	local row = {id = id, model = entity:GetModel(), support = usesSurface and "surface" or "floor",
		authoredZ = basis.z, status = "UNTESTED"}
	report[#report + 1] = row
	local lower, upper = modelBounds(entity)
	if not lower then row.reason = "Габариты модели недоступны" return end
	local bottom, top = verticalOffsets(entity, lower, upper)
	local level = basis.z
	if usesSurface then
		local parentLower, parentUpper
		if IsValid(parent) then parentLower, parentUpper = modelBounds(parent) end
		if not parentLower then row.reason = "Опора стола не найдена" return end
		local _, tabletop = verticalOffsets(parent, parentLower, parentUpper)
		level = parent:GetPos().z + tabletop
	end
	entity:SetPos(Vector(basis.x, basis.y, level - bottom))
	row.expectedZ = level
	row.originZ = entity:GetPos().z
	row.lowerZ = row.originZ + bottom
	row.upperZ = row.originZ + top
	row.bounds = {tostring(lower), tostring(upper)}
	if usesSurface then
		row.reason = "Контакт по габаритам столешницы"
		return
	end

	-- Узкий диапазон вокруг назначенной отметки исключает этаж сверху или снизу.
	local points = {Vector(basis.x, basis.y, level)}
	if id:find("^rad_yard_") then
		for _, x in ipairs({lower.x, upper.x}) do
			for _, y in ipairs({lower.y, upper.y}) do
				local corner = entity:LocalToWorld(Vector(x, y, lower.z))
				corner.z = level
				points[#points + 1] = corner
			end
		end
	end
	row.status = "PASS"
	row.supportHits = {}
	for _, point in ipairs(points) do
		local trace = util.TraceLine({start = point + up * 5, endpos = point - up * 5,
			filter = entity, mask = MASK_SOLID_BRUSHONLY})
		if trace.Hit and not trace.StartSolid then
			row.supportHits[#row.supportHits + 1] = trace.HitPos.z
			if math.abs(trace.HitPos.z - level) > 1 then row.status = "FAIL" end
		else
			row.supportHits[#row.supportHits + 1] = false
			row.status = "FAIL"
		end
	end
end

local function placeProps()
	local floors, surfaces = {}, {}
	report = {}
	for _, entity in ipairs(ents.FindByClass("prop_dynamic_override")) do
		local name = entity:GetName()
		if name:StartWith(floorPrefix) then
			floors[name:sub(#floorPrefix + 1)] = entity
		elseif name:StartWith(surfacePrefix) then
			local id, parent = name:sub(#surfacePrefix + 1):match("^(.-)__(.+)$")
			if id then surfaces[#surfaces + 1] = {entity = entity, id = id, parent = parent} end
		end
	end
	for id, entity in pairs(floors) do
		authored[entity] = authored[entity] or entity:GetPos()
		moveToSupport(entity, id, authored[entity])
	end
	for _, surface in ipairs(surfaces) do
		local entity = surface.entity
		authored[entity] = authored[entity] or entity:GetPos()
		moveToSupport(entity, surface.id, authored[entity], floors[surface.parent], true)
	end
	table.sort(report, function(a, b) return a.id < b.id end)
end

hook.Add("InitPostEntity", "WagtailKotunMountProps", placeProps)
hook.Add("PostCleanupMap", "WagtailKotunMountProps", placeProps)
concommand.Add("wagtail_kotun_placement_report", function(client)
	if IsValid(client) and not client:IsAdmin() then return end
	file.Write("wagtail_kotun_placement.json", util.TableToJSON(report, true))
	print("[Котунь] Отчёт сохранён в garrysmod/data/wagtail_kotun_placement.json")
end)
