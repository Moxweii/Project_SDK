local city, plugin = ix.wagtailCity, PLUGIN
local map = "rp_komsomolsk_kotun"
local class = "wagtail_city_search"
local distance = 104
local caches = {}
local paper = "wagtail_fieldnotes"
local hint = "От Восточного моста держись берега к востоку, затем обойди гряду 132,2 с юга. Синий короб спрятан у камней на южном склоне."

-- Время осмотра, секунды до пополнения и веса находок. Строка без предмета означает пустой ящик.
local sites = {
	courtyard = {4, 420, {{48, "wagtail_fabric"}, {28, "scav_water"}, {10, "scav_bandage"}, {14}}},
	dormitory = {5, 420, {{55, "wagtail_fabric"}, {20, "wagtail_scrap"}, {10, "scav_bandage"}, {15}}},
	station = {5, 540, {{36, "scav_water"}, {28, "scav_bread"}, {21, "wagtail_fabric"}, {15}}},
	garage = {6, 540, {{52, "wagtail_scrap"}, {30, "wagtail_wire"}, {5, "wagtail_blueprint"}, {13}}},
	factory = {7, 660, {{46, "wagtail_scrap"}, {32, "wagtail_wire"}, {8, paper}, {14}}},
	river = {5, 540, {{37, "wagtail_fabric"}, {25, "scav_bandage"}, {12, "wagtail_compass"}, {14, paper}, {12}}},
	forest = {5, 600, {{52, "wagtail_lumber"}, {30, "scav_ration_forest"}, {8, "wagtail_compass"}, {10}}},
	warehouse = {8, 780, {{49, "wagtail_scrap"}, {31, "wagtail_wire"}, {8, "wagtail_blueprint"}, {12}}},
	laboratory = {8, 900, {{38, "scav_bandage"}, {28, "wagtail_wire"}, {16, "wagtail_sample"}, {6, "scav_antirad"}, {12}}},
	ridge = {9, 900, {{46, "scav_ration_forest"}, {28, "wagtail_compass"}, {18, "wagtail_blueprint"}, {8}}},
	forestry = {6, 660, {{49, "wagtail_lumber"}, {29, "wagtail_wire"}, {10, "scav_ration_forest"}, {12}}}
}

local function searchState(id)
	local state = city.state.kotunSearch
	if type(state) ~= "table" then state = {} city.state.kotunSearch = state end
	if type(state[id]) ~= "table" then state[id] = {} end
	return state[id]
end

local function remaining(row)
	return math.max(0, (tonumber(row.ready) or 0) - os.time())
end

local function update(entity, row)
	local wait = remaining(row)
	entity:SetSearchReadyAt(wait > 0 and CurTime() + wait or 0)
end

local function roll(choices)
	local total = 0
	local pool = {}
	for _, entry in ipairs(choices) do
		local item = entry[2] and ix.item.list[entry[2]]
		if not entry[2] or item and not item.isBase then
			total = total + entry[1]
			pool[#pool + 1] = {limit = total, id = entry[2]}
		end
	end
	if total < 1 then return false end
	local pick = math.random(total)
	for _, entry in ipairs(pool) do if pick <= entry.limit then return entry.id or false end end
end

local function canReach(client, entity, id)
	if not IsValid(entity) or caches[id] ~= entity
		or client:GetPos():DistToSqr(entity:WorldSpaceCenter()) > distance ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == entity
end

local function finish(client, char, entity, id, site, row)
	if row.item == nil or row.item and not ix.item.list[row.item] then row.item = roll(site[3]) end
	local reward = row.item
	row.ready = os.time() + (reward and site[2] or 150)
	row.item = nil
	-- Сохраняем расход до выдачи. При отказе инвентаря возвращаем тот же предмет.
	plugin:SaveData()
	local result = "Внутри пусто."
	if reward then
		local ok, added = pcall(city.Give, char, reward, reward == paper and {letter = hint} or nil)
		if ok and added then
			local name = L(ix.item.list[reward].name, client)
			city.PersonLog(char, "Обыск · " .. city.kotunCaches[id][1] .. " · " .. name)
			result = "Найдено · " .. name .. "."
		elseif ok then
			row.item, row.ready = reward, nil
			plugin:SaveData()
			result = "В инвентаре нет места. Находка осталась внутри."
		else
			ErrorNoHalt("[Котунь] Будет повторно доступен после пополнения: " .. id .. "\n" .. tostring(added) .. "\n")
			result = "Выдача прервана. Место осмотра пополнится позже."
		end
	end
	entity.wagtailSearchClient = nil
	entity:SetSearchBusy(false)
	update(entity, row)
	return result
end

function city.SearchKotunCache(client, entity)
	local char = city.Actor(client)
	if not char or game.GetMap() ~= map or not IsValid(entity) then return end
	local id = entity:GetSearchID()
	local site = sites[id]
	if not site or not canReach(client, entity, id) then return end
	if CurTime() < (client.wagtailNextSearch or 0) then return end
	client.wagtailNextSearch = CurTime() + .6
	if entity.wagtailSearchClient then client:Notify("Этот предмет уже обыскивают.") return end
	local row = searchState(id)
	local wait = remaining(row)
	if wait > 0 then client:Notify("Уже осмотрено. Следующая проверка через " .. math.ceil(wait / 60) .. " мин.") return end

	local message, started = city.Perform(client, char, city.SearchTime(char, site[1]), function(current)
		return finish(client, current, entity, id, site, row)
	end, "Обыскиваю…", nil, {
		check = function() return canReach(client, entity, id) end,
		cancel = function()
			entity.wagtailSearchClient = nil
			if IsValid(entity) then entity:SetSearchBusy(false) end
		end
	})
	if not started then client:Notify(message) return end
	entity.wagtailSearchClient = client
	entity:SetSearchBusy(true)
end

function city.PlaceKotunSearch()
	if game.GetMap() ~= map then return end
	for id in pairs(sites) do
		local anchor = not IsValid(caches[id]) and ents.FindByName("kotun_search_" .. id)[1]
		if IsValid(anchor) then
			local entity = ents.Create(class)
			if IsValid(entity) then
				entity.wagtailSearchID = id
				entity:SetPos(anchor:GetPos())
				entity:SetAngles(anchor:GetAngles())
				entity:Spawn()
				caches[id] = entity
				update(entity, searchState(id))
				entity:CallOnRemove("WagtailKotunSearch", function(removed)
					if caches[id] == removed then caches[id] = nil end
					if removed.wagtailSearchClient then city.ClearPlayer(removed.wagtailSearchClient) end
				end)
			end
		end
	end
end

function city.ClearKotunSearch()
	for _, entity in pairs(caches) do if IsValid(entity) then entity:Remove() end end
end
