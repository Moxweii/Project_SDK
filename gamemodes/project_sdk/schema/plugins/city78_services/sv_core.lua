local city, plugin = ix.wagtailCity, PLUGIN
local cfg = city.config
local stations, sessions = {}, {}
local loading, stopping = false, false
local nextSave = "wagtailCityFlush"
local serial = 0
local catalogue = {}
for _, row in ipairs(cfg.catalog) do catalogue[row[1]] = {group = row[2], price = row[3]} end
city.catalogue = catalogue
city.actions = {}
local key = "wagtailCity"
local ledgerKey = "city78Registry"

util.AddNetworkString(city.snapshot)
util.AddNetworkString(city.action)
util.AddNetworkString(city.closeScreen)

function city.Now()
	return math.floor(ix.date.Get():spanseconds())
end

function city.RoundMoney(amount)
	return ix.currency.RoundAmount and ix.currency.RoundAmount(amount) or math.Round(amount * 100) / 100
end

function city.Budget(delta)
	city.state.budget = city.RoundMoney(city.state.budget + delta)
	city.Changed()
end

function city.Day(now) return math.floor((now or city.Now()) / cfg.day) end
function city.Hour(now) return math.floor((now or city.Now()) / 3600) % 24 end

function city.NewState()
	local result = {budget = cfg.initialBudget, order = 52, unrest = 22, trust = 52,
		stock = table.Copy(cfg.stock), district = {}, journal = {}, orders = {}, tickets = {}, applications = {}, posts = {},
		tasks = {}, infrastructure = {power = 100, water = 100}, nextID = 0, homes = {}, housing = {holds = {}}, plants = {},
		letters = {}, lost = {}, weekStats = {}, districtPower = {}, ward = {}, priority = "", season = "winter", gazette = {},
		expeditions = {rumors = {}, finds = {}}, officeDispatch = {}, officeMail = {}, officeOrders = {}, kotunSearch = {},
		publicQueues = {}, coldWave = {}, radio = {history = {}}, stationNews = {}, kotunSites = {}}
	for id in pairs(cfg.districts) do
		result.district[id] = {trust = 50, trash = 0, snow = 0, illnesses = 0}
		result.districtPower[id] = true
	end
	return result
end
city.state = city.NewState()

function city.Changed()
	if not loading and not stopping and not timer.Exists(nextSave) then
		timer.Create(nextSave, 1, 1, function() plugin:SaveData() end)
	end
end

function city.ID()
	local state = city.state
	state.nextID = state.nextID + 1
	return state.nextID
end

function city.Journal(kind, detail, district)
	local state = city.state
	state.journal[#state.journal + 1] = {at = city.Now(), kind = kind, detail = detail, district = district}
	if #state.journal > cfg.maxJournal then table.remove(state.journal, 1) end
	city.Changed()
end

function city.Person(character)
	local data = character:GetData(key)
	if not istable(data) then
		data = {bank = 0, debt = 0, hygiene = 100, fatigue = 0, wild = 0, trace = {}, log = {}, lastDay = city.Day(),
			transfers = 0, dailyOrders = 0, pendingWages = 0, loyaltyToday = 0, weekShifts = 0, stock = {}, reports = 0}
		character:SetData(key, data, true)
	end
	return data
end

function city.SavePerson(character, data)
	character:SetData(key, data, true)
	character:Save()
end

function city.Ledger(character)
	local data = character:GetData(ledgerKey)
	return istable(data) and data or {loyalty = 0, violation = 0, shifts = 0, rations = 0}
end

function city.PersonLog(character, detail)
	local data = city.Person(character)
	data.log[#data.log + 1] = {at = city.Now(), detail = detail}
	if #data.log > cfg.maxJournal then table.remove(data.log, 1) end
	city.SavePerson(character, data)
end

function city.Race(character)
	return character.GetProjectSDKSpecies and character:GetProjectSDKSpecies()
		or character:GetData("race", character:GetData("projectSDKSpecies", "human"))
end

function city.Chip(character)
	local med = ix.plugin.Get("scavhud")
	if not med or not med.medical then return false end
	if (city.Ledger(character).violation or 0) >= 10 or city.state.event and city.state.event.id == "storm" then return false end
	local code, status = med.medical.ReadChip(character)
	return med.medical.chips[code] ~= nil and status == med.medical.chipStatus.active
end

function city.Job(character)
	local roster = ix.staffRoster
	if not roster then return end
	local _, job = roster.GetAssignment(character)
	return job and job.department
end

function city.Faction(character)
	local faction = ix.faction.Get(character:GetFaction())
	return faction and faction.uniqueID
end

function city.Level(character)
	local points = city.Ledger(character).loyalty or 0
	return points >= 100 and 5 or points >= 60 and 4 or points >= 30 and 3 or points >= 10 and 2 or 1
end

function city.Points(character, loyalty, violation, reason)
	local citizen, ledger = city.Person(character), city.Ledger(character)
	local day = city.Day()
	if citizen.loyaltyDay ~= day then citizen.loyaltyDay, citizen.loyaltyToday = day, 0 end
	if loyalty > 0 then
		loyalty = math.min(loyalty * (city.Race(character) == "tailed" and 0.5 or 1), cfg.dailyLoyalty - (citizen.loyaltyToday or 0))
		citizen.loyaltyToday = (citizen.loyaltyToday or 0) + loyalty
	end
	ledger.loyalty = math.max(0, (ledger.loyalty or 0) + loyalty)
	ledger.violation = math.max(0, (ledger.violation or 0) + violation)
	if violation > 0 then citizen.lastViolation = day end
	character:SetData(ledgerKey, ledger, true)
	city.PersonLog(character, string.format("%s · ОЛ %+.1f / ОН %+d", reason, loyalty, violation))
end

function city.MarketFactor(group)
	local state = city.state
	local shortage = math.Clamp(1 - state.stock[group] / cfg.stock[group], 0, 1)
	local factor = 1 + shortage * 0.30
	local event = state.event and cfg.events[state.event.id]
	if event and event.stock == group then factor = factor * event.price end
	if group == "fuel" and city.IsColdWave() then factor = factor * cfg.coldWave.fuelPrice end
	if state.budget < 200 then factor = factor * 1.12 end
	return factor
end

function city.Price(id, character)
	local data = catalogue[id]
	if not data then return end
	local surcharge = character and cfg.roles[city.Job(character)] ~= data.group and 1.10 or 1
	return math.max(0.01, city.RoundMoney(data.price * city.MarketFactor(data.group) * surcharge))
end

local kotunDistricts = {
	centre = {-7800, 4800}, civil = {-10900, 5400}, sloboda = {-7100, 1400},
	joint = {-4700, 4400}, industry = {5700, -6900}, forest = {7300, 4100}
}

function city.District(pos)
	local winner, best
	local districts = game and game.GetMap() == "rp_komsomolsk_kotun" and kotunDistricts
	for _, id in ipairs(cfg.districtOrder) do
		local p = districts and districts[id] or cfg.districts[id].point
		local distance = (pos.x - p[1]) ^ 2 + (pos.y - p[2]) ^ 2
		if not best or distance < best then winner, best = id, distance end
	end
	return winner
end

local up = Vector(0, 0, 16384)
function city.Outside(client)
	local from = client:EyePos()
	local trace = util.TraceLine({start = from, endpos = from + up, filter = client, mask = MASK_SOLID_BRUSHONLY})
	return not trace.Hit or trace.HitSky == true
end

function city.Inventory(character) return character:GetInventory() end

function city.Give(character, id, data)
	local inv = city.Inventory(character)
	return inv and ix.item.list[id] and inv:Add(id, 1, data)
end

function city.FindMaterials(character, requirements, fresh)
	local items = {}
	local inv = city.Inventory(character)
	if not inv then return end
	for id, quantity in pairs(requirements) do
		local count = 0
		for _, item in pairs(inv:GetItems()) do
			if item.uniqueID == id and (not fresh or city.GetFoodGrade(item) < 2) then
				count = count + 1
				items[#items + 1] = item
				if count >= quantity then break end
			end
		end
		if count < quantity then return end
	end
	return items
end

function city.UseMaterials(items)
	for _, item in ipairs(items) do item:Remove() end
end

function city.Actor(client)
	if IsValid(client) and client:IsPlayer() and client:Alive() and not client:IsRestricted() then return client:GetCharacter() end
end

local function stationID(entity)
	if not IsValid(entity) then return end
	local id = entity:GetClass():match("^wagtail_city_(%w+)$")
	return cfg.stations[id] and id
end

local function near(client, entity)
	if not IsValid(entity) or client:GetPos():DistToSqr(entity:GetPos()) > cfg.range ^ 2 then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = entity:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == entity
end

local function allowed(client, char, station, def)
	return not def.check or def.check(client, char, station)
end

function city.Action(id, title, prompt, func, check)
	city.actions[id] = {title = title, prompt = prompt, run = func, check = check}
end

local summaryActions = {"dossier", "diaryOpen", "diaryWrite", "payrollOpen", "tracks", "airOpen", "read", "municipal"}
local function actionList(session)
	if session.office then return session.office.actions end
	return session.station and cfg.stations[session.station].actions or summaryActions
end

local function description(client, session, notice)
	local char, state = session.character, city.state
	local station = session.station
	if station == "civic" then city.CivicTick(char, city.Now()) end
	local person, ledger = city.Person(char), city.Ledger(char)
	local area = session.district
	local district = state.district[area]
	local queue = city.QueueSnapshot(char, session)
	local actions, lines = {}, {}
	local ids = actionList(session)
	for _, id in ipairs(ids) do
		local def = city.actions[id]
		if def and allowed(client, char, station, def) and (not session.office or city.OfficeCanAct(char, session.office, id))
			and (station ~= "civic" or city.CivicCanShow(char, id)) then
			local label = session.office and session.office.labels[id] or def.title
			actions[#actions + 1] = {id, label, def.prompt}
		end
	end
	if session.office then
		city.OfficeLines(lines, char, session.office, session.district)
	elseif station == "civic" then
		city.CivicLines(lines, char)
	else
		if city.ExplorationLines then city.ExplorationLines(lines, client, char, station) end
		if city.DescribeStation then city.DescribeStation(lines, client, char, station) end
		if city.KotunSiteLines then city.KotunSiteLines(lines, station, area) end
	end
	if not session.office then city.CivicGuidance(lines, char, station) end
	if not session.office and (not station or station == "radio") then
		local forecast = Schema:GetLocalForecast()
		table.insert(lines, 1, string.format("Погода · %s · %d °C. %s", forecast[1], forecast[2], forecast[3]))
	end
	local weatherNotice = city.ColdWaveNotice()
	if weatherNotice then table.insert(lines, 1, weatherNotice) end
	for index = #lines, cfg.snapshotRows + 1, -1 do lines[index] = nil end
	local title = session.office and session.office.title or station and cfg.stations[station].name or "Городская сводка"
	local payload = {
		id = session.id, title = title, notice = notice, date = ix.date.GetFormatted("%d.%m.%Y %H:%M"),
		district = cfg.districts[area].name, actions = actions, lines = lines,
		stock = station and cfg.stations[station].stocks and city.StockChoices(char, station),
		rumors = (station == "board" or station == "radio") and city.RumorChoices(char),
		choices = city.TerminalChoices and city.TerminalChoices(char, station, actions),
		civic = station == "civic",
		archive = city.ArchiveSnapshot(char, session),
		air = city.AirSnapshot(session),
		cards = station == "civic" and city.CivicCards(char),
		queue = queue,
		guide = city.CivicGuideSnapshot(char),
		screen = (session.screen or session.office) and session.entity or nil,
		screenStation = station,
		screenOffice = session.office ~= nil,
		screenTime = math.max(0, session.expires - CurTime()),
		funds = session.screen and station == "civic" and {
			ix.currency.Get(char:GetMoney()), ix.currency.Get(person.bank or 0)
		} or nil,
		stats = {string.format("ОЛ %.1f · ОН %d · уровень %d", ledger.loyalty or 0, ledger.violation or 0, city.Level(char)),
			string.format("Усталость %d%% · чистота %d%%", math.Round(person.fatigue or 0), math.Round(person.hygiene or 100)),
			string.format("Порядок %d · недовольство %d · доверие %d", state.order, state.unrest, state.trust),
			string.format("Запасы района · мусор %d · снег %d", district.trash, district.snow),
			"Наличные " .. ix.currency.Get(char:GetMoney()) .. " · счёт " .. ix.currency.Get(person.bank or 0)}
	}
	local event = state.event and cfg.events[state.event.id]
	if event then payload.event = event.name end
	net.Start(city.snapshot)
	net.WriteTable(payload)
	net.Send(client)
end

local function open(client, char, station, entity, office, access, screen)
	serial = serial % 4294967295 + 1
	local value = {id = serial, character = char, station = station, entity = entity, office = office, access = access, screen = screen,
		district = city.District(client:GetPos()), expires = CurTime() + city.StationSessionTime(station), nextCall = CurTime() + 0.15}
	local anchor = office and office.anchor and city.GetStation(office.anchor)
	if IsValid(anchor) then value.district = city.District(anchor:GetPos()) end
	sessions[client] = value
	description(client, value)
end

function city.OpenOffice(client, id, entity, access)
	local char, office = city.Actor(client), city.offices[id]
	if char and office and city.Faction(char) == office.faction and access(client, char) then
		open(client, char, nil, entity, office, access)
	end
end

function city.OpenStation(client, entity)
	local char, id = city.Actor(client), stationID(entity)
	if char and id and near(client, entity) then open(client, char, id, entity, nil, nil, cfg.stations[id].screen) end
end

function city.HasTerminalSession(client, entity)
	local session = sessions[client]
	return session and (session.office or session.screen) and session.entity == entity and CurTime() < session.expires
end

net.Receive(city.closeScreen, function(length, client)
	if length ~= 32 then return end
	local id = net.ReadUInt(32)
	local session = sessions[client]
	if session and session.id == id and (session.screen or session.office) then sessions[client] = nil end
end)

local nextScreenCheck = 0
hook.Add("Think", "WagtailCityValidateScreens", function()
	local now = CurTime()
	if now < nextScreenCheck then return end
	nextScreenCheck = now + 0.3
	for client, session in pairs(sessions) do
		if session.screen or session.office then
			local current = city.Actor(client)
			if current ~= session.character or now >= session.expires
				or session.screen and not near(client, session.entity)
				or session.access and not session.access(client, current) then
				sessions[client] = nil
				if IsValid(client) then
					net.Start(city.snapshot)
					net.WriteTable({id = session.id, screenClosed = true})
					net.Send(client)
				end
			end
		end
	end
end)

function city.UseScreen(client, entity)
	local screen = ix.wagtailStation
	local id = stationID(entity)
	if not id or not cfg.stations[id].screen or not screen then return end
	local char = city.Actor(client)
	if not char then return end
	if city.HasTerminalSession(client, entity) then return end
	local x, y = screen.Aim(client, entity, cfg.range, true)
	if not screen.Inside(x, y, screen.login) or not near(client, entity) then return end
	if CurTime() >= (client.wagtailScreenNext or 0) then
		client.wagtailScreenNext = CurTime() + 0.5
		open(client, char, id, entity, nil, nil, true)
	end
	return true
end

function PLUGIN:KeyPress(client, key)
	if key ~= IN_USE or not city.Actor(client) then return end
	for entity in pairs(stations) do
		if city.UseScreen(client, entity) then return end
	end
end

function city.CanReachStation(client, entity, id)
	return stationID(entity) == id and near(client, entity)
end

function city.GetStation(id)
	local result
	for entity in pairs(stations) do
		if stationID(entity) == id and (not result or entity:EntIndex() < result:EntIndex()) then result = entity end
	end
	return result
end

function city.TrackStation(entity)
	stations[entity] = true
	city.TrackAirDevice(entity, stationID(entity))
	entity:CallOnRemove("wagtailCityStation", function(removed)
		city.UntrackAirDevice(removed)
		stations[removed] = nil
		city.Changed()
	end)
	city.Changed()
end

function PLUGIN:LoadData()
	local saved = self:GetData({})
	city.ResetBroadcast()
	if city.ClearFinds then city.ClearFinds() end
	if city.ClearKotunSearch then city.ClearKotunSearch() end
	local data = city.NewState()
	for k, value in pairs(saved.state or {}) do if data[k] ~= nil or k == "event" or k == "calendar" or k == "train" then data[k] = value end end
	city.NormalizeHousingIDs(data)
	city.state = data
	if ix.date.current then city.SyncColdWave(city.Now()) end
	city.seedRevision = saved.seedRevision or (saved.seeded and 1 or 0)
	loading = true
	for _, entry in ipairs(saved.stations or {}) do
		if cfg.stations[entry.id] then
			local entity = ents.Create("wagtail_city_" .. entry.id)
			if IsValid(entity) then
				entity:SetPos(entry.pos)
				entity:SetAngles(entry.angles)
				entity:Spawn()
			end
		end
	end
	loading = false
end

function PLUGIN:PostLoadData()
	local revision = city.seedRevision or 0
	if game.GetMap() == "rp_komsomolsk_kotun" then
		local placed = {}
		for entity in pairs(stations) do placed[stationID(entity)] = true end
		for id, def in pairs(cfg.stations) do
			local anchor = not placed[id] and ents.FindByName("kotun_service_" .. id)[1]
			if IsValid(anchor) then
				local entity = ents.Create("wagtail_city_" .. id)
				if IsValid(entity) then
					entity.wagtailMapFixture = true
					entity:SetPos(anchor:GetPos() + Vector(0, 0, def.z))
					entity:SetAngles(anchor:GetAngles())
					entity:Spawn()
				end
			end
		end
		if city.PlaceKotunSearch then city.PlaceKotunSearch() end
		return
	end
	if revision >= cfg.stationSeedRevision or game.GetMap() ~= "rp_nizhnelesograviysk" then return end
	local placed = {}
	for entity in pairs(stations) do placed[stationID(entity)] = true end
	for id, def in pairs(cfg.stations) do
		if def.point and not placed[id] and (def.seedRevision or 1) > revision then
			local x, y = unpack(def.point)
			local trace = util.TraceLine({start = Vector(x, y, 55), endpos = Vector(x, y, -95), mask = MASK_SOLID_BRUSHONLY})
			if trace.Hit and trace.HitNormal.z >= 0.6 then
				local entity = ents.Create("wagtail_city_" .. id)
				if IsValid(entity) then
					entity:SetPos(trace.HitPos + Vector(0, 0, def.z))
					entity:SetAngles(Angle(0, -90, 0))
					entity:Spawn()
				end
			end
		end
	end
	city.seedRevision = cfg.stationSeedRevision
	city.Changed()
end

function PLUGIN:SaveData()
	local list = {}
	for entity in pairs(stations) do
		local id = stationID(entity)
		if id and not entity.wagtailMapFixture then
			list[#list + 1] = {id = id, pos = entity:GetPos(), angles = entity:GetAngles()}
		end
	end
	self:SetData({state = city.state, stations = list, seedRevision = city.seedRevision})
end

function PLUGIN:OnUnload()
	hook.Remove("Think", "WagtailCityValidateScreens")
	stopping = true
	city.ResetBroadcast()
	if city.ClearScreenNews then city.ClearScreenNews() end
	SetGlobalBool("wagtailColdWave", false)
	SetGlobalInt("wagtailCityVisual", 0)
	timer.Remove(nextSave)
	if city.ClearFinds then city.ClearFinds() end
	if city.ClearKotunSearch then city.ClearKotunSearch() end
	for entity in pairs(stations) do if IsValid(entity) then entity:Remove() end end
end

function PLUGIN:FilterCharacterSyncData(_, payload)
	if not payload.data or not payload.data[key] then return end
	local data = table.Copy(payload.data)
	data[key] = nil
	payload.data = data
end

function PLUGIN:PlayerDisconnected(client)
	sessions[client] = nil
	if city.ClearPlayer then city.ClearPlayer(client) end
end

function PLUGIN:PlayerLoadedCharacter(client, character)
	self:PlayerDisconnected(client)
	city.CivicSyncGuide(client, character)
	local inventory = character:GetInventory()
	if inventory then
		for _, item in pairs(inventory:GetItems()) do city.MarkFood(item) end
	end
end

function PLUGIN:OnCharacterCreated(_, character)
	city.PersonLog(character, "Заведено личное дело №" .. character:GetID())
end

net.Receive(city.action, function(length, client)
	if length < 32 or length > (cfg.archive.noteBytes + 40) * 8 or CurTime() < (client.wagtailCityNext or 0) then return end
	client.wagtailCityNext = CurTime() + 0.35
	local id = net.ReadUInt(32)
	local char = city.Actor(client)
	if not char then return end
	if id == 0 and length == 32 then open(client, char) return end
	local session = sessions[client]
	if length < 48 or not session or session.id ~= id or session.character ~= char or CurTime() >= session.expires
		or CurTime() < session.nextCall then return end
	if session.station and not near(client, session.entity) then sessions[client] = nil return end
	if session.access and not session.access(client, char) then sessions[client] = nil return end
	local name, value = net.ReadString(), net.ReadString()
	local diary = name == "diaryWrite"
	local limit = diary and cfg.archive.noteBytes or cfg.maxInput
	local controls = diary and "[%z\1-\9\11-\31]" or "[%z\1-\31]"
	if #name > 30 or #value > limit or value:find(controls) then return end
	local def = city.actions[name]
	local list = actionList(session)
	local found = false
	for _, option in ipairs(list) do if option == name then found = true break end end
	if not found or not def or not allowed(client, char, session.station, def)
		or session.office and not city.OfficeCanAct(char, session.office, name) then return end
	session.nextCall = CurTime() + 0.45
	if not city.ArchiveActions[name] then session.archive = nil end
	if name ~= "airOpen" and name ~= "broadcast" then session.airView = nil end
	local result = def.run(client, char, string.Trim(value), session)
	session.expires = CurTime() + (session.archive and cfg.archive.session or city.StationSessionTime(session.station))
	description(client, session, result)
end)

ix.command.Add("City", {description = "Открыть городскую сводку и личное дело.", OnRun = function(_, client)
	local char = city.Actor(client)
	if char then open(client, char) end
end})
