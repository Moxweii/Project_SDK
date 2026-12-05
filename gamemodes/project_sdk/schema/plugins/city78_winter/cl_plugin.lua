local winter = ix.wagtailWinter
local visual = winter.visual
local snow = Material("project_sdk/weather/drift_snow")
local lightGlow = Material("sprites/light_glow02_add")
local drifts, matrix = {}, Matrix()
local white = Color(240, 248, 255)
local lampGlow, lampCore = Color(245, 163, 83), Color(255, 230, 177)
local fireGlow, ember = Color(255, 102, 39), Color(255, 202, 110)
local fireOffset = Vector(0, 0, 25)

local function makeDrift(variant)
	local triangles, rings = {}, {}
	local count, bands = 24, 6
	for band = 0, bands do
		local radius = band / bands
		local ring = {}
		rings[band] = ring
		for i = 0, count - 1 do
			local angle = i * math.pi * 2 / count
			local across, along = math.cos(angle), math.sin(angle)
			local edge = 1 + 0.11 * math.sin(angle * 3 + variant) + 0.06 * math.cos(angle * 5 - variant)
			local x = (across * 25 * edge - 5 * (1 - radius)) * radius
			local y = along * (16 + variant * 2) * radius * edge + 3 * radius * radius * math.sin(angle * 2)
			local crest = (1 - radius ^ 2) ^ 1.65
			local ridge = math.sin(x * 0.19 + y * 0.07 + variant) * 1.15 * radius * crest
			local z = crest * (14 + across * radius * 9 + math.cos(angle * 2) * radius * 3) + ridge - radius * 0.9
			ring[i] = {pos = Vector(x, y, z), normal = Vector(x * 0.048, y * 0.065, 1):GetNormalized(),
				u = x / 43, v = y / 43, color = white}
		end
	end
	for band = 1, bands do
		local inner, outer = rings[band - 1], rings[band]
		for i = 0, count - 1 do
			local nextIndex = (i + 1) % count
			triangles[#triangles + 1] = inner[i]
			triangles[#triangles + 1] = outer[i]
			triangles[#triangles + 1] = outer[nextIndex]
			if band > 1 then
				triangles[#triangles + 1] = inner[i]
				triangles[#triangles + 1] = outer[nextIndex]
				triangles[#triangles + 1] = inner[nextIndex]
			end
		end
	end
	local mesh = Mesh(snow)
	mesh:BuildFromTriangles(triangles)
	return mesh
end

function winter.DrawSnow(entity)
	local depth = entity:GetSnowDepth()
	if depth <= 5 then return end
	local variant = entity:EntIndex() % 3 + 1
	local mesh = drifts[variant]
	if not mesh then
		mesh = makeDrift(variant)
		drifts[variant] = mesh
	end
	local spread = 0.72 + depth * 0.0028
	matrix:Identity()
	matrix:SetTranslation(entity:GetPos())
	matrix:SetAngles(entity:GetAngles())
	matrix:SetScale(Vector(spread, spread, 0.24 + depth * 0.0092))
	render.SetMaterial(snow)
	cam.PushModelMatrix(matrix)
	mesh:Draw()
	cam.PopModelMatrix()
end

local function lightAt(entity, pos, color, strength, size)
	local dist = EyePos():DistToSqr(pos)
	if dist > 570 ^ 2 or ix.option.Get("wagtailWeatherDetail", 2) < 2 then return end
	local light = DynamicLight(entity:EntIndex() + 8192)
	if not light then return end
	light.pos = pos
	light.r, light.g, light.b = color.r, color.g, color.b
	light.brightness = strength
	light.size = size
	light.decay = size * 4
	light.dietime = CurTime() + 0.18
end

function winter.DrawLamp(entity)
	local power = entity:GetLampPower()
	if power <= 0.01 or lightGlow:IsError() then return end
	if not entity.wagtailBulb then
		local low, high = entity:GetModelBounds()
		entity.wagtailBulb = Vector((low.x + high.x) * 0.5, (low.y + high.y) * 0.5, high.z - 5)
	end
	local pos = entity:LocalToWorld(entity.wagtailBulb)
	local weather = visual.forecast and visual.forecast[5] or 0
	local flicker = math.sin(CurTime() * 8 + entity:EntIndex()) * weather * 0.07
	if power < 0.75 then
		flicker = flicker - (0.5 + 0.5 * math.sin(CurTime() * 23 + entity:EntIndex() * 0.38)) ^ 8 * 0.30
	end
	local brightness = math.Clamp((0.55 + visual.night * 0.45) * power + flicker, 0.05, 1)
	local width = 25 + 67 * brightness
	lampGlow.a, lampCore.a = 105 * brightness, 232 * brightness
	render.SetMaterial(lightGlow)
	render.DrawSprite(pos, width, width * 0.69, lampGlow)
	render.DrawSprite(pos, 13, 9, lampCore)
	lightAt(entity, pos - Vector(0, 0, 19), lampGlow, brightness * 1.45, 205)
end

function winter.DrawFire(entity)
	if not entity:GetHeating() or lightGlow:IsError() then return end
	local center = entity:GetPos() + fireOffset
	local pulse = math.sin(RealTime() * 13 + entity:EntIndex()) * 4
	fireGlow.a, ember.a = 135 + pulse * 8, 205
	render.SetMaterial(lightGlow)
	render.DrawSprite(center, 46 + pulse, 55 + pulse, fireGlow)
	render.DrawSprite(center, 19, 34 + pulse, ember)
	lightAt(entity, center, fireGlow, 0.83 + pulse * 0.09, 140)
end

function winter.Tooltip(target, tooltip)
	local kind = target.WinterKind
	if not kind then return end
	local row = tooltip:AddRow("wagtailWinter")
	if kind == "snow" then
		row:SetText(target:GetSnowDepth() > 5 and "[E] Расчистить сугроб лопатой" or "Проход расчищен")
	elseif kind == "lamp" then
		local power = target:GetLampPower()
		row:SetText(power == 0 and "Фонарь обесточен" or power < 0.75 and "Фонарь · низкое напряжение" or "Городской фонарь")
	elseif target:GetBroken() then
		row:SetText("[E] Починить инструментами ГПХ")
	elseif kind == "radiator" then
		row:SetText(target:GetHeating() and "Батарея тёплая" or "Батарея холодная")
	else
		row:SetText(target:GetHeating() and "[E] Доложить уголь · можно согреться" or "[E] Загрузить уголь")
	end
	row:SizeToContents()
end

function PLUGIN:OnUnload()
	winter.StopWeather()
	for _, mesh in pairs(drifts) do mesh:Destroy() end
end
