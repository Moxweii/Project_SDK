local plugin, city = PLUGIN, ix.wagtailCity
local cfg = city.config.kotun
local lamps = {"gik", "kvd", "nkz", "factory", "canteen"}
local lit = setmetatable({}, {__mode = "k"})

local function site(id)
	local sites = city.state.kotunSites
	if not istable(sites) then
		sites = {}
		city.state.kotunSites = sites
	end
	if not istable(sites[id]) then sites[id] = {} end
	return sites[id]
end

local function powered(district)
	return city.state.districtPower[district] == true and city.state.infrastructure.power > 0
end

function city.UpdateKotunLights()
	if game.GetMap() ~= "rp_komsomolsk_kotun" then return end
	for _, group in ipairs(lamps) do
		for _, lamp in ipairs(ents.FindByName("kotun_light_" .. group)) do
			local on = powered(city.District(lamp:GetPos()))
			if lit[lamp] ~= on then
				lamp:Fire(on and "TurnOn" or "TurnOff")
				lit[lamp] = on
			end
		end
	end
end

local function factoryWorker(_, char)
	return city.Job(char) == "gph"
end

local function canteenWorker(_, char)
	return city.Job(char) == "ors"
end

local function activeFactoryShift(char)
	local shift = city.Person(char).shift
	return factoryWorker(nil, char) and shift and shift.department == "gph"
		and os.time() - shift.start <= city.config.shiftSeconds * 3
end

city.Action("factoryOrder", "Открыть заявку ГПХ", nil, function(_, char, _, session)
	local factory = site("m09")
	if factory.order then return "Заявка №" .. factory.order .. " уже открыта." end
	factory.order = city.ID()
	city.Journal("ГПХ", "Заявка №" .. factory.order .. " на хозяйственный крепёж · " .. char:GetName(), session.district)
	return "Открыта заявка №" .. factory.order .. "."
end, factoryWorker)

city.Action("factoryBatch", "Выпустить партию крепежа", nil, function(client, char, _, session)
	local factory = site("m09")
	local order = factory.order
	if not order then return "Сначала откройте заявку ГПХ." end
	if not activeFactoryShift(char) then return "Отметьте действующую смену ГПХ в табеле." end
	if not powered(session.district) then return "Цех обесточен." end
	return city.Perform(client, char, cfg.factory.duration, function(current)
		if not city.CanReachStation(client, session.entity, "factoryworks") then return "Вы отошли от станка." end
		if not activeFactoryShift(current) or not powered(session.district) then return "Работа остановлена." end
		if factory.order ~= order then return "Заявка уже закрыта." end
		if city.state.stock.utility < cfg.factory.materials then return "На складе ОРС закончились хозяйственные материалы." end

		-- Сначала сохраняем расход и закрываем заявку. Повторный запуск после обрыва БД не создаст вторую партию.
		factory.order = nil
		city.state.stock.utility = city.state.stock.utility - cfg.factory.materials
		plugin:SaveData()
		local ok, issued = pcall(city.Give, current, cfg.factory.product, {wagtailBatch = order})
		if ok and not issued then
			factory.order = order
			city.state.stock.utility = city.state.stock.utility + cfg.factory.materials
			plugin:SaveData()
			return "Освободите место для партии в инвентаре."
		end
		if not ok then
			city.Journal("ГПХ", "Ошибка выдачи партии №" .. order .. " · " .. current:GetName(), session.district)
			return "Выдача партии прервана. Номер заявки сохранён в журнале."
		end
		city.Journal("ГПХ", "Партия №" .. order .. " принята к выдаче · " .. current:GetName(), session.district)
		city.PersonLog(current, "ГПХ · партия хозяйственного крепежа №" .. order)
		return "Партия №" .. order .. " оформлена."
	end, "Готовлю хозяйственный крепёж…")
end, factoryWorker)

city.Action("factoryStock", "Сведения о цехе", nil, function(_, _, _, session)
	local order = site("m09").order
	return (powered(session.district) and "Цех под напряжением." or "Цех обесточен.")
		.. (order and " Заявка №" .. order .. "." or " Открытых заявок нет.")
end)

local function serviceDay()
	local canteen = site("m10")
	local today = city.Day()
	if canteen.day ~= today then
		canteen.day, canteen.sold, canteen.cook = today, 0, nil
	end
	return canteen
end

city.Action("canteenShift", "Открыть полное меню", nil, function(_, char, _, session)
	if not powered(session.district) then return "Кухня обесточена." end
	local canteen = serviceDay()
	if canteen.cook == char:GetID() then return "Блюда на сегодня уже подготовлены." end
	canteen.cook = char:GetID()
	city.Journal("ОРС", "Открыто меню Столовой №1 · " .. char:GetName(), session.district)
	return "Полное меню открыто до конца игрового дня."
end, canteenWorker)

local function cookPresent(canteen)
	if not canteen.cook then return false end
	for _, client in player.Iterator() do
		local char = city.Actor(client)
		if char and char:GetID() == canteen.cook then return canteenWorker(client, char) end
	end
	return false
end

local function available(canteen, district)
	if not powered(district) then return 0 end
	local limit = cookPresent(canteen) and cfg.canteen.portionLimit or cfg.canteen.reserveLimit
	return math.max(0, math.min(limit - canteen.sold, city.state.stock.food))
end

city.Action("canteenBuy", "Купить блюдо", "Меню столовой", function(_, char, itemID, session)
	local canteen = serviceDay()
	local dish
	for _, row in ipairs(cfg.canteen.menu) do if row[1] == itemID then dish = row break end end
	if not dish then return "Выберите блюдо из меню." end
	if not powered(session.district) then return "Столовая закрыта. Нет электричества." end
	if available(canteen, session.district) < 1 then return "На сегодня порций больше нет." end
	local price = dish[3]
	if not char:HasMoney(price) then return "К оплате " .. ix.currency.Get(price) .. "." end

	canteen.sold = canteen.sold + 1
	city.state.stock.food = city.state.stock.food - 1
	plugin:SaveData()
	local ok, issued = pcall(city.Give, char, dish[1])
	if ok and not issued then
		canteen.sold = canteen.sold - 1
		city.state.stock.food = city.state.stock.food + 1
		plugin:SaveData()
		return "Освободите место для блюда в инвентаре."
	end
	if not ok then
		city.Journal("ОРС", "Ошибка выдачи блюда · " .. char:GetName(), session.district)
		return "Выдача прервана. Оплата не списана."
	end
	char:TakeMoney(price)
	city.Budget(price)
	return dish[2] .. " · " .. ix.currency.Get(price) .. "."
end)

city.Action("canteenStock", "Остаток порций", nil, function(_, _, _, session)
	return "Сегодня доступно порций: " .. available(serviceDay(), session.district) .. "."
end)

function city.KotunSiteLines(lines, station, district)
	if station == "factoryworks" then
		local node = site("m09")
		lines[#lines + 1] = powered(district) and "Цех под напряжением." or "Цех обесточен."
		lines[#lines + 1] = node.order and ("Заявка ГПХ №" .. node.order) or "Открытых заявок нет."
		lines[#lines + 1] = "Хозяйственные материалы на складе ОРС: " .. city.state.stock.utility .. "."
	elseif station == "canteen" then
		local node = serviceDay()
		local status = powered(district) and (cookPresent(node) and "Полное меню" or "Резервная выдача") or "Закрыта"
		lines[#lines + 1] = status .. " · порций " .. available(node, district) .. "."
	end
end
