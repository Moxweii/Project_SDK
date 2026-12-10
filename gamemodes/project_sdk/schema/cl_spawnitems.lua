local category = "wagtail_items"
local fallbackModel = "models/props_lab/box01a.mdl"
local ui = ix.wagtailServiceUI
local c, font, scale = ui.color, ui.font, ui.Scale

language.Add("Undone_WagtailItem", "Предмет убран")
language.Add("Cleanup_" .. category, "Предметы Wagtail")
language.Add("Cleaned_" .. category, "Предметы Wagtail убраны")

local function catalogue()
	local entries, groups = {}, {}

	for id, item in pairs(ix.item.list) do
		if not item.isBase then
			local name = (item.GetName and item:GetName()) or item.name or id
			local group = item.category or "Другое"
			group = L2(group) or group
			local model = item.GetModel and item:GetModel() or item.model
			entries[#entries + 1] = {
				id = id, name = name, group = group, model = model, skin = item.GetSkin and item:GetSkin() or 0,
				search = (name .. " " .. id .. " " .. group):utf8lower()
			}
			groups[group] = true
		end
	end

	table.sort(entries, function(a, b)
		if a.name == b.name then return a.id < b.id end
		return a.name < b.name
	end)

	return entries, groups
end

local function buildTile(grid, entry)
	local tile = grid:Add("DPanel")
	tile:SetSize(scale(130), scale(122))

	local label = tile:Add("DLabel")
	label:Dock(BOTTOM)
	label:SetTall(scale(39))
	label:SetContentAlignment(5)
	label:SetWrap(true)
	label:SetTextColor(c.text)
	label:SetFont(font.body)
	label:SetText(entry.name)
	label:SetTooltip(entry.name .. "\n" .. entry.id)

	local icon = tile:Add("SpawnIcon")
	icon:Dock(TOP)
	icon:SetTall(scale(81))
	icon:SetModel(entry.model and util.IsValidModel(entry.model) and entry.model or fallbackModel, entry.skin)
	icon:SetTooltip(entry.name .. "\n" .. entry.id)
	icon.DoRightClick = function() end
	tile.Paint = function(_, w, h) ui.Box(w, h, icon:IsHovered() and c.hover or c.raised) end
	icon.DoClick = function()
		local client = LocalPlayer()
		if IsValid(client) and client:IsAdmin() then RunConsoleCommand("wagtail_spawn_item", entry.id) end
	end
end

local function build()
	local panel = vgui.Create("DPanel")
	panel.Paint = function(_, w, h) ui.Box(w, h, c.base) end

	local search = ui.Entry(panel:Add("DTextEntry"))
	search:Dock(TOP)
	search:DockMargin(8, 8, 8, 6)
	search:SetTall(scale(36))
	search:SetPlaceholderText("Поиск по названию, коду или категории")
	search:SetUpdateOnType(true)

	local hint = panel:Add("DLabel")
	hint:Dock(TOP)
	hint:DockMargin(10, 0, 8, 6)
	hint:SetTextColor(c.muted)
	hint:SetFont(font.body)
	hint:SetTall(scale(24))
	local client = LocalPlayer()
	hint:SetText(IsValid(client) and client:IsAdmin() and "ЛКМ · поставить предмет перед собой"
		or "Размещение доступно администраторам")

	local tree = ui.Scroll(panel:Add("DTree"))
	tree:Dock(LEFT)
	tree:SetWide(scale(216))
	tree:SetLineHeight(scale(27))
	tree:DockMargin(8, 0, 6, 8)
	tree.Paint = function(_, w, h) ui.Box(w, h, c.panel) end

	local scroll = ui.Scroll(panel:Add("DScrollPanel"))
	scroll:Dock(FILL)
	scroll:DockMargin(0, 0, 8, 8)
	local grid = scroll:Add("DIconLayout")
	grid:Dock(TOP)
	grid:SetSpaceX(6)
	grid:SetSpaceY(6)

	local empty = scroll:Add("DLabel")
	empty:Dock(TOP)
	empty:DockMargin(8, 8, 4, 4)
	empty:SetTextColor(c.muted)
	empty:SetFont(font.body)
	empty:SetText("Предметы не найдены")

	local entries, groups = catalogue()
	local selected
	local function refresh()
		grid:Clear()
		local term = search:GetValue():Trim():utf8lower()
		local found = false
		for _, entry in ipairs(entries) do
			if (not selected or selected == entry.group) and (term == "" or entry.search:find(term, 1, true)) then
				buildTile(grid, entry)
				found = true
			end
		end
		empty:SetVisible(not found)
		scroll:GetVBar():SetScroll(0)
	end

	local all = tree:AddNode("Все предметы", "icon16/box.png")
	local function styleNode(node)
		if IsValid(node.Label) then
			node.Label:SetFont(font.body)
			node.Label:SetTextColor(c.text)
		end
		node.Paint = function(self, w, h)
			if tree:GetSelectedItem() == self then
				ui.Rect(0, 0, w, h, c.selected)
				ui.Rect(0, 0, 2, h, c.accent)
			elseif self:IsHovered() then
				ui.Rect(0, 0, w, h, c.hover)
			end
		end
	end
	styleNode(all)
	function all:DoClick() selected = nil refresh() end
	for group in SortedPairs(groups) do
		local node = tree:AddNode(group, "icon16/folder.png")
		styleNode(node)
		function node:DoClick() selected = group refresh() end
	end

	function search:OnValueChange()
		panel.searchRefresh = RealTime() + 0.15
	end

	function panel:Think()
		if self.searchRefresh and self.searchRefresh <= RealTime() then
			self.searchRefresh = nil
			refresh()
		end
	end

	tree:SetSelectedItem(all)
	refresh()
	return panel
end

local function register()
	spawnmenu.AddCreationTab("Предметы", build, "icon16/box.png", 45)
end

hook.Add("AddToolMenuTabs", "WagtailItemCatalogue", register)
if spawnmenu and spawnmenu.AddCreationTab then register() end
if IsValid(g_SpawnMenu) then
	timer.Simple(0, function() RunConsoleCommand("spawnmenu_reload") end)
end
