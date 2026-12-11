local winter = ix.wagtailWinter
local upward = Vector(0, 0, 16384)
local down = Vector(0, 0, 400)
local snow = Material("particle/snow")
local flake = snow:IsError() and "sprites/glow04_noz" or "particle/snow"
local vapor = "project_sdk/weather/vapor"
local rim = Material("project_sdk/weather/frost.png", "smooth")
local colors = {
	["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0
}
local styles = {
	storm = {wind = 195, fall = -64, density = 0.76, tint = Color(172, 190, 204)},
	blizzard = {wind = 275, fall = -29, density = 0.88, tint = Color(190, 205, 215)},
	squall = {wind = 160, fall = -87, density = 0.54, tint = Color(156, 176, 195)},
	ground = {wind = 228, fall = -12, density = 0.55, tint = Color(169, 187, 200)},
	drift = {wind = 86, fall = -40, density = 0.37, tint = Color(157, 181, 200)},
	overcast = {wind = 40, fall = -60, density = 0.76, fogStart = 7200, tint = Color(163, 177, 186)},
	snowfall = {wind = 74, fall = -73, density = 0.70, tint = Color(166, 185, 202)},
	coldWave = {wind = 105, fall = -49, density = 0.50, tint = Color(173, 194, 215)},
	whiteWall = {wind = 310, fall = -22, density = 0.95, tint = Color(201, 214, 224)}
}
local nightColor = Color(73, 91, 122)
local state = {outside = 0, night = 0, distance = 2100, density = 0, r = 170, g = 187, b = 204, cold = 0}
winter.visual = state
local emitter, windSound
local nextCheck, nextSnow, nextBreath, nextSound = 0, 0, 0, 0
local breathAt = {}

local options = {
	optWagtailWeatherDetail = "Зимние эффекты",
	optdWagtailWeatherDetail = "0 — только туман, 1 — снег и пар, 2 — полные эффекты с цветокоррекцией и инеем.",
	optWagtailWind = "Ветер на улице",
	optdWagtailWind = "Ветер стихает в помещении и усиливается в метель."
}
ix.lang.AddTable("russian", options)
ix.lang.AddTable("english", options)
ix.option.Add("wagtailWeatherDetail", ix.type.number, 2, {category = "appearance", min = 0, max = 2, decimals = 0})
ix.option.Add("wagtailWind", ix.type.bool, true, {category = "appearance"})

local function openToWeather(pos, filter)
	local trace = util.TraceLine({start = pos, endpos = pos + upward, filter = filter, mask = MASK_SOLID_BRUSHONLY})
	return not trace.Hit or trace.HitSky
end

local function canPlay(client)
	return IsValid(client) and client:Alive() and client:GetCharacter() and not IsValid(ix.gui.characterMenu)
		and not (ix.cityRegistry and ix.cityRegistry.IsFocused and ix.cityRegistry.IsFocused())
end

local function dayDarkness()
	if not ix.date.current then return 0 end
	local date = ix.date.Get()
	local hour = date:gethours() + date:getminutes() / 60
	return math.max(1 - math.Clamp((hour - 5) / 3, 0, 1), math.Clamp((hour - 17) / 3, 0, 1))
end

local function sample(client, pos)
	local forecast = Schema:GetLocalForecast()
	state.forecast = forecast
	state.style = styles[forecast[10]] or styles.drift
	state.exposed = openToWeather(pos, client)
	state.nightTarget = dayDarkness()
	local scav = ix.plugin.Get("scavhud")
	local med = scav and scav.medical
	local vital = med and med.Own and med.Own()
	state.chilled = vital and med.IsChilled and med.IsChilled(vital)
end

local function updateAtmosphere(blend)
	local style = state.style
	state.night = Lerp(blend, state.night, state.nightTarget)
	state.outside = Lerp(blend, state.outside, state.exposed and 1 or 0)
	state.distance = Lerp(blend, state.distance, state.forecast[6])
	state.density = Lerp(blend, state.density, style.density)
	state.r = Lerp(blend, state.r, Lerp(state.night, style.tint.r, nightColor.r))
	state.g = Lerp(blend, state.g, Lerp(state.night, style.tint.g, nightColor.g))
	state.b = Lerp(blend, state.b, Lerp(state.night, style.tint.b, nightColor.b))
	state.cold = Lerp(blend * 0.6, state.cold, state.chilled and 1 or 0)
end

local function emitSnow(viewer, pos, wind, detail)
	local forecast, style = state.forecast, state.style
	local count = math.ceil(forecast[5] * (detail == 2 and 8 or 4))
	for index = 1, count do
		local near = index % 3 == 0
		local spread = near and 145 or 375
		local origin = pos + Vector(math.Rand(-spread, spread), math.Rand(-spread, spread), math.Rand(14, near and 91 or 252))
		if forecast[8] then
			local ground = util.TraceLine({start = origin, endpos = origin - down, filter = viewer, mask = MASK_SOLID_BRUSHONLY})
			if ground.Hit and ground.HitNormal.z >= 0.65 then
				origin = ground.HitPos + Vector(0, 0, math.Rand(5, 28))
			else
				origin = nil
			end
		end
		if origin then
			local particle = emitter:Add(flake, origin)
			if particle then
				local size = math.Rand(0.65, near and 2.45 or 1.65)
				particle:SetDieTime(math.Rand(0.9, 2.25))
				particle:SetStartAlpha(near and 169 or 132)
				particle:SetEndAlpha(0)
				particle:SetStartSize(size)
				particle:SetEndSize(size * 0.55)
				particle:SetRoll(math.Rand(0, math.pi * 2))
				particle:SetRollDelta(math.Rand(-2, 2))
				particle:SetColor(219, 233, 245)
				particle:SetVelocity(Vector(wind.x, wind.y, style.fall - math.Rand(0, 27)))
				particle:SetGravity(Vector(13, -2, forecast[8] and 5 or -30))
				particle:SetAirResistance(4)
			end
		end
	end
end

local function breathing(pos, direction, wind, own)
	for step = 1, 2 do
		local particle = emitter:Add(vapor, pos + direction * (own and 22 or 7))
		if particle then
			particle:SetStartAlpha(own and 43 or 70)
			particle:SetEndAlpha(0)
			particle:SetColor(210, 224, 238)
			particle:SetDieTime(0.7 + step * 0.16)
			particle:SetStartSize(2)
			particle:SetEndSize(9 + step * 3)
			particle:SetRoll(math.Rand(-1, 1))
			particle:SetVelocity(direction * (24 + step * 11) + wind * 0.055 + Vector(0, 0, 7))
			particle:SetAirResistance(13)
		end
	end
end

local function emitBreath(viewer, pos, wind, now)
	for _, player in player.Iterator() do
		if not player:IsDormant() and player:Alive() and player:GetPos():DistToSqr(pos) <= 460 ^ 2
			and player:WaterLevel() < 2 and player:GetCharacter() and now >= (breathAt[player] or 0) then
			breathAt[player] = now + math.Rand(2.4, 4.5)
			local head = player:EyePos()
			local own = player == viewer and not viewer:ShouldDrawLocalPlayer()
			local outdoors = player == viewer and state.exposed or player ~= viewer and openToWeather(head, player)
			if outdoors or player == viewer and viewer:GetLocalVar("wagtailAmbient", 20) <= 5 then
				breathing(head + Vector(0, 0, own and -11 or -5), player:EyeAngles():Forward(), wind, own)
			end
		end
	end
end

local function updateSound(client, now, active)
	if now < nextSound then return end
	nextSound = now + 0.35
	if active and ix.option.Get("wagtailWind", true) and ix.option.Get("scavhudSounds", true) then
		local volume = (0.10 + state.forecast[5] * 0.19) * (0.10 + state.outside * 0.9)
		if not windSound then
			windSound = CreateSound(client, "ambient/wind/wind_med1.wav")
			if windSound then windSound:PlayEx(0, 99) end
		end
		if windSound then windSound:ChangeVolume(volume, 0.4) end
	elseif windSound then
		windSound:Stop()
		windSound = nil
	end
end

function PLUGIN:Think()
	local now, client = RealTime(), LocalPlayer()
	state.playing = canPlay(client)
	if not state.playing then
		state.outside = 0
		state.cold = 0
		updateSound(client, now, false)
		return
	end
	local pos = client:EyePos()
	if now >= nextCheck or not state.forecast then
		nextCheck = now + 0.22
		sample(client, pos)
	end
	updateAtmosphere(math.min(FrameTime() * 2.8, 1))
	updateSound(client, now, true)
	local detail = ix.option.Get("wagtailWeatherDetail", 2)
	if detail < 1 then return end
	local snowDue, breathDue = state.exposed and state.forecast[4] == "snow" and now >= nextSnow, now >= nextBreath
	if not snowDue and not breathDue then return end
	emitter = emitter or ParticleEmitter(pos, false)
	if not emitter then return end
	emitter:SetPos(pos)
	local gust = state.style.wind * (0.77 + math.sin(CurTime() * 0.72) * 0.22)
	local angle = 0.34 + math.sin(CurTime() / 33) * 0.53
	local wind = Vector(math.cos(angle) * gust, math.sin(angle) * gust, 0)
	if snowDue then
		nextSnow = now + (detail == 2 and 0.09 or 0.16)
		emitSnow(client, pos, wind, detail)
	end
	if breathDue then
		nextBreath = now + 0.25
		emitBreath(client, pos, wind, now)
	end
end

local function fog(scale)
	if not state.playing or state.outside < 0.025 then return end
	render.FogMode(MATERIAL_FOG_LINEAR)
	render.FogStart(Lerp(state.outside, 700, state.style.fogStart or 55) * scale)
	render.FogEnd(Lerp(state.outside, 4700, state.distance) * scale)
	render.FogMaxDensity(state.density * state.outside)
	render.FogColor(state.r, state.g, state.b)
	return true
end
function PLUGIN:SetupWorldFog() return fog(1) end
function PLUGIN:SetupSkyboxFog(scale) return fog(scale) end

function PLUGIN:RenderScreenspaceEffects()
	if not state.playing or ix.option.Get("wagtailWeatherDetail", 2) < 2 then return end
	local outside, night = state.outside, state.night
	colors["$pp_colour_brightness"] = -0.024 * outside - 0.039 * night * outside
	colors["$pp_colour_contrast"] = 1.015 + 0.055 * outside
	colors["$pp_colour_colour"] = 1 - 0.30 * outside - 0.14 * night * outside
	colors["$pp_colour_addb"] = 0.024 * outside
	DrawColorModify(colors)
end

function PLUGIN:HUDPaintBackground()
	if not state.playing or state.cold < 0.035 or ix.option.Get("wagtailWeatherDetail", 2) < 2 or rim:IsError() then return end
	if IsValid(ix.gui.menu) then return end
	surface.SetMaterial(rim)
	surface.SetDrawColor(195, 220, 244, state.cold * 140)
	surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
end

hook.Add("EntityRemoved", "WagtailBreathCache", function(entity) breathAt[entity] = nil end)

function winter.StopWeather()
	hook.Remove("EntityRemoved", "WagtailBreathCache")
	if emitter then emitter:Finish() emitter = nil end
	if windSound then windSound:Stop() windSound = nil end
end
