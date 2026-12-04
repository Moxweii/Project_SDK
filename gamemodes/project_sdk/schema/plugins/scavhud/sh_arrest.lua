local med = PLUGIN.medical

med.arrest = {update = "wagtailArrestState", request = "wagtailArrestChoice", window = 55, rescue = 5, range = 104}
local ru = {
	scavArrestTitle = "ОСТАНОВКА КРОВООБРАЩЕНИЯ", scavArrestDamaged = "ТЕЛЕМЕТРИЯ ПРЕРВАНА",
	scavArrestFinal = "РЕАНИМАЦИЯ НЕДОСТУПНА", scavArrestWindow = "Окно реанимации · %d сек.",
	scavArrestRespawn = "Возрождение · %d сек.", scavArrestRescue = "Идёт реанимация…",
	scavArrestInteract = "[E] РЕАНИМИРОВАТЬ",
	scavArrestStarted = "Реанимация начата.", scavArrestHelp = "Пациент стабилизирован.",
	scavArrestAbort = "Реанимация прервана.", scavArrestDenied = "Нужны медицинский допуск и аптечка АИ-2.",
	scavArrestShutdown = "Отключить чип", scavArrestDestroy = "Взорвать чип",
	scavArrestConfirm = "Окно реанимации закроется. Подтвердите действие.",
	scavArrestRespawnButton = "Возродиться",
	scavArrestRespawnConfirm = "Окно реанимации закроется. Возродиться раньше?",
	scavArrestYes = "Подтвердить", scavArrestNo = "Отмена",
	scavArrestChangeDenied = "Смена персонажа доступна после возрождения.",
	scavLogArrest = "Остановка кровообращения", scavLogResuscitated = "Проведена реанимация",
	scavLogChipShutdown = "Чип отключён владельцем", scavLogChipBurn = "Служебный чип уничтожен"
}
ix.lang.AddTable("russian", ru)
ix.lang.AddTable("english", ru)
