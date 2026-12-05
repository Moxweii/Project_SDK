local city = ix.wagtailCity
city.air = {
	slots = {
		{7, "weather"}, {9, "news"}, {12, "lesson"}, {15, "music"},
		{18, "weather"}, {20, "news"}, {23, "night"}
	},
	titles = {
		weather = "Метеосводка", news = "Городские новости", lesson = "Полуденная передача",
		music = "Музыкальная пауза", night = "Ночная перекличка", shelter = "Оповещение об укрытии"
	},
	weather = {
		storm = "weather_storm", blizzard = "weather_blizzard", squall = "weather_squall", ground = "weather_ground",
		drift = "weather_drift", whiteWall = "weather_white", coldWave = "weather_cold"
	},
	duration = {
		weather_storm = 9.89, weather_blizzard = 8.77, weather_squall = 7.43, weather_ground = 8.21,
		weather_drift = 8.21, weather_white = 7.27, weather_cold = 9.33, bulletin = 7.24,
		quiet = 7.67, lesson = 10.63, night = 8.51, shelter = 9.57,
		static = 1.28, clock = 2.10, horn = 3.90, interlude = 26.08
	},
	devices = {
		radio = {level = 57, volume = 0.58, receiver = true},
		speaker = {level = 73, volume = 0.74, receiver = true},
		clock = {level = 69, volume = 0.53},
		horn = {level = 82, volume = 0.59}
	},
	horn = {[8] = true, [18] = true},
	historyRows = 14, freshness = 172800, joinWindow = 90, replayDelay = 18,
	signalKey = "wagtailAirSignal", shelterKey = "wagtailShelterUntil"
}

function city.air.Path(key) return "project_sdk/radio/" .. key .. ".wav" end

if SERVER then
	for key in pairs(city.air.duration) do resource.AddFile("sound/" .. city.air.Path(key)) end
end
