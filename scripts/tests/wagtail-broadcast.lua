-- Чистый Lua: расписание, районная сеть, повтор записи и оповещение.
local root = "gamemodes/project_sdk/schema/plugins/city78_services/"
local absolute, real, wall = 7 * 3600 - 20, 0, 100000
local globals, resources, actions = {}, {}, {}
local changed, serial, cold = 0, 0, false
SERVER, CHAN_STATIC = true, 6
function CurTime() return real end
function IsValid(entity) return type(entity) == "table" and not entity.invalid end
function SetGlobalFloat(key, value) globals[key] = value end
os.time = function() return wall end
resource = {AddFile = function(path) resources[path] = true end}
Schema = {GetLocalForecast = function()
	return {"Вьюга", -24, "Проверьте одежду перед выходом.", "snow", .67, 1500, .50, false, "storm", "squall"}
end}
ix = {date = {GetFormatted = function() return "07:00" end}, wagtailCity = {
	config = {}, state = {districtPower = {centre = true, civil = true, industry = true}, radio = {history = {}}, posts = {}}
}}
local city = ix.wagtailCity
function city.ID() serial = serial + 1 return serial end
function city.District(pos) return pos end
function city.Now() return absolute end
function city.Hour() return math.floor(absolute / 3600) % 24 end
function city.CivicDate(t) return tostring(t) end
function city.IsColdWave() return cold end
function city.Changed() changed = changed + 1 end
function city.Action(id, _, _, fn) actions[id] = fn end
dofile(root .. "sh_broadcast.lua")
dofile(root .. "sv_broadcast.lua")
local air = city.air
local function device(kind, district)
	local row = {events = {}, stops = {}}
	function row:GetPos() return district end
	function row:EmitSound(path, level, pitch, volume, channel)
		assert(resources["sound/" .. path] and level > 0 and volume < 1 and channel == CHAN_STATIC and pitch == 100)
		self.events[#self.events + 1] = path
	end
	function row:StopSound(path) self.stops[#self.stops + 1] = path end
	function row:SetNW2Int(key, value) assert(key == air.signalKey) self.status = value end
	city.TrackAirDevice(row, kind)
	return row
end
local radio = device("radio", "centre")
local speaker = device("speaker", "civil")
local clock = device("clock", "centre")
local horn = device("horn", "industry")
local reader = {entity = radio, station = "radio", district = "centre"}
local function tick(gameTime, realTime)
	absolute, real = gameTime, realTime
	city.TickBroadcast(absolute, real)
end
local function sound(row, key)
	assert(row.events[#row.events] == air.Path(key), row.events[#row.events] or "нет звука")
end

tick(absolute, 0)
assert(#city.state.radio.history == 0 and radio.status == 1)
assert(city.AirSnapshot(reader) == nil)
actions.airOpen(nil, nil, "", reader)
assert(city.AirSnapshot(reader).upcoming:find("07:00", 1, true))
tick(7 * 3600, 1)
sound(radio, "weather_squall")
sound(speaker, "weather_squall")
sound(clock, "clock")
assert(#horn.events == 0 and #city.state.radio.history == 1)
assert(city.AirSnapshot(reader).live == air.titles.weather)
tick(7 * 3600 + 1, 1.3)
assert(#radio.events == 1 and #clock.events == 1)
tick(7 * 3600 + 5, 3.4)
assert(#clock.events == 2)

city.state.districtPower.centre = false
tick(7 * 3600 + 8, 3.7)
assert(radio.status == 0 and radio.stops[1] == air.Path("weather_squall") and #speaker.stops == 0)
assert(actions.broadcast(nil, nil, "", reader):find("обесточен", 1, true))
city.state.districtPower.centre = true
tick(7 * 3600 + 15, 4)
assert(#radio.events == 1, "после восстановления не воспроизводится прерванный выпуск")
assert(actions.broadcast(nil, nil, "", reader):find("Повтор", 1, true))
assert(#radio.events == 2 and #speaker.events == 1)
assert(actions.broadcast(nil, nil, "", reader):find("уже", 1, true))

city.state.event = {id = "storm"}
tick(7 * 3600 + 18, 5)
sound(radio, "static")
sound(speaker, "static")
assert(city.state.radio.history[1].cut and city.AirSnapshot(reader).signal == 2)
tick(7 * 3600 + 20, 7)
assert(#radio.events == 3 and city.AirSnapshot(reader).live == nil)
city.state.event = nil

tick(8 * 3600, 400)
sound(horn, "horn")
tick(9 * 3600 + 100, 800)
assert(#city.state.radio.history == 1, "при скачке времени пропущенный выпуск не повторяется")
city.state.posts[1] = {id = 70, official = true, text = "Отремонтирована котельная.", at = absolute}
tick(20 * 3600, 1200)
sound(radio, "bulletin")
assert(city.AirSnapshot(reader).recent[1].text:find("Отремонтирована котельная", 1, true))

city.state.event = {id = "emission", warningUntil = wall + 180}
city.BroadcastShelter()
tick(20 * 3600 + 1, 1201)
assert(globals[air.shelterKey] == 1381)
assert(radio.stops[#radio.stops] == air.Path("bulletin"))
assert(actions.broadcast(nil, nil, "", reader):find("оповещение", 1, true))
tick(20 * 3600 + 60, 1204)
sound(radio, "shelter")
assert(city.AirSnapshot(reader).recent[1].title == air.titles.shelter)
city.state.event = {id = "blackout"}
tick(20 * 3600 + 75, 1205)
assert(globals[air.shelterKey] == 0)
assert(radio.status == 0 and speaker.status == 0 and horn.status == 0)
assert(radio.stops[#radio.stops] == air.Path("shelter"))

city.state.event = nil
cold = true
tick(36 * 3600, 2000)
assert(city.state.radio.history[#city.state.radio.history].kind == "shelter", "во время сильного мороза лекция отменяется")
tick(39 * 3600, 2100)
sound(radio, "interlude")
city.ResetBroadcast()
assert(radio.stops[#radio.stops] == air.Path("interlude") and globals[air.shelterKey] == 0)
assert(changed > 0)
print("Городской эфир: расписание, отключения, помехи, повтор, гудок, часы и тревога — OK")
