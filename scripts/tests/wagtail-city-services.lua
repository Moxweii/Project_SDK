-- Чистый Lua: права учреждений, выдача, смены, события и хранение.
local root = "gamemodes/project_sdk/schema/plugins/city78_services/"
local currentTime, dateTime, realTime = 0, 9 * 3600, 100000
local clients, handlers, payloads, timers, definitions, globals = {}, {}, {}, {}, {}, {}
local pending, input, saved, sirens

SERVER = true
MASK_SHOT, MASK_SOLID_BRUSHONLY = 1, 2
function CurTime() return currentTime end
os.time = function() return realTime end
function IsValid(value) return type(value) == "table" and not value.invalid end
function istable(value) return type(value) == "table" end
function math.Clamp(value, low, high) return math.min(math.max(value, low), high) end
function math.Round(value) return math.floor(value + 0.5) end
function string.Trim(value) return value:match("^%s*(.-)%s*$") end
function table.Copy(value)
	local result = {}
	for key, element in pairs(value) do result[key] = type(element) == "table" and table.Copy(element) or element end
	return setmetatable(result, getmetatable(value))
end
function SortedPairs(value)
	local keys, index = {}, 0
	for key in pairs(value) do keys[#keys + 1] = key end
	table.sort(keys)
	return function() index = index + 1 return keys[index], value[keys[index]] end
end
unpack = table.unpack or unpack

local vec = {}
vec.__index = vec
function Vector(x, y, z) return setmetatable({x = x or 0, y = y or 0, z = z or 0}, vec) end
function vec.__add(a, b) return Vector(a.x + b.x, a.y + b.y, a.z + b.z) end
function vec.__sub(a, b) return Vector(a.x - b.x, a.y - b.y, a.z - b.z) end
function vec:DistToSqr(b) return (self.x - b.x) ^ 2 + (self.y - b.y) ^ 2 + (self.z - b.z) ^ 2 end
function vec:Length2D() return (self.x ^ 2 + self.y ^ 2) ^ 0.5 end
function SetGlobalBool(key, value) globals[key] = value end
function GetGlobalBool(key, default) if globals[key] == nil then return default else return globals[key] end end
function SetGlobalInt(key, value) globals[key] = value end
function GetGlobalInt(key, default) return globals[key] or default end
function SetGlobalFloat(key, value) globals[key] = value end
function SetGlobalString(key, value) globals[key] = value end
local hooks, console = {}, {}
hook = {Add = function(_, id, fn) hooks[id] = fn end, Remove = function(_, id) hooks[id] = nil end}
concommand = {Add = function(id, fn) console[id] = fn end}
resource = {AddFile = function() end}
util = {AddNetworkString = function() end, TraceLine = function() return {Hit = false} end}
local forecastRoll = 76
function util.SharedRandom(name) return name == "WagtailForecastLikelihood" and forecastRoll or 1 end
timer = {Create = function(id, _, _, fn) timers[id] = fn end,
	Exists = function(id) return timers[id] ~= nil end, Remove = function(id) timers[id] = nil end}
player = {Iterator = function() return ipairs(clients) end, GetAll = function() return clients end}
ents = {FindByClass = function() return {} end}
local currentMap = "gm_flatgrass"
game = {GetMap = function() return currentMap end}
scripted_ents = {Register = function(entity, class) definitions[class] = entity end}
net = {
	Receive = function(id, fn) handlers[id] = fn end,
	ReadUInt = function() return table.remove(input, 1) end, ReadString = function() return table.remove(input, 1) end,
	Start = function() pending = nil end, WriteTable = function(value) pending = table.Copy(value) end,
	Broadcast = function() sirens = (sirens or 0) + 1 end,
	Send = function(client) payloads[client] = pending end
}
Schema = {}
dofile("gamemodes/project_sdk/schema/sh_weather.lua")
local medicine = {
	chips = {citizen = {}}, chipStatus = {active = "active"},
	ReadChip = function(char) return "citizen", char.chip end,
	Get = function(char) return char.health end,
	HasTreatment = function() return false end, ExtractionBusy = function() return false end, Scanning = function() return false end,
	provisions = {}
}
ix = {
	util = {Include = function(file) if not file:match("^cl_") then dofile(root .. file) end end},
	date = {Get = function()
		return {stamp = dateTime, spanseconds = function(self) return self.stamp end,
			addseconds = function(self, offset) self.stamp = self.stamp + offset return self end}
	end, GetFormatted = function() return "01.01.2014" end},
	currency = {}, faction = {Get = function(id) return {uniqueID = ({"gsr", "gs", "vdk", "pack", "resident"})[id]} end},
	staffRoster = {GetAssignment = function(char) return {}, char.role end},
	command = {Add = function() end}, plugin = {Get = function() return {medical = medicine} end},
	item = {list = {}, instances = {}}
}
dofile("gamemodes/project_sdk/schema/libs/sh_wagtail_money.lua")
dofile("gamemodes/project_sdk/schema/libs/sh_station_screen.lua")
function ix.item.Register(id)
	ix.item.list[id] = {uniqueID = id, functions = {}}
	return ix.item.list[id]
end
PLUGIN = {
	SetData = function(_, value) saved = table.Copy(value) end,
	GetData = function(_, default) return saved or default end
}
dofile(root .. "sh_plugin.lua")
local city, plugin = ix.wagtailCity, PLUGIN
plugin:InitializedPlugins()
for id in pairs(city.catalogue) do
	if not ix.item.list[id] then ix.item.Register(id).name = id end
end
for id, def in pairs(city.config.stations) do
	assert(definitions["wagtail_city_" .. id], id)
	assert(definitions["wagtail_city_" .. id].Spawnable == def.screen, id)
	for _, action in ipairs(def.actions) do assert(city.actions[action], id .. " . " .. action) end
end

local function character(id, race, department)
	local client, char, data = {pos = Vector(-3266, 813), actions = {}}, {id = id, money = 250, chip = "active"}, {}
	char.role = department and {department = department}
	char.health = {conscious = 100, dose = 0, temp = 366, survival = {respiratory = 0}}
	local inv = {items = {}, acquired = {}, count = 0}
	function inv:Add(uniqueID, _, properties)
		if self.full then return false end
		self.count = self.count + 1
		self.acquired[uniqueID] = (self.acquired[uniqueID] or 0) + 1
		local item = {id = self.count, uniqueID = uniqueID, data = properties or {}}
		function item:Remove() inv.items[self.id] = nil end
		function item:GetData(key, fallback)
			if key == true then return self.data end
			return self.data[key] or fallback
		end
		function item:SetData(key, value) self.data[key] = value end
		self.items[item.id] = item
		plugin:InventoryItemAdded(nil, self, item)
		return true
	end
	function inv:HasItem(id)
		for _, item in pairs(self.items) do
			if item.uniqueID == id then return item end
		end
	end
	function inv:GetItems() return self.items end
	function char:GetInventory() return inv end
	function char:GetID() return id end
	function char:GetFaction() return self.faction or 1 end
	function char:GetName() return "Житель " .. id end
	function char:GetProjectSDKSpecies() return race end
	function char:GetData(key, fallback) return data[key] or fallback end
	function char:SetData(key, value, silent) assert(silent) data[key] = value end
	function char:Save() end
	function char:GetMoney() return self.money end
	function char:HasMoney(amount) return self.money >= amount end
	function char:GiveMoney(amount) self.money = self.money + amount end
	function char:TakeMoney(amount) assert(self.money >= amount) self.money = self.money - amount end
	function client:IsAdmin() return self.admin == true end
	function client:IsPlayer() return true end
	function client:IsRestricted() return false end
	function client:Alive() return true end
	function client:GetCharacter() return char end
	function client:GetPos() return self.pos end
	function client:EyePos() return self.pos + Vector(0, 0, 52) end
	function client:GetVelocity() return Vector() end
	function client:SetLocalVar(key, value)
		self.localVars = self.localVars or {}
		self.localVars[key] = value
	end
	function client:SetAction(title) self.progress = title end
	function client:Notify(notice) self.notice = notice end
	clients[#clients + 1] = client
	return client, char, inv
end
local function request(client, id, action, value, wait)
	currentTime = currentTime + (wait or 0.5)
	input = {id, action, value}
	handlers[city.action](action and (48 + (#action + #value) * 8) or 32, client)
	return payloads[client]
end
local function station(id, pos)
	return {GetClass = function() return "wagtail_city_" .. id end,
		GetPos = function() return pos end, WorldSpaceCenter = function() return pos end,
		EmitSound = function() end, StopSound = function() end, SetNW2Int = function() end}
end
local function offered(payload, id)
	for _, entry in ipairs(payload.actions) do if entry[1] == id then return true end end
	return false
end

local citizen, char, inv = character(1, "human")
local worker, tailed, otherInv = character(2, "tailed", "gph")
local clinic, doctor = character(3, "human", "nkz")
local foo = station("food", citizen.pos)
city.OpenStation(citizen, foo)
local food = payloads[citizen]
assert(offered(food, "order") and not offered(food, "prescribe"))
assert(#food.stock > 0)
for _, choice in ipairs(food.stock) do
	assert(city.catalogue[choice[1]].group == "food" or city.catalogue[choice[1]].group == "fuel")
end
assert(request(citizen, food.id, "prescribe", "1") == food)
assert(request(worker, food.id, "order", "scav_bread") == nil)
assert(not city.Order(char, {scav_bread = -1}))
assert(not city.Order(char, {scav_antibiotic = 1}))
request(citizen, food.id, "order", "scav_winter_coat")
assert(#city.state.orders == 0 and char.money == 250)
local cost, stock = city.Price("scav_bread", char), city.state.stock.food
request(citizen, food.id, "order", "scav_bread")
assert(#city.state.orders == 1 and char.money == 250 - cost and city.state.stock.food == stock - 1)
request(citizen, food.id, "order", "scav_bread", 0.1)
assert(#city.state.orders == 1)
local order = city.state.orders[1]
city.OpenStation(worker, foo)
request(worker, payloads[worker].id, "claim", tostring(order.id))
request(citizen, food.id, "claim", tostring(order.id))
assert(not inv.acquired.scav_bread and not otherInv.acquired.scav_bread)
dateTime = order.ready
inv.full = true
request(citizen, food.id, "claim", tostring(order.id))
assert(#city.state.orders == 1)
inv.full = false
request(citizen, food.id, "claim", tostring(order.id))
request(citizen, food.id, "claim", tostring(order.id))
assert(#city.state.orders == 0 and inv.acquired.scav_bread == 1)
citizen.pos = Vector(0, 0, 0)
request(citizen, food.id, "order", "scav_bread")
assert(#city.state.orders == 0)
citizen.pos = worker.pos

city.OpenStation(citizen, station("clinic", citizen.pos))
city.OpenStation(clinic, station("clinic", clinic.pos))
local citizenVisit, clinicVisit = payloads[citizen].id, payloads[clinic].id
assert(not offered(payloads[citizen], "prescribe") and offered(payloads[clinic], "prescribe"))
request(citizen, citizenVisit, "queue", "")
assert(#city.state.tickets == 1)
request(citizen, citizenVisit, "queue", "")
assert(#city.state.tickets == 1)
request(clinic, clinicVisit, "receive", "")
currentTime = currentTime + city.config.ticketDelay
city.OpenStation(clinic, station("clinic", clinic.pos))
request(clinic, payloads[clinic].id, "receive", "")
request(clinic, payloads[clinic].id, "prescribe", "1")
assert(city.StockOffer(char, "scav_antibiotic"))
city.OpenStation(citizen, foo)
request(citizen, payloads[citizen].id, "order", "scav_antibiotic")
assert(#city.state.orders == 0, "рецепт не делает антибиотик доступным в совхозмаге")

city.OpenStation(worker, station("work", worker.pos))
local session = {district = "joint"}
local shift = city.actions.shift.run
shift(worker, tailed, "", session)
realTime = realTime + city.config.shiftSeconds
shift(worker, tailed, "", session)
shift(worker, tailed, "", session)
assert(city.Person(tailed).shift.stage == 1)
for _ = 1, 2 do
	realTime = realTime + city.config.shiftSeconds / city.config.shiftSteps
	shift(worker, tailed, "", session)
end
assert(city.Person(tailed).pendingWages > 0 and city.Ledger(tailed).loyalty == 0.5)
local archivedShift = city.Person(tailed).payroll[1]
local workView = payloads[worker].id
local livePay = request(worker, workView, "payrollOpen", "").archive
assert(livePay.week == tostring(archivedShift.week) and livePay.status == "Текущая неделя")
assert(#livePay.lines >= 5 and not livePay.canPrint and not livePay.canDispute)
city.actions.wage.run(worker, tailed)
assert(city.Person(tailed).bank == 0)
dateTime = dateTime + city.config.week
city.actions.wage.run(worker, tailed)
assert(city.Person(tailed).bank > 0 and city.Person(tailed).pendingWages == 0)
local closedPay = request(worker, workView, "payrollOpen", "").archive
assert(closedPay.canPrint and closedPay.canDispute and closedPay.payout.paid == ix.currency.Get(city.Person(tailed).bank))
otherInv.full = true
assert(request(worker, workView, "payrollPrint", "").archive.canPrint)
otherInv.full = false
assert(request(worker, workView, "payrollPrint", "").archive.printed)
request(worker, workView, "payrollPrint", "")
assert(otherInv.acquired.wagtail_pay_statement == 1)
request(worker, workView, "payrollOpen", "99999999")
request(worker, workView, "payrollDispute", "Чужая неделя")
assert(#city.state.applications == 0)
request(worker, workView, "payrollOpen", "")
request(worker, workView, "payrollDispute", "Прошу сверить подоходное удержание")
assert(city.state.applications[1].owner == tailed:GetID() and city.state.applications[1].department == "gik")
assert(city.state.applications[1].kind == "payroll")
table.remove(city.state.applications, 1)
tailed.chip = "damaged"
assert(not city.Chip(tailed) and not city.Order(tailed, {scav_bread = 1}))

assert(city.StartEvent("brokenPipe", "joint"))
assert(city.state.infrastructure.water == 10 and not city.StartEvent("audit", "civil"))
assert(otherInv:Add("wagtail_wire"))
assert(otherInv:Add("wagtail_scrap"))
local repair = city.actions.repairwater
assert(repair.check(worker, tailed) and not repair.check(citizen, char))
repair.run(worker, tailed, "", session)
assert(city.Busy(worker))
plugin:PostEntityTakeDamage(worker, nil, true)
assert(not city.Busy(worker) and city.state.infrastructure.water == 10)
plugin:Think()
assert(globals.wagtailPower_joint ~= nil)
plugin:SaveData()
local priorBudget = city.state.budget
city.state.budget = -1
plugin:LoadData()
assert(city.state.budget == priorBudget and city.state.event.id == "brokenPipe")
repair.run(worker, tailed, "", session)
currentTime = currentTime + 21
plugin:Think()
assert(not city.Busy(worker) and city.state.infrastructure.water >= 88)
assert(not otherInv:HasItem("wagtail_wire") and not otherInv:HasItem("wagtail_scrap") and otherInv:HasItem("wagtail_pay_statement"))
local payload = {data = {wagtailCity = {bank = 50}, other = true}}
plugin:FilterCharacterSyncData(char, payload)
assert(payload.data.wagtailCity == nil and payload.data.other)

local cellar = station("cellar", citizen.pos)
local warehouse = station("warehouse", citizen.pos)
local perishable = "wagtail_fish"
local foodDay = 86400
assert(inv:Add(perishable))
local fish = inv:HasItem(perishable)
local expiry = city.Now() + foodDay
assert(fish:GetData("wagtailFoodExpiry") == expiry)
plugin:InventoryItemAdded(nil, inv, fish)
assert(fish:GetData("wagtailFoodExpiry") == expiry, "перекладывание не обновляет срок")
city.OpenStation(citizen, cellar)
request(citizen, payloads[citizen].id, "store", perishable)
assert(not inv:HasItem(perishable) and city.Person(char).stock[1].storedAt == city.Now())
dateTime = dateTime + foodDay * 2
city.OpenStation(citizen, warehouse)
request(citizen, payloads[citizen].id, "retrieve", "1")
assert(not inv:HasItem(perishable), "погреб не открывается через склад ОРС")
city.OpenStation(citizen, cellar)
inv.full = true
request(citizen, payloads[citizen].id, "retrieve", "1")
assert(city.Person(char).stock[1].data.wagtailFoodExpiry == expiry, "неудачное получение не добавляет срок повторно")
inv.full = false
request(citizen, payloads[citizen].id, "retrieve", "1")
fish = inv:HasItem(perishable)
assert(fish:GetData("wagtailFoodExpiry") == expiry + foodDay * 1.5)
assert(city.GetFoodGrade(fish) == 0)
dateTime = dateTime + foodDay
local adjusted, freshness = city.FoodProvision(fish, {food = 14, water = 10, heat = 5})
assert(freshness == 2 and adjusted.food == 4 and adjusted.heat == nil and adjusted.upset == 44)
assert(not city.FindMaterials(char, {[perishable] = 1}, true))
city.OpenStation(citizen, cellar)
request(citizen, payloads[citizen].id, "store", perishable)
dateTime = dateTime + foodDay
request(citizen, payloads[citizen].id, "retrieve", "1")
assert(inv:HasItem(perishable):GetData("wagtailFoodExpiry") == expiry + foodDay * 1.5)

local weatherIndex = Schema:GetWinterWeatherIndex(realTime + Schema.wagtailForecastPeriod)
local nextWeather = Schema.wagtailWinter[weatherIndex][1]
local radio = city.actions.weatherReport.run
local signs = city.actions.weatherSigns.run
assert(not radio():find(nextWeather, 1, true))
assert(signs(worker, tailed):find(nextWeather, 1, true))
forecastRoll = 88
assert(not signs(worker, tailed):find(nextWeather, 1, true))
tailed.role.department = "ld"
assert(signs(worker, tailed):find(nextWeather, 1, true))
city.EndEvent("Проверка прогноза")
assert(city.StartEvent("blizzard", "joint") and radio():find("Белая стена", 1, true))

city.EndEvent("Проверка вылазок")
local sites = {}
for index, id in ipairs({"board", "radio", "forest", "river", "lab", "factory"}) do
	local marker = station(id, Vector(index * 280, index * 190))
	function marker:EntIndex() return index end
	function marker:CallOnRemove() end
	function marker:GetAngles() return {} end
	city.TrackStation(marker)
	sites[id] = marker
end
local spawned = {}
function ents.Create(class)
	assert(class == "wagtail_city_find")
	local entity = {}
	function entity:SetPos(pos) self.pos = pos end
	function entity:GetPos() return self.pos end
	function entity:WorldSpaceCenter() return self.pos end
	function entity:SetModel(model) self.model = model end
	function entity:Spawn() spawned[#spawned + 1] = self end
	function entity:Remove() self.invalid = true end
	return entity
end
function util.IsInWorld() return true end
function util.IsValidModel() return true end
function util.TraceHull() return {Hit = false} end
local traceBlocked
function util.TraceLine(trace)
	if trace.mask == MASK_SHOT and traceBlocked then return {Hit = true} end
	if trace.start.z > trace.endpos.z and trace.mask == MASK_SOLID_BRUSHONLY then
		return {Hit = true, HitNormal = Vector(0, 0, 1), HitPos = Vector(trace.endpos.x, trace.endpos.y, 0)}
	end
	return {Hit = false}
end
local random = math.random
local storyRolls = 0
math.random = function(limit)
	if limit == 100 then
		storyRolls = storyRolls + 1
		return storyRolls == 1 and 1 or 100
	end
	return 1
end
city.TickExploration(city.Now())
math.random = random
assert(#city.state.expeditions.rumors == 2 and #spawned == 3)
local lead = city.state.expeditions.rumors[1]
local story = city.config.exploration.stories[lead.story]
local function visit(client, id)
	client.pos = sites[id]:GetPos()
	city.OpenStation(client, sites[id])
	return payloads[client].id
end
local boardID = visit(citizen, "board")
assert(#payloads[citizen].rumors == 2)
for _, choice in ipairs(payloads[citizen].rumors) do assert(#choice == 2) end
request(citizen, boardID, "takeRumor", tostring(lead.id + 1000))
assert(not city.Person(char).research)
request(citizen, boardID, "takeRumor", tostring(lead.id))
local dossier = city.Person(char).research[currentMap]
local active = dossier.active
assert(active.stage == 1 and not offered(payloads[citizen], "archiveRumor"))
request(citizen, boardID, "takeRumor", tostring(city.state.expeditions.rumors[2].id))
assert(dossier.active == active)
request(citizen, visit(citizen, story.last), "rumorClue", "")
assert(not city.Busy(citizen) and active.stage == 1)
request(citizen, visit(citizen, story.first), "rumorClue", "")
assert(city.Busy(citizen))
citizen.pos = Vector(0, 0, 5000)
currentTime = currentTime + 12
plugin:Think()
assert(not city.Busy(citizen) and active.stage == 1)

for _, site in ipairs({story.first, story.last}) do
	request(citizen, visit(citizen, site), "rumorClue", "")
	assert(city.Busy(citizen))
	currentTime = currentTime + 12
	plugin:Think()
end
assert(active.stage == 3)
local money = char.money
inv.full = true
boardID = visit(citizen, "board")
request(citizen, boardID, "archiveRumor", "")
assert(dossier.active == active and char.money == money)
inv.full = false
request(citizen, boardID, "archiveRumor", "")
request(citizen, boardID, "archiveRumor", "")
assert(not dossier.active and dossier.resolved[tostring(lead.id)])
assert(inv.acquired[story.reward] == 1 and char.money == money + city.config.exploration.storyCash)
request(citizen, boardID, "takeRumor", tostring(lead.id))
assert(not dossier.active, "выданная вылазка не должна запускаться повторно")

local falseLead = city.state.expeditions.rumors[2]
local falseStory = city.config.exploration.stories[falseLead.story]
request(worker, visit(worker, "radio"), "takeRumor", tostring(falseLead.id))
local otherDossier = city.Person(tailed).research[currentMap]
assert(otherDossier.active.stage == 1 and not otherDossier.active.genuine)
for _, site in ipairs({falseStory.first, falseStory.last}) do
	request(worker, visit(worker, site), "rumorClue", "")
	currentTime = currentTime + 12
	plugin:Think()
end
local otherMoney = tailed.money
request(worker, visit(worker, "board"), "archiveRumor", "")
local account = otherInv:HasItem("wagtail_fieldnotes")
assert(account and account:GetData("letter"):find(falseStory.falsehood, 1, true))
assert(otherMoney == tailed.money and not otherDossier.active)

local entry = city.state.expeditions.finds[1]
local stash = spawned[1]
assert(stash.WagtailFind == entry.id)
city.TakeFind(citizen, stash)
assert(not entry.claimed, "до точки нужно дойти")
citizen.pos, worker.pos = stash:GetPos(), stash:GetPos()
traceBlocked = true
city.TakeFind(citizen, stash)
traceBlocked = false
inv.full = true
city.TakeFind(citizen, stash)
assert(not entry.claimed and not stash.invalid)
inv.full = false
local existing = inv.acquired[entry.item] or 0
city.TakeFind(citizen, stash)
city.TakeFind(worker, stash)
assert(entry.claimed and stash.invalid and inv.acquired[entry.item] == existing + 1)
assert(not otherInv.acquired[entry.item])
plugin:SaveData()
assert(saved.state.expeditions.finds[1].claimed)
city.ClearFinds()
local previous = #spawned
city.TickExploration(city.Now())
assert(#spawned == previous + 2, "найденный предмет не должен появляться повторно")

local fieldPos = Vector(-100, -3300)
assert(not city.RadiationAt(fieldPos, city.Now()))
currentMap = "rp_nizhnelesograviysk"
local wave = city.config.exploration.driftHours * 3600
local _, near = city.RadiationAt(fieldPos, wave * 0.75)
local _, far = city.RadiationAt(fieldPos, wave * 0.25)
assert(near > far)
city.EndEvent("Проверка радиации")
local exp = city.state.expeditions
exp.emissionCycle = math.floor(city.Day() / city.config.exploration.emissionDays) - 1
city.TickExploration(city.Now())
assert(city.state.event and city.state.event.id == "emission" and sirens == 1)
local _, normal, warning = city.RadiationAt(fieldPos, wave * 0.25)
realTime = realTime + 181
local _, expanded, during = city.RadiationAt(fieldPos, wave * 0.25)
assert(not warning and during and expanded > normal)

local connected = true
local function authorizeOffice() return connected end
city.OpenOffice(citizen, "gik", sites.board, authorizeOffice)
local earlier = payloads[citizen]
assert(earlier.title ~= city.offices.gik.title)
city.OpenOffice(citizen, "nkt", sites.board, authorizeOffice)
local nkt = payloads[citizen]
assert(nkt.title == city.offices.nkt.title and offered(nkt, "officeSend"))
assert(not offered(nkt, "officePost") and not offered(nkt, "resolve"))
request(citizen, nkt.id, "officePost", "Несанкционированная запись")
assert(not city.state.officeDispatch.nkt)
request(citizen, nkt.id, "officeSend", "3 Дежурный ожидает у перехода")
local notes = city.state.officeMail["3"]
assert(notes and #notes == 1 and notes[1].text == "Дежурный ожидает у перехода")
assert(not table.concat(payloads[citizen].lines, "\n"):find(notes[1].text, 1, true))
request(citizen, nkt.id, "officeRead", tostring(notes[1].id))
assert(not notes[1].read)
city.OpenOffice(clinic, "nkz", sites.board, authorizeOffice)
local clinicID = payloads[clinic].id
assert(offered(payloads[clinic], "receive") and offered(payloads[clinic], "officePost"))
assert(not offered(payloads[clinic], "shift"))
connected = false
request(clinic, clinicID, "officeRead", tostring(notes[1].id))
assert(not notes[1].read, "отключение терминала отбирает доступ и после открытия")
connected = true
city.OpenOffice(clinic, "nkz", sites.board, authorizeOffice)
request(clinic, payloads[clinic].id, "officeRead", tostring(notes[1].id))
assert(notes[1].read and payloads[clinic].notice:find(notes[1].text, 1, true))
doctor.faction = 3
city.OpenOffice(clinic, "vdk", sites.board, authorizeOffice)
local vdkID = payloads[clinic].id
assert(offered(payloads[clinic], "officeRoute") and not offered(payloads[clinic], "receive"))
request(clinic, vdkID, "officeRead", tostring(notes[1].id))
assert(not payloads[clinic].notice:find(notes[1].text, 1, true), "новая фракция не получает старые письма")
request(clinic, vdkID, "officeRoute", "forest")
local mission = city.state.officeOrders.vdk
assert(mission and mission.site == "forest" and not mission.report)
request(clinic, visit(clinic, "forest"), "officeSurvey", "")
currentTime = currentTime + 10
plugin:Think()
assert(mission.report == doctor:GetName())

city.state.event = nil
char.chip, tailed.chip = "active", "active"
local previousBank = city.Person(char).bank
local targetBank = city.Person(tailed).bank
city.actions.bank.run(citizen, char, "1,15")
assert(city.Person(char).bank == city.RoundMoney(previousBank + 1.15))
city.actions.sendMoney.run(citizen, char, "2 0,14")
assert(city.Person(tailed).bank == city.RoundMoney(targetBank + 0.14))
city.actions.withdraw.run(citizen, char, "1,01")
assert(city.Person(char).bank == previousBank)

local wallet, available = char.money, city.state.stock.food
city.actions.buyVoucher.run(citizen, char, "meal")
assert(inv:HasItem("wagtail_meal_voucher") and char.money == wallet - 23.50)
inv.full = true
city.actions.voucherMeal.run(citizen, char)
assert(inv:HasItem("wagtail_meal_voucher") and city.state.stock.food == available)
inv.full = false
city.actions.voucherMeal.run(citizen, char)
assert(not inv:HasItem("wagtail_meal_voucher") and city.state.stock.food == available - 1)

local resident, taxpayer, residentInv = character(20, "human")
taxpayer.faction, taxpayer.chip = 5, "removed"
local civicTerminal = station("civic", resident.pos)
city.OpenStation(resident, civicTerminal)
local civic = payloads[resident]
local tax = city.Person(taxpayer).civic
assert(civic.civic and civic.choices and civic.title == "Гражданский терминал")
for _, entry in ipairs(civic.actions) do
	if entry[1] == "civicHousing" then assert(entry[2]:find("0,50 ₽", 1, true)) end
end
assert(tax.utility == 0 and tax.registry == 0 and not offered(civic, "civicTax"))
assert(offered(civic, "civicHousing") and not offered(civic, "resolve") and not offered(civic, "fine"))

local billedAt = dateTime + city.config.week
dateTime = billedAt
city.OpenStation(resident, civicTerminal)
local docket = payloads[resident]
assert(offered(docket, "civicTax") and tax.utility == 10 and tax.registry == 0.35)
assert(not payloads[worker].civic, "снимок кассы отправляется только владельцу")
city.CivicTick(taxpayer, dateTime)
assert(tax.utility == 10 and tax.registry == 0.35, "повторное открытие не удваивает начисление")
request(resident, civic.id, "civicTax", "cash")
request(resident, docket.id, "civicTaxPart", "10,36")
request(resident, docket.id, "civicTax", "bank")
assert(taxpayer.money == 250 and tax.utility == 10 and tax.registry == 0.35)
local budget = city.state.budget
request(resident, docket.id, "civicTaxPart", "0,50")
assert(taxpayer.money == 249.50 and tax.utility == 9.50 and tax.registry == 0.35)
request(resident, docket.id, "civicTax", "cash")
request(resident, docket.id, "civicTax", "cash")
assert(taxpayer.money == 239.65 and tax.utility == 0 and tax.registry == 0 and #tax.receipts == 2)
assert(city.state.budget == city.RoundMoney(budget + 10.35))

residentInv.full = true
request(resident, docket.id, "civicReceipt", "")
assert(taxpayer.money == 239.65 and not tax.receipts[2].printed)
residentInv.full = false
request(resident, docket.id, "civicReceipt", "")
request(resident, docket.id, "civicReceipt", "")
assert(taxpayer.money == 239.40 and residentInv.acquired.wagtail_civic_receipt == 1 and tax.receipts[2].printed)
local balance = city.Person(taxpayer)
balance.debt = 2.35
request(resident, docket.id, "civicDebtPart", "0,25")
assert(balance.debt == 2.10 and taxpayer.money == 239.15 and tax.registry == 0)
balance.bank, taxpayer.chip = 3, "active"
request(resident, docket.id, "civicDebtPart", "счёт 1,20")
assert(balance.debt == 0.90 and balance.bank == 1.80)
request(resident, docket.id, "civicDebt", "bank")
assert(balance.debt == 0 and balance.bank == 0.90)

taxpayer.chip = "removed"
request(resident, docket.id, "civicHousing", "flat")
assert(taxpayer.money == 239.15)
request(resident, docket.id, "civicHousing", "dorm")
request(resident, docket.id, "civicHousing", "dorm")
assert(city.RoundMoney(taxpayer.money) == 238.65)
local application = city.state.applications[#city.state.applications]
assert(application.owner == 20 and application.housing.kind == "dorm" and application.status == "waiting")
request(resident, docket.id, "room", "cash")
assert(not balance.room and application.status == "waiting")

dateTime = billedAt + city.config.day + 3600
city.ProcessHousing(dateTime)
assert(application.status == "ok" and city.state.housing.holds["char:20"].slot == 1)
request(resident, docket.id, "room", "cash")
request(resident, docket.id, "room", "cash")
assert(balance.room and balance.room.kind == "dorm" and balance.room.slot == 1 and application.status == "registered")
assert(not city.state.housing.holds["char:20"] and city.RoundMoney(taxpayer.money) == 228.65)
assert(city.state.homes["char:20"].expires == balance.room.expires)
request(resident, docket.id, "civicCertificate", "")
request(resident, docket.id, "civicCertificate", "")
assert(residentInv.acquired.wagtail_housing_extract == 1 and city.RoundMoney(taxpayer.money) == 227.90)
for _ = 1, 3 do request(resident, docket.id, "rent", "cash") end
assert(balance.room.expires == dateTime + 3 * city.config.week and city.RoundMoney(taxpayer.money) == 207.90)

local _, oldResident = character(21, "human")
local legacy = city.Person(oldResident)
legacy.room = {expires = dateTime + city.config.week}
city.state.homes[21] = legacy.room.expires
city.NormalizeHousingIDs(city.state)
assert(city.state.homes["char:21"] == legacy.room.expires and city.state.homes[21] == nil)
city.actions.rent.run(nil, oldResident, "cash")
assert(legacy.room.expires == dateTime + 2 * city.config.week and city.state.homes["char:21"].expires == legacy.room.expires)

local _, applicantA = character(22, "human")
local _, applicantB = character(23, "tailed")
applicantA:SetData("city78Registry", {loyalty = 60}, true)
applicantB:SetData("city78Registry", {loyalty = 30}, true)
city.HousingRequest(applicantB, "flat")
assert(applicantB.money == 250, "хвостатому для комнаты нужен уровень 5")
applicantB:SetData("city78Registry", {loyalty = 100}, true)
local requestCount = #city.state.applications
city.HousingRequest(applicantA, "flat")
city.HousingRequest(applicantB, "flat")
local groupA, groupB = city.state.applications[requestCount + 1], city.state.applications[requestCount + 2]
local month = city.config.civic.housing.allocationDays * city.config.day
local allocationAt = (math.floor(dateTime / month) + 1) * month
for slot = 1, city.config.civic.housing.flat.capacity - 1 do
	city.state.homes["flat" .. slot] = {kind = "flat", slot = slot, expires = allocationAt + city.config.week}
end
dateTime = allocationAt
city.ProcessHousing(dateTime)
city.ProcessHousing(dateTime)
assert(groupA.status == "waiting" and groupB.status == "ok", "последнее место достаётся заявке с большим приоритетом")
assert(city.state.housing.holds["char:23"].slot == city.config.civic.housing.flat.capacity)

city.CivicTick(taxpayer, dateTime)
assert(tax.utility <= 10 * city.config.civic.tax.catchup)
local before = tax.utility
city.CivicTick(taxpayer, dateTime - city.config.week)
city.CivicTick(taxpayer, dateTime)
assert(tax.utility == before, "перевод часов назад не создаёт дубликаты начислений")

local guideClient, guideChar, guideInv = character(24, "human")
guideChar.faction = 5
for index, id in ipairs({"desk", "warehouse", "work"}) do
	local marker = station(id, Vector(index * 280, index * 190))
	function marker:EntIndex() return 500 + index end
	function marker:CallOnRemove() end
	function marker:GetAngles() return {} end
	city.TrackStation(marker)
	sites[id] = marker
end
sites.civic = civicTerminal
request(guideClient, visit(guideClient, "civic"), "civicGuide", "")
local itinerary = city.Person(guideChar).civic.guide
assert(itinerary and itinerary.step == 1)
assert(guideClient.localVars.wagtailGuide.label == city.config.stations.desk.name)
request(guideClient, visit(guideClient, "work"), "civicGuideStep", "")
assert(itinerary.step == 1 and not itinerary.done)
request(guideClient, visit(guideClient, "desk"), "civicGuideStep", "")
assert(itinerary.step == 2)
assert(guideClient.localVars.wagtailGuide.point == sites.warehouse:GetPos())
local atORS = visit(guideClient, "warehouse")
guideInv.full = true
request(guideClient, atORS, "civicGuideStep", "")
assert(itinerary.step == 2 and not guideInv.acquired.wagtail_meal_voucher)
guideInv.full = false
request(guideClient, atORS, "civicGuideStep", "")
request(guideClient, atORS, "civicGuideStep", "")
assert(itinerary.step == 3 and guideInv.acquired.wagtail_meal_voucher == 1)
local atWork = visit(guideClient, "work")
request(guideClient, atWork, "civicGuideStep", "")
request(guideClient, atWork, "civicGuideStep", "")
assert(itinerary.done and city.Ledger(guideChar).loyalty == 1)
assert(not guideClient.localVars.wagtailGuide)

-- Очередь в баню. Место нельзя обойти, а обмен требует запроса с обеих сторон.
dateTime = allocationAt + 9 * 3600
city.state.infrastructure.water = 100
local first, firstChar = character(25, "human")
local second, secondChar = character(26, "tailed")
local third, thirdChar = character(27, "human")
for _, visitor in ipairs({firstChar, secondChar, thirdChar}) do city.Person(visitor).hygiene = 40 end
local publicBath = station("bath", first.pos)
for _, client in ipairs({first, second, third}) do city.OpenStation(client, publicBath) end
local firstVisit, secondVisit, thirdVisit = payloads[first].id, payloads[second].id, payloads[third].id
local firstPass = request(first, firstVisit, "ticketTake", "").queue
local secondPass = request(second, secondVisit, "ticketTake", "").queue
local thirdPass = request(third, thirdVisit, "ticketTake", "").queue
assert(firstPass.position == 1 and firstPass.remaining == city.config.serviceQueues.call)
assert(secondPass.position == 2 and secondPass.estimate and thirdPass.position == 3)
assert(request(second, secondVisit, "ticketTake", "").queue.id == secondPass.id)
request(second, secondVisit, "wash", "")
assert(city.Person(secondChar).hygiene == 40 and secondChar.money == 250)
request(second, secondVisit, "ticketExchange", tostring(firstPass.id))
assert(request(second, secondVisit, "ticketExchange", tostring(thirdPass.id)).queue.id == secondPass.id)
assert(request(third, thirdVisit, "ticketStatus", "").queue.id == thirdPass.id)
assert(request(third, thirdVisit, "ticketExchange", tostring(secondPass.id)).queue.id == secondPass.id)
assert(request(second, secondVisit, "ticketStatus", "").queue.position == 3)

firstChar.money = 0
assert(request(first, firstVisit, "wash", "").queue.id == firstPass.id)
firstChar.money = 10
assert(request(first, firstVisit, "wash", "").queue.id == nil and firstChar.money == 8)
assert(third.notice:find(tostring(secondPass.id), 1, true))
assert(request(third, thirdVisit, "ticketStatus", "").queue.remaining)
realTime = realTime + city.config.serviceQueues.call + 1
city.TickQueues()
assert(request(third, thirdVisit, "ticketStatus", "").queue.id == nil)
assert(request(second, secondVisit, "wash", "").queue.id == nil and secondChar.money == 248)

-- При закрытии бани вызов приостанавливается. Услуги разных учреждений независимы.
city.state.infrastructure.water = 0
local suspended = request(third, thirdVisit, "ticketTake", "").queue
assert(suspended.id and not suspended.remaining and not suspended.estimate)
city.TickQueues()
city.state.infrastructure.water = 100
city.TickQueues()
assert(request(third, thirdVisit, "ticketStatus", "").queue.remaining)
assert(request(third, thirdVisit, "ticketCancel", "").queue.id == nil)
local frontDesk = station("desk", first.pos)
city.OpenStation(first, frontDesk)
city.OpenStation(second, frontDesk)
local deskA, deskB = payloads[first].id, payloads[second].id
request(first, deskA, "ticketTake", "")
request(second, deskB, "apply", "permit Нужен пропуск на смену")
assert(payloads[second].queue.position == 2)
local count = #city.state.applications
request(first, deskA, "ticketCancel", "")
request(second, deskB, "apply", "permit Нужен пропуск на смену")
assert(#city.state.applications == count + 1 and payloads[second].queue.id == nil)
assert(payloads[resident].cards[1][1] == "Городские сборы")

-- Сильный мороз имеет собственный календарь и переживает перезагрузку.
city.state.coldWave = {}
city.TickColdWave(dateTime)
local scheduled = city.state.coldWave.next
dateTime = scheduled - city.config.day
city.TickColdWave(dateTime)
assert(city.state.coldWave.starts == scheduled and city.ColdWaveNotice():find("Метеопредупреждение", 1, true))
assert(not Schema:IsColdWave())
local normalCoal = city.MarketFactor("fuel")
dateTime = scheduled
city.TickColdWave(dateTime)
assert(Schema:IsColdWave() and Schema:GetLocalForecast()[2] == -35 and city.MarketFactor("fuel") > normalCoal)
local unrest = city.state.unrest
city.TickColdWave(dateTime)
assert(city.state.unrest == unrest)
city.OpenStation(third, publicBath)
request(third, payloads[third].id, "wash", "")
assert(payloads[third].notice:find("сильных морозов", 1, true))
assert(payloads[third].queue.status == "Приём приостановлен")
plugin:SaveData()
assert(saved.state.coldWave.starts == scheduled and saved.state.coldWave.ends - scheduled == 7 * city.config.day)
dateTime = saved.state.coldWave.ends
city.TickColdWave(dateTime)
assert(not city.IsColdWave() and not Schema:IsColdWave())
assert(city.state.coldWave.next == dateTime + city.config.coldWave.interval * city.config.day)
city.PlanColdWave()
assert(city.state.coldWave.starts == dateTime + 3600 and not Schema:IsColdWave())
city.CancelColdWave()
assert(not city.state.coldWave.starts and not Schema:IsColdWave())

-- Личные заметки идут только тому персонажу, который открыл свой архив.
local memo = "Видел свет у проходной.\nНайду дежурного завтра."
city.PersonLog(thirdChar, "Получен пропуск")
third.pos = civicTerminal:GetPos()
city.OpenStation(third, civicTerminal)
local archiveVisit = payloads[third].id
assert(not payloads[third].archive)
local diary = request(third, archiveVisit, "diaryWrite", memo).archive
assert(diary.filter == "personal" and #diary.items == 1 and diary.items[1].text == memo)
diary = request(third, archiveVisit, "diaryOpen", "service 99").archive
assert(diary.page == diary.pages and diary.items[1].text == "Получен пропуск")
local other = request(first, archiveVisit, "diaryOpen", "")
assert(not other or not other.archive)
request(first, 0)
local reader = request(first, payloads[first].id, "diaryOpen", "personal 1")
assert(#reader.archive.items == 0)
local syncData = {data = {wagtailCity = city.Person(thirdChar), visible = true}}
plugin:FilterCharacterSyncData(third, syncData)
assert(not syncData.data.wagtailCity and syncData.data.visible)
assert(city.StartEvent("blackout", "centre") and globals.wagtailCityVisual == 1)
city.EndEvent("Проверка")
assert(globals.wagtailCityVisual == 0)
assert(city.StartEvent("raid", "centre") and globals.wagtailCityVisual == 2)
city.EndEvent("Проверка")
assert(city.StartEvent("blizzard", "centre") and globals.wagtailCityVisual == 3)
city.EndEvent("Проверка")

-- Физический вход, защита чужого сеанса, подтверждение вызова и публичная лента.
local terminalScreen = ix.wagtailStation
assert(city.config.stations.civic.screen and not city.config.stations.kitchen.screen)
terminalScreen.Aim = function() return 12, 12 end
resident.pos = civicTerminal:GetPos()
local previousVisit = payloads[resident]
input = {previousVisit.id}
handlers[city.closeScreen](32, resident)
assert(not city.UseScreen(resident, civicTerminal))
terminalScreen.Aim = function() return terminalScreen.login.x + 1, terminalScreen.login.y + 1 end
assert(city.UseScreen(resident, civicTerminal))
local screenData = payloads[resident]
assert(screenData.civic and screenData.screen and screenData.funds[1]:find("₽", 1, true))
assert(screenData.choices.permit[1][1] == "day" and screenData.choices.permit[1][2]:find("Суточный", 1, true))
assert(offered(screenData, "civicPatrol") and not offered(screenData, "resolve"))
local officer = character(91, "human", "ms")
local call = request(resident, screenData.id, "civicPatrol", "")
assert(call.notice:find("Запрос передан", 1, true) and officer.notice:find("Вызов с гражданского терминала", 1, true))
assert(request(resident, screenData.id, "civicPatrol", "").notice:find("До повторного вызова", 1, true))
resident.pos = Vector(0, 0)
hooks.WagtailCityValidateScreens()
assert(payloads[resident].screenClosed and not city.HasTerminalSession(resident, civicTerminal))
resident.pos = civicTerminal:GetPos()
resident.IsAdmin = function() return false end
console.civic_news_add(resident, nil, nil, "Попытка сменить сводку")
assert(#city.state.stationNews == 0)
console.civic_news_add(nil, nil, nil, "Выдача пайков до девятнадцати часов")
assert(#city.state.stationNews == 1 and globals.wagtailStationNews == city.state.stationNews[1])
console.civic_news_clear(nil)
assert(#city.state.stationNews == 0)

-- Чертёж или профессия открывают верстак, характеристики открывают сложный рецепт.
ix.char, ix.lang = {RegisterVar = function() end}, {AddTable = function() end}
dofile("gamemodes/project_sdk/schema/sh_traits.lua")
local mechanic, builder, supplies = character(92, "human", "gph")
local bench = station("workbench", mechanic.pos)
city.OpenStation(mechanic, bench)
local benchData = payloads[mechanic]
assert(benchData.choices.craft and #benchData.choices.craft == 4)
assert(request(mechanic, benchData.id, "craft", "wagtail_compass").notice:find("Внимательность 6", 1, true))
builder:SetData("wagtailTraits", {strength = 3, agility = 3, intelligence = 6, attention = 6, composure = 3, toughness = 3}, true)
supplies:Add("wagtail_wire")
supplies:Add("wagtail_wire")
supplies:Add("wagtail_scrap")
assert(request(mechanic, benchData.id, "craft", "wagtail_compass").notice:find("Работаю", 1, true))
currentTime = currentTime + 61
plugin:Think()
assert(supplies:HasItem("wagtail_compass") and not supplies:HasItem("wagtail_scrap"))

print("Городские службы: жилфонд, очереди, мороз, личный дневник и расчётные листы — OK")

-- Маркеры BSP создают одну рабочую стойку, а сохранение не дублирует её при загрузке.
currentMap = "rp_komsomolsk_kotun"
local clinicAnchor = {GetPos = function() return Vector(-8200, 6200, 55) end, GetAngles = function() return {} end}
local clinicFixture, created = nil, 0
function ents.FindByName(name) return name == "kotun_service_clinic" and {clinicAnchor} or {} end
function ents.Create(class)
	assert(class == "wagtail_city_clinic")
	created = created + 1
	local fixture = station("clinic")
	function fixture:SetPos(pos) self.pos = pos end
	function fixture:GetPos() return self.pos end
	function fixture:SetAngles(angles) self.angles = angles end
	function fixture:GetAngles() return self.angles end
	function fixture:CallOnRemove() end
	function fixture:Spawn() city.TrackStation(self) end
	clinicFixture = fixture
	return fixture
end
plugin:PostLoadData()
plugin:PostLoadData()
assert(created == 1 and clinicFixture.wagtailMapFixture and clinicFixture:GetPos().z == 55)
plugin:SaveData()
for _, entry in ipairs(saved.stations) do assert(entry.id ~= "clinic") end
print("Котунь: служебная стойка появляется один раз по маркеру BSP — OK")

-- Две одновременные работы по одной заявке не выдают вторую партию и не списывают склад дважды.
local smith, smithChar, smithInv = character(95, "human", "gph")
local assistant, workerChar, workerInv = character(96, "tailed", "gph")
local diner, dinerChar, dinerInv = character(97, "human")
city.state.districtPower.centre = true
city.state.stock.utility, city.state.stock.food = 10, 10
local factory = station("factoryworks", smith.pos)
local factorySession = {station = "factoryworks", district = "centre", entity = factory}
for _, person in ipairs({smithChar, workerChar}) do
	city.Person(person).shift = {department = "gph", start = os.time(), stage = 0}
end
assert(not city.actions.factoryBatch.check(diner, dinerChar))
assert(city.actions.factoryOrder.run(smith, smithChar, "", factorySession):find("Открыта", 1, true))
local orderID = city.state.kotunSites.m09.order
assert(city.actions.factoryBatch.run(smith, smithChar, "", factorySession):find("Готовлю", 1, true))
assert(city.actions.factoryBatch.run(assistant, workerChar, "", factorySession):find("Готовлю", 1, true))
currentTime = currentTime + city.config.kotun.factory.duration + 1
plugin:Think()
assert(not city.state.kotunSites.m09.order and city.state.stock.utility == 9)
local batch = smithInv:HasItem("wagtail_fasteners") or workerInv:HasItem("wagtail_fasteners")
assert(batch and batch:GetData("wagtailBatch") == orderID)
assert(not smithInv:HasItem("wagtail_fasteners") or not workerInv:HasItem("wagtail_fasteners"))

local canteenSession = {station = "canteen", district = "centre"}
city.state.districtPower.centre = false
assert(city.actions.canteenBuy.run(diner, dinerChar, "wagtail_compote", canteenSession):find("закрыта", 1, true))
city.state.districtPower.centre = true
dinerInv.full = true
local stockBefore, moneyBefore = city.state.stock.food, dinerChar.money
assert(city.actions.canteenBuy.run(diner, dinerChar, "wagtail_compote", canteenSession):find("Освободите", 1, true))
assert(city.state.stock.food == stockBefore and dinerChar.money == moneyBefore)
dinerInv.full = false
for _ = 1, city.config.kotun.canteen.reserveLimit do
	assert(city.actions.canteenBuy.run(diner, dinerChar, "wagtail_compote", canteenSession):find("Компот", 1, true))
end
assert(city.actions.canteenBuy.run(diner, dinerChar, "wagtail_compote", canteenSession):find("больше нет", 1, true))
assert(city.state.stock.food == stockBefore - 3 and math.abs(dinerChar.money - (moneyBefore - 4.35)) < .001)
assert(city.TerminalChoices(dinerChar, "canteen", {{"canteenBuy"}}).canteenBuy[1][2]:find("₽", 1, true))
print("Котунь: параллельные работы, питание, остатки и продажа блюд — OK")

local switches = {}
local function testLight(id)
	return {GetPos = function() return Vector(-7800, 4800, 64) end,
		Fire = function(_, state) switches[id] = state end}
end
local lamps = {kotun_light_nkz = {testLight("regular")},
	kotun_light_nkz_emergency = {testLight("emergency")}}
function ents.FindByName(name) return lamps[name] or {} end
city.state.infrastructure.power = 100
city.state.districtPower.centre = true
city.UpdateKotunLights()
assert(switches.regular == "TurnOn" and switches.emergency == nil)
city.state.districtPower.centre = false
city.UpdateKotunLights()
assert(switches.regular == "TurnOff" and switches.emergency == nil)
print("Котунь: аварийный свет НКЗ отделён от районной группы — OK")

-- Обыск идёт через тот же серверный таймер действий, что смены и ремонт.
local function checkKotunSearch()
	local cacheEntities, searchAnchors = {}, {}
	local position = Vector(-6000, 2500, 32)
	for index, id in ipairs({"courtyard", "river"}) do
		local origin = position + Vector(index * 280, 0, 0)
		searchAnchors["kotun_search_" .. id] = {GetPos = function() return origin end, GetAngles = function() return {} end}
	end
	function ents.FindByName(name) return searchAnchors[name] and {searchAnchors[name]} or {} end
	function ents.Create(class)
		if class == "wagtail_city_find" then return end
		assert(class == "wagtail_city_search", class)
		local entity = setmetatable({}, {__index = definitions[class]})
		function entity:SetPos(pos) self.pos = pos end
		function entity:GetPos() return self.pos end
		function entity:WorldSpaceCenter() return self.pos end
		function entity:SetAngles() end
		function entity:SetSearchID(id) self.id = id end
		function entity:GetSearchID() return self.id end
		function entity:SetSearchBusy(value) self.busy = value end
		function entity:SetSearchReadyAt(time) self.ready = time end
		function entity:SetModel(model) self.model = model end
		function entity:GetModelBounds() return Vector(-20, -20, -5), Vector(20, 20, 28) end
		function entity:PhysicsInit() end
		function entity:SetMoveType() end
		function entity:SetSolid() end
		function entity:SetCollisionBounds() end
		function entity:SetUseType() end
		function entity:GetPhysicsObject() return nil end
		function entity:Spawn() self:Initialize() cacheEntities[self.id] = self end
		function entity:CallOnRemove(_, callback) self.callback = callback end
		function entity:Remove() self.invalid = true self.callback(self) end
		return entity
	end
	function L(key) return key end
	local function setSearchRoll(pick)
		math.random = function(...)
			if select("#", ...) == 1 and ... == 100 then return pick end
			return random(...)
		end
	end
	plugin:PostLoadData()
	local box, satchel = cacheEntities.courtyard, cacheEntities.river
	assert(box.pos.z == position.z + 5 and not definitions.wagtail_city_search.Spawnable)
	plugin:PostLoadData()
	assert(box == cacheEntities.courtyard and satchel == cacheEntities.river)

	local finder, finderChar, finderInv = character(98, "human")
	local visitor, _, visitorInv = character(99, "tailed")
	box:Use(finder)
	assert(not city.Busy(finder))
	finder.pos, visitor.pos = box.pos, box.pos
	traceBlocked = true
	box:Use(finder)
	assert(not city.Busy(finder))
	traceBlocked = false
	box:Use(finder)
	box:Use(visitor)
	assert(box.busy and city.Busy(finder) and not city.Busy(visitor))
	plugin:PostEntityTakeDamage(finder, nil, true)
	assert(not box.busy and not city.Busy(finder) and finderInv.count == 0)

	local function searchStep(seconds)
		currentTime, realTime = currentTime + seconds, realTime + seconds
		plugin:Think()
	end
	searchStep(1)
	box:Use(finder)
	traceBlocked = true
	searchStep(5)
	assert(not box.busy and finderInv.count == 0)
	traceBlocked = false
	setSearchRoll(1)
	finderInv.full = true
	box:Use(finder)
	searchStep(5)
	assert(finderInv.count == 0 and not box.busy and saved.state.kotunSearch.courtyard.item == "wagtail_fabric")
	setSearchRoll(100)
	box:Use(visitor)
	searchStep(5)
	assert(visitorInv.acquired.wagtail_fabric == 1 and not box.busy and box.ready > currentTime)
	assert(city.Person(finderChar).log[1] == nil)
	box:Use(finder)
	assert(not city.Busy(finder))

	-- Загруженный сервер сохраняет срок пополнения, а прежняя сущность удаляется.
	plugin:SaveData()
	local untilRefill = saved.state.kotunSearch.courtyard.ready
	saved.stations = {}
	plugin:LoadData()
	plugin:PostLoadData()
	assert(box.invalid and cacheEntities.courtyard.ready > currentTime and city.state.kotunSearch.courtyard.ready == untilRefill)
	box = cacheEntities.courtyard
	finder.pos = box.pos
	searchStep(420)
	finderInv.full = false
	box:Use(finder)
	searchStep(5)
	assert(finderInv.count == 0 and city.state.kotunSearch.courtyard.ready == realTime + 150)

	setSearchRoll(85)
	satchel = cacheEntities.river
	finder.pos = satchel.pos
	satchel:Use(finder)
	searchStep(6)
	math.random = random
	local note = finderInv:HasItem("wagtail_fieldnotes")
	assert(note and note:GetData("letter"):find("гряду 132,2", 1, true))
	assert(city.Person(finderChar).log[1].detail:find("Полевые записи", 1, true))
	print("Котунь: обыск по E, дистанция, преграда, конкуренция, полный инвентарь, сохранение и записка — OK")
end
checkKotunSearch()
