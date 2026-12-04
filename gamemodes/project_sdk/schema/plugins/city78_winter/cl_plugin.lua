local winter = ix.wagtailWinter
local emitter, nextParticles, nextCheck, exposed = nil, 0, 0, false
local snow = Material("particle/snow")
local fireGlow = Material("sprites/light_glow02_add")
local snowPath = not snow:IsError() and "particle/snow" or "sprites/glow04_noz"
local snowColor, shadow = Color(226, 236, 243), Color(169, 191, 208)
local up = Vector(0, 0, 16384)

local function mode()
	return Schema:GetLocalForecast()
end

function winter.DrawSnow(entity)
	local depth = entity:GetSnowDepth()
	if depth <= 5 then return end
	local pos, size = entity:GetPos(), 13 + depth * 0.078
	render.SetColorMaterial()
	render.DrawSphere(pos + Vector(-10, -5, -size * 0.58), size, 12, 8, shadow)
	render.DrawSphere(pos + Vector(7, 4, -size * 0.66), size * 0.95, 12, 8, shadow)
	render.DrawSphere(pos + Vector(-2, 0, -size * 0.54), size * 0.86, 12, 8, snowColor)
end

function PLUGIN:Think()
	local client = LocalPlayer()
	if not IsValid(client) or not client:GetCharacter() or not ix.option.Get("scavhudEffects", true) then return end
	local now = RealTime()
	local pos = client:EyePos()
	if now >= nextCheck then
		nextCheck = now + 0.5
		local trace = util.TraceLine({start = pos, endpos = pos + up, filter = client, mask = MASK_SOLID_BRUSHONLY})
		exposed = trace.HitSky or not trace.Hit
	end
	if not exposed or now < nextParticles then return end
	nextParticles = now + 0.05
	emitter = emitter or ParticleEmitter(pos, false)
	if not emitter then return end
	emitter:SetPos(pos)
	local spec = mode()
	for _ = 1, math.ceil(spec[5] * 7) do
		local origin = pos + Vector(math.Rand(-420, 420), math.Rand(-420, 420), math.Rand(spec[8] and -61 or 35, spec[8] and -12 or 275))
		local particle = emitter:Add(snowPath, origin)
		if particle then
			particle:SetDieTime(math.Rand(0.7, 1.7))
			particle:SetStartAlpha(125)
			particle:SetEndAlpha(0)
			particle:SetStartSize(math.Rand(0.6, 2.2))
			particle:SetEndSize(0.45)
			particle:SetColor(229, 239, 248)
			particle:SetVelocity(Vector(220 * spec[5], math.Rand(-48, 48), spec[8] and -9 or -87))
			particle:SetAirResistance(7)
			particle:SetGravity(Vector(115 * spec[5], 0, -80))
		end
	end
end

local function fog(scale)
	if not exposed or not ix.option.Get("scavhudEffects", true) then return end
	local spec = mode()
	render.FogMode(MATERIAL_FOG_LINEAR)
	render.FogStart(90 * scale)
	render.FogEnd(spec[6] * scale)
	render.FogMaxDensity(0.78 * spec[5])
	render.FogColor(160, 177, 190)
	return true
end

function PLUGIN:SetupWorldFog() return fog(1) end
function PLUGIN:SetupSkyboxFog(scale) return fog(scale) end
function PLUGIN:OnUnload()
	if emitter then emitter:Finish() emitter = nil end
end

function winter.Tooltip(target, tooltip)
	local kind = target.WinterKind
	if not kind then return end
	local row = tooltip:AddRow("wagtailWinter")
	if kind == "snow" then
		row:SetText(target:GetSnowDepth() > 5 and "[E] Расчистить сугроб лопатой" or "Проход расчищен")
	elseif target:GetBroken() then
		row:SetText("[E] Починить инструментами ГПХ")
	elseif kind == "radiator" then
		row:SetText(target:GetHeating() and "Батарея тёплая" or "Батарея холодная")
	else
		row:SetText(target:GetHeating() and "[E] Доложить уголь · можно согреться" or "[E] Загрузить уголь")
	end
	row:SizeToContents()
end

local glow, ember, fireOffset = Color(255, 104, 35, 185), Color(255, 186, 66, 200), Vector(0, 0, 25)
function winter.DrawFire(entity)
	if not entity:GetHeating() or fireGlow:IsError() then return end
	local center = entity:GetPos() + fireOffset
	local pulse = math.sin(RealTime() * 15) * 4
	render.SetMaterial(fireGlow)
	render.DrawSprite(center, 46 + pulse, 64 + pulse, glow)
	render.DrawSprite(center, 22, 38 + pulse, ember)
end
