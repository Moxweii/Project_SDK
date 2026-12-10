-- Проверка 3D2D-навигации без курсора, видимости по дистанции и работы реестра.
local root = "gamemodes/project_sdk/schema/"
local registryRoot = root .. "plugins/city78_registry/"
SERVER = false
PLUGIN = {}
local noop = function() end
local callbacks, packet, sent, drawn = {}, {}, {}, {}
local time, x, y, visualMode, escape, blocked = 0, 250, 240, 0, false, false
local function read() return table.remove(packet, 1) end
function IsValid(value) return value and not value.invalid end
function Color(r, g, b, a) return {r = r, g = g, b = b, a = a or 255} end
function Material() return {} end
function GetGlobalInt() return visualMode end
function GetGlobalString(_, default) return default end
function RealTime() return time end
function math.Clamp(n, a, b) return math.min(b, math.max(a, n)) end
function math.Approach(a, b, d) return a < b and math.min(a + d, b) or math.max(a - d, b) end
function table.Empty(t) for k in pairs(t) do t[k] = nil end end
local vec = {}
vec.__index = vec
function Vector(x, y, z) return setmetatable({x = x or 0, y = y or 0, z = z or 0}, vec) end
function vec.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function vec:Dot(v) return self.x * v.x + self.y * v.y + self.z * v.z end
function vec:DistToSqr(v) return (self.x - v.x) ^ 2 + (self.y - v.y) ^ 2 + (self.z - v.z) ^ 2 end
angle_zero = {}
function WorldToLocal() return Vector(x * ix.wagtailStation.scale, -y * ix.wagtailStation.scale, 0) end
function string:utf8sub(a, b)
	return self:sub(utf8.offset(self, a), (utf8.offset(self, b + 1) or #self + 1) - 1)
end
file = {Exists = function() return true end}
net = {Receive = function(channel, fn) callbacks[channel] = fn end, ReadUInt = read, ReadEntity = read,
	ReadBool = read, ReadFloat = read, ReadString = read, ReadInt = read,
	Start = function(channel) sent[#sent + 1] = {channel} end,
	WriteUInt = function(n) table.insert(sent[#sent], n) end, SendToServer = noop}
local modeNames = {"ПЕРЕБОЙ СЕТИ", "КРАСНАЯ ТРЕВОГА", "СНЕЖНОЕ ПРЕДУПРЕЖДЕНИЕ", "ПРАЗДНИЧНЫЙ ЭФИР"}
ix = {util = {Include = function(name) if name ~= "sv_plugin.lua" then dofile(registryRoot .. name) end end},
	option = {Get = function(_, default) return default end}, gui = {},
	faction = {Get = function() return {name = "Галактический Союз"} end},
	wagtailServiceUI = {CityMode = function()
		if modeNames[visualMode] then return {label = modeNames[visualMode], color = Color(1, 1, 1)} end
	end}}
input = {IsKeyDown = function() return escape end}
util = {IntersectRayWithPlane = function() return Vector() end, TraceLine = function() return {Hit = blocked} end}
surface = {CreateFont = noop, SetDrawColor = noop, DrawRect = noop, DrawOutlinedRect = noop, DrawLine = noop,
	SetMaterial = noop, DrawTexturedRect = noop, SetFont = noop, GetTextSize = function(s) return (utf8.len(s) or #s) * 8 end,
	GetAlphaMultiplier = function() return 1 end, SetAlphaMultiplier = noop, PlaySound = noop}
draw = {SimpleText = function(value) assert(type(value) == "string") drawn[value] = true end}
cam = {Start3D2D = noop, End3D2D = noop}
local playerPos, eyeDir = Vector(500, 0, 0), Vector(-1, 0, 0)
function EyePos() return playerPos end
local player = {GetPos = EyePos, EyePos = EyePos, Alive = function() return true end,
	EyeAngles = function() return {Forward = function() return eyeDir end} end}
function LocalPlayer() return player end

dofile(root .. "libs/sh_station_screen.lua")
dofile(root .. "libs/cl_inventory_theme.lua")
dofile(root .. "libs/cl_station_screen.lua")
dofile(registryRoot .. "sh_plugin.lua")
local screen, registry = ix.wagtailStation, ix.cityRegistry
local inventory = ix.wagtailInventoryTheme
assert(screen.color.base == inventory.matte and screen.color.edge == inventory.colors.slotEdge)
assert(screen.color.accent == inventory.colors.green and screen.color.news == inventory.colors.copper)
local status = registry.states
local terminal = {GetDepartment = function() return 1 end, GetClass = function() return registry.entity end,
	GetPos = function() return Vector() end}
screen.Surface = function() return Vector(), {Up = function() return Vector(1, 0, 0) end} end
local function receive(code, id, ...)
	packet = {code, terminal, id, 1, ...}
	callbacks[registry.state]()
	assert(#packet == 0)
end
local function click(px, py)
	x, y = px, py
	return PLUGIN:PlayerBindPress(player, "+use", true)
end

registry.Draw(terminal)
assert(terminal.wagtailScreenFade == 0)
playerPos, time = Vector(60, 0, 0), 0.1
registry.Draw(terminal)
assert(terminal.wagtailScreenFade > 0 and terminal.wagtailScreenFade < 1 and drawn["E   ·   ПОДКЛЮЧИТЬСЯ"])
assert(screen.Aim(player, terminal, registry.distance, true))
eyeDir = Vector(1, 0, 0)
assert(not screen.Aim(player, terminal, registry.distance, true))
eyeDir = Vector(-1, 0, 0)
playerPos, time = Vector(500, 0, 0), 0.2
registry.Draw(terminal)
assert(terminal.wagtailScreenFade == 0 and not screen.Aim(player, terminal, registry.distance))

playerPos, time = Vector(60, 0, 0), 0.4
receive(status.granted, 21, "Оператор")
registry.Draw(terminal)
assert(PLUGIN:HUDShouldDraw() == false and PLUGIN:PreDrawViewModel() == true)
assert(drawn["ДОСТУП РАЗРЕШЁН"] and drawn["Оператор"] and drawn["Галактический Союз"])
receive(status.records, 21, 1, 77, "Лев", "Г1", 5, true, 1, -1, 96, 26, 10, 8, 2)
registry.Draw(terminal)
assert(drawn["СИГНАЛЫ"] and drawn["Вне карты"] and drawn["Последний сигнал · 96 с"])
assert(not click(400, 293), "blank area must not capture E")
assert(click(156, 80))
registry.Draw(terminal)
assert(drawn["ОЛ"] and drawn["26"])
for mode, title in ipairs(modeNames) do
	visualMode = mode
	registry.Draw(terminal)
	assert(drawn[title])
end
blocked = true
assert(not click(510, 80), "wall must block actions")
blocked = false
assert(click(510, 80) and sent[#sent][1] == registry.service and sent[#sent][2] == 21)
assert(click(550, 27) and sent[#sent][1] == registry.input and sent[#sent][2] == 21)
assert(not registry.IsFocused() and PLUGIN:HUDShouldDraw() == nil)
receive(status.denied, 22)
registry.Draw(terminal)
assert(drawn["ДОСТУП ЗАКРЫТ"] and drawn["Терминал доступен только своей фракции."])
escape = true
PLUGIN:Think()
assert(sent[#sent][2] == 22 and not registry.IsFocused())
PLUGIN:OnUnload()
print("Wagtail screen: 3D2D display, fade, E hit areas, walls, access, records, public alerts and exit passed.")

-- Прямой выбор жилья проходит через те же защищённые серверные действия, что форма.
local civil = {GetID = function() return 100 end, GetName = function() return "Житель" end}
player.GetCharacter = function() return civil end
escape, visualMode = false, 0
terminal.GetClass = function() return "wagtail_city_civic" end
ix.util.WrapText = function(line) return {line} end
ix.currency = {Get = function() return "0,50 ₽" end}
ix.wagtailServiceUI.Scale = function(n) return n end
ix.wagtailServiceUI.font = {}
ix.wagtailServiceUI.Rect = noop
ix.wagtailServiceUI.Frame = function() error("Терминал должен оставаться в пространстве карты") end
ix.wagtailCity = {
	action = "cityAction", snapshot = "citySnapshot", closeScreen = "cityClose", config = {
		range = 125, session = 45, stations = {civic = {name = "Гражданский терминал"}},
		civic = {tariffs = {housing = 0.5}}, archive = {noteBytes = 560}, maxInput = 160
	}
}
local city = ix.wagtailCity
hook = {Add = noop, Remove = noop}
net.ReadTable = read
net.WriteString = net.WriteUInt
function string.Trim(value) return value:match("^%s*(.-)%s*$") end
KEY_ENTER = 64
local entry
vgui = {Create = function(class)
	assert(class == "DTextEntry", "Видимое окно не должно открываться")
	entry = {SetSize = noop, SetPos = noop, SetMultiline = noop, SetUpdateOnType = noop, SetValue = noop,
		MakePopup = noop, SetKeyboardInputEnabled = noop, RequestFocus = noop,
		SetMouseInputEnabled = function(_, enable) assert(not enable) end,
		SetAlpha = function(_, alpha) assert(alpha == 0) end,
		Remove = function(self) self.invalid = true end}
	return entry
end}
PLUGIN = {}
dofile(root .. "plugins/city78_services/cl_panel.lua")
dofile(root .. "plugins/city78_services/cl_station.lua")
local civicData = {
	id = 26, screen = terminal, screenStation = "civic", funds = {"7,50 ₽", "3,11 ₽"}, title = "Гражданский терминал",
	actions = {{"civicHousing", "Подать заявку на жильё"}, {"civicPatrol", "Вызвать патруль МС"},
		{"permit", "Получить пропуск", "Выберите срок"}, {"appeal", "Подать апелляцию", "Укажите основание"}},
	choices = {civicHousing = {{"dorm", "Общежитие Слободы · от уровня 1"}},
		permit = {{"day", "Суточный пропуск · бесплатно"}, {"week", "Недельный · 20,00 ₽"}}}
}
local function received(data)
	packet = {data}
	callbacks[city.snapshot]()
end
local function press(px, py)
	city.DrawScreen(terminal)
	return click(px, py)
end
received(civicData)
assert(press(410, 195))
city.DrawScreen(terminal)
assert(drawn["БАЛАНС И НАЧИСЛЕНИЯ"] and drawn["3,11 ₽"])
assert(press(90, 280) and press(110, 97))
city.DrawScreen(terminal)
assert(drawn["ЗАЯВКА НА ЖИЛЬЁ"] and drawn["ЖИЛФОНД · СБОР ЗА ПОДАЧУ  0,50 ₽"])
assert(press(110, 124) and press(440, 280))
assert(sent[#sent][1] == city.action and sent[#sent][2] == 26 and sent[#sent][3] == "civicHousing" and sent[#sent][4] == "dorm")
local submitted = #sent
assert(press(440, 280) and #sent == submitted)
civicData.notice = "Заявка принята."
received(civicData)
city.DrawScreen(terminal)
assert(drawn["Заявка принята."] and drawn["ОТВЕТ ДИСПЕТЧЕРСКОЙ"])
assert(press(90, 280) and press(110, 139))
assert(press(110, 147) and press(110, 85) and press(440, 280))
assert(sent[#sent][3] == "permit" and sent[#sent][4] == "day" and drawn["Суточный пропуск · бесплатно"])
civicData.notice = "Пропуск выдан."
received(civicData)
assert(press(90, 280) and press(90, 280))
assert(press(430, 232) and press(110, 234))
assert(press(110, 150))
entry:OnValueChange("Прошу пересмотреть взыскание.")
entry:OnKeyCodeTyped(KEY_ENTER)
assert(entry.invalid)
assert(press(440, 280))
assert(sent[#sent][3] == "appeal" and sent[#sent][4] == "Прошу пересмотреть взыскание.")
assert(city.HasScreenSession(terminal))
received({id = 26, screenClosed = true})
assert(not city.HasScreenSession(terminal))

terminal.GetClass = function() return registry.entity end
received({id = 27, title = "Канцелярия", screen = terminal, screenOffice = true,
	actions = {{"officePost", "Запись ведомства", "Текст записи"}}, lines = {"Запланирован обход."}})
assert(city.HasScreenSession(terminal))
registry.Draw(terminal)
assert(drawn["ОПЕРАЦИИ"] and drawn["Запись ведомства"])
assert(press(90, 280) and not city.HasScreenSession(terminal))
assert(sent[#sent][1] == city.closeScreen and sent[#sent][2] == 27)
print("Wagtail civic display: housing, Russian permit choices, text entry, office projection and server revocation passed.")
