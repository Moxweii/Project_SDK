local winter, plugin = ix.wagtailWinter, PLUGIN
local entities, jobs, exposure = {}, {}, {}
local stateAt, tickAt, weather = 0, 0, 0
local nextSnow = 0
local loading, unloading = false, false
local up = Vector(0, 0, 16384)

local function openToWeather(pos, filter)
	local trace = util.TraceLine({start = pos, endpos = pos + up, filter = filter, mask = MASK_SOLID_BRUSHONLY})
	return trace.HitSky == true or not trace.Hit
end

local function saveSoon()
	if not loading and not unloading then timer.Create("wagtailWinterSave", 0.7, 1, function() plugin:SaveData() end) end
end

function winter.Track(entity)
	entities[entity] = entity.WinterKind
	entity:CallOnRemove("wagtailWinter", function(target)
		entities[target] = nil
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
	local _, role = ix.staffRoster.GetAssignment(char)
	return role and role.department == "gph"
end

function winter.Use(entity, client)
	local inv = IsValid(client) and client:IsPlayer() and inventory(client)
	if not inv or not reachable(client, entity) then return end
	if entity.WinterKind == "radiator" then
		client:Notify(entity:GetHeating() and "Батарея тёплая." or "Батарея холодная. Нужен работающий котёл поблизости.")
	elseif entity.WinterKind == "boiler" then
		if not worker(client) then client:Notify("Котёл обслуживает ГПХ.") return end
		local fuel = inv:HasItem("wagtail_coal")
		if not fuel then client:Notify("Нужен мешок угля.") return end
		if (entity.fuelUntil or 0) > CurTime() + winter.fuelTime then client:Notify("Топка уже заполнена.") return end
		fuel:Remove()
		entity.fuelUntil = math.max(CurTime(), entity.fuelUntil or 0) + winter.fuelTime
		entity:SetHeating(true)
		exposure = {}
		client:Notify("Топка загружена. Батареи рядом получают тепло.")
		saveSoon()
	elseif entity:GetSnowDepth() > 5 and not busy(client) and not entity.winterCleaner then
		local shovel = inv:HasItem("wagtail_shovel")
		if not shovel then client:Notify("Для уборки нужна лопата.") return end
		local time = 2.5 + entity:GetSnowDepth() / 30
		entity.winterCleaner = client
		jobs[client] = {character = client:GetCharacter(), pile = entity, shovel = shovel, finish = CurTime() + time}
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
			or inv:GetItems()[job.shovel.id] ~= job.shovel then
			stop(client)
		elseif now >= job.finish then
			job.pile:SetSnowDepth(0)
			job.pile:SetNotSolid(true)
			job.pile:EmitSound("physics/dirt/dirt_impact_hard1.wav", 49)
			stop(client)
			client:Notify("Проход расчищен. Следующая метель снова принесёт снег.")
			saveSoon()
		end
	end
end

local function updateHeat(now)
	local active = {}
	for entity, kind in pairs(entities) do
		if kind == "boiler" then
			local hot = (entity.fuelUntil or 0) > now
			entity:SetHeating(hot)
			if hot then active[#active + 1] = entity end
		end
	end
	for entity, kind in pairs(entities) do
		if kind == "radiator" then
			local hot = false
			for _, boiler in ipairs(active) do
				if entity:GetPos():DistToSqr(boiler:GetPos()) <= winter.pipeRange ^ 2 then hot = true break end
			end
			entity:SetHeating(hot)
		end
	end
end

function PLUGIN:Think()
	local now = CurTime()
	if now >= tickAt then
		tickAt = now + 0.25
		updateJobs(now)
	end
	if now < stateAt then return end
	stateAt = now + 3
	if #Schema.wagtailWinter > 0 then
		-- Метель меняется каждые шесть реальных минут; карты видят одинаковый прогноз.
		local index = (math.floor(os.time() / 360) % #Schema.wagtailWinter) + 1
		if index ~= weather then weather = index SetGlobalInt("wagtailWinterForecast", weather) end
	end
	updateHeat(now)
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
	local now, pos = CurTime(), client:EyePos()
	local cached = exposure[client]
	if cached and now < cached.next and pos:DistToSqr(cached.pos) < 70 ^ 2 then return cached.ambient, cached.fall end
	local weatherData = Schema:GetLocalForecast()
	local outside = openToWeather(pos, client)
	local ambient = outside and weatherData[2] or math.max(3, 10 + weatherData[2] * 0.19)
	local warmth = 0
	for entity, kind in pairs(entities) do
		if kind ~= "snow" and entity:GetHeating() then
			local radius = kind == "boiler" and 260 or 205
			local point = entity:WorldSpaceCenter()
			if point:DistToSqr(pos) < radius ^ 2 then
				local trace = util.TraceLine({start = pos, endpos = point, filter = {client, entity}, mask = MASK_SOLID_BRUSHONLY})
				if not trace.Hit then warmth = math.max(warmth, 31 * (1 - math.sqrt(point:DistToSqr(pos)) / radius)) end
			end
		end
	end
	ambient = math.min(28, ambient + warmth)
	local fall = outside and weatherData[5] or false
	exposure[client] = {next = now + 2, pos = pos, ambient = ambient, fall = fall}
	client:SetLocalVar("wagtailAmbient", math.Round(ambient))
	return ambient, fall
end

local function place(class, pos, angles, depth, fuel)
	local entity = ents.Create(class)
	if not IsValid(entity) then return end
	entity:SetPos(pos)
	entity:SetAngles(angles)
	entity.winterSavedDepth = depth
	entity.fuelUntil = fuel and CurTime() + math.Clamp(fuel, 0, winter.fuelTime * 2)
	entity:Spawn()
end

function PLUGIN:LoadData()
	loading = true
	for _, entry in ipairs(self:GetData({})) do
		for _, definition in ipairs(winter.definitions) do
			if entry.class == definition.class then place(entry.class, entry.pos, entry.angles, entry.depth, entry.fuel) break end
		end
	end
	loading = false
end

function PLUGIN:PostLoadData()
	if game.GetMap() ~= "rp_nizhnelesograviysk" then return end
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
					place("wagtail_snowdrift", trace.HitPos, Angle(0, i * 27, 0), 35 + (i * 3), nil)
					if #positions >= 14 then return end
				end
			end
		end
	end
end

function PLUGIN:SaveData()
	local data = {}
	for entity, kind in pairs(entities) do
		if IsValid(entity) then
			data[#data + 1] = {class = entity:GetClass(), pos = entity:GetPos(), angles = entity:GetAngles(),
				depth = kind == "snow" and entity:GetSnowDepth() or nil,
				fuel = kind == "boiler" and math.max(0, (entity.fuelUntil or 0) - CurTime()) or nil}
		end
	end
	self:SetData(data)
end

function PLUGIN:OnUnload()
	unloading = true
	timer.Remove("wagtailWinterSave")
	for client in pairs(jobs) do stop(client) end
	for entity in pairs(entities) do if IsValid(entity) then entity:Remove() end end
end
