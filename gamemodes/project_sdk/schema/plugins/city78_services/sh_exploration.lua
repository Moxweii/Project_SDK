local city = ix.wagtailCity
city.emissionWarning = "wagtailCityEmissionWarning"
city.config.exploration = {
	map = "rp_nizhnelesograviysk",
	rumorsPerDay = 2,
	findsPerDay = 3,
	storyDays = 2,
	storyCash = 16,
	searchTime = 9,
	driftHours = 30,
	emissionDays = 3,
	emissionReach = 1.65,
	normalDose = 1900,
	emissionDose = 8800,
	fields = {
		{site = "lab", x = 266, y = -3300, radius = 390, drift = 122, phase = 0},
		{site = "factory", x = 3244, y = -1646, radius = 330, drift = 96, phase = 2.4}
	},
	stories = {
		{
			title = "Белый волк у старого брода", first = "forest", last = "river", chance = 65,
			lead = "Лесники утверждают, что белый волк три ночи подряд возвращался к одному и тому же броду.",
			clue = "Через чужие следы тянется отпечаток сапога с треснувшей пяткой. На коре зарубка в сторону переправы.",
			truth = "У воды найден свёрток обходчика. Под ватником лежал журнал с датами, когда по льду исчезали обозы.",
			falsehood = "В снегу застрял белый брезент, а следы оставила одичавшая собака. Никакого тайника у воды не было.",
			reward = "wagtail_compass"
		},
		{
			title = "Смена без табеля", first = "factory", last = "lab", chance = 55,
			lead = "На заводской двери нашли список ночной смены. В графе выхода пусто у всей бригады.",
			clue = "В табеле пропущена целая строка. На оторванном уголке остался штамп лабораторного хранилища.",
			truth = "В журнале Лабы эта смена проходит как эвакуация. Сухая копия журнала пережила зиму в жестяной папке.",
			falsehood = "Даты в двух журналах не совпадают. Список составили из старых табелей, чтобы напугать дежурного.",
			reward = "wagtail_blueprint"
		},
		{
			title = "Фонарь под снегом", first = "river", last = "forest", chance = 70,
			lead = "Люди с переправы видели вдалеке мерцающий фонарь. Утром там лежала только красная нить.",
			clue = "К камню привязана красная лента. Такие метки ставят на обходе лесной тропы.",
			truth = "У сломанной сосны сохранились припасы для заблудившихся и записка с отметкой старого дозора.",
			falsehood = "Красная нить заканчивается у пустой отражающей банки. За свет приняли отражение с переправы.",
			reward = "scav_ration_forest"
		},
		{
			title = "Гудок после отбоя", first = "lab", last = "factory", chance = 50,
			lead = "С площади слышали заводской гудок уже после отключения питания.",
			clue = "В служебной тетради указан обходной кабель к заброшенному заводу. Покрытие вокруг кабеля вздулось.",
			truth = "У переключателя найдено письмо дежурного: краткое включение проверяли до отключения линии.",
			falsehood = "Кабель давно перерезан. Звук появился из-за ветра, который гнал воздух по пустой трубе.",
			reward = "wagtail_wire"
		},
		{
			title = "Письмо без обратного адреса", first = "forest", last = "factory", chance = 60,
			lead = "У просеки кто-то оставляет письма с датой, но без обратного адреса.",
			clue = "На конверте отпечатан старый заводской номер. У черты карандашом отмечен корпус с заколоченной дверью.",
			truth = "Под жестяной табличкой лежит дневник сторожа. Письма стали метками для людей, ушедших через лес.",
			falsehood = "В конвертах клочки одной заводской ведомости. Номера перенесли на конверты по порядку, без маршрута.",
			reward = "wagtail_fabric"
		}
	},
	findSites = {
		{site = "board", items = {"wagtail_letter", "scav_bread"}, model = "models/props_c17/paper01.mdl"},
		{site = "cellar", items = {"scav_ration_city", "wagtail_fabric"}, model = "models/props_lab/box01a.mdl"},
		{site = "forest", items = {"wagtail_lumber", "scav_ration_forest"}, model = "models/props_lab/box01a.mdl"},
		{site = "river", items = {"wagtail_compass", "scav_bandage"}, model = "models/props_lab/box01a.mdl"},
		{site = "factory", items = {"wagtail_wire", "wagtail_scrap"}, model = "models/props_lab/box01a.mdl"},
		{site = "lab", items = {"wagtail_sample", "wagtail_blueprint"}, model = "models/props_lab/box01a.mdl"}
	}
}

local cache = {Type = "anim", Base = "base_anim", PrintName = "Бесхозная находка",
	Spawnable = false, bNoPersist = true}
if SERVER then
	function cache:Initialize()
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		local physics = self:GetPhysicsObject()
		if IsValid(physics) then physics:EnableMotion(false) end
	end

	function cache:Use(client) city.TakeFind(client, self) end
else
	function cache:Draw() self:DrawModel() end
	function cache:PopulateEntityInfo(tooltip)
		local row = tooltip:AddRow("wagtailFind")
		row:SetText("[E] Подобрать бесхозную находку")
		row:SizeToContents()
	end
end
if scripted_ents then scripted_ents.Register(cache, "wagtail_city_find") end

if CLIENT then
	local siren
	function city.StopSiren()
		timer.Remove("wagtailCityEndSiren")
		if siren then
			siren:Stop()
			siren = nil
		end
	end

	net.Receive(city.emissionWarning, function()
		if not IsValid(LocalPlayer()) then return end
		city.StopSiren()
		siren = CreateSound(LocalPlayer(), "ambient/alarms/klaxon1.wav")
		if not siren then return end
		siren:PlayEx(0.45, 98)
		timer.Create("wagtailCityEndSiren", 3.2, 1, city.StopSiren)
	end)
end
