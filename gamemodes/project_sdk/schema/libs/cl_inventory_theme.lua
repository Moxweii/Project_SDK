local colors = {
	tray = Color(26, 32, 34, 253), tile = Color(32, 39, 42), tileAlt = Color(37, 45, 47),
	nav = Color(22, 27, 29, 250), navHover = Color(39, 48, 51), navSelected = Color(56, 64, 60),
	steel = Color(125, 146, 154), copper = Color(202, 166, 112), slotEdge = Color(65, 77, 80),
	darkWash = Color(3, 5, 6), lightWash = Color(150, 178, 191, 23),
	light = Color(235, 238, 230), muted = Color(174, 184, 177), green = Color(157, 177, 139)
}
local gradient = Material("vgui/gradient-u")
local matte = Color(colors.tray.r, colors.tray.g, colors.tray.b)
local theme = {colors = colors, matte = matte}
ix.wagtailInventoryTheme = theme

function theme.Surface(w, h, opaque)
	surface.SetDrawColor(opaque and matte or colors.tray)
	surface.DrawRect(0, 0, w, h)
	surface.SetMaterial(gradient)
	surface.SetDrawColor(colors.lightWash)
	surface.DrawTexturedRect(1, 1, w - 2, math.min(h - 2, 112))
	surface.SetDrawColor(colors.slotEdge)
	surface.DrawOutlinedRect(0, 0, w, h)
end
