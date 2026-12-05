local city = ix.wagtailCity
local newsKey = "wagtailStationNews"
local cursor, nextItem = 0, 0

local function display()
	local news = city.state.stationNews
	if #news > 0 then
		cursor = cursor % #news + 1
		SetGlobalString(newsKey, news[cursor])
		return
	end
	for i = #city.state.posts, 1, -1 do
		local post = city.state.posts[i]
		if post.official then
			SetGlobalString(newsKey, "ГИК · " .. post.text)
			return
		end
	end
	SetGlobalString(newsKey, "")
end

hook.Add("Think", "WagtailStationNews", function()
	local now = CurTime()
	if now < nextItem then return end
	nextItem = now + 46
	display()
end)

function city.ClearScreenNews()
	hook.Remove("Think", "WagtailStationNews")
	SetGlobalString(newsKey, "")
end

local function admin(client)
	return not IsValid(client) or client:IsAdmin()
end

concommand.Add("civic_news_add", function(client, _, _, raw)
	if not admin(client) then return end
	local line = string.Trim(raw)
	if #line < 8 or #line > 220 or line:find("[%z\1-\31]") or not utf8.len(line) then
		local message = "Строка сводки должна содержать от 8 до 220 байт текста. Символы управления запрещены."
		if IsValid(client) then client:Notify(message) else MsgN(message) end
		return
	end
	local news = city.state.stationNews
	news[#news + 1] = line
	if #news > 12 then table.remove(news, 1) end
	cursor, nextItem = #news - 1, CurTime() + 46
	display()
	city.Changed()
end)

concommand.Add("civic_news_clear", function(client)
	if not admin(client) then return end
	city.state.stationNews = {}
	cursor, nextItem = 0, 0
	display()
	city.Changed()
end)

city.Action("civicPatrol", "Вызвать патруль МС", nil, function(client, char, _, session)
	local now = CurTime()
	local remaining = (client.wagtailPatrolUntil or 0) - now
	if remaining > 0 then return "До повторного вызова " .. math.ceil(remaining) .. " сек." end
	local district = city.config.districts[session.district].name
	local accepted = 0
	for _, officer in player.Iterator() do
		local active = city.Actor(officer)
		if officer ~= client and active and city.Job(active) == "ms" then
			officer:Notify("Вызов с гражданского терминала · " .. district .. " · " .. char:GetName() .. " #" .. char:GetID())
			accepted = accepted + 1
		end
	end
	client.wagtailPatrolUntil = now + (accepted > 0 and 120 or 30)
	city.Journal("МС", "Вызов #" .. char:GetID() .. " · " .. (accepted > 0 and "передан патрулю" or "нет патруля"), session.district)
	return accepted > 0 and "Запрос передан патрулю. Оставайтесь у терминала, если это безопасно."
		or "Свободного патруля на линии нет. Повторный вызов доступен через 30 сек."
end, function(_, char, station)
	return station == "civic" and city.IsCityResident(char)
end)
