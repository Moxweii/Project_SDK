local med = PLUGIN.medical

local upward = Vector(0, 0, 16384)
local forecast, forecastAt
local function exposure(client, character, state, now)
	local ambient, raining = hook.Run("ScavHUDGetExposure", client, character)
	if isnumber(ambient) then return math.Clamp(ambient, -40, 50), isnumber(raining) and math.Clamp(raining, 0, 1) or raining == true end
	if now >= (state.nextShelterCheck or 0) then
		state.nextShelterCheck = now + 3
		local origin = client:EyePos()
		local trace = util.TraceLine({start = origin, endpos = origin + upward, filter = client, mask = MASK_SOLID_BRUSHONLY})
		state.outdoors = not trace.Hit or trace.HitSky == true
	end
	if not state.outdoors then return 19, false end
	if Schema and Schema.GetLocalForecast and ix.date and ix.date.current then
		if not forecastAt or now >= forecastAt then
			forecast, forecastAt = Schema:GetLocalForecast(), now + 3
		end
		return forecast[2], forecast[4] == "rain"
	end
	return 9, false
end

function med.TickSurvival(client, state, health, now)
	local activity = 0
	if client:Alive() and not client:InVehicle() and client:GetMoveType() == MOVETYPE_WALK then
		if client:WaterLevel() >= 2 then
			activity = client:GetVelocity():Length2D() > 35 and 0.55 or 0.15
		elseif client:OnGround() then
			local speed = client:GetVelocity():Length2D()
			activity = math.Clamp((speed - 50) / math.max(100, client:GetRunSpeed() - 50), 0, 1)
		end
	end
	local character = client:GetCharacter()
	local ambient, raining = exposure(client, character, state, now)
	med.StepSurvival(health, 1, activity, ambient, client:WaterLevel() >= 2, raining)

	local mask = med.SurvivalConditionMask(health)
	local prior = state.conditionMask or 0
	if bit.band(mask, prior) ~= mask and med.RecordTerminalEvent then med.RecordTerminalEvent(character, "illness") end
	state.conditionMask = mask

	if health.survival.respiratory >= 22 and now >= (state.nextCough or 0) then
		state.nextCough = now + math.Rand(28, 44)
		client:NotifyLocalized("scavSurvivalCough")
	end
end

function PLUGIN:OnCharacterCreated(_, character)
	local inventory = character:GetInventory()
	if not inventory then return end
	local ration = med.CharacterRace(character).id == "tailed" and "scav_ration_forest" or "scav_ration_city"
	inventory:Add(ration)
	inventory:Add("scav_water")
end
