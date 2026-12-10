PLUGIN.name = "Точки появления предметов"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Сохраняемые на карте источники предметов и случайных находок."

ix.wagtailSpawner = {
	class = "ix_wagtail_item_source", edit = "wagtailItemSourceEdit", show = "wagtailItemSourceShow",
	min = 30, max = 3600, distance = 144, limit = 128,
	presets = {
		forest = {name = "Лесные припасы", items = {"wagtail_lumber", "scav_ration_forest", "wagtail_compass"}},
		industry = {name = "Промышленная находка", items = {"wagtail_scrap", "wagtail_wire", "wagtail_blueprint"}},
		lab = {name = "Лабораторная находка", items = {"wagtail_sample", "scav_bandage", "scav_antirad"}},
		supplies = {name = "Бытовые припасы", items = {"scav_bread", "scav_water", "wagtail_fabric"}}
	}
}
local system = ix.wagtailSpawner
ix.util.Include("sv_spawner.lua")
ix.util.Include("cl_spawner.lua")

local marker = {Type = "anim", Base = "base_anim", PrintName = "Точка появления предметов", Category = "Project Wagtail / Службы",
	Spawnable = false, AdminOnly = true, bNoPersist = true}

if SERVER then
	function marker:SpawnFunction(client, trace)
		if not client:IsAdmin() or not client:GetCharacter() or not trace.Hit
			or trace.HitNormal.z < 0.6 or not system.CanPlace() then return end
		local entity = ents.Create(system.class)
		if not IsValid(entity) then return end
		entity:SetPos(trace.HitPos)
		entity:Spawn()
		return entity
	end

	function marker:Initialize()
		self:SetModel("models/props_lab/tpplugholder_single.mdl")
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_BBOX)
		self:SetCollisionBounds(Vector(-10, -10, 0), Vector(10, 10, 7))
		self:SetUseType(SIMPLE_USE)
		system.Track(self)
	end

	function marker:UpdateTransmitState() return TRANSMIT_PVS end
	function marker:Use(client) system.Open(client, self) end
else
	function marker:Draw()
		local client = LocalPlayer()
		if IsValid(client) and client:IsAdmin() then self:DrawModel() end
	end

	function marker:PopulateEntityInfo(tooltip)
		if not LocalPlayer():IsAdmin() then return end
		local row = tooltip:AddRow("wagtailItemSource")
		row:SetText("[E] Настроить спавн предметов")
		row:SizeToContents()
	end
end

scripted_ents.Register(marker, system.class)
