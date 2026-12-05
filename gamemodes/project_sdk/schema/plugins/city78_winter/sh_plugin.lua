PLUGIN.name = "Зима Нижнелесогравийска"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Метель, уборка снега, котельные и отопление."

ix.wagtailWinter = {
	definitions = {
		{class = "wagtail_snowdrift", title = "Сугроб", model = "models/props_junk/garbage_bag001a.mdl", kind = "snow"},
		{class = "wagtail_boiler", title = "Котёл котельной", model = "models/props_c17/oildrum001.mdl", kind = "boiler"},
		{class = "wagtail_radiator", title = "Батарея отопления", model = "models/props_c17/radiator01a.mdl", kind = "radiator"},
		{class = "wagtail_stove", title = "Угольная печка", model = "models/props_c17/furniturestove001a.mdl", kind = "stove"},
		{class = "wagtail_campfire", title = "Костёр в жаровне", model = "models/props_c17/oildrum001.mdl", kind = "fire"},
		{class = "wagtail_streetlamp", title = "Городской фонарь", model = "models/props_c17/lamppost03a_off.mdl", kind = "lamp"}
	},
	range = 106, pipeRange = 880, fuelTime = 600,
	heater = {
		boiler = {range = 260, peak = 38, wearSeconds = 1800},
		radiator = {range = 205, peak = 27, wearSeconds = 2400},
		stove = {range = 205, peak = 34, fuel = 420},
		fire = {range = 165, peak = 30, fuel = 260}
	},
	repairTime = 7, warmZone = 0.38, shelterBase = 10, shelterLeak = 0.19,
	-- Точки уже установленных фонарей из rp_nizhnelesograviysk.vmf.
	mapLamps = {
		{-5418, 2926}, {-4606, 2926}, {-4004, 2926}, {-2870, 2926}, {-2170, 2926}, {-1540, 2926}, {-462, 2926},
		{-5012, 1582}, {-4088, 1582}, {-3262, 1582}, {-2226, 1582}, {-1596, 1582}, {-308, 1582}
	}
}
local winter = ix.wagtailWinter
local function spawn(_, client, trace, class)
	if not client:IsAdmin() or not trace.Hit or trace.HitNormal.z < 0.55 then return end
	local entity = ents.Create(class)
	if not IsValid(entity) then return end
	entity:SetPos(trace.HitPos + Vector(0, 0, (class == "wagtail_boiler" or class == "wagtail_campfire") and 24 or 0))
	entity:SetAngles(Angle(0, (client:GetPos() - trace.HitPos):Angle().y, 0))
	entity:Spawn()
	return entity
end

for _, definition in ipairs(winter.definitions) do
	local ent = {
		Type = "anim", Base = "base_anim", PrintName = definition.title, Category = "Project Wagtail",
		Spawnable = true, AdminOnly = true, WinterKind = definition.kind
	}
	function ent:SetupDataTables()
		self:NetworkVar("Float", 0, "SnowDepth")
		self:NetworkVar("Float", 1, "LampPower")
		self:NetworkVar("Bool", 0, "Heating")
		self:NetworkVar("Bool", 1, "Broken")
		self:NetworkVar("Bool", 2, "FixtureOnly")
	end
	if SERVER then
		ent.SpawnFunction = spawn
		function ent:Initialize()
			self:SetModel(util.IsValidModel(definition.model) and definition.model or "models/props_c17/oildrum001.mdl")
			self:SetUseType(SIMPLE_USE)
			self:SetMoveType(MOVETYPE_NONE)
			if definition.kind == "snow" then
				local mins, maxs = Vector(-22, -19, 0), Vector(22, 19, 15)
				self:SetSolid(SOLID_BBOX)
				self:SetCollisionBounds(mins, maxs)
				self:SetNotSolid((self.winterSavedDepth or 42) <= 5)
				self:SetSnowDepth(self.winterSavedDepth or 42)
			elseif self.wagtailMapFixture then
				self:SetFixtureOnly(true)
				self:SetSolid(SOLID_NONE)
			else
				self:PhysicsInit(SOLID_VPHYSICS)
				self:SetSolid(SOLID_VPHYSICS)
				local physics = self:GetPhysicsObject()
				if IsValid(physics) then
					physics:EnableMotion(false)
				else
					self:SetSolid(SOLID_BBOX)
					self:SetCollisionBounds(Vector(-20, -20, 0), Vector(20, 20, 48))
				end
				self:SetBroken((self.winterWear or 0) >= 1)
			end
			winter.Track(self)
		end
		function ent:Use(client) winter.Use(self, client) end
	else
		function ent:Initialize()
			if definition.kind == "snow" then self:SetRenderBounds(Vector(-28, -24, -4), Vector(28, 24, 21)) end
		end
		function ent:PopulateEntityInfo(tooltip) winter.Tooltip(self, tooltip) end
		function ent:Draw()
			if definition.kind == "snow" then winter.DrawSnow(self) else
				if not self:GetFixtureOnly() then self:DrawModel() end
				if definition.kind == "fire" then winter.DrawFire(self) end
				if definition.kind == "lamp" then winter.DrawLamp(self) end
			end
		end
	end
	scripted_ents.Register(ent, definition.class)
end

ix.util.Include("sh_tracks.lua")
ix.util.Include("sv_plugin.lua")
ix.util.Include("sv_tracks.lua")
ix.util.Include("cl_weather.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_tracks.lua")

if SERVER then
	resource.AddFile("materials/project_sdk/weather/drift_snow.vmt")
	resource.AddFile("materials/project_sdk/weather/drift_snow.vtf")
	resource.AddFile("materials/project_sdk/weather/frost.png")
	resource.AddFile("materials/project_sdk/weather/vapor.vmt")
	resource.AddFile("materials/project_sdk/weather/vapor.vtf")
	for _, name in ipairs({"bootprint", "tailgroove"}) do
		resource.AddFile("materials/project_sdk/weather/" .. name .. ".vmt")
		resource.AddFile("materials/project_sdk/weather/" .. name .. ".vtf")
	end
end

function PLUGIN:InitializedPlugins()
	local items = {
		wagtail_shovel = {"Лопата для снега", "Складской инвентарь для расчистки проходов. Подойдите к сугробу и нажмите E.", "models/props_junk/shovel01a.mdl", 42, 1.7},
		wagtail_coal = {"Мешок угля", "Топливо для котла, печки и жаровни.", "models/props_junk/garbage_bag001a.mdl", 28, 3.2},
		wagtail_heating_tools = {"Инструменты отопления", "Многоразовый набор ГПХ для ремонта котла и батарей. Подойдите к поломке и нажмите E.", "models/props_lab/box01a.mdl", 58, 1.4}
	}
	for id, data in pairs(items) do
		local prior = ITEM
		local item = ix.item.Register(id, nil, false, nil, true)
		ITEM = prior
		item.name, item.description, item.model, item.price, item.weight = unpack(data)
		if not util.IsValidModel(item.model) then item.model = "models/props_lab/box01a.mdl" end
		item.category = "Коммунальное хозяйство"
		if id == "wagtail_shovel" then
			item.functions.SweepTracks = {
				name = "Замести следы",
				icon = "icon16/arrow_refresh.png",
				OnCanRun = function(instance) return IsValid(instance.player) and not IsValid(instance.entity) end,
				OnRun = function(instance)
					winter.SweepTracks(instance.player)
					return false
				end
			}
		end
	end
end
