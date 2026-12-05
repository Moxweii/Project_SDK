local winter = ix.wagtailWinter
local rules = winter.tracks
local cells, views, steps = {}, {}, {}
local cellCount, serial, markEpoch = 0, 0, 0
local timerName = "WagtailTrackVisibility"
local down = Vector(0, 0, 26)
local lift = Vector(0, 0, 8)
local head = Vector(0, 0, 27)
local directions = {"север", "северо-восток", "восток", "юго-восток", "юг", "юго-запад", "запад", "северо-запад"}

util.AddNetworkString(rules.channel)

local function cellIndex(value) return math.floor(value / rules.cellSize) end
local function cellKey(x, y) return x .. "/" .. y end

local function forNearby(pos, range, fn)
	for x = cellIndex(pos.x - range), cellIndex(pos.x + range) do
		for y = cellIndex(pos.y - range), cellIndex(pos.y + range) do
			local cell = cells[cellKey(x, y)]
			if cell then fn(cell.rows) end
		end
	end
end

local function evict()
	local key, oldest
	for id, cell in pairs(cells) do
		if not oldest or cell.touched < oldest then key, oldest = id, cell.touched end
	end
	cells[key] = nil
	cellCount = cellCount - 1
end

local function shortLife()
	local forecast = Schema:GetLocalForecast()
	return forecast[5] >= 0.65
end

local function snowSurface(trace)
	local material = trace.MatType
	if material == MAT_SNOW or material == MAT_GRASS or material == MAT_DIRT then return true end
	return material == MAT_CONCRETE and game.GetMap() == "rp_nizhnelesograviysk"
end

function PLUGIN:PlayerFootstep(client, position, foot)
	if not client:Alive() or client:GetMoveType() ~= MOVETYPE_WALK or client:WaterLevel() > 0 then return end
	local char = client:GetCharacter()
	if not char then return end
	local velocity = client:GetVelocity()
	if velocity:Length2D() < 24 then return end
	local now = CurTime()
	local old = steps[client]
	if old and old.char == char and (now < old.next or position:DistToSqr(old.pos) < 11 ^ 2) then return end

	local yaw = velocity:Angle().y
	local side = Angle(0, yaw, 0):Right() * (foot == 0 and -3.2 or 3.2)
	local step = position + side
	local trace = util.TraceLine({start = step + lift, endpos = step - down, filter = client, mask = MASK_SOLID_BRUSHONLY})
	if not trace.HitWorld or trace.HitNormal.z < 0.62 or not snowSurface(trace) then return end
	if not winter.OpenToWeather(trace.HitPos + head, client) then return end
	steps[client] = {next = now + 0.21, char = char, pos = position}

	local key = cellKey(cellIndex(step.x), cellIndex(step.y))
	local cell = cells[key]
	if not cell then
		if cellCount >= rules.cellLimit then evict() end
		cell = {rows = {}}
		cells[key], cellCount = cell, cellCount + 1
	end
	local life = shortLife() and rules.stormLife or rules.life
	local tailed = char.GetProjectSDKSpecies and char:GetProjectSDKSpecies() == "tailed"
	serial = serial + 1
	cell.touched = now
	cell.rows[#cell.rows + 1] = {
		id = serial, at = now, untilTime = now + life, owner = char:GetID(), tail = tailed and foot == 0,
		position = trace.HitPos, normal = trace.HitNormal, heading = math.floor((yaw % 360) * 512 / 360)
	}
	if #cell.rows > rules.cellMarks then table.remove(cell.rows, 1) end
end

local function cull(now, enteredStorm)
	for key, cell in pairs(cells) do
		local rows = cell.rows
		for index = #rows, 1, -1 do
			local mark = rows[index]
			if enteredStorm then mark.untilTime = math.min(mark.untilTime, now + rules.stormLife) end
			if mark.untilTime <= now then table.remove(rows, index) end
		end
		if #rows == 0 then
			cells[key], cellCount = nil, cellCount - 1
		end
	end
end

local function nearest(client)
	local list, at = {}, client:GetPos()
	forNearby(at, rules.range, function(rows)
		for _, row in ipairs(rows) do
			local distance = at:DistToSqr(row.position)
			if distance < rules.range ^ 2 and math.abs(at.z - row.position.z) < 110 then
				list[#list + 1] = {mark = row, distance = distance}
			end
		end
	end)
	table.sort(list, function(a, b)
		if a.distance ~= b.distance then return a.distance < b.distance end
		return a.mark.id > b.mark.id
	end)
	for i = #list, rules.visible + 1, -1 do list[i] = nil end
	return list
end

local function sync(client, list)
	local ids = {}
	for index, candidate in ipairs(list) do ids[index] = candidate.mark.id end
	if #list > 0 then table.sort(ids) ids[#ids + 1] = markEpoch end
	local signature = table.concat(ids, ",")
	if (views[client] or "") == signature then return end
	views[client] = signature ~= "" and signature or nil
	net.Start(rules.channel)
	net.WriteUInt(#list, 6)
	for _, candidate in ipairs(list) do
		local mark = candidate.mark
		net.WriteVector(mark.position)
		net.WriteNormal(mark.normal)
		net.WriteUInt(mark.heading, 9)
		net.WriteFloat(mark.untilTime)
		net.WriteBool(mark.tail == true)
	end
	net.Send(client)
end

local inStorm = false
timer.Create(timerName, 1.15, 0, function()
	local storm = shortLife()
	local entered = storm and not inStorm
	if entered then markEpoch = markEpoch + 1 end
	inStorm = storm
	cull(CurTime(), entered)
	if cellCount == 0 and next(views) == nil then return end
	for _, client in player.Iterator() do
		if client:Alive() and client:GetCharacter() then
			sync(client, nearest(client))
		elseif views[client] then
			sync(client, {})
			views[client] = nil
		end
	end
end)

local function reachableGround(client, mark)
	local trace = util.TraceLine({start = client:EyePos(), endpos = mark.position + lift, filter = client, mask = MASK_SOLID_BRUSHONLY})
	return not trace.Hit
end

function winter.ReadTracks(client, character)
	local now, selected = CurTime(), nil
	for _, candidate in ipairs(nearest(client)) do
		local mark = candidate.mark
		if candidate.distance <= 185 ^ 2 and mark.owner ~= character:GetID() and mark.untilTime > now
			and reachableGround(client, mark) and (not selected or mark.at > selected.at) then
			selected = mark
		end
	end
	if not selected then return "На снегу рядом нет читаемых чужих следов." end
	local heading = selected.heading * 360 / 512
	local direction = directions[math.floor((112.5 - heading) / 45) % 8 + 1]
	local age = now - selected.at
	local freshness = age < 20 and "совсем свежий" or age < 65 and "недавний" or "старый"
	return "След " .. freshness .. " · направление " .. direction .. (selected.tail and " · заметна борозда хвоста." or ".")
end

function winter.SweepTracks(client)
	local city = ix.wagtailCity
	local char = city and city.Actor(client)
	if not char then return end
	local required = {wagtail_shovel = 1}
	local trace = client:GetEyeTrace()
	if not trace.HitWorld or client:EyePos():DistToSqr(trace.HitPos) > 102 ^ 2 then
		client:Notify("Посмотрите на снег у ног.")
		return
	end
	local center, radius = trace.HitPos, 42
	client:Notify(city.Perform(client, char, 3.2, function(current)
		if not city.FindMaterials(current, required) then return "Для заметания следов нужна лопата." end
		local erased = 0
		forNearby(center, radius, function(rows)
			for index = #rows, 1, -1 do
				local mark = rows[index]
				if mark.position:DistToSqr(center) <= radius ^ 2 and reachableGround(client, mark) then
					table.remove(rows, index)
					erased = erased + 1
				end
			end
		end)
		return erased > 0 and "Следы заметены." or "Уцелевших следов здесь уже нет."
	end, "Заметаю снег…", required))
end

hook.Add("PlayerDisconnected", timerName, function(client)
	steps[client], views[client] = nil, nil
end)

function winter.StopTracks()
	timer.Remove(timerName)
	hook.Remove("PlayerDisconnected", timerName)
	for client in pairs(views) do if IsValid(client) then sync(client, {}) end end
end
