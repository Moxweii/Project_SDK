local med = PLUGIN.medical
local Theme = {
	frame = {cut = 7, inset = 3, innerCut = 5, header = 30, pad = 10, line = 1, bodyCut = 8},
	effects = {gridSize = 12, gridAlpha = 8, scanStep = 2, scanAlpha = 11, scanFlicker = 4,
		scanFrequency = 37, vignetteAlpha = 84, glitchMin = 8, glitchMax = 15, glitchDuration = 0.032,
		openDuration = 0.25, extinguish = 216, errorDrift = 2, errorFrequency = 27,
		painBase = 66, painSwing = 11, painFrequency = 5, blurAdd = 0.13, blurAmount = 0.19, blurFrame = 0.018},
	hud = {monitorWidth = 278, monitorTall = 72, instinctTall = 92, noteWidth = 252, noteTall = 72,
		inset = 11, noteInset = 17, noteHeader = 19, noteStart = 36, row = 17, minRow = 14,
		margin = 24, minMargin = 12, toastGap = 24, toastRow = 19, marker = 23, tagY = 16,
		ruleY = 29, barY = 41, barLabelY = 44, barX = 63, warningY = 61, instinctY = 81},
	menu = {cap = 34, capMin = 24, capGap = 9, button = 39, buttonMin = 30,
		bodyGap = 12, panelGap = 8, padding = 10, detailGap = 12, footer = 28, left = 0.33, right = 0.30,
		navTall = 49, navMin = 34, navText = 27, navSectionText = 35, navMarker = 3,
		frameWidth = 1300, frameHeight = 720, frameMargin = 14, headerTall = 31, headerMin = 27,
		statsMin = 17, statsMax = 24, statsPad = 8, trace = 58, traceMin = 38, traceGap = 8,
		readoutGap = 16, detailMin = 100, layoutInset = 12, layoutTop = 49, layoutTopMin = 43,
		frameMarginLeft = 16, frameMarginTop = 34, bodyCorners = 2,
		rosterRow = 32, rosterRowMin = 26, rosterHeader = 35, rosterHeaderMin = 27},
	device = {hitMiniature = 0.125, textureW = 512, textureH = 256, header = 20, footer = 22,
		lampGap = 17, flicker = 0.6, swing = 2.6, hitTime = 0.62, trailDelay = 0.4,
		deathTime = 0.46, bootStep = 0.68, noiseRows = 10, minimum = 0.78, minCompactHeight = 64, minHeight = 76,
		dossierTop = 55, dossierBottom = 56, dossierInset = 13, scanWidth = 415, scanHeight = 160},
	inventory = {gap = 10, pad = 11, header = 34, headerMin = 30, metric = 55, metricMin = 45,
		tileMin = 46, tileMax = 88, gearWidth = 0.36, imageHeight = 0.52, gearRow = 49, gearRowMin = 38},
	context = {width = 366, maxPage = 225, margin = 24, screenY = 0.32,
		inset = 9, gap = 6, header = 32, nav = 30, row = 28, footer = 32,
		label = 21, slider = 7, sliderPadding = 9, close = 28, scroll = 8, maxScale = 1.5, minScale = 0.7,
		distanceMax = 100, distanceDefault = 50, shoulderMax = 30, confirmCash = 1000}
}
med.theme = Theme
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
	darkWash = Color(3, 5, 6), lightWash = Color(150, 178, 191, 23),
	grid = Color(157, 177, 139, 8), blackout = Color(0, 0, 0, 247), faint = Color(0, 0, 0, 105),
	human = Color(157, 177, 139), tailed = Color(158, 194, 198),
	case = Color(39, 43, 39), caseshadow = Color(16, 20, 17), caseWear = Color(99, 99, 82),
	caseWearDim = Color(71, 74, 62), glassEdge = Color(60, 53, 46), glassBlue = Color(32, 44, 49),
	paperStock = Color(153, 141, 120), paperEdge = Color(106, 95, 78), paperInk = Color(34, 31, 26),
	stamp = Color(108, 48, 41), medic = Color(171, 197, 166), guard = Color(221, 175, 117),
	contrast = Color(230, 238, 221),
	previewTop = Color(219, 224, 214), previewSide = Color(108, 132, 145)
}
local colors = med.colors
Theme.colors = colors
colors.bg, colors.main, colors.warn, colors.crit = colors.background, colors.green, colors.amber, colors.critical
colors.rad, colors.info, colors.off = colors.radiation, colors.blue, colors.muted

med.font = {small = "ScavHUDSmall", normal = "ScavHUDNormal", header = "ScavHUDHeader",
	big = "ScavHUDBig", field = "ScavHUDField", ui = "ScavHUDInterface", uiSmall = "ScavHUDInterfaceSmall",
	uiBold = "ScavHUDInterfaceBold", uiTitle = "ScavHUDInterfaceTitle"}
local sizes = {small = 12, normal = 16, header = 22, big = 32}
local interfaceFonts = {ui = {17, 500, 13}, uiSmall = {14, 500, 12}, uiBold = {18, 700, 14}, uiTitle = {24, 700, 17}}
local fontScale

function med.UpdateFonts()
	local scale = math.Clamp(ScrH() / 1080 * ix.option.Get("scavhudScale", 1), 0.45, 2)
	med.scale = scale
	if scale == fontScale then return end
	fontScale = scale
	local font = file.Exists("resource/fonts/PressStart2P-Regular.ttf", "GAME") and "Press Start 2P" or "Lucida Console"
	for role, size in pairs(sizes) do
		surface.CreateFont(med.font[role], {font = font, size = math.max(8, math.Round(scale * size)),
			antialias = false, extended = true, weight = 400})
	end
	for role, spec in pairs(interfaceFonts) do
		surface.CreateFont(med.font[role], {font = "Roboto", size = math.max(spec[3], math.Round(scale * spec[1])),
			weight = spec[2], extended = true, antialias = true})
	end
	surface.CreateFont(med.font.field, {font = "Georgia", size = math.max(12, math.Round(scale * 17)),
		weight = 600, italic = true, antialias = true, extended = true})
end

Theme.fonts = med.font
med.font.S12, med.font.M16, med.font.L22, med.font.XL32 = med.font.small, med.font.normal, med.font.header, med.font.big

local corner = {{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0},{x=0,y=0}}
local gradientDown = Material("vgui/gradient-d")
local gradientUp = Material("vgui/gradient-u")
local gradientRight = Material("vgui/gradient-r")
local gradientLeft = Material("vgui/gradient-l")
local worldVignette = Material("project_sdk/ui/vignette.png", "smooth")
local glitchAt, glitchEnd, glitchHeight = 0, 0, 0.5
local sounds = {open = "buttons/button15.wav", hover = "buttons/lightswitch2.wav",
	alarm = "buttons/blip1.wav", tick = "player/geiger1.wav",
	head = "ambient/alarms/klaxon1.wav", tape = "project_sdk/scavhud/tape.wav",
	heartbeat = "project_sdk/scavhud/heartbeat.wav", coldBreath = "player/pl_breathe1.wav"}

function med.Accent(race)
	local selected = ix.option.Get("scavhudColor", "green")
	if ix.option.Get("scavhudContrast", false) then return colors.contrast end
	if selected ~= "green" then return colors[selected] or colors.main end
	local client = LocalPlayer()
	local char = IsValid(client) and client.GetCharacter and client:GetCharacter()
	if char then
		local class = char.GetClass and ix.class and ix.class.Get(char:GetClass())
		if class and class.department == "nkz" then return colors.medic end
		local faction = char.GetFaction and ix.faction and ix.faction.indices[char:GetFaction()]
		if (class and (class.department == "vdk" or class.department == "gs"))
			or (faction and (faction.uniqueID == "gs" or faction.uniqueID == "vdk")) then return colors.guard end
	end
	return colors[med.Race(race).accent]
end

function med.Sound(kind, volume)
	if not ix.option.Get("scavhudSounds", true) then return end
	local client = LocalPlayer()
	if IsValid(client) and sounds[kind] then client:EmitSound(sounds[kind], 55, 100, volume or 0.12, CHAN_AUTO) end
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
	local fx = Theme.effects
	local cell = math.max(7, math.Round(fx.gridSize * med.scale))
	surface.SetDrawColor(accent.r, accent.g, accent.b, fx.gridAlpha)
	for i = x + cell, x + w - 1, cell do surface.DrawLine(i, y, i, y + h) end
	for i = y + cell, y + h - 1, cell do surface.DrawLine(x, i, x + w, i) end
	if not crt or not ix.option.Get("scavhudEffects", true) then return end

	local now = RealTime()
	surface.SetDrawColor(0, 0, 0, fx.scanAlpha + math.floor(math.sin(now * fx.scanFrequency) * fx.scanFlicker))
	local step = math.max(2, math.Round(fx.scanStep * med.scale))
	for i = y + 1, y + h - 1, step do surface.DrawLine(x, i, x + w, i) end
	med.Vignette(x, y, w, h, colors.dim, fx.vignetteAlpha)
	if now >= glitchAt then
		glitchAt, glitchEnd, glitchHeight = now + math.Rand(fx.glitchMin, fx.glitchMax), now + fx.glitchDuration, math.Rand(0.19, 0.86)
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
	cut(x, y, w, h, Theme.frame.cut, true)
	if detailed then med.Texture(x + 4, y + 4, w - 8, h - 8, true) end
	surface.SetDrawColor(accent.r, accent.g, accent.b, 111)
	cut(x, y, w - Theme.frame.line, h - Theme.frame.line, Theme.frame.cut)
	surface.SetDrawColor(colors.line)
	local inset = Theme.frame.inset
	cut(x + inset, y + inset, w - inset * 2 - 1, h - inset * 2 - 1, Theme.frame.innerCut)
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

local silhouetteCache = setmetatable({}, {__mode = "k"})
local function silhouetteLines(shape, w, h)
	local previous = silhouetteCache[shape]
	if previous and previous.w == w and previous.h == h then return previous.lines end
	local lines = {}
	for y = 0, h - 1 do
		local intersections = {}
		local row = y / h
		for i, point in ipairs(shape) do
			local nextPoint = shape[i % #shape + 1]
			if (point[2] <= row and nextPoint[2] > row) or (nextPoint[2] <= row and point[2] > row) then
				intersections[#intersections + 1] = point[1] + (row - point[2]) * (nextPoint[1] - point[1]) / (nextPoint[2] - point[2])
			end
		end
		table.sort(intersections)
		for i = 1, #intersections - 1, 2 do lines[#lines + 1] = {intersections[i] * w, y, intersections[i + 1] * w} end
	end
	silhouetteCache[shape] = {w = w, h = h, lines = lines}
	return lines
end

function med.BodyPart(w, h, fill, border, active, silhouette)
	if silhouette then
		surface.SetDrawColor(fill)
		for _, line in ipairs(silhouetteLines(silhouette, w, h)) do
			surface.DrawLine(line[1], line[2], line[3], line[2])
		end
		surface.SetDrawColor(active and med.Accent("tailed") or border)
		for i, point in ipairs(silhouette) do
			local nextPoint = silhouette[i % #silhouette + 1]
			surface.DrawLine(point[1] * w, point[2] * h, nextPoint[1] * w, nextPoint[2] * h)
		end
		return
	end
	local cornerSize = math.min(Theme.frame.bodyCut * med.scale, w / 3, h / 3)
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

function Theme.DrawPanel(x, y, w, h, title)
	med.Frame(x, y, w, h, false)
	if title then med.Header(title, x + Theme.frame.cut, y + Theme.frame.cut, w - Theme.frame.cut * 2, Theme.frame.header) end
end

function Theme.DrawSegBar(x, y, w, h, fraction, tone)
	med.Track(x, y, w, h, fraction, tone, true)
end

local icons = {camera = "◉", cash = "₽", voice = "»", body = "+", hud = "▣", warning = "!", fracture = "X", burn = "^"}
function Theme.DrawIcon(name, x, y, tone)
	draw.SimpleText(icons[name] or "", med.font.uiBold, x, y, tone or colors.main, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local d = Theme.device
local casing
local function drawCasing(w, h)
	local inset = math.floor(w * 0.029)
	surface.SetDrawColor(colors.case)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(colors.caseWearDim)
	surface.DrawOutlinedRect(0, 0, w, h)
	surface.SetDrawColor(colors.caseshadow)
	surface.DrawOutlinedRect(2, 2, w - 4, h - 4)
	cut(inset, h * 0.15, w - inset * 2, h * 0.68, w * 0.016, true)
	surface.SetDrawColor(colors.glassEdge)
	cut(inset + 2, h * 0.15, w - inset * 2 - 4, h * 0.68, w * 0.016)
	surface.SetDrawColor(colors.glassBlue)
	cut(inset + 4, h * 0.15 + 2, w - inset * 2 - 8, h * 0.68 - 4, w * 0.012)
	for index = 0, 3 do
		local x = index % 2 == 0 and inset * 0.63 or w - inset * 0.63
		local y = index < 2 and h * 0.09 or h * 0.91
		local size = math.max(3, math.floor(w * 0.014))
		surface.SetDrawColor(colors.caseshadow)
		surface.DrawRect(x - size / 2, y - size / 2, size, size)
		surface.SetDrawColor(colors.caseWear)
		surface.DrawLine(x - size * 0.3, y + size * 0.25, x + size * 0.25, y - size * 0.3)
	end
	for index = 1, 21 do
		local x = w * (0.054 + (index * 37 % 89) / 100)
		local y = index % 2 == 0 and h * 0.12 or h * 0.86
		surface.SetDrawColor(index % 3 == 0 and colors.caseWear or colors.caseWearDim)
		surface.DrawLine(x, y, x + w * (index % 4 + 1) / 420, y + h * 0.012)
	end
end

-- Корпус постоянный, шкалы и светодиоды рисуются поверх.
function Theme.CacheDevice()
	if casing == nil then
		casing = false
		if GetRenderTarget and CreateMaterial and render.PushRenderTarget then
			local rt = GetRenderTarget("scavhud_device_case_v1", d.textureW, d.textureH)
			render.PushRenderTarget(rt)
			render.Clear(0, 0, 0, 255, true, true)
			cam.Start2D()
			drawCasing(d.textureW, d.textureH)
			cam.End2D()
			render.PopRenderTarget()
			casing = CreateMaterial("scavhud_device_case_v1_mat", "UnlitGeneric",
				{["$basetexture"] = rt:GetName(), ["$vertexalpha"] = 1, ["$vertexcolor"] = 1})
		end
	end
end

function Theme.DrawDevice(x, y, w, h)
	if casing then
		surface.SetMaterial(casing)
		surface.SetDrawColor(colors.light)
		surface.DrawTexturedRect(x, y, w, h)
	else
		surface.SetDrawColor(colors.case)
		surface.DrawRect(x, y, w, h)
		surface.SetDrawColor(colors.caseshadow)
		surface.DrawRect(x + w * 0.029, y + h * 0.15, w * 0.942, h * 0.68)
	end
end

function Theme.DrawDossier(w, h, form, serial, stamp)
	surface.SetDrawColor(colors.paperStock)
	surface.DrawRect(0, 0, w, h)
	surface.SetDrawColor(colors.paperEdge)
	surface.DrawOutlinedRect(3, 3, w - 6, h - 6)
	surface.DrawRect(d.dossierInset, d.dossierTop - 9, w - d.dossierInset * 2, 1)
	surface.DrawRect(d.dossierInset, h - d.dossierBottom, w - d.dossierInset * 2, 1)
	draw.SimpleText(form, med.font.uiBold, d.dossierInset, 11, colors.paperInk)
	draw.SimpleText(serial, med.font.uiSmall, d.dossierInset, h - 43, colors.paperInk)
	draw.SimpleText(stamp, med.font.uiBold, w - d.dossierInset, h - 42, colors.stamp, TEXT_ALIGN_RIGHT)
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
		surface.SetDrawColor(0, 0, 0, Theme.effects.extinguish)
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
