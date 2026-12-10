local city = ix.wagtailCity
local cfg = city.config
local cargo = {}
for _, id in ipairs({"food", "fuel", "medicine", "utility"}) do cargo[#cargo + 1] = {id, cfg.cargoNames[id]} end
local routes, priorities = {}, {}
for _, id in ipairs({"forest", "river", "lab", "factory"}) do
	routes[#routes + 1] = {id, cfg.stations[id].name}
end
for _, id in ipairs(cfg.districtOrder) do priorities[#priorities + 1] = {id, cfg.districts[id].name} end

local function items(ids, inv)
	local result = {}
	for _, id in ipairs(ids) do
		local item = ix.item.list[id]
		if item and (not inv or inv:HasItem(id)) then
			local russian = ix.lang and ix.lang.stored and ix.lang.stored.russian
			result[#result + 1] = {id, russian and russian[item.name] or item.name}
		end
	end
	return result
end

function city.TerminalChoices(char, station, actions)
	local civic = city.CivicChoices()
	local recipes = city.RecipeChoices(station) or {}
	local result = {}
	local function selectFor(key)
		if civic[key] then return civic[key] end
		if recipes[key] then return recipes[key] end
		if key == "officeRoute" then return routes end
		if key == "priority" then return priorities end
		if key == "deliver" then return cargo end
		if key == "canteenBuy" then
			local menu = {}
			for _, dish in ipairs(cfg.kotun.canteen.menu) do
				menu[#menu + 1] = {dish[1], dish[2] .. " · " .. ix.currency.Get(dish[3])}
			end
			return menu
		end
		if key == "buyVoucher" then
			return {{"bath", "Баня · " .. ix.currency.Get(1.80)}, {"meal", "Обед · " .. ix.currency.Get(23.50)}}
		end
		if key == "packGift" then return {{"food", "Хлеб"}, {"medicine", "Бинт"}} end
		if key == "trade" then return items({"scav_bandage", "scav_antibiotic", "wagtail_coal", "wagtail_compass"}) end
		local inv = city.Inventory(char)
		if key == "utill" then return items({"wagtail_scrap", "wagtail_fabric", "wagtail_wire"}, inv) end
		if key == "repairwear" then
			return items({"scav_winter_coat", "scav_winter_sweater", "scav_tail_cover", "wagtail_shovel", "wagtail_heating_tools"}, inv)
		end
		if key == "event" then
			local list = {{"stop", "Завершить текущее событие"}, {"coldWave", "Объявить «Мёртвый месяц»"},
				{"coldWaveStop", "Завершить «Мёртвый месяц»"}}
			for id, event in SortedPairs(cfg.events) do list[#list + 1] = {id, event.name} end
			return list
		end
		if key == "store" then
			local owned, list = {}, {}
			for _, item in pairs(inv and inv:GetItems() or {}) do
				local id = item.uniqueID
				if not owned[id] and (city.catalogue[id] or cfg.items[id])
					and (station ~= "cellar" or cfg.foodShelfHours[id])
					and not item:GetData("equip") and not item:GetData("cityRental") then
					owned[id] = true
					local name = item.name or ix.item.list[id] and ix.item.list[id].name
					local russian = ix.lang and ix.lang.stored and ix.lang.stored.russian
					list[#list + 1] = {id, russian and russian[name] or name or "Предмет в сумке"}
				end
			end
			table.sort(list, function(a, b) return a[2] < b[2] end)
			return list
		end
	end
	for _, action in ipairs(actions) do result[action[1]] = selectFor(action[1]) end
	return result
end
