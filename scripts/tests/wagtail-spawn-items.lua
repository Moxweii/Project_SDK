-- Чистый Lua: права размещения, ванильные покупки и вкладка каталога.
local schema = "gamemodes/project_sdk/schema/"
local handlers, commands, requests = {}, {}, {}
local placed, undone, cleaned, owned = 0, 0, 0, 0
local time, pending, engineDenial = 0
local admin, character = {admin = true}, {}
local enabled = true
function IsValid(value) return type(value) == "table" and not value.invalid end
function CurTime() return time end
function admin:IsAdmin() return self.admin end
function admin:IsPlayer() return true end
function admin:Alive() return not self.dead end
function admin:IsRestricted() return self.restricted == true end
function admin:GetCharacter() return character end
function admin:GetItemDropPos() return {valid = not self.outside} end
function admin:AddCleanup(category)
	assert(category == "wagtail_items")
	cleaned = cleaned + 1
end
cleanup = {Register = function(category) assert(category == "wagtail_items") end}
concommand = {Add = function(name, fn) commands[name] = fn end}
undo = {
	Create = function(name) assert(name == "WagtailItem") end, AddEntity = function() end,
	SetPlayer = function(client) assert(client == admin) end, Finish = function() undone = undone + 1 end
}
hook = {Add = function(name, _, fn) handlers[name] = fn end, Run = function(name)
	if name == "PlayerSpawnSENT" and engineDenial then return false end
	if name == "PlayerSpawnedSENT" then owned = owned + 1 end
end}
util = {AddNetworkString = function() end, IsInWorld = function(pos) return pos.valid end, IsValidModel = function() return true end}
net = {
	Receive = function(name, fn) handlers[name] = fn end,
	ReadUInt = function() error("Отключённый «Бизнес» не должен читать заказ") end,
	ReadString = function() error("Отключённая посылка не должна читаться") end
}
ix = {
	config = {Get = function() return enabled end},
	item = {
		list = {
			bread = {name = "Хлеб", category = "Провизия"},
			bandage = {name = "Бинт", category = "Медицина"},
			base_food = {name = "Шаблон", isBase = true}
		},
		Spawn = function(id, position, callback)
			assert(position.valid)
			placed = placed + 1
			pending = {id = id, finish = callback}
		end
	}
}
Schema, SERVER = {disableBusiness = true}, true
local source = assert(io.open("gamemodes/helix/gamemode/core/libs/sh_business.lua", "r"))
local native = source:read("*a"):gsub("!=", "~="):gsub("!", "not ")
source:close()
assert(load(native, "sh_business.lua"))()
assert(not ix.business.IsEnabled())
handlers.ixBusinessBuy(80, admin)
handlers.ixShipmentUse(48, admin)
Schema = {}
assert(ix.business.IsEnabled())
enabled = false
assert(not ix.business.IsEnabled())

dofile(schema .. "sv_spawnitems.lua")
local request = commands.wagtail_spawn_item
admin.admin = false
request(admin, "", {"bread"})
admin.admin = true
request(admin, "", {"base_food"})
request(admin, "", {"unknown"})
request(admin, "", {"bread", "2"})
admin.restricted = true
request(admin, "", {"bread"})
admin.restricted, admin.outside = false, true
request(admin, "", {"bread"})
admin.outside, engineDenial = false, true
request(admin, "", {"bread"})
engineDenial = false
assert(placed == 0)
request(admin, "", {"bread"})
request(admin, "", {"bread"})
assert(placed == 1 and pending.id == "bread")

local removed = 0
local instance = {Remove = function() removed = removed + 1 end}
pending.finish(instance, {})
assert(removed == 0 and undone == 1 and cleaned == 1 and owned == 1)
time = 1
request(admin, "", {"bandage"})
character = {}
pending.finish(instance, {})
assert(removed == 1 and undone == 1)

local noop = function() end
local panelMethods = {
	Add = function(self, class) return vgui.Create(class, self) end,
	SetText = function(self, value) self.value = value end,
	GetValue = function(self) return rawget(self, "value") or "" end,
	SetVisible = function(self, state) self.visible = state end,
	GetVBar = function(self) return self end,
	Clear = function(self) self.children = {} end,
	AddNode = function(self, name) local item = self:Add("Node") item.value = name return item end,
	SetTooltip = function(self, value) self.tip = value end
}
local menu
vgui = {Create = function(class, parent)
	local panel = setmetatable({class = class, children = {}}, {__index = function(_, key)
		return panelMethods[key] or noop
	end})
	if parent then parent.children[#parent.children + 1] = panel end
	return panel
end}
spawnmenu = {AddCreationTab = function(title, build) assert(title == "Предметы") menu = build end}
language = {Add = noop}
function LocalPlayer() return admin end
function RealTime() return time end
function L2() end
function RunConsoleCommand(command, id) requests[#requests + 1] = {command, id} end
function string.Trim(value) return value:match("^%s*(.-)%s*$") end
string.utf8lower = string.lower
SortedPairs = pairs
Color = function(...) return {...} end
Material = noop
file = {Exists = function() return false end}
surface = {CreateFont = noop}
math.Round = math.Round or function(value) return math.floor(value + 0.5) end
math.Clamp = math.Clamp or function(value, low, high) return math.min(math.max(value, low), high) end
function ScrH() return 1080 end

dofile(schema .. "libs/cl_inventory_theme.lua")
dofile(schema .. "libs/cl_service_theme.lua")
dofile(schema .. "cl_spawnitems.lua")
local ui = menu()
local search, tree, scroll = ui.children[1], ui.children[3], ui.children[4]
local grid = scroll.children[1]
assert(#grid.children == 2 and #tree.children == 3)
search.value = "BAND"
search:OnValueChange()
time = time + 0.2
ui:Think()
assert(#grid.children == 1)
local icon = grid.children[1].children[2]
assert(icon.tip:find("Бинт", 1, true))
admin.admin = false
icon:DoClick()
assert(#requests == 0)
admin.admin = true
icon:DoClick()
assert(requests[1][1] == "wagtail_spawn_item" and requests[1][2] == "bandage")

print("Q: каталог, поиск, права размещения, очистка и отключение «Бизнеса» — OK")
