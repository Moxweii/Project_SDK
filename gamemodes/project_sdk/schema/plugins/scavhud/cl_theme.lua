local med = PLUGIN.medical
med.colors = {
	background = Color(10, 18, 12), dim = Color(6, 11, 8), glass = Color(11, 25, 16, 246),
	line = Color(31, 143, 71), muted = Color(139, 182, 149), light = Color(187, 217, 193),
	green = Color(60, 255, 122), amber = Color(255, 176, 32), blue = Color(107, 209, 250),
	critical = Color(255, 59, 48), radiation = Color(184, 255, 60), track = Color(15, 41, 24),
	damage = Color(57, 15, 14), bruised = Color(58, 42, 17), world = Color(4, 12, 8, 179),
	row = Color(12, 26, 17), rowAlt = Color(15, 31, 20)
}
local colors = med.colors
local corner = {{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0}}
local gradientDown = Material("vgui/gradient-d")
local gradientUp = Material("vgui/gradient-u")
local gradientRight = Material("vgui/gradient-r")
local gradientLeft = Material("vgui/gradient-l")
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
	local cell = math.max(5, math.Round(8 * med.scale))
	surface.SetDrawColor(accent.r, accent.g, accent.b, 12)
	for i = x + cell, x + w - 1, cell do surface.DrawLine(i, y, i, y + h) end
	for i = y + cell, y + h - 1, cell do surface.DrawLine(x, i, x + w, i) end
	if not crt or not ix.option.Get("scavhudEffects", true) then return end

	local now = RealTime()
	surface.SetDrawColor(0, 0, 0, 20 + math.floor(math.sin(now * 37) * 7))
	local step = math.max(2, math.Round(2 * med.scale))
	for i = y + 1, y + h - 1, step do surface.DrawLine(x, i, x + w, i) end
	med.Vignette(x, y, w, h, colors.dim, 125)
	if now >= glitchAt then
		glitchAt, glitchEnd, glitchHeight = now + math.Rand(8, 15), now + 0.032, math.Rand(0.19, 0.86)
	end
	if now < glitchEnd then
		local line = math.Round(y + h * glitchHeight)
		surface.SetDrawColor(accent.r, accent.g, accent.b, 33)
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
	surface.SetDrawColor(accent.r, accent.g, accent.b, 173)
	cut(x, y, w - 1, h - 1, 7)
	surface.SetDrawColor(colors.line)
	cut(x + 3, y + 3, w - 7, h - 7, 5)
end

function med.Header(label, x, y, w, h)
	surface.SetDrawColor(med.Accent())
	surface.DrawRect(x, y, w, h)
	draw.SimpleText(label, med.font.small, x + 7, y + h / 2, colors.background, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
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
	if not ix.option.Get("cheapBlur", false) then ix.util.DrawBlur(panel, math.max(1, (alpha or 1) * 5)) end
	surface.SetDrawColor(colors.world)
	surface.DrawRect(0, 0, w, h)
	med.Texture(0, 0, w, h, true)
end

function skin:DrawImportantBackground(x, y, w, h)
	med.Frame(x, y, w, h, false)
end

function skin:PaintInventorySlot(panel, w, h)
	local hovered = panel:IsHovered()
	surface.SetDrawColor(hovered and colors.track or colors.dim)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(hovered and med.Accent() or colors.line)
	surface.DrawOutlinedRect(0, 0, w, h)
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
