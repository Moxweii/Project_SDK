local city = ix.wagtailCity
local screen = ix.wagtailStation and ix.wagtailStation.model or "models/props_combine/combine_interface001.mdl"
local crate = "models/props_junk/wood_crate001a.mdl"
local metal = "models/props_junk/garbage_metalcan001a.mdl"
local box = "models/props_lab/box01a.mdl"
local radio = "models/props_lab/citizenradio.mdl"
local cabinet = "models/props_c17/lockers001a.mdl"
local function station(name, model, z, point, actions, stocks)
	return {name = name, model = model, z = z, point = point, actions = actions, stocks = stocks, screen = model == screen}
end

city.config = {
	cargoNames = {food = "Продовольствие", fuel = "Топливо", medicine = "Медикаменты", utility = "Хозяйственные материалы"},
	range = 125, session = 45, maxInput = 160, snapshotRows = 30, maxJournal = 80, maxPending = 96,
	minute = 60, day = 86400, week = 604800, orderDelay = 86400, ticketDelay = 55,
	serviceQueues = {stations = {"warehouse", "bath", "desk"}, life = 900, call = 65, estimate = 35, exchange = 45},
	coldWave = {first = 6, interval = 35, warning = 1, duration = 7, unrest = 2, fuelPrice = 1.5},
	archive = {session = 240, noteBytes = 560, noteLines = 6, notes = 64, pageSize = 6, payrollWeeks = 12, reviewDays = 30},
	shiftSeconds = 1800, shiftSteps = 3, incomeTax = 12, bioTax = 5, rent = 10,
	dailyLoyalty = 10, dailyOrders = 3, accountLimit = 100, accountFee = 0,
	initialBudget = 600, sleeps = {bed = 100, dorm = 70, floor = 40},
	kotun = {
		factory = {duration = 9, materials = 1, product = "wagtail_fasteners"},
		canteen = {portionLimit = 12, reserveLimit = 3, menu = {
			{"scav_broth", "Суп", 4.50}, {"wagtail_meal", "Каша", 3.75}, {"scav_bread", "Хлеб", 0.65},
			{"scav_tea", "Чай", 1.20}, {"wagtail_compote", "Компот", 1.45}
		}}
	},
	stationSeedRevision = 4,
	civic = {
		tax = {utilities = 10, registry = 0.35, catchup = 4, limit = 100000},
		tariffs = {housing = 0.50, certificate = 0.75, receipt = 0.25, weekPass = 20},
		residents = {resident = true, gs = true, gsr = true},
		housing = {
			dorm = {name = "Общежитие Слободы", capacity = 6, level = 1},
			flat = {name = "Городской жилфонд", capacity = 8, level = 3, tailedLevel = 5},
			holdDays = 7, applicationDays = 35, allocationDays = 30, graceWeeks = 2, maxPrepaidWeeks = 3
		}
	},
	cellarAging = 0.25,
	forecastAccuracy = {city = 70, tailed = 82, forest = 92},
	weatherSigns = {
		"Ветер разбрасывает сухой снег ещё до того, как видимость падает.",
		"Под ногами ломкий снег, а с открытой стороны тянет резким холодом.",
		"Порывы разворачивают снежные вихри поперёк улицы.",
		"Снег начинает плыть длинными полосами у самой земли.",
		"У сугробов тянутся редкие струйки позёмки. Верхушки деревьев почти неподвижны."
	},
	foodShelfHours = {
		scav_bread = {72, 120}, wagtail_potato = {168}, wagtail_fish = {24},
		wagtail_berries = {48}, wagtail_meal = {12}, scav_broth = {12},
		scav_ration_city = {720}, scav_ration_worker = {720},
		scav_ration_forest = {720}, scav_ration_patrol = {720}
	},
	curfewHuman = 22, curfewTailed = 20, curfewEnd = 6, curfewFine = 10, curfewRepeat = 3,
	trainHours = {7, 14, 20}, powerCapacity = 100, outageHours = 4, outageDuration = 30,
	factions = {gs = true, gsr = true, vdk = true, pack = true},
	districtOrder = {"centre", "civil", "sloboda", "joint", "industry", "forest"},
	districts = {
		centre = {name = "Центр", point = {-2600, 1900}, demand = 30},
		civil = {name = "Гражданский район", point = {-5100, 2500}, demand = 25},
		sloboda = {name = "Слобода", point = {-4700, 850}, demand = 15},
		joint = {name = "Совмещённая зона", point = {-3250, 500}, demand = 15},
		industry = {name = "Промзона", point = {3000, 0}, demand = 25},
		forest = {name = "Лес", point = {600, -3300}, demand = 0}
	},
	stations = {
		board = station("Доска объявлений", cabinet, 0, {-3400, 1309}, {"takeRumor", "archiveRumor", "read", "post", "parcel", "lost", "newspaper", "paperLetter"}),
		desk = station("Приёмная НКТ", screen, 0, {-2739, 1640}, {"civicGuideStep", "apply", "appeal", "permit", "dossier", "read", "resolve", "publish", "fine", "amnesty"}),
		civic = station("Гражданский терминал", screen, 0, {-2690, 1870},
			{"civicTax", "civicTaxPart", "civicDebt", "civicDebtPart", "civicReceipt",
			"civicHousing", "room", "rent", "civicCertificate", "permit", "civicGuide", "appeal", "dossier", "civicPatrol",
			"diaryOpen", "diaryWrite", "payrollOpen", "payrollPrint", "payrollDispute"}),
		warehouse = station("Распределитель ОРС", cabinet, 0, {-1808, 3206}, {"civicGuideStep", "claim", "ration", "fuel", "deliver", "utill", "store", "retrieve", "buyVoucher", "voucherMeal"}),
		clothes = station("Универмаг", cabinet, 0, {-4054, 1150}, {"order", "repairwear"}, {utility = true}),
		food = station("Совхозмаг", cabinet, 0, {-3266, 813}, {"order", "claim"}, {food = true, fuel = true}),
		clinic = station("Регистратура НКЗ", screen, 0, {-3752, 1142}, {"queue", "receive", "order", "prescribe", "ward"}, {medicine = true}),
		bath = station("Городская баня", cabinet, 0, {-4390, 1112}, {"wash"}),
		dorm = station("Общежитие Слободы", "models/props_c17/furniturebed001a.mdl", 0, {-4671, 773}, {"dorm", "room", "rent", "store", "retrieve"}),
		cellar = station("Холодный погреб", crate, 0, {-4554, 773}, {"store", "retrieve"}),
		work = station("Табельная смен", screen, 0, {-1436, 3220},
			{"civicGuideStep", "shift", "wage", "payrollOpen", "payrollPrint", "payrollDispute", "task", "contract"}),
		kitchen = station("Общая кухня", "models/props_c17/furniturestove001a.mdl", 0, {-5486, 1696}, {"cook", "boil", "feast"}),
		tap = station("Водоразборная колонка", "models/props_canal/mattpipe.mdl", 0, {-4314, 780}, {"drawWater"}),
		power = station("Подстанция ГПХ", "models/props_lab/powerbox02d.mdl", 0, {4014, 1052}, {"power", "repairpower", "priority"}),
		water = station("Узел водоснабжения", "models/props_c17/oildrum001.mdl", 24, {-3164, -660}, {"waterStatus", "repairwater", "drawWater", "extinguish"}),
		workbench = station("Верстак ГПХ", "models/props_c17/furnituretable001a.mdl", 0, {3980, -1840}, {"craft", "rentTool", "returnTool", "repairwear"}),
		garden = station("Грядка Слободы", crate, 0, {-4802, 598}, {"plant", "irrigate", "harvest"}),
		checkpoint = station("Считыватель КПП", screen, 0, {483, 1557}, {"cross", "inspect", "permit"}),
		station = station("Вокзал", screen, 0, {-5177, 2350}, {"train", "parcel", "lost", "buyTicket"}),
		lab = station("Заброшенная лаборатория", "models/props_lab/crematorcase.mdl", 0, {333, -3368}, {"rumorClue", "officeSurvey", "search", "measure"}),
		factory = station("Заброшенный завод", crate, 0, {3244, -1646}, {"rumorClue", "officeSurvey", "search", "measure"}),
		forest = station("Лесная тропа", crate, 0, {-3567, -3088}, {"rumorClue", "officeSurvey", "forage", "tracks", "weatherSigns", "caravan", "packGift", "packTrial"}),
		river = station("Переправа", crate, 0, {-3346, -1070}, {"rumorClue", "officeSurvey", "fish", "ford", "weatherSigns"}),
		radio = station("Радиоприёмник", radio, 24, {-3020, 2261}, {"airOpen", "broadcast", "takeRumor", "weatherReport", "lecture"}),
		speaker = station("Городской громкоговоритель", "models/props_lab/speaker.mdl", 8, {-3400, 1910}, {"airOpen"}),
		clock = station("Городские часы", "models/props_lab/reciever01b.mdl", 6, {-5070, 2420}, {"clockRead", "airOpen"}),
		horn = station("Заводской гудок", "models/props_lab/speaker.mdl", 8, {4000, 1155}, {"airOpen"}),
		market = station("Меняла", crate, 0, {-3751, 456}, {"trade", "bank", "withdraw", "sendMoney"}),
		council = station("Городской диспетчер", screen, 0, {-2844, 2248}, {"task", "contract", "read", "publish", "resolve", "event", "cleanup"}),
		factoryworks = station("Завод малых изделий ГПХ «Котунь»", screen, 0, nil,
			{"factoryOrder", "factoryBatch", "factoryStock", "shift", "wage"}),
		canteen = station("Столовая ОРС №1", screen, 0, nil, {"canteenBuy", "canteenStock", "canteenShift"})
	},
	items = {
		wagtail_lumber = {name = "Поленья", model = "models/props_debris/wood_board04a.mdl", weight = 1.15, price = 2},
		wagtail_scrap = {name = "Металлолом", model = metal, weight = 1, price = 4},
		wagtail_wire = {name = "Провода", model = box, weight = 0.2, price = 5},
		wagtail_fabric = {name = "Ткань", model = "models/props_junk/garbage_bag001a.mdl", weight = 0.2, price = 5},
		wagtail_seeds = {name = "Семена", model = box, weight = 0.05, price = 2},
		wagtail_potato = {name = "Картофель", model = box, weight = 0.2, food = 8},
		wagtail_berries = {name = "Лесные ягоды", model = metal, weight = 0.1, food = 12},
		wagtail_fish = {name = "Речная рыба", model = metal, weight = 0.4, food = 14},
		wagtail_meal = {name = "Горячая каша", model = metal, weight = 0.3, food = 42, heat = 12},
		wagtail_compote = {name = "Компот", model = metal, weight = 0.28, food = 3, water = 18, heat = 5},
		wagtail_fasteners = {name = "Партия хозяйственного крепежа", model = box, weight = 0.65},
		wagtail_compass = {name = "Компас", model = box, weight = 0.1, price = 25},
		wagtail_blueprint = {name = "Чертёж мастерской", model = "models/props_c17/paper01.mdl", weight = 0.03},
		wagtail_sample = {name = "Образец из Лабы", model = "models/healthvial.mdl", weight = 0.16},
		wagtail_rail_ticket = {name = "Билет на поезд", model = "models/props_c17/paper01.mdl", weight = 0.02},
		wagtail_pass = {name = "Городской пропуск", model = "models/props_c17/paper01.mdl", weight = 0.02},
		wagtail_letter = {name = "Запечатанное письмо", model = "models/props_c17/paper01.mdl", weight = 0.02},
		wagtail_newspaper = {name = "Городская правда", model = "models/props_c17/paper01.mdl", weight = 0.05},
		wagtail_fieldnotes = {name = "Полевые записи", model = "models/props_c17/paper01.mdl", weight = 0.05},
		wagtail_bath_voucher = {name = "Талон в баню", model = "models/props_c17/paper01.mdl", weight = 0.01},
		wagtail_meal_voucher = {name = "Талон на обед", model = "models/props_c17/paper01.mdl", weight = 0.01},
		wagtail_civic_receipt = {name = "Квитанция городской кассы", model = "models/props_c17/paper01.mdl", weight = 0.01},
		wagtail_housing_extract = {name = "Выписка о регистрации жилья", model = "models/props_c17/paper01.mdl", weight = 0.02},
		wagtail_pay_statement = {name = "Расчётный лист", model = "models/props_c17/paper01.mdl", weight = 0.02}
	},
	catalog = {
		{ "scav_ration_city", "food", 26 }, { "scav_ration_worker", "food", 38 }, { "scav_ration_forest", "food", 27 },
		{ "scav_ration_patrol", "food", 48 }, { "scav_bread", "food", 9 }, { "scav_water", "food", 13 },
		{ "scav_tea", "food", 19 }, { "scav_broth", "food", 17 }, { "wagtail_coal", "fuel", 28 },
		{ "wagtail_lumber", "fuel", 2 }, { "wagtail_seeds", "food", 2 }, { "scav_winter_coat", "utility", 73 },
		{ "scav_winter_sweater", "utility", 39 }, { "scav_tail_cover", "utility", 22 }, { "wagtail_shovel", "utility", 42 },
		{ "wagtail_heating_tools", "utility", 58 }, { "wagtail_compass", "utility", 25 }, { "scav_bandage", "medicine", 10 },
		{ "scav_tourniquet", "medicine", 16 }, { "scav_ai2", "medicine", 46 }, { "scav_antibiotic", "medicine", 32 },
		{ "scav_antirad", "medicine", 38 }, { "scav_splint", "medicine", 18 }, { "scav_saline", "medicine", 28 },
		{ "scav_dosimeter", "utility", 60 }, { "scav_painkiller", "medicine", 12 }, { "scav_surgical", "medicine", 60 },
		{ "scav_adrenaline", "medicine", 48 }, { "scav_medscanner", "medicine", 60 }, { "scav_tonometer", "medicine", 44 }
	},
	stock = {food = 60, fuel = 26, medicine = 40, utility = 30},
	rates = {gph = 80, nkz = 90, ors = 60, nkt = 60, ms = 65, gik = 60, kvd = 65, bg = 55, pa = 50},
	roles = {gph = "utility", nkz = "medicine", ors = "food"},
	recipes = {
		wagtail_meal = {at = "kitchen", from = {scav_water = 1, wagtail_potato = 1}},
		scav_tea = {at = "kitchen", from = {scav_water = 1, wagtail_berries = 1}},
		scav_broth = {at = "kitchen", from = {scav_water = 1, wagtail_fish = 1}},
		wagtail_shovel = {at = "workbench", from = {wagtail_scrap = 1, wagtail_lumber = 1}},
		scav_bandage = {at = "workbench", from = {wagtail_fabric = 1}},
		wagtail_heating_tools = {at = "workbench", from = {wagtail_scrap = 2, wagtail_wire = 1}, intelligence = 4, attention = 3},
		wagtail_compass = {at = "workbench", from = {wagtail_scrap = 1, wagtail_wire = 2}, intelligence = 6, attention = 6}
	},
	events = {
		blizzard = {name = "Белая стена", department = "gph", stock = "fuel", price = 1.20, hours = 5, unrest = 3, act = "repairpower"},
		blackout = {name = "Блэкаут", department = "gph", hours = 4, unrest = 4, act = "repairpower"},
		brokenPipe = {name = "Прорыв трубы", department = "gph", hours = 4, unrest = 3, act = "repairwater"},
		epidemic = {name = "Эпидемия", department = "nkz", stock = "medicine", price = 2, hours = 36, unrest = 5, act = "receive"},
		foodShortage = {name = "Голодная неделя", department = "ors", stock = "food", price = 1.5, hours = 24, unrest = 6, act = "deliver"},
		audit = {name = "Ревизия из центра", department = "gik", hours = 12, unrest = 1, act = "publish"},
		raid = {name = "Красная тревога", department = "ms", hours = 4, unrest = 4, act = "inspect"},
		emission = {name = "Выброс у Лабы", department = "gph", hours = 3, unrest = 4, act = "measure"},
		wreck = {name = "Крушение на путях", department = "gph", hours = 48, unrest = 6, stock = "food", price = 1.5, act = "deliver"},
		festival = {name = "День города", department = "gik", hours = 10, unrest = -8, act = "feast"},
		storm = {name = "Магнитная буря", department = "gph", hours = 2, unrest = 2, act = "repairpower"},
		fire = {name = "Пожар", department = "gph", hours = 4, unrest = 5, act = "extinguish"},
		cleanup = {name = "Субботник", department = "gph", hours = 5, unrest = -2, act = "cleanup"}
	}
}

city.config.stations.cellar.seedRevision = 2
city.config.stations.civic.seedRevision = 3
for _, id in ipairs({"speaker", "clock", "horn"}) do
	city.config.stations[id].seedRevision = 4
	city.config.stations[id].fallback = radio
end
