local med = PLUGIN.medical

local ru = {
	scavProvisions = "Провизия", scavEat = "Съесть", scavDrink = "Выпить", scavDry = "Вытереться",
	scavMealAction = "Приём пищи…", scavDrinkAction = "Питьё…", scavDryAction = "Сушка одежды…",
	scavMealDone = "Вы поели.", scavDrinkDone = "Вы выпили порцию.", scavDryDone = "Одежда стала суше.",
	scavConsumptionDenied = "Сейчас это использовать нельзя.", scavFull = "Сейчас вам это не нужно.",
	scavPortions = "%s\nПорций осталось: %d из %d.",
	scavCourseCity = "Городской паёк", scavCourseCityDesc = "Хлеб, крупа и банка овощей. Одна порция.",
	scavCourseWorker = "Рабочий паёк", scavCourseWorkerDesc = "Плотный набор на заводскую смену. В комплекте чай.",
	scavCoursePatrol = "Полевой сухпаёк", scavCoursePatrolDesc = "Две порции консервов и сухарей. Запас воды нужен отдельно.",
	scavCourseForest = "Дорожный паёк Вольных", scavCourseForestDesc = "Две небольшие порции хлеба и сушёных ягод.",
	scavCourseBread = "Ржаной хлеб", scavCourseBreadDesc = "Небольшой кусок без начинки.",
	scavCourseWater = "Фляга чистой воды", scavCourseWaterDesc = "Питьевая вода. Два приёма.",
	scavCourseTea = "Термос чая", scavCourseTeaDesc = "Две порции горячего чая. Согревает на короткое время.",
	scavCourseDirty = "Бутылка мутной воды", scavCourseDirtyDesc = "Вода с осадком. Может вызвать желудочное расстройство.",
	scavCourseSpoiled = "Вздутая банка консервов", scavCourseSpoiledDesc = "Испорченная еда. Может вызвать отравление.",
	scavCourseDry = "Сухая ветошь", scavCourseDryDesc = "Одно применение. Впитывает влагу с одежды.",
	scavCourseBroth = "Фляга бульона", scavCourseBrothDesc = "Тёплый бульон. Подходит для питья при слабости.",
	scavWet = "ВЛАЖНОСТЬ ОДЕЖДЫ", scavSweat = "ПОТООТДЕЛЕНИЕ", scavDiagnosis = "ПРИЗНАКИ СОСТОЯНИЙ",
	scavSelfSigns = "Самочувствие", scavNoHunger = "Сильного голода нет.", scavNoThirst = "Сильной жажды нет.",
	scavClammy = "Одежда сырая.", scavSweating = "Вы сильно вспотели.",
	scavExposureCold = "Руки коченеют, пробирает дрожь.", scavExposureHeat = "Душно, бросает в жар.",
	scavRunnyNose = "Заложен нос, першит в горле.", scavCramps = "Крутит живот.",
	scavColdStress = "Переохлаждение", scavHeatStress = "Перегрев",
	scavRespiratory = "Респираторное недомогание", scavStomach = "Пищевое отравление",
	scavWoundInfection = "Раневая инфекция", scavRadiationSickness = "Лучевая болезнь",
	scavDehydration = "Обезвоживание", scavStarvation = "Истощение",
	scavSurvivalCough = "Вы закашлялись.",
	scavSurvivalDrink = "Нужно пить", scavSurvivalEat = "Нужно поесть",
	scavColdHands = "Руки коченеют. Найдите тепло.", scavColdFrost = "Признаки обморожения. Нужен медосмотр.",
	scavColdPenal = "Сильная слабость от холода. Дежурным НКЗ отправлен вызов.",
	scavColdCall = "МСЧ · переохлаждение у %s. Сектор %d / %d.",
	scavColdCallOffline = "Сильная слабость от холода. Дежурный НКЗ не в сети.",
	scavWinterClothes = "Зимняя одежда", scavWinterWear = "Надеть", scavWinterRemove = "Снять",
	scavWinterCoat = "Бушлат", scavWinterCoatDesc = "Плотная зимняя куртка. В душном помещении повышает риск перегрева.",
	scavWinterSweater = "Свитер", scavWinterSweaterDesc = "Утепляет на холоде. В сырости медленнее сохнет.",
	scavWinterTail = "Чехол на хвост", scavWinterTailDesc = "Защищает хвост от обморожения. В чехле хвост не даёт дополнительного тепла.",
	scavWinterRobe = "Штрафная роба", scavWinterRobeDesc = "Тонкая служебная одежда. При переохлаждении вызывает дежурного НКЗ.",
	scavLogSick = "Зарегистрированы признаки недомогания", scavLogVomit = "Приступ рвоты"
}
ix.lang.AddTable("russian", ru)
ix.lang.AddTable("english", ru)

local food, flask, box = "models/props_junk/garbage_metalcan001a.mdl",
	"models/props_junk/garbage_plasticbottle003a.mdl", "models/props_lab/box01a.mdl"
med.provisions = {
	scav_ration_city = {name = "scavCourseCity", model = box, weight = 0.42, price = 26, food = 38},
	scav_ration_worker = {name = "scavCourseWorker", model = box, weight = 0.60, price = 38, food = 51, water = 12},
	scav_ration_patrol = {name = "scavCoursePatrol", model = box, weight = 0.68, price = 48, food = 30, portions = 2},
	scav_ration_forest = {name = "scavCourseForest", model = box, weight = 0.45, price = 27, food = 22, portions = 2},
	scav_bread = {name = "scavCourseBread", model = box, weight = 0.16, price = 9, food = 15},
	scav_water = {name = "scavCourseWater", model = flask, weight = 0.47, price = 13, water = 27, portions = 2, kind = "drink"},
	scav_tea = {name = "scavCourseTea", model = flask, weight = 0.45, price = 19, water = 20, heat = 24, portions = 2, kind = "drink"},
	scav_broth = {name = "scavCourseBroth", model = flask, weight = 0.28, price = 17, water = 24, food = 10, heat = 16, kind = "drink"},
	scav_dirty_water = {name = "scavCourseDirty", model = flask, weight = 0.29, water = 18, upset = 36, kind = "drink"},
	scav_spoiled = {name = "scavCourseSpoiled", model = food, weight = 0.26, food = 20, upset = 44},
	scav_cloth = {name = "scavCourseDry", model = box, weight = 0.16, price = 11, dry = 50, kind = "dry"}
}
med.consumptionActions = {drink = "scavDrinkAction", dry = "scavDryAction", eat = "scavMealAction"}
med.consumptionDone = {drink = "scavDrinkDone", dry = "scavDryDone", eat = "scavMealDone"}

-- Доли нагрузки и пороги регулируются вместе. Скорость выражена в единицах холода за секунду.
med.thermal = {
	base = 44 / 900, weather = {clear = 1, frost = 1.5, storm = 2.5},
	nightBonus = 0.3, nightFrom = 22, nightUntil = 6,
	shelter = {inside = 0.2, outside = 1, wind = 1.2, heated = 0},
	neutral = 12, hot = 20, recovery = 0.57, heatedRecovery = 1.2, exerciseRelief = 0.22,
	warmthLoss = 0.24, warmthRelief = 0.70, warmthRecovery = 0.14,
	wetStart = 32, wetFull = 55, wetDry = 0.092, wetShelterDry = 0.58, wetHeatDry = 1.35,
	soak = 11, snow = 0.085, rain = 0.45, sweatWet = 0.022, sweatStart = 14,
	tremble = 27, weak = 44, severe = 68, faint = 90, lethalCold = 95, weakHeat = 53, lethalHeat = 87, heatRate = 0.38,
	coldTemp = 0.39, hotTemp = 0.34, frostStart = 32, frostChance = 0.0025, coveredFrost = 0.2,
	frostInjury = 12, lightSlow = 0.86, deepSlow = 0.65, severeConscious = 55,
	weakNotifyDelay = 50, callRetry = 40, punchPeriod = 2, punch = 0.22,
	races = {human = {cold = 1, wet = 1.14, heat = 1, drying = 1, clothes = 1},
		tailed = {cold = 0.65, wet = 1.30, heat = 1.5, drying = 0.53, clothes = 0.74, tail = 0.95}},
	forestMultiplier = 0.9, forestDepartments = {ld = true, pa = true, sh = true, camp = true},
	wearKey = "scavWinterWear",
	wear = {
		scav_winter_coat = {name = "scavWinterCoat", slot = "body", cold = 0.50, heat = 1.22, price = 73, weight = 1.8},
		scav_winter_sweater = {name = "scavWinterSweater", slot = "body", cold = 0.70, heat = 1.12, price = 39, weight = 0.8},
		scav_tail_cover = {name = "scavWinterTail", slot = "tail", price = 22, weight = 0.2},
		scav_penal_robe = {name = "scavWinterRobe", slot = "body", cold = 1, penal = true, weight = 0.45}
	}
}
local thermal = med.thermal

function med.GetPortions(item, def)
	return math.Clamp(math.floor(tonumber(item:GetData("portions")) or def.portions or 1), 0, def.portions or 1)
end

function med.RegisterProvisions()
	local choices = {eat = "scavEat", drink = "scavDrink", dry = "scavDry"}
	for id, def in pairs(med.provisions) do
		local previous = ITEM
		local item = ix.item.Register(id, nil, false, nil, true)
		ITEM = previous
		local name, description = def.name, def.name .. "Desc"
		local kind = def.kind or "eat"
		item.name, item.description, item.category = ru[name], ru[description], "scavProvisions"
		item.model, item.weight, item.price, item.noBusiness = def.model, def.weight, def.price, def.price == nil
		function item:GetName() return CLIENT and L(name) or self.name end
		function item:GetDescription()
			if not CLIENT then return ru[description] end
			if not def.portions then return L(description) end
			return L("scavPortions", L(description), med.GetPortions(self, def), def.portions)
		end
		item.functions.scavConsume = {
			name = choices[kind], icon = kind == "drink" and "icon16/drink.png" or "icon16/cup.png",
			OnCanRun = function(instance) return not IsValid(instance.entity) and IsValid(instance.player) end,
			OnRun = function(instance)
				med.BeginConsumption(instance.player, instance)
				return false
			end
		}
	end
	for id, def in pairs(thermal.wear) do
		local previous = ITEM
		local item = ix.item.Register(id, nil, false, nil, true)
		ITEM = previous
		local name, description = def.name, def.name .. "Desc"
		item.name, item.description, item.category = ru[name], ru[description], "scavWinterClothes"
		item.model, item.weight, item.price, item.noBusiness = "models/props_lab/box01a.mdl", def.weight, def.price, def.price == nil
		function item:GetName() return CLIENT and L(name) or self.name end
		function item:GetDescription() return CLIENT and L(description) or self.description end
		item.functions.scavWinterWear = {
			name = "scavWinterWear", icon = "icon16/user.png",
			OnCanRun = function(instance) return med.CanToggleWinterWear(instance, def, false) end,
			OnRun = function(instance) med.ToggleWinterWear(instance, def) return false end
		}
		item.functions.scavWinterRemove = {
			name = "scavWinterRemove", icon = "icon16/user_delete.png",
			OnCanRun = function(instance) return med.CanToggleWinterWear(instance, def, true) end,
			OnRun = function(instance) med.ToggleWinterWear(instance, def) return false end
		}
	end
end

-- Привычные симптомы и диагнозы кодируются отдельно. Числа видны только при полной телеметрии.
med.survivalSigns = {"scavClammy", "scavSweating", "scavExposureCold", "scavExposureHeat", "scavRunnyNose", "scavCramps"}
med.survivalConditions = {"scavColdStress", "scavHeatStress", "scavRespiratory", "scavStomach", "scavWoundInfection",
	"scavRadiationSickness", "scavDehydration", "scavStarvation"}
local choices = #med.survivalSigns
local conditionBase = 2 ^ choices
local conditionCount = 2 ^ #med.survivalConditions
local wetBase = conditionBase * conditionCount
local sweatBase = wetBase * 128
local profileFields = {"wet", "sweat", "cold", "heat", "exposure", "respiratory", "stomach", "warmth"}

function med.RestoreSurvival(state, saved)
	saved = istable(saved.survival) and saved.survival or {}
	local survival = {}
	for _, key in ipairs(profileFields) do survival[key] = math.Clamp(tonumber(saved[key]) or 0, 0, 100) end
	state.survival = survival
end

function med.CanToggleWinterWear(item, def, takingOff)
	if IsValid(item.entity) or not IsValid(item.player) then return false end
	local char = item.player:GetCharacter()
	if not char or def.slot == "tail" and med.CharacterRace(char).id ~= "tailed" then return false end
	local worn = char:GetData(thermal.wearKey, {})
	return (worn[def.slot] == item.id) == takingOff
end

function med.IsChilled(state)
	local signs = med.SurvivalReadout(state.wellbeing)
	return bit.band(signs, 4) ~= 0
end

local emptyConditions = {}
function med.StepSurvival(state, dt, activity, ambient, soaking, precipitation, conditions)
	local env = conditions or emptyConditions
	local s, profile = state.survival, thermal.races[state.race] or thermal.races.human
	s.penal = env.penal == true
	s.warmth = math.max(0, s.warmth - dt * thermal.warmthLoss)
	local work = math.Clamp(activity * 70 + math.max(0, ambient - 21) * 3 + state.infection * 0.26 + s.respiratory * 0.22, 0, 100)
	s.sweat = math.Approach(s.sweat, work, dt * (work > s.sweat and 1.15 or 0.76))
	if soaking then
		s.wet = math.min(100, s.wet + dt * thermal.soak)
	else
		local drying = (env.heated and thermal.wetHeatDry or ambient >= thermal.neutral and thermal.wetShelterDry
			or thermal.wetDry) * profile.drying
		local fall = type(precipitation) == "number" and precipitation * (env.rain and thermal.rain or thermal.snow)
			or (precipitation and thermal.rain or 0)
		s.wet = math.Clamp(s.wet + dt * (math.max(0, s.sweat - thermal.sweatStart) * thermal.sweatWet + fall - drying), 0, 100)
	end

	local storm = env.weather or (ambient <= -18 and thermal.weather.storm or ambient < 0 and thermal.weather.frost or thermal.weather.clear)
	local shelter = env.shelter or (ambient >= thermal.neutral and thermal.shelter.inside or thermal.shelter.wind)
	local fur = profile.cold * (not env.covered and profile.tail or 1)
	local damp = math.Clamp((s.wet - thermal.wetStart) / (thermal.wetFull - thermal.wetStart), 0, 1)
	local clothes = 1 - (1 - (env.clothes or 1)) * profile.clothes
	local gain = thermal.base * (storm + (env.night and thermal.nightBonus or 0)) * shelter * clothes
		* (fur + (profile.wet - fur) * damp) * (env.forest and thermal.forestMultiplier or 1) * (env.resilience or 1)
		* (1 - thermal.exerciseRelief * activity) * (1 - thermal.warmthRelief * math.min(1, s.warmth / 24))
	if env.heated or ambient >= thermal.neutral then
		gain = -(env.heated and thermal.heatedRecovery or thermal.recovery) - s.warmth / 24 * thermal.warmthRecovery
	end
	s.cold = math.Clamp(s.cold + dt * gain, 0, s.penal and thermal.faint - 7 or 100)
	local overheated = (math.max(0, ambient - thermal.hot) * 3 + activity * math.max(0, ambient - 10) * 2.8)
		* profile.heat * (env.clothesHeat or 1)
	s.heat = math.Approach(s.heat, math.min(100, overheated), dt * thermal.heatRate * (overheated > s.heat and profile.heat or 1))

	-- Для игрового недомогания требуется накопить нагрузку от сырости и холода.
	s.exposure = math.Clamp(s.exposure + dt * (s.wet >= 32 and s.cold >= 22 and 0.55 + s.cold / 180 or -0.30), 0, 100)
	local recovering = state.water >= 36 and state.food >= 25 and s.cold < 24
	if s.exposure >= 75 then
		s.respiratory = math.max(42, s.respiratory)
		s.exposure = 32
	end
	s.respiratory = math.max(0, s.respiratory - dt * (recovering and 0.14 or 0.035))
	s.stomach = math.max(0, s.stomach - dt * (recovering and 0.24 or 0.11))
	state.food = math.max(0, state.food - dt * (activity * 0.022 + s.stomach * 0.00055))
	state.water = math.max(0, state.water - dt * (s.sweat * 0.00115 + s.stomach * 0.00105))
end

function med.SurvivalTemperatureOffset(state)
	local s = state.survival
	return s.heat * thermal.hotTemp - s.cold * thermal.coldTemp + s.respiratory * 0.24 + s.stomach * 0.14
end

function med.ApplySurvivalVitals(state)
	local s = state.survival
	if s.cold >= thermal.faint then
		state.conscious = 0
	elseif s.cold >= thermal.severe then
		state.conscious = math.min(state.conscious, thermal.severeConscious)
	end
	local tired = math.max(0, 36 - state.water)
	state.pulse = math.min(210, state.pulse + tired * 0.22 + s.heat * 0.14 + s.respiratory * 0.10)
	state.breath = math.min(48, state.breath + s.respiratory * 0.075 + s.heat * 0.036)
	state.spo = math.max(35, state.spo - s.respiratory * 0.06)
end

function med.SurvivalConditionMask(state)
	local s = state.survival
	local flags = 0
	if s.cold >= thermal.weak then flags = flags + 1 end
	if s.heat >= thermal.weakHeat then flags = flags + 2 end
	if s.respiratory >= 18 then flags = flags + 4 end
	if s.stomach >= 22 then flags = flags + 8 end
	if state.infection >= 28 then flags = flags + 16 end
	if state.dose >= med.Race(state.race).rad.warn then flags = flags + 32 end
	if state.water <= 27 then flags = flags + 64 end
	if state.food <= 22 then flags = flags + 128 end
	return flags
end

function med.EncodeSurvival(state, numbers)
	if state.dead == 1 or state.conscious <= 0 then return 0 end
	local s = state.survival
	local signs = 0
	if s.wet >= 27 then signs = signs + 1 end
	if s.sweat >= 43 then signs = signs + 2 end
	if s.cold >= thermal.tremble then signs = signs + 4 end
	if s.heat >= 31 then signs = signs + 8 end
	if s.respiratory >= 18 then signs = signs + 16 end
	if s.stomach >= 16 then signs = signs + 32 end
	if not numbers then return signs end
	return signs + med.SurvivalConditionMask(state) * conditionBase
		+ math.Round(s.wet / 5) * 5 * wetBase + math.Round(s.sweat / 5) * 5 * sweatBase
end

function med.SurvivalReadout(value)
	value = value or 0
	return value % conditionBase, math.floor(value / conditionBase) % conditionCount,
		math.floor(value / wetBase) % 128, math.floor(value / sweatBase)
end

function med.ApplyProvisions(state, def)
	local s = state.survival
	state.food = math.min(100, state.food + (def.food or 0))
	state.water = math.min(100, state.water + (def.water or 0))
	s.stomach = math.min(100, s.stomach + (def.upset or 0))
	if def.heat then s.warmth = math.max(s.warmth, def.heat) end
	if def.dry then s.wet, s.sweat = math.max(0, s.wet - def.dry), math.max(0, s.sweat - 18) end
end

function med.CanConsume(state, def)
	return (def.food and state.food < 99) or (def.water and state.water < 99)
		or (def.dry and state.survival.wet > 4)
		or (def.heat and state.survival.cold > 12 and state.survival.warmth < def.heat)
end
