local med = PLUGIN.medical

med.terminal = {
	request = "scavTerminalRequest", update = "scavTerminalUpdate",
	journal = "scavTerminalJournalV3", hit = "scavTerminalHit",
	journalLimit = 32, civicJournalLimit = 24, scanTime = 6, consentTime = 18, reportTime = 50,
	devices = {tonometer = 1, pda = 2},
	events = {"penetrating", "blunt", "fall", "blast", "burn", "radiation", "treatment", "tourniquet",
		"scan", "chipDamage", "chipOut", "chipIn", "illness", "vomit", "arrest", "resuscitated", "chipShutdown", "chipBurn"},
	eventLabels = {"scavLogPenetrating", "scavLogBlunt", "scavLogFall", "scavLogBlast", "scavLogBurn",
		"scavLogRadiation", "scavLogTreatment", "scavLogTourniquet", "scavLogScan", "scavLogChipDamage",
		"scavLogChipOut", "scavLogChipIn", "scavLogSick", "scavLogVomit", "scavLogArrest", "scavLogResuscitated", "scavLogChipShutdown", "scavLogChipBurn"}
}
med.terminal.eventIDs = {}
for i, key in ipairs(med.terminal.events) do med.terminal.eventIDs[key] = i end

function med.terminal.JournalCategory(event)
	local name = med.terminal.events[event]
	return name and name:sub(1, 4) == "chip" and "chip" or "medical"
end

local language = {
	scavDeviceMark = "ИЗД. 7-М / НИИ ГИГИЕНЫ", scavDeviceModel = "ПУЛЬС-М",
	scavLampPower = "ПИТАНИЕ", scavLampChip = "ЧИП", scavLampLink = "СВЯЗЬ", scavLampAlert = "ТРЕВОГА",
	scavDeviceBootChip = "ИНИЦИАЛИЗАЦИЯ ЧИПА… ОК", scavDeviceBootSensors = "КАЛИБРОВКА ДАТЧИКОВ… ОК",
	scavDeviceBootPulse = "СИНХРОНИЗАЦИЯ ПУЛЬСА… ОК", scavDeviceBootAbsent = "ЧИП НЕ ОБНАРУЖЕН",
	scavDeviceBootError = "СБОЙ СВЯЗИ С ЧИПОМ", scavDeviceCheck = "ПЛАНОВАЯ ДИАГНОСТИКА ЗАВЕРШЕНА",
	scavDeviceEat = "РЕКОМЕНДУЕТСЯ ПРИЁМ ПИЩИ", scavDevice50Hz = "ЧАСТОТА 50 ГЦ",
	scavDeviceForm = "ФОРМА №3-МЕД", scavDeviceFile = "КАРТОЧКА НАБЛЮДЕНИЯ",
	scavDeviceSerial = "ЛИЧНОЕ ДЕЛО №%06d", scavDeviceStamp = "УЧЁТ",
	scavDeviceMove = "Расположение показаний", scavDeviceMoveHint = "Перетащите панель за заголовок.",
	scavDeviceReset = "Сбросить позицию", scavDeviceSave = "Сохранить",
	optScavhudMinimum = "Краткие показания", optScavhudContrast = "Контраст и знаки состояния",
	optScavhudOpacity = "Непрозрачность показаний", optScavhudHum = "Гул прибора",
	scavTonometerName = "Тонометр", scavTonometerDesc = "Открывает канал артериального давления при наличии телеметрии.",
	scavPDAName = "КПК «Регистратор»", scavPDADesc = "Выводит часы и календарь на терминал.",
	scavModuleName = "Извлечённый модуль чипа", scavModuleDesc = "Отсоединённый модуль. Персональный доступ стёрт.",
	scavModuleImplant = "Установить себе", scavModuleDenied = "Нужны совместимый модуль, хирургический набор и свободное место под чип.",
	scavTonometer = "ТОНОМЕТР", scavPressureValue = "%d/%d мм рт. ст.", scavPulseOnly = "%d уд/мин",
	scavTonometerMissing = "НЕ ПОДКЛЮЧЁН", scavDosimeterChannel = "ДОЗИМЕТР ДП-5",
	scavJournal = "Журнал событий", scavJournalEmpty = "В этом разделе пока нет записей.",
	scavJournalAll = "Все записи", scavJournalCity = "Город", scavJournalMedical = "Медицина", scavJournalChip = "Чип",
	scavLogPenetrating = "Проникающее ранение", scavLogBlunt = "Тупая травма", scavLogFall = "Травма при падении",
	scavLogBlast = "Взрывная травма", scavLogBurn = "Ожог", scavLogRadiation = "Радиационное воздействие",
	scavLogTreatment = "Оказана помощь", scavLogTourniquet = "Наложен жгут", scavLogScan = "Сканирование завершено",
	scavLogChipDamage = "Чип повреждён", scavLogChipOut = "Чип извлечён", scavLogChipIn = "Чип установлен",
	scavScan = "Подключить сканер", scavScanTitle = "МЕДИЦИНСКОЕ СКАНИРОВАНИЕ",
	scavScanConsent = "%s предлагает провести медицинское сканирование.",
	scavScanRunning = "ИДЁТ СКАНИРОВАНИЕ… %d%%", scavScanAccept = "Согласиться", scavScanCancel = "Отмена",
	scavScanWait = "Ожидание согласия пациента…", scavScanDenied = "Для сканирования нужен свободный пациент рядом и медицинский сканер.",
	scavScanEnded = "Сканирование прервано.", scavScanReady = "Отчёт доступен в медосмотре 50 секунд.",
	scavScanPatientDone = "Сканирование завершено."
}
med.terminal.language = language
ix.lang.AddTable("russian", language)
ix.lang.AddTable("english", language)

function med.HasTerminalDevice(state, name)
	return state and bit.band(state.devices or 0, med.terminal.devices[name]) ~= 0
end
