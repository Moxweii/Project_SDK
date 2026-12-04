-- Корпус задаётся в единицах Source. Сетки строятся один раз и переиспользуются.
local cases = {
	scav_ai2 = {
		{{-7,-5,-2,7,5,2}, Color(200, 104, 49)}, {{-7,-5,2,7,5,3}, Color(229, 140, 62)},
		{{-7,-5,-1,7,-4,1}, Color(113, 49, 33)}, {{-0.8,-2.5,3,0.8,2.5,3.15}, Color(241, 220, 184)},
		{{-2.5,-0.8,3,2.5,0.8,3.15}, Color(241, 220, 184)}, {{3.8,-4.7,1,6,-3.9,2.8}, Color(69, 59, 48)}
	},
	scav_pda = {
		{{-5,-8,-2,5,8,2}, Color(61, 71, 58)}, {{-4,-6,2,4,3,2.6}, Color(39, 50, 45)},
		{{-3.1,-5.2,2.6,3.1,2.2,2.8}, Color(102, 161, 133)}, {{-3.6,4,2,3.6,6.7,2.5}, Color(170, 174, 143)},
		{{-1,4,2.5,0.4,6.7,2.7}, Color(56, 70, 60)}, {{-5,-7,-2,-4.3,7,2.7}, Color(79, 84, 70)}
	},
	scav_tonometer = {
		{{-6,-6,-2,6,6,2.5}, Color(191, 188, 167)}, {{-4.8,-5,2.5,4.7,0.8,2.8}, Color(69, 94, 85)},
		{{-4.3,-4.6,2.8,4.2,0.5,3}, Color(162, 191, 173)}, {{-1.6,2,2.5,2,4.1,3}, Color(53, 117, 128)},
		{{6,-4,-1,9,4,1.3}, Color(99, 107, 101)}, {{7,-4,1.3,9,4,2}, Color(125, 129, 114)}
	},
	scav_medscanner = {
		{{-8,-4,-2,8,4,1.8}, Color(72, 81, 79)}, {{-8,-4,1.8,4,4,2.8}, Color(112, 127, 122)},
		{{-5,-2.7,2.8,1.5,2.7,3.2}, Color(96, 188, 181)}, {{5,-3,-1.7,9,3,1.7}, Color(198, 164, 100)},
		{{-7,-2.7,2.8,-5.7,2.7,3.1}, Color(50, 69, 69)}, {{2,-2.2,2.8,3.5,2.2,3.1}, Color(199, 101, 80)}
	},
	wagtail_coal = {
		{{-6,-5,-3,6,5,3}, Color(133, 119, 90)}, {{-5,-4,3,5,4,5}, Color(150, 131, 98)},
		{{-3,-0.8,5,3,0.8,5.55}, Color(60, 53, 43)}, {{-5,-3,4,5,-2,5.1}, Color(111, 92, 63)}
	}
}
local faces = {
	{{4,3,2,1}, Vector(0,0,-1), 0.62}, {{5,6,7,8}, Vector(0,0,1), 1},
	{{1,2,6,5}, Vector(0,-1,0), 0.86}, {{3,4,8,7}, Vector(0,1,0), 0.70},
	{{4,1,5,8}, Vector(-1,0,0), 0.77}, {{2,3,7,6}, Vector(1,0,0), 0.92}
}
local order = {1,2,3,1,3,4}
local material = CreateMaterial("wagtail_medical_casings", "UnlitGeneric",
	{["$basetexture"] = "vgui/white", ["$vertexcolor"] = "1", ["$nocull"] = "1"})
local cache, matrix = {}, Matrix()

local function modelFor(id)
	if cache[id] then return cache[id] end
	local parts = cases[id]
	if not parts then return end
	local triangles = {}
	for _, part in ipairs(parts) do
		local x,y,z,a,b,c = unpack(part[1])
		local points = {Vector(x,y,z), Vector(a,y,z), Vector(a,b,z), Vector(x,b,z),
			Vector(x,y,c), Vector(a,y,c), Vector(a,b,c), Vector(x,b,c)}
		for _, face in ipairs(faces) do
			local rgb, tone = part[2], face[3]
			local color = Color(math.Round(rgb.r * tone), math.Round(rgb.g * tone), math.Round(rgb.b * tone))
			for _, corner in ipairs(order) do
				triangles[#triangles + 1] = {pos = points[face[1][corner]], normal = face[2], color = color, u = 0, v = 0}
			end
		end
	end
	local mesh = Mesh()
	mesh:BuildFromTriangles(triangles)
	cache[id] = mesh
	return mesh
end

function PLUGIN:WagtailDrawItemModel(entity, id)
	local model = modelFor(id)
	if not model then return end
	matrix:Identity()
	matrix:SetTranslation(entity:GetPos())
	matrix:SetAngles(entity:GetAngles())
	cam.PushModelMatrix(matrix, true)
	render.SetMaterial(material)
	model:Draw()
	cam.PopModelMatrix()
	return true
end

function PLUGIN:WagtailDrawItemIcon(id, w, h)
	local parts = cases[id]
	if not parts then return end
	local size = math.min(w, h) * 0.031
	local cx, cy = w / 2, h * 0.41
	for _, part in ipairs(parts) do
		local x, y, _, a, b = unpack(part[1])
		surface.SetDrawColor(part[2])
		surface.DrawRect(cx + x * size, cy + y * size, (a - x) * size, (b - y) * size)
	end
	return true
end

function PLUGIN:OnUnload()
	for _, mesh in pairs(cache) do mesh:Destroy() end
end
