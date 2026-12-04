ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Ведомственный терминал"
ENT.Spawnable = false

function ENT:SetupDataTables()
	self:NetworkVar("Int", 0, "Department")
end
