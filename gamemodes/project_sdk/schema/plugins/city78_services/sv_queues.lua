local city = ix.wagtailCity
local cfg = city.config
local rules = cfg.serviceQueues
local exchanges = {}
local queueStations = {}

for _, station in ipairs(rules.stations) do
	queueStations[station] = true
	local actions = cfg.stations[station].actions
	for index, id in ipairs({"ticketTake", "ticketStatus", "ticketCancel", "ticketExchange"}) do
		table.insert(actions, index, id)
	end
end

local function find(rows, key, value)
	for index, row in ipairs(rows) do
		if row[key] == value then return row, index end
	end
end

local function notify(owner, message)
	for _, client in player.Iterator() do
		local char = city.Actor(client)
		if char and char:GetID() == owner then client:Notify(message) return end
	end
end

local function accepting(station)
	if station ~= "bath" then return true end
	local hour = city.Hour()
	return hour >= 8 and hour < 21 and city.state.infrastructure.water >= 15
end

local function advance(station, now)
	local queues = city.state.publicQueues
	local rows = queues[station]
	if not rows then rows = {} queues[station] = rows end
	local open = accepting(station)
	local first = rows[1]
	if first and not open and first.calledUntil then
		first.calledUntil = nil
		city.Changed()
	end
	for index = #rows, 1, -1 do
		local row = rows[index]
		if row.expires <= now or row.calledUntil and row.calledUntil <= now then
			table.remove(rows, index)
			exchanges[row.id] = nil
			city.Changed()
		end
	end
	first = rows[1]
	if open and first and not first.calledUntil then
		first.calledUntil = math.min(now + rules.call, first.expires)
		exchanges[first.id] = nil
		city.Changed()
		notify(first.owner, cfg.stations[station].name .. " вызывает талон №" .. first.id .. ".")
	end
	return rows, open
end

function city.TickQueues()
	local now = os.time()
	for _, station in ipairs(rules.stations) do advance(station, now) end
	for id, exchange in pairs(exchanges) do
		if exchange.expires <= now then exchanges[id] = nil end
	end
end

function city.StationSessionTime(station)
	return (queueStations[station] or station == "clinic") and rules.life or cfg.session
end

local function issue(station, rows, char, now)
	if #rows >= cfg.maxPending then return nil end
	local ticket = {id = city.ID(), owner = char:GetID(), expires = now + rules.life}
	rows[#rows + 1] = ticket
	city.Changed()
	advance(station, now)
	return ticket
end

function city.GetQueueTurn(char, session)
	local station = session and session.station
	if not queueStations[station] then return end
	local now = os.time()
	local rows, open = advance(station, now)
	if not open then return nil, "Приём приостановлен. Можно взять талон." end
	local ticket = find(rows, "owner", char:GetID()) or issue(station, rows, char, now)
	if not ticket then return nil, "Очередь заполнена." end
	if not ticket.calledUntil then return nil, "Пока ждите вызова по талону №" .. ticket.id .. "." end
	return ticket
end

function city.CompleteQueue(session, ticket)
	if not ticket then return end
	local station = session.station
	local rows = city.state.publicQueues[station]
	if rows[1] ~= ticket then return end
	table.remove(rows, 1)
	city.Journal("Электронная очередь", cfg.stations[station].name .. " · обслужен талон №" .. ticket.id, session.district)
	advance(station, os.time())
end

-- Клиент получает только собственный талон и его место. Список владельцев остаётся на сервере.
function city.QueueSnapshot(char, session)
	local station = session.station
	if station == "clinic" or session.office and session.office.anchor == "clinic" then
		return city.ClinicQueueSnapshot(char, session.district)
	end
	if not queueStations[station] then return end
	local now = os.time()
	local rows, open = advance(station, now)
	local row, position = find(rows, "owner", char:GetID())
	if not row then return {status = open and "Талон не взят" or "Приём приостановлен", waiting = #rows} end
	local remaining = row.calledUntil and row.calledUntil - now
	local wait = open and not remaining and rows[1].calledUntil - now + (position - 2) * rules.estimate
	return {id = row.id, position = position, remaining = remaining, estimate = wait or nil,
		status = remaining and "Вас вызывают" or open and "Ожидайте вызова" or "Приём приостановлен"}
end

local function ownTicket(_, char, station)
	local rows = city.state.publicQueues[station]
	return rows and find(rows, "owner", char:GetID()) ~= nil
end

city.Action("ticketTake", "Взять талон", nil, function(_, char, _, session)
	local station, now = session.station, os.time()
	local rows = advance(station, now)
	local ticket = find(rows, "owner", char:GetID()) or issue(station, rows, char, now)
	return ticket and ("Талон №" .. ticket.id .. " выдан.") or "Очередь заполнена."
end)

city.Action("ticketStatus", "Обновить талон", nil, function() end)

city.Action("ticketCancel", "Отказаться от талона", nil, function(_, char, _, session)
	local station, now = session.station, os.time()
	local rows = advance(station, now)
	local ticket, index = find(rows, "owner", char:GetID())
	if not ticket then return "У вас нет действующего талона." end
	table.remove(rows, index)
	exchanges[ticket.id] = nil
	city.Changed()
	advance(station, now)
	return "Талон №" .. ticket.id .. " отменён."
end, ownTicket)

city.Action("ticketExchange", "Обменяться местом", "Номер талона другого игрока", function(_, char, input, session)
	local station, now = session.station, os.time()
	local rows = advance(station, now)
	local mine = find(rows, "owner", char:GetID())
	local other = input:match("^%d+$") and find(rows, "id", tonumber(input))
	if not mine or not other or mine == other or mine.calledUntil or other.calledUntil then
		return "Обмен возможен между двумя ожидающими талонами этой очереди."
	end
	local offer = exchanges[other.id]
	if offer and offer.peer == mine.id and offer.expires > now and offer.from == other.owner and offer.to == mine.owner then
		mine.owner, other.owner = other.owner, mine.owner
		exchanges[mine.id], exchanges[other.id] = nil, nil
		city.Journal("Электронная очередь", string.format("Обмен талонами №%d и №%d", mine.id, other.id), session.district)
		notify(mine.owner, "Обмен подтверждён. Ваш новый талон №" .. mine.id .. ".")
		return "Обмен подтверждён. Ваш новый талон №" .. other.id .. "."
	end
	offer = exchanges[mine.id]
	if offer and offer.expires > now then return "Дождитесь ответа на предыдущее предложение." end
	exchanges[mine.id] = {peer = other.id, expires = now + rules.exchange, from = mine.owner, to = other.owner}
	notify(other.owner, cfg.stations[station].name .. " · предложен обмен. Для согласия введите №" .. mine.id .. " в «Обменяться местом».")
	return "Предложение отправлено. Для обмена нужен встречный запрос."
end, ownTicket)
