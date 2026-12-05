local city = ix.wagtailCity
local cfg = city.config
local expiryKey = "wagtailFoodExpiry"
local hour = 3600

local function grade(shelf, expiry, now)
	if not expiry or now < expiry then return 0 end
	local spoiledAfter = ((shelf[2] or shelf[1]) - shelf[1]) * hour
	return now >= expiry + spoiledAfter and 2 or 1
end

if SERVER then
	function city.MarkFood(item)
		local shelf = cfg.foodShelfHours[item.uniqueID]
		if not shelf then return end

		local deadline = item:GetData(expiryKey)
		if not deadline then
			deadline = city.Now() + shelf[1] * hour
			item:SetData(expiryKey, deadline)
		end
		return deadline
	end

	function city.GetFoodGrade(item)
		local shelf = cfg.foodShelfHours[item.uniqueID]
		return shelf and grade(shelf, city.MarkFood(item), city.Now()) or 0
	end

	function city.CellarData(row)
		local shelf = cfg.foodShelfHours[row.id]
		local deadline = row.data[expiryKey]
		if not shelf or not deadline or grade(shelf, deadline, row.storedAt) == 2 then return row.data end

		local stored = math.max(0, city.Now() - row.storedAt)
		local result = table.Copy(row.data)
		result[expiryKey] = deadline + math.floor(stored * (1 - cfg.cellarAging))
		return result
	end

	function city.FoodProvision(item, provision)
		local state = city.GetFoodGrade(item)
		local quality = item:GetData("cityQuality", 1)
		if state == 0 and quality == 1 then return provision, state end

		local adjusted = table.Copy(provision)
		local portion = state == 2 and 0.35 or state == 1 and 0.75 or 1
		local recipe = quality == 0 and 0.8 or quality == 2 and 1.1 or 1
		if adjusted.food then adjusted.food = math.floor(adjusted.food * portion * recipe) end
		if adjusted.water and state == 2 then adjusted.water = math.floor(adjusted.water * 0.4) end
		if state ~= 0 then adjusted.heat = nil end
		if state == 2 then adjusted.upset = math.max(adjusted.upset or 0, 44) end
		return adjusted, state
	end

	function PLUGIN:InventoryItemAdded(_, _, item) city.MarkFood(item) end

	function PLUGIN:OnItemSpawned(entity)
		local item = ix.item.instances[entity.ixItemID]
		if item then city.MarkFood(item) end
	end
else
	local spoiledColor, staleColor = Color(147, 56, 44), Color(112, 78, 42)

	function PLUGIN:PopulateItemTooltip(tooltip, item)
		local shelf, expiry = cfg.foodShelfHours[item.uniqueID], item:GetData(expiryKey)
		if not shelf or not expiry or not ix.date.current then return end

		local now = ix.date.Get()
		local freshness = grade(shelf, expiry, now:spanseconds())
		local row = tooltip:AddRow("wagtailFood")
		if freshness == 2 then
			row:SetText("Испорчено · может вызвать отравление")
			row:SetBackgroundColor(spoiledColor)
		elseif freshness == 1 then
			row:SetText("Зачерствело · питательность снижена")
			row:SetBackgroundColor(staleColor)
		else
			local deadline = now:copy():addseconds(expiry - now:spanseconds())
			row:SetText("Годен до " .. deadline:fmt("%d.%m.%Y %H:%M"))
		end
		row:SizeToContents()
	end
end
