include("shared.lua")

function ENT:Initialize()
	self:SetRenderBounds(Vector(-72, -72, -48), Vector(72, 72, 104))
end

function ENT:Draw()
	self:DrawModel()
	local registry = ix.cityRegistry
	if registry and registry.Draw then registry.Draw(self) end
end
