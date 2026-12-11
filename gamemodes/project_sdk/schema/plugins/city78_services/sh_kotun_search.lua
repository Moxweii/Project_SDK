local city = ix.wagtailCity

city.kotunCaches = {
	courtyard = {"Дворовый ящик", "models/props_junk/wood_crate001a.mdl"},
	dormitory = {"Корзина с ветошью", "models/props_junk/garbage_metalcan001a.mdl"},
	station = {"Оставленный чемодан", "models/props_c17/BriefCase001a.mdl"},
	garage = {"Ящик в гаражном дворе", "models/props_junk/wood_crate001a.mdl"},
	factory = {"Тара у заводской ограды", "models/props_junk/wood_crate001a.mdl"},
	river = {"Сумка у переправы", "models/props_lab/box01a.mdl"},
	forest = {"Лесной запас", "models/props_lab/box01a.mdl"},
	warehouse = {"Списанный ящик Радиохима", "models/props_junk/wood_crate001a.mdl"},
	laboratory = {"Полевой кофр", "models/props_c17/BriefCase001a.mdl"},
	ridge = {"Тайник на склоне", "models/props_lab/box01a.mdl"},
	forestry = {"Ящик лесхоза", "models/props_junk/wood_crate001a.mdl"}
}

local cache = {Type = "anim", Base = "base_anim", PrintName = "Место для обыска", Spawnable = false, bNoPersist = true}

function cache:SetupDataTables()
	self:NetworkVar("String", 0, "SearchID")
	self:NetworkVar("Bool", 0, "SearchBusy")
	self:NetworkVar("Float", 0, "SearchReadyAt")
end

if SERVER then
	function cache:Initialize()
		local definition = city.kotunCaches[self.wagtailSearchID]
		if not definition then self:Remove() return end
		self:SetSearchID(self.wagtailSearchID)
		self:SetModel(util.IsValidModel(definition[2]) and definition[2] or "models/props_junk/wood_crate001a.mdl")
		if self.wagtailSearchID == "ridge" then self:SetColor(Color(102, 144, 178)) end
		local bottom, top = self:GetModelBounds()
		self:SetPos(self:GetPos() - Vector(0, 0, bottom.z))
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_VPHYSICS)
		local physics = self:GetPhysicsObject()
		if IsValid(physics) then
			physics:EnableMotion(false)
		else
			self:SetSolid(SOLID_BBOX)
			self:SetCollisionBounds(bottom, top)
		end
		self:SetUseType(SIMPLE_USE)
	end

	function cache:Use(client) city.SearchKotunCache(client, self) end
else
	function cache:Draw() self:DrawModel() end

	function cache:PopulateEntityInfo(tooltip)
		local definition = city.kotunCaches[self:GetSearchID()]
		if not definition then return end
		local row = tooltip:AddRow("wagtailKotunSearch")
		local wait = math.ceil(self:GetSearchReadyAt() - CurTime())
		local status = "[E] Обыскать"
		if self:GetSearchBusy() then
			status = "Идёт обыск"
		elseif wait > 0 then
			status = string.format("Осмотрено · %d:%02d", math.floor(wait / 60), wait % 60)
		end
		row:SetText(definition[1] .. " · " .. status)
		row:SizeToContents()
	end
end

if scripted_ents then scripted_ents.Register(cache, "wagtail_city_search") end
