AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

function ENT:SpawnFunction(client, trace, class)
	if not client:IsAdmin() or not trace.Hit or trace.HitNormal.z < 0.55 then return end
	local entity = ents.Create(class)
	if not IsValid(entity) then return end
	entity:SetPos(trace.HitPos)
	entity:SetAngles(Angle(0, (client:GetPos() - trace.HitPos):Angle().y, 0))
	entity:Spawn()
	return entity
end

function ENT:Initialize()
	if self:GetDepartment() == 0 then self:SetDepartment(self.WagtailDepartment or 0) end
	self:SetModel("models/props_combine/combine_interface001.mdl")
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(SIMPLE_USE)
	local physics = self:GetPhysicsObject()
	if IsValid(physics) then physics:EnableMotion(false) end
	if ix.cityRegistry then ix.cityRegistry.Track(self) end
end

function ENT:Use(client)
	if ix.cityRegistry then ix.cityRegistry.Open(client, self) end
end
