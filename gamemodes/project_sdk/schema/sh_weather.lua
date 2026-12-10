-- Состояние из одного расписания используется погодой, меню и температурой тела.
Schema.wagtailForecastPeriod = 360
Schema.wagtailWinter = {
	{"Пурга", -29, "Укройтесь под крышей. Открытые участки быстро заметает.", "snow", 0.84, 1000, 0.66, false, "storm", "storm"},
	{"Буран", -36, "На ветру опасно задерживаться. Держите котельную в работе.", "snow", 1.00, 640, 0.89, false, "storm", "blizzard"},
	{"Вьюга", -24, "Порывы несут снег поперёк улиц. Проверьте одежду перед выходом.", "snow", 0.67, 1500, 0.50, false, "storm", "squall"},
	{"Низовая метель", -21, "Снег стелется вдоль земли. У входов снова растут сугробы.", "snow", 0.70, 1800, 0.79, true, "storm", "ground"},
	{"Позёмка", -17, "Слабый перенос снега. Самое время расчистить проходы.", "snow", 0.36, 2400, 0.35, true, "frost", "drift"}
}
Schema.wagtailKotunWeather = {
	{"Пасмурно", -12, "Поднимется слабый ветер. Дальние ориентиры видны.", "none", 0, 11500, 0, false, "frost", "overcast",
		"Серые облака стоят ровно, снег с ветвей почти не срывает."},
	{"Снегопад", -17, "Снег задерживается на открытых дорогах. У мостов видимость хуже.", "snow", 0.39, 4800, 0.22, false, "frost", "snowfall",
		"Снег сыплется мелкими хлопьями. Над рекой постепенно исчезает дальний берег."}
}

Schema.wagtailWhiteWall = {"Белая стена", -36, "Ищите укрытие. Видимость резко упала.", "snow", 1, 415, 1, false, "storm", "whiteWall"}
Schema.wagtailColdWave = {
	forecast = {"Мёртвый месяц", -35, "Берегите топливо и избегайте открытых участков.", "snow", 0.55, 1880, 0.45, true, "storm", "coldWave"},
	fuel = 2, boilerWear = 3, frost = 2
}

function Schema:IsColdWave()
	return GetGlobalBool and GetGlobalBool("wagtailColdWave", false) or false
end

function Schema:GetWinterWeatherIndex(timestamp)
	return math.floor(timestamp / self.wagtailForecastPeriod) % #self:GetWinterWeatherProfiles() + 1
end

function Schema:GetWinterWeatherProfiles()
	if game and game.GetMap() == "rp_komsomolsk_kotun" then return self.wagtailKotunWeather end
	return self.wagtailWinter
end

function Schema:GetLocalForecast(date)
	if GetGlobalBool and GetGlobalBool("wagtailWhiteWall", false) then return self.wagtailWhiteWall end
	if self:IsColdWave() then return self.wagtailColdWave.forecast end
	local profiles = self:GetWinterWeatherProfiles()
	local index = GetGlobalInt and GetGlobalInt("wagtailWinterForecast", 0) or 0
	if profiles[index] then return profiles[index] end
	date = date or ix and ix.date and ix.date.current and ix.date.Get()
	local seed = date and date:getyear() + date:getmonth() + date:getday() or 2014
	return profiles[seed % #profiles + 1]
end
