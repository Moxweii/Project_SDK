AddCSLuaFile("shared.lua")
AddCSLuaFile("cl_init.lua")
include("shared.lua")

function ENT:Initialize()
	self:SetModel("models/props_combine/combine_interface001.mdl")
	self:PhysicsInit(SOLID_VPHYSICS)
	self:SetMoveType(MOVETYPE_NONE)
	self:SetSolid(SOLID_VPHYSICS)
	self:SetUseType(SIMPLE_USE)
	local physics = self:GetPhysicsObject()
	if IsValid(physics) then physics:EnableMotion(false) end
end

function ENT:Use(client)
	if ix.cityRegistry then ix.cityRegistry.Open(client, self) end
end
