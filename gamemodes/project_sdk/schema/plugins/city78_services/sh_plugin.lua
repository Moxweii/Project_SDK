PLUGIN.name = "Городские службы Нижнелесогравийска"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Смены, снабжение, районные службы и городские события."

ix.wagtailCity = {
	snapshot = "wagtailCitySnapshot", action = "wagtailCityAction", closeScreen = "wagtailCityCloseScreen"
}
local city = ix.wagtailCity
ix.util.Include("sh_config.lua")
ix.util.Include("sh_food.lua")
ix.util.Include("sh_exploration.lua")
ix.util.Include("sh_broadcast.lua")
ix.util.Include("sv_core.lua")
ix.util.Include("sv_coldwave.lua")
ix.util.Include("sv_queues.lua")
ix.util.Include("sv_services.lua")
ix.util.Include("sv_civic.lua")
ix.util.Include("sv_archive.lua")
ix.util.Include("sv_housing.lua")
ix.util.Include("sv_broadcast.lua")
ix.util.Include("sv_station_news.lua")
ix.util.Include("sv_world.lua")
ix.util.Include("sv_kotun_sites.lua")
ix.util.Include("sh_kotun_search.lua")
ix.util.Include("sv_kotun_search.lua")
ix.util.Include("sv_exploration.lua")
ix.util.Include("sv_offices.lua")
ix.util.Include("sv_terminal_choices.lua")
ix.util.Include("cl_archive.lua")
ix.util.Include("cl_broadcast.lua")
ix.util.Include("cl_panel.lua")
ix.util.Include("cl_station.lua")
ix.util.Include("cl_guide.lua")

-- Источник координат стартовой расстановки — точки карты. Для других карт доступно меню Q.
local function spawn(_, client, trace, class)
	if not client:IsAdmin() or not trace.Hit then return end
	local id = class:match("^wagtail_city_(%w+)$")
	local def = city.config.stations[id]
	if not def or not def.screen then return end
	local pos, angles = ix.wagtailStation.SpawnPose(client, trace)
	if not pos then return end
	local entity = ents.Create(class)
	if not IsValid(entity) then return end
	entity:SetPos(pos)
	entity:SetAngles(angles)
	entity:Spawn()
	return entity
end

for id, def in pairs(city.config.stations) do
	local entity = {Type = "anim", Base = "base_anim", PrintName = def.name, Category = "Project Wagtail / Службы",
		Spawnable = def.screen, AdminOnly = true, WagtailStation = id}
	if SERVER then
		entity.SpawnFunction = spawn
		function entity:Initialize()
			self:SetModel(util.IsValidModel(def.model) and def.model or def.fallback or "models/props_lab/box01a.mdl")
			self:PhysicsInit(SOLID_VPHYSICS)
			self:SetMoveType(MOVETYPE_NONE)
			self:SetSolid(SOLID_VPHYSICS)
			self:SetUseType(SIMPLE_USE)
			local physics = self:GetPhysicsObject()
			if IsValid(physics) then physics:EnableMotion(false) end
			city.TrackStation(self)
		end
		function entity:Use(client)
			if def.screen then city.UseScreen(client, self) else city.OpenStation(client, self) end
		end
	else
		if def.screen then
			function entity:Initialize()
				self:SetRenderBounds(Vector(-56, -56, -20), Vector(65, 56, 90))
			end
		end
		function entity:Draw()
			self:DrawModel()
			if def.screen then city.DrawScreen(self, id) end
			if city.air.devices[id] then city.DrawAirDevice(self, id) end
		end
		function entity:PopulateEntityInfo(tooltip)
			local row = tooltip:AddRow("wagtailCityService")
			row:SetText(def.screen and "Наведите на кнопку подключения · E" or "[E] " .. def.name)
			row:SizeToContents()
		end
	end
	if scripted_ents then scripted_ents.Register(entity, "wagtail_city_" .. id) end
end

function PLUGIN:InitializedPlugins()
	for id, def in pairs(city.config.items) do
		local previous = ITEM
		local item = ix.item.Register(id, nil, false, nil, true)
		ITEM = previous
		item.name, item.description, item.model = def.name, def.description or def.name, def.model
		item.weight, item.price, item.noBusiness = def.weight or 0.2, def.price, def.price == nil
		item.category = def.food and "scavProvisions" or "Городские службы"
		if id == "wagtail_letter" or id == "wagtail_newspaper" or id == "wagtail_fieldnotes"
			or id == "wagtail_civic_receipt" or id == "wagtail_housing_extract" or id == "wagtail_pay_statement" then
			function item:GetDescription() return self:GetData("letter", self.description) end
		end
		if def.food then
			item.functions.CityEat = {
				name = "Съесть", icon = "icon16/cup.png",
				OnCanRun = function(instance) return not IsValid(instance.entity) and IsValid(instance.player) end,
				OnRun = function(instance)
					local med = ix.plugin.Get("scavhud")
					if med then med.medical.BeginConsumption(instance.player, instance) end
					return false
				end
			}
			local med = ix.plugin.Get("scavhud")
			if med then med.medical.provisions[id] = def end
		end
	end
end
