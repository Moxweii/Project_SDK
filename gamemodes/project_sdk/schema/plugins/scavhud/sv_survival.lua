local med = PLUGIN.medical

local thermal = med.thermal
local upward = Vector(0, 0, 16384)
local forecast, forecastAt
local function exposure(client, character, state, now)
	local ambient, precipitation, conditions = hook.Run("ScavHUDGetExposure", client, character)
	if isnumber(ambient) then
		local outdoors = ambient < thermal.neutral or precipitation and precipitation ~= 0
		return math.Clamp(ambient, -40, 50), precipitation, conditions or {outdoors = outdoors,
			shelter = outdoors and thermal.shelter.wind or thermal.shelter.inside, rain = precipitation == true}
	end
	if now >= (state.nextShelterCheck or 0) then
		state.nextShelterCheck = now + 3
		local origin = client:EyePos()
		local trace = util.TraceLine({start = origin, endpos = origin + upward, filter = client, mask = MASK_SOLID_BRUSHONLY})
		state.outdoors = not trace.Hit or trace.HitSky == true
	end
	if not forecastAt or now >= forecastAt then
		forecast = Schema and Schema.GetLocalForecast and Schema:GetLocalForecast()
		forecastAt = now + 3
	end
	local outdoors = state.outdoors
	return tonumber(ambient) or (outdoors and forecast and forecast[2] or 19),
		precipitation or (outdoors and forecast and forecast[4] == "rain"),
		{outdoors = outdoors, weather = outdoors and forecast and thermal.weather[forecast[9]],
			shelter = outdoors and thermal.shelter.wind or thermal.shelter.inside,
			rain = outdoors and forecast and forecast[4] == "rain"}
end

local function assignment(character)
	local roster = ix.staffRoster
	if not roster then return end
	local _, role = roster.GetAssignment(character)
	return role and role.department
end

function med.ToggleWinterWear(item, def)
	local client = item.player
	if not IsValid(client) or not client:Alive() or client:IsRestricted() then return end
	local char = client:GetCharacter()
	if not char or med.Get(char).conscious <= 0 then return end
	local inv = char and char:GetInventory()
	if not inv or inv:GetItems()[item.id] ~= item or IsValid(item.entity) then return end
	if def.slot == "tail" and med.CharacterRace(char).id ~= "tailed" then return end
	local worn = char:GetData(thermal.wearKey, {})
	local takingOff = worn[def.slot] == item.id
	if hook.Run(takingOff and "CanPlayerUnequipItem" or "CanPlayerEquipItem", client, item) == false then return end
	worn[def.slot] = not takingOff and item.id or nil
	char:SetData(thermal.wearKey, worn)
	char:Save()
end

function PLUGIN:InventoryItemRemoved(inventory, item)
	if not item or not thermal.wear[item.uniqueID] then return end
	local owner = inventory:GetOwner()
	local char = IsValid(owner) and owner:GetCharacter()
	if not char then return end
	local worn, slot = char:GetData(thermal.wearKey, {}), thermal.wear[item.uniqueID].slot
	if worn[slot] == item.id then
		worn[slot] = nil
		char:SetData(thermal.wearKey, worn)
		char:Save()
	end
end

local function clothing(character, state)
	local now = CurTime()
	local ids = character:GetData(thermal.wearKey, {})
	if now < (state.wearCheck or 0) and ids.body == state.winterBodyID and ids.tail == state.winterTailID then
		return state.winterBody, state.winterTail, state.winterInsulation
	end
	state.wearCheck, state.winterBodyID, state.winterTailID = now + 2, ids.body, ids.tail
	local inv = character:GetInventory()
	local items = inv and inv:GetItems() or {}
	local body, tail = items[ids.body], items[ids.tail]
	state.winterBody = body and thermal.wear[body.uniqueID]
	state.winterTail = tail and thermal.wear[tail.uniqueID]
	local durability = body and body:GetData("wagtailDurability", 100) or 100
	state.winterInsulation = durability >= 20 and 1 or durability > 0 and 0.5 or 0
	if tail and tail:GetData("wagtailDurability", 100) <= 0 then state.winterTail = nil end
	return state.winterBody, state.winterTail, state.winterInsulation
end

local frostParts = {"head", "tail"}
local humanFrostParts = {"l_arm", "r_arm"}
local function frostbite(client, health, env)
	local tailed = health.race == "tailed"
	if (not tailed and not env.frostMultiplier) or not env.outdoors or env.heated or env.weather ~= thermal.weather.storm
		or health.survival.cold < thermal.frostStart then return end
	for _, id in ipairs(tailed and frostParts or humanFrostParts) do
		local part = health.parts[id]
		local chance = thermal.frostChance * (env.frostMultiplier or 1) * (id == "tail" and env.covered and thermal.coveredFrost or 1)
		if part and not part.frost and math.random() < chance then
			med.Hurt(health, id, thermal.frostInjury, "frost")
			client:NotifyLocalized("scavColdFrost")
		end
	end
end

local function alertMedical(client, character)
	local position = client:GetPos()
	local x, y = math.floor(position.x / 256), math.floor(position.y / 256)
	local sent = false
	for _, medic in player.Iterator() do
		local char = medic:GetCharacter()
		if char and assignment(char) == "nkz" then
			medic:NotifyLocalized("scavColdCall", character:GetName(), x, y)
			sent = true
		end
	end
	client:NotifyLocalized(sent and "scavColdPenal" or "scavColdCallOffline")
	return sent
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
	local ambient, precipitation, conditions = exposure(client, character, state, now)
	local body, tail, insulation = clothing(character, state)
	conditions.clothes = body and (1 - (1 - body.cold) * insulation)
	conditions.clothesHeat = body and body.heat
	conditions.penal, conditions.covered = body and body.penal, tail and tail.slot == "tail"
	conditions.forest = health.race == "tailed" and thermal.forestDepartments[assignment(character)] == true
	local traits = ix.wagtailTraits
	conditions.resilience = traits and 1 - 0.06 * traits.Offset(character, "toughness") or 1
	local date = ix.date and ix.date.current and ix.date.Get()
	local hour = date and date.gethours and date:gethours()
	conditions.night = hour and (hour >= thermal.nightFrom or hour < thermal.nightUntil)
	med.StepSurvival(health, 1, activity, ambient, client:WaterLevel() >= 2, precipitation, conditions)
	frostbite(client, health, conditions)

	local cold = health.survival.cold
	if cold >= thermal.tremble and now >= (state.nextColdNotice or 0) then
		state.nextColdNotice = now + thermal.weakNotifyDelay
		client:NotifyLocalized("scavColdHands")
	end
	if cold >= thermal.tremble and now >= (state.nextShiver or 0) then
		state.nextShiver = now + thermal.punchPeriod
		local swing = thermal.punch * math.min(2, cold / thermal.tremble)
		client:ViewPunch(Angle(math.Rand(-swing, swing), math.Rand(-swing, swing), 0))
	end
	if conditions.penal and cold >= thermal.severe then
		if not state.calledMedical and now >= (state.nextColdCall or 0) then
			state.calledMedical = alertMedical(client, character)
			state.nextColdCall = now + thermal.callRetry
		end
	elseif not conditions.penal or cold < thermal.weak then
		state.calledMedical, state.nextColdCall = nil, nil
	end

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
