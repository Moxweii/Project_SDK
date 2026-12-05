-- Состояние из одного расписания используется погодой, меню и температурой тела.
Schema.wagtailForecastPeriod = 360
Schema.wagtailWinter = {
	{"Пурга", -29, "Укройтесь под крышей. Открытые участки быстро заметает.", "snow", 0.84, 1000, 0.66, false, "storm"},
	{"Буран", -36, "На ветру опасно задерживаться. Держите котельную в работе.", "snow", 1.00, 640, 0.89, false, "storm"},
	{"Вьюга", -24, "Порывы несут снег поперёк улиц. Проверьте одежду перед выходом.", "snow", 0.67, 1500, 0.50, false, "storm"},
	{"Низовая метель", -21, "Снег стелется вдоль земли. У входов снова растут сугробы.", "snow", 0.70, 1800, 0.79, true, "storm"},
	{"Позёмка", -17, "Слабый перенос снега. Самое время расчистить проходы.", "snow", 0.36, 2400, 0.35, true, "frost"}
}

function Schema:GetWinterWeatherIndex(timestamp)
	return math.floor(timestamp / self.wagtailForecastPeriod) % #self.wagtailWinter + 1
end

function Schema:GetLocalForecast(date)
	if GetGlobalBool and GetGlobalBool("wagtailWhiteWall", false) then return self.wagtailWinter[2] end
	local index = GetGlobalInt and GetGlobalInt("wagtailWinterForecast", 0) or 0
	if self.wagtailWinter[index] then return self.wagtailWinter[index] end
	date = date or ix and ix.date and ix.date.current and ix.date.Get()
	local seed = date and date:getyear() + date:getmonth() + date:getday() or 2014
	return self.wagtailWinter[seed % #self.wagtailWinter + 1]
end
