-- Проверка штатных операций Helix с дробной суммой и совместимого формата сохранения.
local root = "gamemodes/helix/"
SERVER = true
GM = {}
ix = {meta = {character = {}}, log = {Add = function() end}}
local function loadGLua(path)
	local file = assert(io.open(path))
	local source = file:read("*a")
	file:close()
	return assert(load(source:gsub("!=", "~="):gsub("!", "not "), path))()
end
function math.Round(n) return math.floor(n + 0.5) end
function table.Copy(value)
	local out = {}
	for key, element in pairs(value) do out[key] = element end
	return out
end
function IsValid(value) return type(value) == "table" and value.valid end
function isvector(value) return type(value) == "table" and value.vector end
function Vector(x, y, z) return {vector = true, x = x, y = y, z = z} end
function AddCSLuaFile() end
loadGLua(root .. "gamemode/core/libs/sh_currency.lua")
dofile("gamemodes/project_sdk/schema/libs/sh_wagtail_money.lua")
local money = ix.currency
assert(money.ParseAmount(" 12,5 ") == 12.5 and money.ParseAmount("0.01") == 0.01)
assert(money.ParseAmount("001.09") == 1.09)
for _, amount in ipairs({"1.001", "0e1", "nan", "-1", "1,2.3", "", "9999999999999.99"}) do
	assert(money.ParseAmount(amount) == nil, amount)
end
assert(money.Get(12.5) == "12,50 ₽" and money.Get(0.01) == "0,01 ₽")
local before = {race = "tailed", nested = {true}}
local cash, packed = money.EncodeBalance(135.07, before)
assert(cash == 135 and packed.wagtailKopeks == 7 and before.wagtailKopeks == nil)
assert(money.DecodeBalance(tostring(cash), packed) == 135.07 and packed.wagtailKopeks == nil and packed.race == before.race)
assert(money.DecodeBalance("2750", {race = "human"}) == 2750)
cash, packed = money.EncodeBalance(0.09, {})
assert(cash == 0 and money.DecodeBalance(cash, packed) == 0.09)

local meta = ix.meta.character
function meta:GetMoney() return self.cash end
function meta:SetMoney(value) self.cash = value end
function meta:GetPlayer() return self.player end
local target = setmetatable({cash = 10.02}, {__index = meta})
for _ = 1, 200 do target:GiveMoney(0.01) end
for _ = 1, 200 do target:TakeMoney(0.01) end
assert(target:GetMoney() == 10.02)
ENT = {}
loadGLua(root .. "entities/entities/ix_money.lua")
function ENT:NetworkVar(_, _, key)
	assert(key == "StoredAmount")
	self.SetStoredAmount = function(entity, value) entity.stored = value end
	self.GetStoredAmount = function(entity) return entity.stored end
end
local worldDrop
ents = {Create = function(class)
	assert(class == "ix_money")
	local drop = setmetatable({valid = true}, {__index = ENT})
	function drop:Spawn() self:SetupDataTables() end
	function drop:SetPos() end
	function drop:SetAngles() end
	function drop:Activate() end
	worldDrop = drop
	return drop
end}
local player = {valid = true}
function player:GetCharacter() return target end
function player:IsPlayer() return true end
function player:GetItemDropPos() return {vector = true} end
function player:SteamID() return "STEAM_0:1:1" end
function target:GetID() return 1 end
function player:GetShootPos() return 0 end
function player:GetAimVector() return 1 end
function player:NotifyLocalized() end
target.player = player
local drops = {}
ix.command = {Add = function(name, def) drops[name] = def end}
ix.util = {ExpandCamelCase = function(name) return name end}
ix.type = {string = 1, number = 2, character = 3}
ix.config = {Get = function() return 0.01 end}
hook = {Add = function(_, _, callback) callback() end}
util = {TraceLine = function() return {} end}

local f = assert(io.open(root .. "gamemode/core/sh_commands.lua"))
local raw = f:read("*a")
f:close()
local start = assert(raw:find('do\n\thook.Add("InitializedConfig", "ixMoneyCommands"', 1, true))
local stop = assert(raw:find('ix.command.Add("PlyWhitelist"', start, true))
assert(load(raw:sub(start, stop - 1):gsub("!=", "~="):gsub("!", "not "), "money commands"))()
local drop = drops["Dropрубли"]
assert(drop and drop.alias[1] == "DropMoney")
assert(drop.arguments == ix.type.string)
drop.OnRun(drop, player, "0,07")
assert(worldDrop.stored == 7 and worldDrop:GetAmount() == 0.07 and target:GetMoney() == 9.95)
GM:OnPickupMoney(player, worldDrop)
assert(target:GetMoney() == 10.02)
assert(not money.Spawn(player, 21474836.48))
assert(drop.OnRun(drop, player, "0.001") == "@invalidArg" and target:GetMoney() == 10.02)
print("Рубли и копейки: разбор, старые записи, сохранение, точный баланс и выпадение наличных — OK")
