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
	local registry = ix.cityRegistry
	local department = registry and registry.Department(self)
	if department then self:SetDepartment(department) end
	self:SetModel("models/props_combine/combine_interface001.mdl")
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(SIMPLE_USE)
	local physics = self:GetPhysicsObject()
	if IsValid(physics) then
		physics:EnableMotion(false)
	else
		self:SetSolid(SOLID_BBOX)
		self:SetCollisionBounds(Vector(-20, -23, 0), Vector(26, 23, 80))
	end
	if registry then registry.Track(self) end
end

function ENT:Use(client)
	if ix.cityRegistry then ix.cityRegistry.Open(client, self) end
end
