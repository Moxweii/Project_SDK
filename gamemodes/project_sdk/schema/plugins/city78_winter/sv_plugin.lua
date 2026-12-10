local winter, plugin = ix.wagtailWinter, PLUGIN
local entities, jobs, exposure = {}, {}, {}
local stateAt, tickAt, weather = 0, 0, 0
local nextSnow, heatAt = 0, nil
local loading, unloading = false, false
local up = Vector(0, 0, 16384)
local kotunFixtures = {
	kotun_winter_boiler = "wagtail_boiler",
	kotun_winter_radiator_04e = "wagtail_radiator",
	kotun_winter_radiator_17 = "wagtail_radiator",
	kotun_winter_m07 = "wagtail_snowdrift"
}
local kotunSaved = {}

local function openToWeather(pos, filter)
	local trace = util.TraceLine({start = pos, endpos = pos + up, filter = filter, mask = MASK_SOLID_BRUSHONLY})
	return trace.HitSky == true or not trace.Hit
end
winter.OpenToWeather = openToWeather

local function saveSoon()
	if not loading and not unloading then timer.Create("wagtailWinterSave", 0.7, 1, function() plugin:SaveData() end) end
end

function winter.Track(entity)
	entities[entity] = entity.WinterKind
	entity:CallOnRemove("wagtailWinter", function(target)
		entities[target] = nil
		exposure = {}
		saveSoon()
	end)
	saveSoon()
end

local function inventory(client)
	local char = IsValid(client) and client:Alive() and not client:IsRestricted() and client:GetCharacter()
	return char and char:GetInventory()
end

local function reachable(client, entity)
	if not IsValid(entity) or client:GetPos():DistToSqr(entity:GetPos()) > winter.range ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == entity
end

local function busy(client)
	local medical = ix.plugin.Get("scavhud")
	local med = medical and medical.medical
	return jobs[client] or med and (med.HasTreatment(client) or med.ExtractionBusy(client) or med.Scanning(client))
end

local function worker(client)
	if client:IsAdmin() then return true end
	local char = client:GetCharacter()
	if not ix.staffRoster then return false end
	local _, role = ix.staffRoster.GetAssignment(char)
	return role and role.department == "gph"
end

function winter.Use(entity, client)
	local kind = entity.WinterKind
	if kind == "lamp" then return end
	local inv = IsValid(client) and client:IsPlayer() and inventory(client)
	if not inv or not reachable(client, entity) then return end
	if kind ~= "snow" and entity:GetBroken() then
		if not worker(client) then client:Notify("Оборудование сломано. Вызовите механика ГПХ.") return end
		local tools = inv:HasItem("wagtail_heating_tools")
		if not tools then client:Notify("Нужен набор инструментов отопления.") return end
		if busy(client) or entity.winterCleaner then return end
		entity.winterCleaner = client
		jobs[client] = {character = client:GetCharacter(), pile = entity, tool = tools,
			repair = true, finish = CurTime() + winter.repairTime}
		client:SetAction("Ремонтирую отопление…", winter.repairTime)
	elseif kind == "radiator" then
		client:Notify(entity:GetHeating() and "Батарея тёплая." or "Батарея холодная. Нужен работающий котёл поблизости.")
	elseif kind ~= "snow" then
		if kind == "boiler" and not worker(client) then client:Notify("Котёл обслуживает ГПХ.") return end
		local fuel = inv:HasItem("wagtail_coal")
		if not fuel then client:Notify("Нужен мешок угля.") return end
		local duration = winter.heater[kind].fuel or winter.fuelTime
		if (entity.fuelUntil or 0) > CurTime() + duration then client:Notify("Топка уже заполнена.") return end
		fuel:Remove()
		if (entity.fuelUntil or 0) <= CurTime() then entity.wagtailFuelAt = CurTime() end
		entity.fuelUntil = math.max(CurTime(), entity.fuelUntil or 0) + duration
		entity:SetHeating(true)
		exposure = {}
		client:Notify(kind == "boiler" and "Топка загружена. Батареи рядом получают тепло." or "Уголь разгорелся. Здесь можно согреться.")
		saveSoon()
	elseif entity:GetSnowDepth() > 5 and not busy(client) and not entity.winterCleaner then
		local shovel = inv:HasItem("wagtail_shovel")
		if not shovel then client:Notify("Для уборки нужна лопата.") return end
		if shovel.GetData and shovel:GetData("wagtailDurability", 100) <= 0 then client:Notify("Лопата сломана. Почините её на верстаке.") return end
		local time = 2.5 + entity:GetSnowDepth() / 30
		entity.winterCleaner = client
		jobs[client] = {character = client:GetCharacter(), pile = entity, tool = shovel, finish = CurTime() + time}
		client:SetAction("Расчищаю сугроб…", time)
	end
end

function winter.IsBusy(client) return jobs[client] ~= nil end

local function stop(client)
	local job = jobs[client]
	if not job then return end
	jobs[client] = nil
	if IsValid(job.pile) then job.pile.winterCleaner = nil end
	if IsValid(client) then client:SetAction() end
end

function PLUGIN:PostEntityTakeDamage(entity, _, applied)
	if applied and jobs[entity] then stop(entity) end
end

function PLUGIN:PlayerDisconnected(client)
	stop(client)
	exposure[client] = nil
end

local function updateJobs(now)
	for client, job in pairs(jobs) do
		local inv = inventory(client)
		if not inv or client:GetCharacter() ~= job.character or not reachable(client, job.pile)
			or inv:GetItems()[job.tool.id] ~= job.tool or job.repair and not worker(client) then
			stop(client)
		elseif now >= job.finish then
			if job.repair then
				job.pile.winterWear = 0
				job.pile:SetBroken(false)
				client:Notify("Отопление отремонтировано.")
				exposure = {}
				local city = ix.wagtailCity
				if job.pile.wagtailHeatGroup and city and city.Journal then
					city.Journal("Отопление", "Отремонтирован узел «Котунь»", city.District(job.pile:GetPos()))
				end
			else
				job.pile:SetSnowDepth(0)
				job.pile:SetNotSolid(true)
				job.pile:EmitSound("physics/dirt/dirt_impact_hard1.wav", 49)
				client:Notify("Проход расчищен. Следующая метель снова принесёт снег.")
				if hook then hook.Run("WagtailCitySnowCleared", client, job.pile, job.tool) end
			end
			stop(client)
			saveSoon()
		end
	end
end

local function setHeat(entity, hot, dt, heater)
	if hot and heater.wearSeconds and entity:GetHeating() then
		entity.winterWear = math.min(1, (entity.winterWear or 0) + dt / heater.wearSeconds)
		if entity.winterWear >= 1 then
			entity:SetBroken(true)
			hot = false
			saveSoon()
		end
	end
	if entity:GetHeating() ~= hot then
		entity:SetHeating(hot)
		exposure = {}
	end
	return hot
end

local function updateHeat(now)
	local dt = math.min(10, now - (heatAt or now))
	heatAt = now
	local active = {}
	local cold = Schema:IsColdWave() and Schema.wagtailColdWave
	for entity, kind in pairs(entities) do
		if kind ~= "radiator" and winter.heater[kind] then
			local running = not entity:GetBroken()
			local elapsed = math.min(dt, math.max(0, now - (entity.wagtailFuelAt or now - dt)))
			if cold and running and entity.fuelUntil and entity.fuelUntil > now - elapsed then
				entity.fuelUntil = math.max(now, entity.fuelUntil - elapsed * (cold.fuel - 1))
			end
			local hot = running and (entity.fuelUntil or 0) > now
			local wear = cold and kind == "boiler" and cold.boilerWear or 1
			if setHeat(entity, hot, elapsed * wear, winter.heater[kind]) and kind == "boiler" then active[#active + 1] = entity end
		end
	end
	for entity, kind in pairs(entities) do
		if kind == "radiator" then
			local hot = false
			if not entity:GetBroken() then
				for _, boiler in ipairs(active) do
					local group = entity.wagtailHeatGroup
					if (group and group == boiler.wagtailHeatGroup)
						or (not group and entity:GetPos():DistToSqr(boiler:GetPos()) <= winter.pipeRange ^ 2) then
						hot = true
						break
					end
				end
			end
			setHeat(entity, hot, dt, winter.heater[kind])
		end
	end
end

local function updateLamps()
	local city = ix.wagtailCity
	for entity, kind in pairs(entities) do
		if kind == "lamp" then
			local power = 1
			if city and city.state then
				local state = city.state
				local district = city.District(entity:GetPos())
				local blackout = state.event and state.event.id == "blackout"
				power = not blackout and state.districtPower[district] and math.Round(state.infrastructure.power / 5) / 20 or 0
			end
			if math.abs(entity:GetLampPower() - power) > 0.01 then entity:SetLampPower(power) end
		end
	end
end

function winter.SnowDistricts()
	local result = {}
	local city = ix.wagtailCity
	for entity, kind in pairs(entities) do
		if kind == "snow" and entity:GetSnowDepth() > 5 then result[city.District(entity:GetPos())] = true end
	end
	return result
end

function PLUGIN:Think()
	local now = CurTime()
	if now >= tickAt then
		tickAt = now + 0.25
		updateJobs(now)
	end
	if now < stateAt then return end
	stateAt = now + 3
	if #Schema:GetWinterWeatherProfiles() > 0 then
		-- Сервер задаёт фазу прогноза для всех клиентов.
		local index = Schema:GetWinterWeatherIndex(os.time())
		if index ~= weather then weather = index SetGlobalInt("wagtailWinterForecast", weather) end
	end
	updateHeat(now)
	updateLamps()
	if now >= nextSnow then
		nextSnow = now + 8
		for entity, kind in pairs(entities) do
			if kind == "snow" and openToWeather(entity:GetPos() + Vector(0, 0, 20), entity) then
				entity:SetSnowDepth(math.min(100, entity:GetSnowDepth() + Schema:GetLocalForecast()[7] * 2.5))
				entity:SetNotSolid(entity:GetSnowDepth() <= 5)
			end
		end
	end
end

function PLUGIN:ScavHUDGetExposure(client, character)
	if not IsValid(client) or not character then return end
	local med = ix.plugin.Get("scavhud")
	local thermal = med and med.medical.thermal
	local now, pos = CurTime(), client:EyePos()
	local cached = exposure[client]
	if cached and now < cached.next and pos:DistToSqr(cached.pos) < 70 ^ 2 then
		return cached.ambient, cached.fall, cached.conditions
	end
	local weatherData = Schema:GetLocalForecast()
	local outside = openToWeather(pos, client)
	local base = outside and weatherData[2] or math.max(3, winter.shelterBase + weatherData[2] * winter.shelterLeak)
	local ambient, heated = base, false
	for entity, kind in pairs(entities) do
		local heater = winter.heater[kind]
		if heater and entity:GetHeating() and (entity.fuelUntil == nil or entity.fuelUntil > now) then
			local point = entity:WorldSpaceCenter()
			local distance = point:DistToSqr(pos)
			if distance < heater.range ^ 2 then
				local trace = util.TraceLine({start = pos, endpos = point, filter = {client, entity}, mask = MASK_SOLID_BRUSHONLY})
				if not trace.Hit then
					local strength = 1 - math.sqrt(distance) / heater.range
					ambient = math.max(ambient, base + (heater.peak - base) * strength)
					if strength >= winter.warmZone then heated = true end
				end
			end
		end
	end
	local fall = outside and weatherData[5] or false
	local conditions = thermal and {outdoors = outside, heated = heated, rain = outside and weatherData[4] == "rain",
		frostMultiplier = Schema:IsColdWave() and Schema.wagtailColdWave.frost or nil,
		weather = thermal.weather[weatherData[9] or "clear"],
		shelter = heated and thermal.shelter.heated or (not outside and thermal.shelter.inside
			or weatherData[4] == "snow" and thermal.shelter.wind or thermal.shelter.outside)}
	exposure[client] = {next = now + 2, pos = pos, ambient = ambient, fall = fall, conditions = conditions}
	client:SetLocalVar("wagtailAmbient", math.Round(ambient))
	return ambient, fall, conditions
end

local function place(entry, mapFixture)
	local entity = ents.Create(entry.class)
	if not IsValid(entity) then return end
	entity:SetPos(entry.pos)
	entity:SetAngles(entry.angles)
	entity.wagtailMapFixture = mapFixture
	entity.wagtailWinterTemporary = entry.temporary
	entity.wagtailWinterAnchor = entry.anchor
	if entry.anchor and (entry.class == "wagtail_boiler" or entry.class == "wagtail_radiator") then
		entity.wagtailHeatGroup = "kotun"
	end
	entity.winterSavedDepth, entity.winterWear = entry.depth, math.Clamp(tonumber(entry.wear) or 0, 0, 1)
	entity.fuelUntil = entry.fuel and CurTime() + math.Clamp(entry.fuel, 0, winter.fuelTime * 2)
	entity:Spawn()
end

function PLUGIN:LoadData()
	loading = true
	kotunSaved = {}
	for _, entry in ipairs(self:GetData({})) do
		for _, definition in ipairs(winter.definitions) do
			if entry.class == definition.class then
				if not entry.anchor then
					place(entry)
				elseif kotunFixtures[entry.anchor] == entry.class then
					kotunSaved[entry.anchor] = entry
				end
				break
			end
		end
	end
	loading = false
end

function PLUGIN:PostLoadData()
	if game.GetMap() == "rp_komsomolsk_kotun" then
		local placed = {}
		for entity in pairs(entities) do
			if entity.wagtailWinterAnchor then placed[entity.wagtailWinterAnchor] = true end
		end
		for name, class in pairs(kotunFixtures) do
			local anchor = not placed[name] and ents.FindByName(name)[1]
			if IsValid(anchor) then
				local saved = kotunSaved[name] or {}
				place({anchor = name, class = class, pos = anchor:GetPos(), angles = anchor:GetAngles(),
					depth = saved.depth, fuel = saved.fuel, wear = saved.wear})
			end
		end
		if not self.wagtailMapLampsPlaced then
			for i = 1, 6 do
				local anchor = ents.FindByName("kotun_winter_lamp_" .. i)[1]
				if IsValid(anchor) then
					place({class = "wagtail_streetlamp", pos = anchor:GetPos(), angles = anchor:GetAngles(), temporary = true})
				end
			end
			self.wagtailMapLampsPlaced = true
		end
		return
	end
	if game.GetMap() ~= "rp_nizhnelesograviysk" then return end
	if not self.wagtailMapLampsPlaced then
		self.wagtailMapLampsPlaced = true
		for _, point in ipairs(winter.mapLamps) do
			place({class = "wagtail_streetlamp", pos = Vector(point[1], point[2], 0), angles = angle_zero}, true)
		end
	end
	for _, kind in pairs(entities) do if kind == "snow" then return end end
	local positions = {}
	for _, spawn in ipairs(ents.FindByClass("info_player_start")) do
		for i = 1, 8 do
			local theta = i * math.pi / 4
			local start = spawn:GetPos() + Vector(math.cos(theta) * 295, math.sin(theta) * 295, 64)
			local trace = util.TraceLine({start = start, endpos = start - Vector(0, 0, 220), mask = MASK_SOLID_BRUSHONLY})
			if trace.HitWorld and trace.HitNormal.z > 0.8 and openToWeather(trace.HitPos + Vector(0, 0, 25)) then
				local duplicate = false
				for _, old in ipairs(positions) do if old:DistToSqr(trace.HitPos) < 150 ^ 2 then duplicate = true break end end
				if not duplicate then
					positions[#positions + 1] = trace.HitPos
					place({class = "wagtail_snowdrift", pos = trace.HitPos, angles = Angle(0, i * 27, 0), depth = 35 + i * 3})
					if #positions >= 14 then return end
				end
			end
		end
	end
end

function PLUGIN:SaveData()
	local data = {}
	for entity, kind in pairs(entities) do
		if IsValid(entity) and not entity.wagtailMapFixture and not entity.wagtailWinterTemporary then
			local record = {class = entity:GetClass(), pos = entity:GetPos(), angles = entity:GetAngles(),
				anchor = entity.wagtailWinterAnchor,
				depth = kind == "snow" and entity:GetSnowDepth() or nil,
				fuel = entity.fuelUntil and math.max(0, entity.fuelUntil - CurTime()) or nil, wear = entity.winterWear}
			if record.anchor then kotunSaved[record.anchor] = record else data[#data + 1] = record end
		end
	end
	for _, record in pairs(kotunSaved) do data[#data + 1] = record end
	self:SetData(data)
end

function PLUGIN:OnUnload()
	unloading = true
	if winter.StopTracks then winter.StopTracks() end
	self.wagtailMapLampsPlaced = nil
	timer.Remove("wagtailWinterSave")
	for client in pairs(jobs) do stop(client) end
	for entity in pairs(entities) do if IsValid(entity) then entity:Remove() end end
end
