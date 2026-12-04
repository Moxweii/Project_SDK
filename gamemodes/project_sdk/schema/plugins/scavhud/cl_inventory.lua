local med = PLUGIN.medical
local theme = med.theme
local colors, fonts, ui = theme.colors, theme.fonts, theme.inventory
local previewAngles = Angle(0, 152, 0)
local equipmentKinds = {scavOutfit = 1, scavMainWeapon = 2, scavSidearm = 3, scavWeapon = 4, scavUnassigned = 5}

local function label(parent, text, font, tone)
	local control = parent:Add("DLabel")
	control:SetText(text)
	control:SetFont(font or fonts.ui)
	control:SetTextColor(tone or colors.light)
	return control
end

local function heading(parent, key)
	local panel = parent:Add("DPanel")
	local title = L(key)
	panel:Dock(TOP)
	panel:SetTall(math.max(ui.headerMin, math.Round(ui.header * med.scale)))
	panel:DockMargin(0, 0, 0, 8)
	function panel:Paint(w, h) med.Header(title, 0, 0, w, h) end
	return panel
end

local function tray(parent)
	local panel = parent:Add("DPanel")
	panel:DockPadding(ui.pad, ui.pad, ui.pad, ui.pad)
	function panel:Paint(w, h) med.InventorySurface(w, h) end
	return panel
end

local function equipmentType(item)
	if item.isWeapon then
		if item.weaponCategory == "sidearm" then return "scavSidearm" end
		if item.weaponCategory == "primary" then return "scavMainWeapon" end
		return "scavWeapon"
	end
	if item.outfitCategory then return "scavOutfit" end
	return "scavUnassigned"
end

local function inventoryIcon(item)
	local main = ix.gui.inv1
	if IsValid(main) and main.invID == item.invID then
		return main.panels[item.id]
	end
	local bag = ix.gui["inv" .. item.invID]
	if IsValid(bag) then return bag.panels[item.id] end
end

local function makeEquipmentRow(parent, item)
	local row = parent:Add("DButton")
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 5)
	row:SetTall(math.max(ui.gearRowMin, math.Round(ui.gearRow * med.scale)))
	row:SetText("")
	row:SetHelixTooltip(function(tooltip) ix.hud.PopulateItemTooltip(tooltip, item) end)
	function row:DoRightClick()
		local icon = inventoryIcon(item)
		if IsValid(icon) then icon:DoRightClick() end
	end
	local category = label(row, L(equipmentType(item)), fonts.uiSmall, colors.muted)
	category:Dock(TOP)
	category:DockMargin(10, 3, 5, 0)
	category:SetTall(math.max(15, math.Round(17 * med.scale)))
	category:SetMouseInputEnabled(false)
	local text = label(row, item:GetName(), fonts.uiBold)
	text:Dock(FILL)
	text:DockMargin(10, 0, 5, 3)
	text:SetMouseInputEnabled(false)
	function row:Paint(w, h)
		surface.SetDrawColor(self:IsHovered() and colors.navHover or colors.tile)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(colors.copper)
		surface.DrawRect(0, 0, 2, h)
	end
end

local function portrait(gear, client)
	local frame = gear:Add("DPanel")
	frame:Dock(TOP)
	frame:DockMargin(0, 0, 0, 9)
	function frame:Paint(w, h)
		surface.SetDrawColor(colors.background)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(colors.slotEdge)
		for i = 1, 4 do
			local y = math.floor(h * i / 5)
			surface.DrawLine(8, y, 15, y)
			surface.DrawLine(w - 16, y, w - 9, y)
		end
		surface.DrawOutlinedRect(0, 0, w, h)
	end

	local armor = label(frame, "", fonts.uiSmall, colors.muted)
	armor:Dock(BOTTOM)
	armor:DockMargin(8, 0, 8, 5)
	armor:SetTall(math.max(18, math.Round(23 * med.scale)))
	local model = frame:Add("DModelPanel")
	model:Dock(FILL)
	model:SetFOV(32)
	model:SetAmbientLight(colors.previewSide)
	model:SetDirectionalLight(BOX_TOP, colors.previewTop)
	model:SetMouseInputEnabled(false)
	model:SetKeyboardInputEnabled(false)
	function model:LayoutEntity(entity) entity:SetAngles(previewAngles) end

	function frame:UpdatePlayer()
		local currentModel = client:GetModel()
		if currentModel and currentModel ~= model:GetModel() then
			model:SetModel(currentModel)
			local preview = model:GetEntity()
			if IsValid(preview) then
				local minimum, maximum = preview:GetRenderBounds()
				local center = (minimum + maximum) / 2
				local height = math.max(maximum.z - minimum.z, 42)
				model:SetLookAt(center)
				model:SetCamPos(center + Vector(height * 1.94, 0, height * 0.05))
			end
		end
		local preview = model:GetEntity()
		if IsValid(preview) then
			preview:SetSkin(client:GetSkin())
			for i = 0, client:GetNumBodyGroups() - 1 do preview:SetBodygroup(i, client:GetBodygroup(i)) end
		end
		local value = client:Armor()
		if self.armor ~= value then
			self.armor = value
			armor:SetText(L("scavArmor", value))
		end
	end
	return frame
end

local function resizeGrid(grid, size)
	if grid:GetIconSize() == size and grid:GetTall() == grid.gridH * size + grid:GetPadding(2) + grid:GetPadding(4) then return end
	local w = grid.gridW * size + 8
	local h = grid.gridH * size + grid:GetPadding(2) + grid:GetPadding(4)
	grid:SetIconSize(size)
	grid:SetMinWidth(w)
	grid:SetMinHeight(h)
	grid:SetSize(w, h)
	grid:RebuildItems()
end

local function metric(parent, key)
	local card = parent:Add("DPanel")
	card:DockPadding(8, 4, 8, 4)
	function card:Paint(w, h)
		surface.SetDrawColor(colors.tile)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(colors.slotEdge)
		surface.DrawRect(0, h - 1, w, 1)
	end
	local title = label(card, L(key), fonts.uiSmall, colors.muted)
	title:Dock(TOP)
	title:SetTall(math.max(15, math.Round(18 * med.scale)))
	local value = label(card, "—", fonts.uiBold)
	value:Dock(FILL)
	return card, value
end

function PLUGIN:CreateMenuInventoryCanvas(container)
	local client = LocalPlayer()
	local char = client:GetCharacter()
	if not char then return end

	local content = container:Add("DPanel")
	content:Dock(FILL)
	content:SetPaintBackground(false)
	local gear = tray(content)
	gear:Dock(LEFT)
	gear:DockMargin(0, 0, ui.gap, 0)
	heading(gear, "scavEquipment")
	local photo = portrait(gear, client)
	local equipment = gear:Add("DScrollPanel")
	equipment:Dock(FILL)

	local storage = tray(content)
	storage:Dock(FILL)
	heading(storage, "scavPockets")
	local stats = storage:Add("DPanel")
	stats:Dock(TOP)
	stats:SetTall(math.max(ui.metricMin, math.Round(ui.metric * med.scale)))
	stats:DockMargin(0, 0, 0, 9)
	stats:SetPaintBackground(false)
	local weightCard, weightValue = metric(stats, "scavLoad")
	local cashCard, cashValue = metric(stats, "scavCash")
	weightCard:Dock(LEFT)
	weightCard:DockMargin(0, 0, 6, 0)
	cashCard:Dock(FILL)
	function stats:PerformLayout(w) weightCard:SetWide(math.floor(w * 0.52)) end

	local scroll = storage:Add("DScrollPanel")
	scroll:Dock(FILL)
	local canvas = scroll:Add("DTileLayout")
	canvas:Dock(TOP)
	canvas.wagtailInventoryCanvas = true
	local inventory = char:GetInventory()
	local mainID = inventory and inventory:GetID()

	function canvas:GetInventoryIconSize(columns)
		local available = self:GetWide()
		if available < 48 then available = math.floor(container:GetWide() * 0.60) - 48 end
		local cap = math.Clamp(math.Round(ScrH() / 14), ui.tileMin, ui.tileMax)
		return math.Clamp(math.floor((available - 10) / math.max(1, columns)), 1, cap)
	end

	function canvas:PerformLayout(w)
		local y, x, rowHeight = 0, 0, 0
		local main
		for _, grid in ipairs(self:GetChildren()) do
			if grid.invID == mainID and grid.gridW then main = grid break end
		end
		if IsValid(main) then
			resizeGrid(main, self:GetInventoryIconSize(main.gridW))
			main:SetPos(0, 0)
			y = main:GetTall() + ui.gap
		end
		for _, grid in ipairs(self:GetChildren()) do
			if grid.gridW and grid ~= main and grid:IsVisible() then
				resizeGrid(grid, self:GetInventoryIconSize(grid.gridW))
				local gw, gh = grid:GetSize()
				if x > 0 and x + gw > w then
					x, y, rowHeight = 0, y + rowHeight + ui.gap, 0
				end
				grid:SetPos(x, y)
				x, rowHeight = x + gw + ui.gap, math.max(rowHeight, gh)
			end
		end
		self:SetTall(math.max(1, y + rowHeight))
	end

	function content:PerformLayout(w, h)
		gear:SetWide(math.floor(w * ui.gearWidth))
		photo:SetTall(math.floor(h * ui.imageHeight))
	end

	local previous, itemsShown = {}, {}
	local nextUpdate = 0
	function content:Think()
		if not self:IsVisible() or client:GetCharacter() ~= char or RealTime() < nextUpdate then return end
		nextUpdate = RealTime() + 0.4
		photo:UpdatePlayer()
		inventory = char:GetInventory()
		local money = char:GetMoney()
		local weightLabel, overloaded = med.LoadLabel(med.Own())
		if previous.weightLabel ~= weightLabel or previous.overloaded ~= overloaded then
			weightValue:SetText(weightLabel)
			weightValue:SetTextColor(overloaded and colors.critical or colors.light)
			previous.weightLabel, previous.overloaded = weightLabel, overloaded
		end
		if previous.money ~= money then
			cashValue:SetText(ix.currency.Get(money))
			previous.money = money
		end
		for _, grid in ipairs(canvas:GetChildren()) do
			local count = 0
			if grid.slots then
				for _, column in ipairs(grid.slots) do
					for _, slot in pairs(column) do
						if IsValid(slot.item) then count = count + 1 end
					end
				end
				if grid.wagtailUsed ~= count then
					grid.wagtailUsed = count
					grid.wagtailUsage = L("scavGridCells", count, grid.gridW * grid.gridH)
				end
			end
		end
		local worn = {}
		for _, item in pairs(inventory and inventory:GetItems() or {}) do
			if item:GetData("equip") then worn[#worn + 1] = item end
		end
		table.sort(worn, function(a, b)
			local first, second = equipmentKinds[equipmentType(a)], equipmentKinds[equipmentType(b)]
			if first ~= second then return first < second end
			return a.id < b.id
		end)
		local changed = not previous.equipment or #worn ~= #itemsShown
		for i, item in ipairs(worn) do
			if itemsShown[i] ~= item then changed = true break end
		end
		if not changed then return end
		previous.equipment, itemsShown = true, worn
		equipment:Clear()
		if #worn == 0 then
			local empty = label(equipment, L("scavEquipmentEmpty"), fonts.uiSmall, colors.muted)
			empty:Dock(TOP)
			empty:SetWrap(true)
			empty:SetAutoStretchVertical(true)
		else
			for _, item in ipairs(worn) do makeEquipmentRow(equipment, item) end
		end
	end
	return canvas
end

function PLUGIN:InventoryPanelReady(grid, inventory)
	local parent = grid:GetParent()
	if not IsValid(parent) or not parent.wagtailInventoryCanvas then return end
	grid.wagtailInventory = true
	grid.lblTitle:SetFont(fonts.uiBold)
	grid.lblTitle:SetTextColor(colors.light)
	grid.lblTitle:SetVisible(true)
	if inventory == LocalPlayer():GetCharacter():GetInventory() then
		grid:SetTitle(L("scavOnPerson"))
		resizeGrid(grid, parent:GetInventoryIconSize(grid.gridW))
	end
	if not grid.wagtailMetrics then
		local paintOver = grid.PaintOver
		grid.wagtailMetrics = true
		function grid:PaintOver(w, h)
			paintOver(self, w, h)
			if self.wagtailUsage and self:GetPadding(2) >= 24 then
				surface.SetFont(fonts.uiBold)
				local titleWidth = surface.GetTextSize(self:GetTitle())
				surface.SetFont(fonts.uiSmall)
				if titleWidth + surface.GetTextSize(self.wagtailUsage) + 32 <= w and not self.btnClose:IsVisible() then
					draw.SimpleText(self.wagtailUsage, fonts.uiSmall, w - 8, 12, colors.muted, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				end
			end
		end
	end
	parent:Layout()
end

function PLUGIN:InventoryItemIconReady(grid, icon, item)
	local canvas = grid:GetParent()
	if not item or not IsValid(canvas) or not canvas.wagtailInventoryCanvas or icon.wagtailStyled then return end
	icon.wagtailStyled = true
	local paint, paintOver = icon.Paint, icon.PaintOver
	local tone = item.isWeapon and colors.copper or item.isBag and colors.steel or colors.green
	local text = item:GetName():utf8sub(1, 28)
	local equipped = L("scavEquippedItem")
	local function inInventory(control)
		local owner = control:GetParent()
		return IsValid(owner) and owner.wagtailInventory
	end
	function icon:Paint(w, h)
		if not inInventory(self) then return paint(self, w, h) end
		med.InventoryIconSurface(w, h, tone, self:IsHovered())
		if not hook.Run("WagtailDrawItemIcon", item.uniqueID, w, h) then self:ExtraPaint(w, h) end
	end
	function icon:PaintOver(w, h)
		if inInventory(self) and w >= 28 and h >= 30 then
			local isEquipped = item:GetData("equip")
			med.InventoryIconCaption(w, h, isEquipped and colors.copper or tone, self:IsHovered())
			if self.captionWidth ~= w or self.captionScale ~= med.scale then
				self.captionWidth, self.captionScale = w, med.scale
				surface.SetFont(fonts.uiSmall)
				local caption = text
				while surface.GetTextSize(caption) > w - 9 and caption:utf8len() > 1 do
					caption = caption:utf8sub(1, caption:utf8len() - 1)
				end
				self.caption = caption
			end
			if isEquipped and w >= 63 and h >= 50 then
				draw.SimpleText(equipped, fonts.uiSmall, w - 5, 6, colors.light, TEXT_ALIGN_RIGHT)
			end
			draw.SimpleText(self.caption, fonts.uiSmall, 5, h - 4, colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		end
		paintOver(self, w, h)
	end
end
