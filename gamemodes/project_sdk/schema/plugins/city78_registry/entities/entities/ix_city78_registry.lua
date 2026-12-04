AddCSLuaFile()
ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Ведомственный терминал"
ENT.Spawnable = false

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Department")
end

if SERVER then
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
else
	function ENT:Initialize()
		self:SetRenderBounds(Vector(-72, -72, -48), Vector(72, 72, 104))
	end

	function ENT:Draw()
		self:DrawModel()
		local registry = ix.cityRegistry
		if registry and registry.Draw then registry.Draw(self) end
	end
end
