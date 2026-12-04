local med = PLUGIN.medical
med.colors = {
	background = Color(13, 16, 14), dim = Color(13, 16, 14), glass = Color(19, 23, 19, 248),
	line = Color(62, 70, 65), muted = Color(174, 184, 177), light = Color(235, 238, 230),
	green = Color(157, 177, 139), amber = Color(207, 165, 111), blue = Color(148, 173, 183),
	critical = Color(218, 121, 104), radiation = Color(190, 185, 122), track = Color(41, 47, 39),
	damage = Color(52, 31, 29), bruised = Color(51, 42, 32), world = Color(15, 19, 20, 198),
	row = Color(23, 27, 24), rowAlt = Color(29, 34, 30), inset = Color(29, 34, 29),
	bezel = Color(20, 23, 20, 250), edge = Color(79, 84, 72),
	paper = Color(221, 207, 188), ash = Color(183, 166, 152), soot = Color(26, 23, 22, 234),
	seam = Color(111, 92, 82), dried = Color(210, 134, 117), shadow = Color(12, 10, 9, 225),
	tray = Color(26, 32, 34, 253), tile = Color(32, 39, 42), tileAlt = Color(37, 45, 47),
	nav = Color(22, 27, 29, 250), navHover = Color(39, 48, 51), navSelected = Color(56, 64, 60),
	steel = Color(125, 146, 154), copper = Color(202, 166, 112), slotEdge = Color(65, 77, 80),
	darkWash = Color(3, 5, 6), lightWash = Color(150, 178, 191, 23)
}
local colors = med.colors
local corner = {{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0}}
local gradientDown = Material("vgui/gradient-d")
local gradientUp = Material("vgui/gradient-u")
local gradientRight = Material("vgui/gradient-r")
local gradientLeft = Material("vgui/gradient-l")
local worldVignette = Material("project_sdk/ui/vignette.png", "smooth")
local glitchAt, glitchEnd, glitchHeight = 0, 0, 0.5
local sounds = {open = "buttons/button15.wav", hover = "buttons/lightswitch2.wav",
	alarm = "buttons/blip1.wav", tick = "player/geiger1.wav",
	head = "ambient/alarms/klaxon1.wav"}

function med.Accent()
	return colors[ix.option.Get("scavhudColor", "green")] or colors.green
end

function med.Sound(kind, volume)
	if not ix.option.Get("scavhudSounds", true) then return end
	local client = LocalPlayer()
	if IsValid(client) then client:EmitSound(sounds[kind], 55, 100, volume or 0.12, CHAN_AUTO) end
end

local function cut(x, y, w, h, n, fill)
	local e, b = x + w, y + h
	if fill then
		corner[1].x, corner[1].y = x + n, y
		corner[2].x, corner[2].y = e - n, y
		corner[3].x, corner[3].y = e, y + n
		corner[4].x, corner[4].y = e, b - n
		corner[5].x, corner[5].y = e - n, b
		corner[6].x, corner[6].y = x + n, b
		corner[7].x, corner[7].y = x, b - n
		corner[8].x, corner[8].y = x, y + n
		draw.NoTexture()
		surface.DrawPoly(corner)
		return
	end
	surface.DrawLine(x+n,y,e-n,y) surface.DrawLine(e-n,y,e,y+n)
	surface.DrawLine(e,y+n,e,b-n) surface.DrawLine(e,b-n,e-n,b)
	surface.DrawLine(e-n,b,x+n,b) surface.DrawLine(x+n,b,x,b-n)
	surface.DrawLine(x,b-n,x,y+n) surface.DrawLine(x,y+n,x+n,y)
end

local function gradient(material, x, y, w, h)
	surface.SetMaterial(material)
	surface.DrawTexturedRect(x, y, w, h)
end

function med.Vignette(x, y, w, h, color, alpha)
	surface.SetDrawColor(color.r, color.g, color.b, alpha)
	gradient(gradientUp, x, y, w, h * 0.19)
	gradient(gradientDown, x, y + h * 0.81, w, h * 0.19)
	gradient(gradientLeft, x, y, w * 0.14, h)
	gradient(gradientRight, x + w * 0.86, y, w * 0.14, h)
end

function med.Texture(x, y, w, h, crt)
	local accent = med.Accent()
	local cell = math.max(7, math.Round(12 * med.scale))
	surface.SetDrawColor(accent.r, accent.g, accent.b, 8)
	for i = x + cell, x + w - 1, cell do surface.DrawLine(i, y, i, y + h) end
	for i = y + cell, y + h - 1, cell do surface.DrawLine(x, i, x + w, i) end
	if not crt or not ix.option.Get("scavhudEffects", true) then return end

	local now = RealTime()
	surface.SetDrawColor(0, 0, 0, 11 + math.floor(math.sin(now * 37) * 4))
	local step = math.max(2, math.Round(2 * med.scale))
	for i = y + 1, y + h - 1, step do surface.DrawLine(x, i, x + w, i) end
	med.Vignette(x, y, w, h, colors.dim, 84)
	if now >= glitchAt then
		glitchAt, glitchEnd, glitchHeight = now + math.Rand(8, 15), now + 0.032, math.Rand(0.19, 0.86)
	end
	if now < glitchEnd then
		local line = math.Round(y + h * glitchHeight)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 20)
		surface.DrawRect(x + 2, line, w - 4, math.max(1, math.Round(med.scale * 3)))
		surface.SetDrawColor(colors.background)
		surface.DrawRect(x + 2, line + 3, w - 7, 1)
	end
end

function med.Frame(x, y, w, h, detailed, accent)
	if w <= 9 or h <= 9 then return end
	accent = accent or med.Accent()
	surface.SetDrawColor(colors.glass)
	cut(x, y, w, h, 7, true)
	if detailed then med.Texture(x + 4, y + 4, w - 8, h - 8, true) end
	surface.SetDrawColor(accent.r, accent.g, accent.b, 111)
	cut(x, y, w - 1, h - 1, 7)
	surface.SetDrawColor(colors.line)
	cut(x + 3, y + 3, w - 7, h - 7, 5)
end

function med.Header(label, x, y, w, h, font)
	if w <= 0 or h <= 0 then return end
	local accent = med.Accent()
	surface.SetDrawColor(colors.inset)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(colors.line)
	surface.DrawRect(x, y + h - 1, w, 1)
	surface.SetDrawColor(accent)
	surface.DrawRect(x, y + 3, 2, math.max(1, h - 7))
	draw.SimpleText(label, font or med.font.uiBold, x + 11, y + h / 2, colors.light, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function med.InventorySurface(w, h)
	surface.SetDrawColor(colors.tray)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(colors.lightWash)
	gradient(gradientUp, 1, 1, w - 2, math.min(h - 2, 112))
	surface.SetDrawColor(colors.slotEdge)
	surface.DrawOutlinedRect(0, 0, w, h)
end

function med.InventoryIconSurface(w, h, tone, hovered)
	surface.SetDrawColor(hovered and colors.navHover or colors.tile)
	surface.DrawRect(1, 1, w - 2, h - 2)
	surface.SetDrawColor(tone.r, tone.g, tone.b, hovered and 68 or 39)
	gradient(gradientUp, 2, 2, w - 4, h - 4)
end

function med.InventoryIconCaption(w, h, tone, hovered)
	surface.SetDrawColor(colors.darkWash.r, colors.darkWash.g, colors.darkWash.b, 219)
	gradient(gradientDown, 1, h * 0.53, w - 2, h * 0.47 - 1)
	surface.SetDrawColor(hovered and tone or colors.slotEdge)
	surface.DrawOutlinedRect(1, 1, w - 2, h - 2)
	surface.SetDrawColor(tone)
	surface.DrawRect(2, 2, math.min(18, w - 4), 2)
end

function med.BodyPart(w, h, fill, border, active)
	local cornerSize = math.min(8 * med.scale, w / 3, h / 3)
	surface.SetDrawColor(fill)
	cut(1, 1, w - 2, h - 2, cornerSize, true)
	surface.SetDrawColor(border)
	cut(0, 0, w - 1, h - 1, cornerSize)
	if active and w > 10 and h > 10 then cut(3, 3, w - 7, h - 7, cornerSize) end
end

function med.FieldShade(x, y, w, h)
	surface.SetDrawColor(colors.soot)
	gradient(gradientLeft, x, y, w, h)
end

function med.Track(x, y, w, h, fraction, color, blocks)
	if w <= 0 or h <= 0 then return end
	surface.SetDrawColor(colors.track)
	surface.DrawRect(x, y, w, h)
	local fill = math.Clamp(fraction, 0, 1) * w
	surface.SetDrawColor(color or med.Accent())
	if blocks then
		local cell = w / 12
		for i = 0, 11 do
			local size = math.min(cell - 1, fill - i * cell)
			if size >= 1 then surface.DrawRect(x + i * cell, y, size, h) end
		end
	else
		surface.DrawRect(x, y, fill, h)
	end
end

local helix = derma.GetNamedSkin("helix")
local skin = {Base = "helix", Colours = table.Copy(helix.Colours)}
skin.Colours.Info, skin.Colours.Success = colors.blue, colors.green
skin.Colours.Warning, skin.Colours.Error = colors.amber, colors.critical
skin.Colours.SegmentedProgress.Bar = colors.green
skin.Colours.Label.Default, skin.Colours.MenuLabel = colors.light, colors.light
skin.Colours.Button.Normal, skin.Colours.Button.Hover, skin.Colours.Button.Down = colors.light, colors.green, colors.green
skin.Colours.Button.Disabled = colors.muted
skin.Colours.Window.TitleActive, skin.Colours.Window.TitleInactive = colors.light, colors.muted
if skin.Colours.Tree then skin.Colours.Tree.Normal = colors.light end
if skin.Colours.ListView then skin.Colours.ListView.Normal = colors.light end

function skin:PaintMenuBackground(panel, w, h, alpha)
	if not ix.option.Get("cheapBlur", false) then ix.util.DrawBlur(panel, math.max(2, (alpha or 1) * 6)) end
	surface.SetDrawColor(colors.world)
	surface.DrawRect(0, 0, w, h)
	if worldVignette:IsError() then
		med.Vignette(0, 0, w, h, colors.darkWash, 215)
	else
		surface.SetDrawColor(0, 0, 0, 216)
		gradient(worldVignette, 0, 0, w, h)
	end
end

function skin:DrawImportantBackground(x, y, w, h)
	med.Frame(x, y, w, h, false)
end

function skin:PaintFrame(panel)
	if not panel.wagtailInventory then return helix.PaintFrame(self, panel) end
	local w, h = panel:GetSize()
	med.InventorySurface(w, h)
	surface.SetDrawColor(panel.bHighlighted and colors.navSelected or colors.nav)
	surface.DrawRect(1, 1, w - 2, 22)
	surface.SetDrawColor(panel.bHighlighted and colors.copper or colors.slotEdge)
	surface.DrawRect(1, 23, w - 2, 1)
end

function skin:PaintInventorySlot(panel, w, h)
	local hovered = panel:IsHovered()
	local alternate = ((panel.gridX or 0) + (panel.gridY or 0)) % 2 == 0
	surface.SetDrawColor(hovered and colors.navHover or alternate and colors.tile or colors.tileAlt)
	surface.DrawRect(1, 1, w - 2, h - 2)
	surface.SetDrawColor(hovered and colors.steel or colors.slotEdge)
	surface.DrawOutlinedRect(0, 0, w, h)
	if w >= 34 and h >= 34 then
		local x, y = math.floor(w / 2), math.floor(h / 2)
		surface.DrawLine(x - 2, y, x + 2, y)
		surface.DrawLine(x, y - 2, x, y + 2)
	end
end

function skin:PaintListView(panel, w, h)
	med.Frame(0, 0, w, h, false)
end

function skin:PaintListViewLine(panel, w, h)
	surface.SetDrawColor(panel:IsSelected() and colors.track or (panel:GetID() % 2 == 0 and colors.rowAlt or colors.row))
	surface.DrawRect(0, 0, w, h)
end

function skin:PaintTextEntry(panel, w, h)
	surface.SetDrawColor(colors.dim)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(panel:HasFocus() and med.Accent() or colors.line)
	surface.DrawOutlinedRect(0, 0, w, h)
	local placeholder = panel.GetPlaceholderText and panel:GetPlaceholderText()
	if placeholder and placeholder ~= "" and panel:GetText() == "" and not panel:HasFocus() then
		draw.SimpleText(placeholder, panel:GetFont(), 5, h / 2, colors.muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	else
		panel:DrawTextEntryText(colors.light, med.Accent(), med.Accent())
	end
end

function skin:PaintButton(panel, w, h)
	w, h = w or panel:GetWide(), h or panel:GetTall()
	surface.SetDrawColor(panel:IsHovered() and colors.track or colors.dim)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(panel:IsHovered() and med.Accent() or colors.line)
	surface.DrawOutlinedRect(0, 0, w, h)
end
skin.PaintComboBox = skin.PaintButton

function skin:PaintComboDownArrow(panel, w, h)
	surface.SetDrawColor(med.Accent())
	local x, y = w / 2, h / 2
	surface.DrawLine(x - 4, y - 2, x, y + 2)
	surface.DrawLine(x, y + 2, x + 4, y - 2)
end

function skin:PaintCheckBox(panel, w, h)
	skin:PaintButton(panel, w, h)
	if panel:GetChecked() then
		draw.SimpleText("X", med.font.small, w / 2, h / 2, med.Accent(), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function skin:PaintMenu(panel, w, h)
	med.Frame(0, 0, w, h, false)
end

function skin:PaintMenuOption(panel, w, h)
	if panel:IsHovered() then
		surface.SetDrawColor(colors.track)
		surface.DrawRect(0, 0, w, h)
	end
end

function skin:PaintSettingsRowBackground(panel, w, h)
	surface.SetDrawColor(colors.row)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(colors.line)
	surface.DrawRect(0, h - 1, w, 1)
end

function skin:PaintListRow(panel, w, h)
	surface.SetDrawColor(colors.row)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(colors.line)
	surface.DrawRect(0, h - 1, w, 1)
end

function skin:PaintHelixSlider(panel, w, h)
	med.Track(0, h * 0.62, w, math.max(2, math.Round(med.scale * 5)), panel:GetVisualFraction(), med.Accent(), true)
	return false
end

derma.DefineSkin("scavhud", "ScavHUD · терминал НИИ", skin)
