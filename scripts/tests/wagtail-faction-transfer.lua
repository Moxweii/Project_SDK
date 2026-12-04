-- Проверяет команду Helix вместе с действительными фракциями и назначениями Wagtail.
local folder = "gamemodes/project_sdk/schema/plugins/staff_roster/"
local function read(path)
    local handle = assert(io.open(path))
    local source = handle:read("*a")
    handle:close()
    return source
end

local lower = {}
local alphabet = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
local translated = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
for i = 1, #alphabet, 2 do lower[alphabet:sub(i, i + 1)] = translated:sub(i, i + 1) end
function string:utf8lower() return (self:lower():gsub("[\208\209][\128-\191]", lower)) end
function string.Trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function Color(...) return {...} end
function IsValid(value) return value ~= nil end
function istable(value) return type(value) == "table" end
function L(name) return name end

local teams, factions, classes, commands = {}, {}, {}, {}
local service, clients = {}, {}
ix = {
    faction = {teams = teams, indices = factions,
        Get = function(id) return factions[id] or teams[id] end,
        GetIndex = function(id) return teams[id].index end},
    class = {list = classes, Get = function(index) return classes[index] end},
    util = {Include = function(file)
        if file ~= "cl_roster.lua" then dofile(folder .. file) end
    end},
    log = {AddType = function() end, Add = function() end},
    type = {character = 1, text = 2},
    command = {Add = function(name, spec) commands[name] = spec end}
}
util = {AddNetworkString = function() end}
net = {Receive = function() end}
hook = {Run = function(event, ...)
    if event == "CharacterVarChanged" then service:CharacterVarChanged(...) end
end}
player = {Iterator = function() return ipairs(clients) end}

for index, id in ipairs({"resident", "gs", "gsr", "vdk", "pack", "visitors"}) do
    FACTION = {uniqueID = id, index = index, name = "Сторонний отряд"}
    if index == 1 then dofile("gamemodes/project_sdk/schema/factions/sh_resident.lua")
    elseif index < 6 then dofile(folder .. "factions/sh_" .. id .. ".lua") end
    factions[index], teams[id] = FACTION, FACTION
end
PLUGIN = service
dofile(folder .. "sh_plugin.lua")
local roster = ix.staffRoster
local ids = {}
for id in pairs(roster.jobs) do ids[#ids + 1] = id end
table.sort(ids)
assert(#ids == 78)
for index, id in ipairs(ids) do
    CLASS = {index = index, uniqueID = id}
    dofile(folder .. "classes/sh_" .. id .. ".lua")
    assert(CLASS.faction and roster.departments[CLASS.department])
    classes[index] = CLASS
end

local code = read("gamemodes/helix/gamemode/core/sh_commands.lua")
local first = assert(code:find('ix.command.Add("PlyTransfer"', 1, true))
local last = assert(code:find('ix.command.Add("CharSetClass"', first, true))
assert((loadstring or load)(code:sub(first, last - 1):gsub("!", "not ")))()
local transfer = commands.PlyTransfer
assert(transfer.adminOnly == true)
function transfer:OnCheckAccess(client) return client.admin end

local admin = {admin = true, GetName = function() return "Администратор" end, NotifyLocalized = function() end}
local subject = {GetName = function() return "Житель" end, NotifyLocalized = function() end,
    Notify = function(self, message) self.notice = message end,
    HasWhitelist = function(_, index) return factions[index].isDefault end}
clients = {admin, subject}
local char = {vars = {faction = "resident"}, data = {city78RegistryGrade = 9, city78RegistryApprovals = {kvd = true}}}
function char:GetFaction() return teams[self.vars.faction].index end
function char:SetFaction(index)
    local old = self:GetFaction()
    self.vars.faction = factions[index].uniqueID
    hook.Run("CharacterVarChanged", self, "faction", old, index)
end
function char:GetData(key, fallback) return self.data[key] or fallback end
function char:SetData(key, value) self.data[key] = value end
function char:GetPlayer() return subject end
function char:GetClass() return self.class end
function char:SetClass(index)
    local old = self.class
    self.class = index
    hook.Run("CharacterVarChanged", self, "class", old, index)
end
function char:GetName() return "Имя Фамилия" end
function char:Save() self.saved = self.vars.faction end
local function go(name, faction, job)
    assert(transfer:OnRun(admin, char, name) == nil, name)
    local data, assigned = roster.GetAssignment(char)
    assert(char.saved == faction and char:GetFaction() == teams[faction].index)
    assert(data.job == job and (assigned and assigned.uniqueID) == job)
    assert(not subject:HasWhitelist(char:GetFaction()) or faction == "resident")
end

go("  ГСР  ", "gsr", "nkt_registrar")
assert(char.data.city78RegistryGrade == nil and char.data.city78RegistryApprovals == nil)
char:SetClass(roster.GetJob("gph_mechanic").index)
go("GSR", "gsr", "gph_mechanic")
go("Союзная Опека", "gs", "gik_secretary")
go("ВДК", "vdk", "osp_liaison")
go("ДИКАЯ СТАЯ", "pack", "camp_newcomer")
char:SetClass(nil)
go("СВС", "pack", "camp_newcomer")
assert(transfer:OnRun(admin, char, "visitors") == "@charNotWhitelisted")
assert(transfer:OnRun(admin, char, "НЕИЗВЕСТНАЯ") == "@invalidFaction")
assert(transfer:OnRun(admin, char, "союз") == "@invalidFaction")
go("Жители", "resident", nil)
print("PlyTransfer: four factions, Russian names and aliases, starter roles, persistence, no stale access and third-party whitelist passed.")
