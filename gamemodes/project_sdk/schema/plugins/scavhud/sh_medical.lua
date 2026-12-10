local med = PLUGIN.medical

local ru = {
	scavTail = "Хвост", scavPartStable = "Без заметных повреждений", scavPartHurt = "Замечено повреждение",
	scavPartCritical = "Тяжёлое повреждение", scavInstincts = "ИНСТИНКТЫ", scavInstinctCalm = "Спокойствие",
	scavInstinctAlert = "Настороженность", scavInstinctStress = "Стресс",
	scavNoSignal = "НЕТ СИГНАЛА", scavChipAbsent = "БЕЗ ЧИПА", scavChipDamaged = "ЧИП ПОВРЕЖДЁН",
	scavChipOffline = "СИГНАЛ ПРЕРВАН", scavTelemetryError = "ERR", scavWeightLight = "Лёгкая нагрузка",
	scavFeelBloodNormal = "Кровопотеря не ощущается", scavFeelPulseNormal = "Пульс прощупывается",
	scavFeelTempNormal = "Озноба нет", scavFeelBreathNormal = "Дыхание ровное",
	scavWeightHeavy = "Тяжёлая нагрузка", scavDosimeter = "Дозиметр", scavDosimeterDesc = "Позволяет читать дозу без телеметрии чипа.",
	scavContextTitle = "ИНТЕРФЕЙС УПРАВЛЕНИЯ", scavContextCamera = "Камера",
	scavContextExam = "Медосмотр", scavContextHudTab = "Показания", scavContextCloseSymbol = "×",
	scavContextThirdPerson = "Третье лицо", scavContextDistance = "Дистанция", scavContextShoulder = "Плечо",
	scavContextCameraLocked = "Камера отключена сервером", scavContextVehicle = "Камера занята транспортом",
	scavContextCameraHint = "Смещение плеча влево и вправо", scavContextMoney = "Деньги",
	scavContextAmount = "Сумма в рублях, например 12,50", scavContextFunds = "Недостаточно наличных",
	scavContextDrop = "Выбросить деньги", scavContextConfirm = "Выбросить %s?", scavContextCancel = "Отмена",
	scavContextVoice = "Речь", scavContextVoiceHint = "Громкость местной речи",
	scavContextVoiceLocked = "Голос отключён сервером", scavContextWhisper = "Шёпот",
	scavContextNormal = "Обычная речь", scavContextYell = "Крик", scavContextCondition = "Состояние",
	scavContextLower = "Опустить оружие", scavContextAlreadyLowered = "Оружие уже опущено",
	scavContextHands = "Действие недоступно в текущем состоянии", scavContextHud = "Настройки показаний",
	scavContextHudToggle = "Показывать показания", scavContextStress = "Самообладание",
	scavAmbient = "ТЕМП. СРЕДЫ", scavStress = "НАСТРОЕНИЕ",
	scavStressCalm = "Спокойно", scavStressConcern = "Тревожно", scavStressCritical = "Сильное напряжение",
	scavCategory = "Терминал / ScavHUD", scavTitle = "МЕДИЦИНСКИЙ ОСМОТР",
	scavMonitor = "МЕДБЛОК / МОНИТОР", scavBody = "ОСМОТР", scavApply = "ПРИМЕНИТЬ",
	scavHead = "Голова", scavChest = "Грудь", scavStomach = "Живот",
	scavLeftArm = "Левая рука", scavRightArm = "Правая рука", scavLeftLeg = "Левая нога", scavRightLeg = "Правая нога",
	scavBruise = "Ушиб", scavBleed = "Кровотечение", scavHeavy = "Сильное кровотечение",
	scavFracture = "Перелом", scavBurn = "Ожог", scavBandaged = "Повязка", scavSplinted = "Шина", scavTourniquet = "Жгут",
	scavFrostbite = "Обморожение", scavFrostEars = "Обморожение ушей", scavFrostTail = "Обморожение хвоста",
	scavNoWounds = "Видимых повреждений нет.", scavNoSupplies = "Подходящих средств нет.",
	scavPartHealth = "Состояние участка  %d%%", scavObserve = "Доступен внешний осмотр",
	scavDiagnostic = "Диагностический доступ", scavUnavailable = "Данные недоступны.",
	scavNoChip = "ЧИП ОТСУТСТВУЕТ", scavVitals = "ПОКАЗАТЕЛИ",
	scavChipActive = "СВЯЗЬ ЕСТЬ", scavChipLocked = "ЗАБЛОКИРОВАН", scavChipJammed = "СИГНАЛ ПОДАВЛЕН",
	scavChipG1 = "Гражданин", scavChipG2 = "Работник", scavChipBio = "Биоформа",
	scavChipS1 = "Страж", scavChipS2 = "Администратор", scavChipS3 = "Элита",
	scavChipDescription = "%s «%s» / %s", scavChipTag = "%s / №%d",
	scavChipSet = "Выдать, снять или изменить состояние учётного чипа.",
	scavChipUpdated = "Учётная запись чипа обновлена.",
	scavChipInvalid = "Коды: g1, g2, bio, s1, s2, s3, default, none. Состояния: ok, damaged, locked, jammed.",
	scavChipWait = "Подключение медблока…", scavChipLine = "Состояние", scavLookRegistry = "[%s] Терминал %s",
	scavHudChipLocked = "ЧИП ЗАБЛОКИРОВАН", scavHudChipJammed = "СИГНАЛ ЧИПА ПОДАВЛЕН",
	scavSignalOK = "Критических отметок нет", scavSignalBlood = "Потеря крови",
	scavSignalVitals = "Отклонение показателей", scavSignalDose = "Повышенная доза",
	scavSignalCritical = "Требуется осмотр", scavSignalUnconscious = "Сознание потеряно",
	scavSelf = "САМООСМОТР", scavExamKey = "[%s] Медосмотр",
	scavFeelStill = "Пока ничего не беспокоит.", scavFeelDead = "Пульс не прощупывается.",
	scavFeelBlackout = "Темнеет в глазах.", scavFeelFaint = "Холодный пот. Ватные ноги.",
	scavFeelBlood = "Одежда липнет к телу.", scavFeelBreath = "Не хватает воздуха.",
	scavFeelLimp = "Больно опираться на ногу.", scavFeelHead = "Шумит в ушах.",
	scavFeelPain = "Боль мешает сосредоточиться.", scavFeelChills = "Трясёт от озноба.",
	scavFeelSick = "Подступает тошнота.", scavFeelWeak = "Тяжело держаться на ногах.",
	scavFeelThirst = "Пересохло во рту.", scavFeelHunger = "Сводит желудок.",
	scavFeelTired = "Нужно перевести дух.", scavFeelArm = "Рука плохо слушается.",
	scavFeelBurn = "Кожу жжёт.",
	scavCondition = "СОСТОЯНИЕ", scavBlood = "КРОВЬ", scavBloodRate = "КРОВОПОТЕРЯ", scavTemp = "ТЕМПЕРАТУРА",
	scavFood = "СЫТОСТЬ", scavWater = "ЗАПАС ВОДЫ", scavWeight = "ВЕС", scavStamina = "ВЫНОСЛИВОСТЬ",
	scavRadiation = "ДОЗА", scavBreath = "ДЫХАНИЕ", scavPulse = "ПУЛЬС / АД",
	scavPain = "БОЛЬ", scavInfection = "ИНФЕКЦИЯ", scavToxins = "ТОКСИНЫ", scavConscious = "СОЗНАНИЕ",
	scavVitalsLine = "Кровь %.2f л  |  %d уд/мин  |  %d%% O2", scavPressureLine = "АД %d/%d  |  %.1f °C  |  боль %d%%",
	scavSystemsLine = "Инфекция %d%%  |  токсины %d%%  |  сознание %d%%",
	scavIDLine = "%d см · %d кг · %d лет · №%d", scavPct = "%d%%", scavLitres = "%.2f л",
	scavExtractTitle = "Извлечь чип", scavExtractStop = "Остановить сцену",
	scavExtractAsk = "%s запрашивает согласие на игровое извлечение чипа. Сцену можно остановить в любой момент.",
	scavExtractRisk = "Разрешаю лёгкое игровое осложнение при провале",
	scavExtractAccept = "Согласиться", scavExtractDecline = "Отказаться",
	scavExtractWaiting = "Ожидаем согласия пациента.", scavExtractUnderway = "Врач проходит маршрут извлечения.",
	scavExtractHint = "Зажмите ЛКМ и ведите курсор от точки 1 к точке 8. Красные зоны отнимают попытки.",
	scavExtractStatus = "Осталось %d сек.  ·  Допустимо ошибок: %d",
	scavExtractDone = "Чип извлечён.", scavExtractFailed = "Процедура сорвалась. Чип остался установленным.",
	scavExtractCanceled = "Сцена извлечения остановлена.", scavExtractDeclined = "Пациент отказался от процедуры.",
	scavExtractExpired = "Время на процедуру или согласие истекло.",
	scavExtractComplication = "Процедура сорвалась. Чип остался установленным. Появилось лёгкое кровотечение.",
	scavExtractDoctorDenied = "Для извлечения нужен допуск врача и хирургический набор. Освободите руки и подойдите к пациенту.",
	scavExtractChipDenied = "В этой процедуре можно извлечь только установленный УЧИ-Г1 или УЧИ-Б.",
	scavBloodLoss = "%.2f л/мин", scavDegrees = "%.1f °C", scavKilos = "%.1f/%.1f кг",
	scavDose = "%d мкЗв", scavBreathValue = "%d / %d%% O2", scavPulseValue = "%d | %d/%d",
	scavAmmo = "%s  |  %d / %d", scavReserve = "%s  |  %d",
	scavAsystole = "АСИСТОЛИЯ", scavEKG = "ЭКГ", scavAlert = "Критическое состояние!",
	scavNausea = "Мутит. Сильная слабость.", scavVomit = "Приступ рвоты.",
	scavRecord = "> ЗАПИСЬ  %s", scavLook = "[E] ОСМОТРЕТЬ", scavInspect = "Осмотреть",
	scavAction = "Полевое лечение", scavDone = "Обработка завершена.",
	scavCancel = "Обработка прервана.", scavDenied = "Применить средство сейчас нельзя.",
	scavUse = "Применить", scavScreen = "Открыть медтерминал.", scavMedSet = "Изменить игровой медицинский показатель.",
	scavMedHeal = "Сбросить травмы и восстановить состояние.", scavMedInfo = "Показать показатели персонажа.",
	scavInvalid = "Неизвестный показатель или персонаж вне игры.", scavUpdated = "Медицинская запись обновлена.",
	scavAdmin = "%s | кровь %d мл | пульс %d | температура %.1f °C | доза %d мкЗв",
	scavBandageName = "Бинт", scavBandageDesc = "Полевая повязка. Ослабляет кровотечение на выбранном участке.",
	scavTourniquetName = "Жгут", scavTourniquetDesc = "Останавливает кровотечение на конечности.",
	scavSplintName = "Шина", scavSplintDesc = "Фиксирует перелом руки или ноги.",
	scavKitName = "Аптечка АИ-2", scavKitDesc = "Обрабатывает ушибы и лёгкие раны.",
	scavPainName = "Обезболивающее", scavPainDesc = "Снижает боль на ограниченное время.",
	scavAntibioticName = "Антибиотик", scavAntibioticDesc = "Снижает уровень инфекции.",
	scavAntiradName = "Антирад", scavAntiradDesc = "Снижает накопленную игровую дозу.",
	scavAdrenalineName = "Адреналин", scavAdrenalineDesc = "Временно повышает сознание при шоке.",
	scavSalineName = "Физраствор", scavSalineDesc = "Восстанавливает объём жидкости и снимает часть жажды.",
	scavSurgeryName = "Хирургический набор", scavSurgeryDesc = "Устраняет тяжёлые повреждения выбранного участка.",
	scavScannerName = "Диагностический прибор", scavScannerDesc = "Открывает внутренние показатели при осмотре.",
	scavPlayer = "Персонаж", scavDepartment = "Подразделение", scavJob = "Должность", scavPing = "Пинг",
	scavSearch = "Поиск по списку", scavFile = "ЛИЧНОЕ ДЕЛО", scavFaction = "Фракция",
	scavSkill = "Медицина", scavSkillDesc = "Навык полевой диагностики. Открывает внутренние показатели при уровне 35.",
	scavCash = "Наличные", scavRank = "Звание", scavSkills = "АТРИБУТЫ", scavMedical = "Медицина",
	scavInventory = "Инвентарь", scavEquipment = "Экипировка", scavOnPerson = "При себе", scavPockets = "Сумки и карманы",
	scavLoad = "Нагрузка", scavGridCells = "Занято %d из %d", scavArmor = "Броня %d",
	scavEquipmentEmpty = "Экипированных предметов нет", scavUnassigned = "Снаряжение",
	scavOutfit = "Одежда", scavWeapon = "Оружие", scavSidearm = "Кобура", scavMainWeapon = "Основное оружие",
	scavEquippedItem = "Экип.",
	scavMissing = "—", scavOnline = "Дежурный список  %d/%d",
	optScavhudEnabled = "Экран показаний", optScavhudEffects = "ЭЛТ и шум", optScavhudScale = "Размер показаний",
	optScavhudPosition = "Положение показаний", optScavhudSounds = "Звуки терминала",
	optScavhudColor = "Цвет фосфора", optScavhudShowECG = "ЭКГ в медицинском осмотре",
	optScavhudMedKey = "Клавиша осмотра", scavGreen = "Зелёный", scavAmber = "Янтарный", scavBlue = "Синий",
	scavLeft = "Слева внизу", scavRight = "Справа внизу", scavTopLeft = "Слева вверху"
}
ix.lang.AddTable("russian", ru)
ix.lang.AddTable("english", ru)

med.fields = {
	{"blood", 13, 5000}, {"loss", 13, 0}, {"temp", 10, 366}, {"pulse", 8, 78},
	{"sys", 8, 120}, {"dia", 8, 80}, {"spo", 7, 100}, {"breath", 6, 16}, {"dose", 25, 0},
	{"pain", 7, 0}, {"conscious", 7, 100}, {"food", 7, 100}, {"water", 7, 100}, {"toxins", 7, 0},
	{"infection", 7, 0}, {"condition", 7, 100}, {"dead", 1, 0}, {"chipType", 3, 0}, {"chipStatus", 3, 0},
	{"symptoms", 16, 0}, {"motion", 7, 100}, {"instinct", 2, 0}, {"load", 32, 0}, {"wellbeing", 28, 0}
}
med.flags = {{"bruise", "scavBruise"}, {"fracture", "scavFracture"}, {"burn", "scavBurn"},
	{"bandage", "scavBandaged"}, {"splint", "scavSplinted"}, {"tourniquet", "scavTourniquet"}, {"frost", "scavFrostbite"}}
med.partBits = 9 + #med.flags
med.channels = {state = "scavhudStateV6", resync = "scavhudResync", treat = "scavhudApplyV2", inspect = "scavhudInspect"}

function med.New(saved, race)
	saved = istable(saved) and saved or {}
	local profile = med.Race(race)
	local state = {parts = {}, race = profile.id}
	if med.RestoreSurvival then med.RestoreSurvival(state, saved) end
	for _, field in ipairs(med.fields) do
		local id, bits, initial = unpack(field)
		state[id] = math.Clamp(tonumber(saved[id]) or profile[id] or initial, 0, 2 ^ bits - 1)
	end
	for _, definition in ipairs(profile.parts) do
		local old = istable(saved.parts) and saved.parts[definition.id]
		old = istable(old) and old or {}
		local part = {hp = math.Clamp(tonumber(old.hp) or 100, 0, 100), bleed = math.Clamp(math.floor(tonumber(old.bleed) or 0), 0, 2)}
		for _, flag in ipairs(med.flags) do part[flag[1]] = old[flag[1]] == true end
		state.parts[definition.id] = part
	end
	return state
end

function med.PartCode(part, visual, descriptive)
	local bits = 0
	for i, flag in ipairs(med.flags) do
		if part[flag[1]] then bits = bits + 2 ^ (i - 1) end
	end
	local health = visual and (descriptive and (part.hp < 30 and 2 or part.hp < 90 and 1 or 0) or 0) or math.Round(part.hp)
	return health + part.bleed * 128 + bits * 512
end

function med.DecodePart(part, code, visual, descriptive)
	part.hp = not visual and code % 128 or nil
	part.severity = descriptive and code % 128 or nil
	part.bleed = math.floor(code / 128) % 4
	for i, flag in ipairs(med.flags) do part[flag[1]] = bit.band(code, 2 ^ (8 + i)) ~= 0 end
end

function med.Hurt(state, id, amount, kind)
	local part = state.parts[id]
	if not part then return end
	part.hp = math.max(0, part.hp - amount * 0.75)
	state.pain = math.min(100, state.pain + amount * 0.5)
	if kind == "burn" then part.burn = true end
	if kind == "frost" then part.frost = true end
	if kind == "blunt" or kind == "fall" or kind == "blast" then part.bruise = true end
	if (kind == "fall" or kind == "blast" or kind == "blunt") and amount >= 24 then
		part.fracture, part.splint = true, false
	end
	if kind == "penetrating" or kind == "blast" then
		part.bleed = math.max(part.bleed, amount >= 25 and 2 or 1)
		part.bandage = false
	end
end

function med.Step(state, dt, now)
	local profile = med.Race(state.race)
	local loss, contamination = 0, 0
	for _, part in pairs(state.parts) do
		if part.bleed > 0 and not part.tourniquet then
			loss = loss + (part.bleed == 2 and 900 or 190)
		end
		if part.bleed > 0 and not part.bandage then contamination = contamination + 0.027 end
		if part.burn then contamination = contamination + 0.13 end
	end
	state.loss = loss
	state.blood = math.Clamp(state.blood + (loss == 0 and 1 or -loss / 60) * dt, 0, profile.blood)
	state.food = math.max(0, state.food - dt / 150)
	state.water = math.max(0, state.water - dt / 95)
	state.toxins = math.Clamp(state.toxins + (state.dose >= profile.rad.warn and 0.022 or -0.024) * dt, 0, 100)
	state.infection = math.Clamp(state.infection + (contamination > 0 and contamination or -0.035) * dt, 0, 100)
	state.pain = math.max(0, state.pain - dt * (now < (state.analgesiaUntil or 0) and 1.8 or 0.08))

	local deficit = math.max(0, 1 - state.blood / profile.blood)
	local shock = deficit >= 0.5
	local chest = (100 - state.parts.chest.hp) / 100
	local thermal = med.SurvivalTemperatureOffset and med.SurvivalTemperatureOffset(state) or 0
	state.temp = math.Approach(state.temp, profile.temp + thermal + state.infection * 0.36 - deficit * 18, dt * 0.4)
	state.pulse = math.Clamp(profile.pulse + deficit * 110 + state.pain * 0.25 + (shock and math.sin(now * 3) * 13 or 0), 30, 210)
	state.sys = math.max(28, 120 - deficit * 103)
	state.dia = math.max(16, 80 - deficit * 73)
	state.spo = math.Clamp(100 - deficit * 24 - chest * 21 - state.toxins * 0.12, 35, 100)
	state.breath = math.Clamp(16 + deficit * 20 + chest * 9 + state.infection * 0.06, 8, 48)
	state.conscious = shock and (now < (state.stimulantUntil or 0) and 35 or 0)
		or math.Clamp(100 - deficit * 76 - state.toxins * 0.18, 30, 100)
end

med.symptoms = {"scavFeelDead", "scavFeelBlackout", "scavFeelFaint", "scavFeelBlood", "scavFeelBreath",
	"scavFeelLimp", "scavFeelHead", "scavFeelPain", "scavFeelArm", "scavFeelBurn", "scavFeelSick",
	"scavFeelChills", "scavFeelWeak", "scavFeelThirst", "scavFeelHunger", "scavFeelTired"}
local symptomBits = {}
for i, key in ipairs(med.symptoms) do symptomBits[key] = 2 ^ (i - 1) end

function med.HasSymptom(state, key)
	return bit.band(state.symptoms or 0, symptomBits[key]) ~= 0
end

function med.SymptomMask(state, stamina)
	if state.dead == 1 then return symptomBits.scavFeelDead end
	if state.conscious <= 0 then return symptomBits.scavFeelBlackout end
	local profile, parts, mask = med.Race(state.race), state.parts, 0
	local function mark(key, yes)
		if yes then mask = mask + symptomBits[key] end
	end
	mark("scavFeelFaint", state.blood < profile.blood * 0.7)
	mark("scavFeelBlood", state.loss > 0)
	mark("scavFeelBreath", state.spo < 92)
	mark("scavFeelLimp", (parts.l_leg.fracture and not parts.l_leg.splint) or (parts.r_leg.fracture and not parts.r_leg.splint))
	mark("scavFeelHead", parts.head.hp < 68)
	mark("scavFeelPain", state.pain > 39)
	mark("scavFeelArm", (parts.l_arm.fracture and not parts.l_arm.splint) or (parts.r_arm.fracture and not parts.r_arm.splint))
	for _, part in pairs(parts) do
		if part.burn then mark("scavFeelBurn", true) break end
	end
	mark("scavFeelSick", state.dose >= profile.rad.warn or state.toxins > 24 or (state.survival and state.survival.stomach >= 22))
	mark("scavFeelChills", math.abs(state.temp - profile.temp) >= 13 or state.infection >= 36)
	mark("scavFeelWeak", state.condition < 70)
	mark("scavFeelThirst", state.water < 45)
	mark("scavFeelHunger", state.food < 40)
	mark("scavFeelTired", stamina < 35)
	return mask
end

local function limb(id)
	return id == "l_arm" or id == "r_arm" or id == "l_leg" or id == "r_leg"
end

med.treatments = {
	scav_bandage = {name = "scavBandageName", desc = "scavBandageDesc", time = 3, weight = 0.12,
		can = function(s, p) return p.bleed > 0 and not p.tourniquet end,
		apply = function(s, p) p.bleed, p.bandage = p.bleed - 1, true end},
	scav_tourniquet = {name = "scavTourniquetName", desc = "scavTourniquetDesc", time = 3, weight = 0.14,
		can = function(s, p, id) return limb(id) and p.bleed > 0 and not p.tourniquet end,
		apply = function(s, p) p.tourniquet = true end},
	scav_splint = {name = "scavSplintName", desc = "scavSplintDesc", time = 5, weight = 0.45,
		can = function(s, p, id) return limb(id) and p.fracture and not p.splint end,
		apply = function(s, p) p.splint = true end},
	scav_ai2 = {name = "scavKitName", desc = "scavKitDesc", time = 5, weight = 0.46,
		can = function(s, p) return (p.hp and p.hp < 100 or p.bruise or p.frost) and not p.fracture and p.bleed < 2 end,
		apply = function(s, p) p.hp, p.bruise, p.frost = math.min(100, p.hp + 25), false, false end, engineHealth = 15},
	scav_painkiller = {name = "scavPainName", desc = "scavPainDesc", time = 2, weight = 0.06, systemic = true,
		can = function(s) return s.pain ~= nil and s.pain >= 5 end,
		apply = function(s, p, now) s.pain, s.analgesiaUntil = math.max(0, s.pain - 42), now + 55 end},
	scav_antibiotic = {name = "scavAntibioticName", desc = "scavAntibioticDesc", time = 3, weight = 0.08, systemic = true,
		can = function(s) return s.infection ~= nil and s.infection >= 2 end,
		apply = function(s) s.infection = math.max(0, s.infection - 50) end},
	scav_antirad = {name = "scavAntiradName", desc = "scavAntiradDesc", time = 3, weight = 0.1, systemic = true,
		can = function(s) return s.dose ~= nil and s.dose >= 1000 end,
		apply = function(s) s.dose, s.toxins = math.max(0, s.dose - 150000), math.max(0, s.toxins - 25) end},
	scav_adrenaline = {name = "scavAdrenalineName", desc = "scavAdrenalineDesc", time = 2, weight = 0.07, systemic = true,
		can = function(s) return s.conscious ~= nil and s.conscious < 65 end,
		apply = function(s, p, now) s.stimulantUntil = now + 25 end},
	scav_saline = {name = "scavSalineName", desc = "scavSalineDesc", time = 7, weight = 0.55, systemic = true,
		can = function(s) return (s.blood and s.blood < med.Race(s.race).blood * 0.96) or (s.water and s.water < 88) end,
		apply = function(s) s.blood, s.water = math.min(med.Race(s.race).blood, s.blood + 480), math.min(100, s.water + 15) end},
	scav_surgical = {name = "scavSurgeryName", desc = "scavSurgeryDesc", time = 12, weight = 0.9,
		can = function(s, p) return p.burn or p.fracture or p.tourniquet or p.bleed == 2 end,
		apply = function(s, p)
			p.burn, p.fracture, p.splint, p.tourniquet, p.bleed, p.bandage = false, false, false, false, 0, true
			p.hp = math.min(100, p.hp + 32)
			s.pain = math.min(100, s.pain + 12)
		end, engineHealth = 10}
}

local legs = {"l_leg", "r_leg"}
function med.MoveFactor(state)
	if not state or state.dead == 1 then return 1 end
	if state.conscious <= 0 then return 0 end
	local factor = state.blood < med.Race(state.race).blood * 0.7 and 0.76 or 1
	local survival = state.survival
	if survival and med.thermal then
		local thermal = med.thermal
		if survival.cold >= thermal.severe then
			factor = factor * thermal.deepSlow
		elseif state.water <= 22 or state.food <= 18 or survival.cold >= thermal.weak or survival.heat >= thermal.weakHeat then
			factor = factor * thermal.lightSlow
		end
	end
	for _, id in ipairs(legs) do
		local part = state.parts[id]
		if part.fracture then factor = factor * (part.splint and 0.91 or 0.67) end
	end
	return factor
end

-- Предметы регистрируются в обеих областях. Идентификаторы пригодны для штатной выдачи Helix.
local itemModels = {
	scav_ai2 = "models/items/healthkit.mdl",
	scav_saline = "models/healthvial.mdl",
	scav_adrenaline = "models/healthvial.mdl",
	scav_medscanner = "models/props_lab/reciever01b.mdl",
	scav_tonometer = "models/props_lab/reciever01a.mdl",
	scav_pda = "models/props_lab/harddrive02.mdl",
	scav_dosimeter = "models/props_lab/tpplug.mdl",
	scav_chipmodule = "models/Items/combine_rifle_cartridge01.mdl"
}
local function register(id, treatment)
	local previous = ITEM
	local item = ix.item.Register(id, nil, false, nil, true)
	ITEM = previous
	item.name, item.description, item.category = ru[treatment.name] or (med.terminal and med.terminal.language[treatment.name]),
		ru[treatment.desc] or (med.terminal and med.terminal.language[treatment.desc]), "scavMedical"
	item.model, item.weight = itemModels[id] or "models/props_lab/box01a.mdl", treatment.weight
	if util.IsValidModel and not util.IsValidModel(item.model) then item.model = "models/items/healthkit.mdl" end
	function item:GetName() return CLIENT and L(treatment.name) or self.name end
	function item:GetDescription() return CLIENT and L(treatment.desc) or self.description end
	if not treatment.time then return item end

	item.functions.scavTreat = {
		name = "scavUse", icon = "icon16/heart.png",
		OnCanRun = function(instance) return not IsValid(instance.entity) and IsValid(instance.player) end,
		OnRun = function(instance)
			local client = instance.player
			local state = med.Get(client:GetCharacter())
			if not state then return false end
			for i, definition in ipairs(med.Race(state.race).parts) do
				if treatment.can(state, state.parts[definition.id], definition.id) then
					med.BeginTreatment(client, client, instance, i)
					return false
				end
			end
			client:NotifyLocalized("scavDenied")
			return false
		end
	}
end
function PLUGIN:InitializedPlugins()
	for id, treatment in pairs(med.treatments) do register(id, treatment) end
	if med.RegisterProvisions then med.RegisterProvisions() end
	register("scav_medscanner", {name = "scavScannerName", desc = "scavScannerDesc", weight = 0.75})
	register("scav_dosimeter", {name = "scavDosimeter", desc = "scavDosimeterDesc", weight = 0.22})
	if not med.terminal then return end
	register("scav_tonometer", {name = "scavTonometerName", desc = "scavTonometerDesc", weight = 0.40})
	register("scav_pda", {name = "scavPDAName", desc = "scavPDADesc", weight = 0.28})
	local module = register("scav_chipmodule", {name = "scavModuleName", desc = "scavModuleDesc", weight = 0.03})
	module.functions.scavImplant = {
		name = "scavModuleImplant", icon = "icon16/heart.png",
		OnCanRun = function(item) return not IsValid(item.entity) and IsValid(item.player) end,
		OnRun = function(item) return med.ImplantTerminalChip(item.player, item) end
	}
end
