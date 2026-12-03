local scenes = {
	{
		duration = 5.8, image = "factory", drift = -1,
		location = "01  /  РАДИОХИМ", title = "После разрыва",
		lines = {"Связь с Москвой оборвалась.", "Завод всё ещё даёт гудок к первой смене."}
	},
	{
		duration = 6.7, image = "square", drift = 1,
		location = "02  /  ГОРОДСКАЯ ПЛОЩАДЬ", title = "Пропуск в город",
		lines = {"На проходной считывают чипы.", "За ту же смену хвостатым платят меньше."}
	},
	{
		duration = 6.5, image = "forest", drift = -1,
		location = "03  /  ЛЕСНАЯ ЧЕРТА", title = "До гудка",
		lines = {"За периметром Вольные укрывают беженцев.", "До рассвета через лес нужно провезти лекарства."}
	},
	{
		duration = 4.4, image = "forest", drift = -1,
		location = "HALF LIFE 2 RP", title = "Project: Wagtail",
		lines = {"Нижнелесогравийск · 2014"}
	}
}

local panelClass = "ixProjectSDKEntryCinematic"
local audioPath = "sound/project_sdk/entry.mp3"
local musicVolume = GetConVar("volume")
local background = Color(8, 11, 16)
local text = Color(248, 243, 230)
local muted = Color(184, 197, 200)
local accent = Color(241, 181, 108)
local highlight = Color(61, 43, 26)
local dissolve = 0.7
local duration = 0
local fontScale

for _, scene in ipairs(scenes) do
	scene.offset = duration
	duration = duration + scene.duration
end

local function smooth(fraction)
	fraction = math.Clamp(fraction, 0, 1)
	return fraction * fraction * (3 - 2 * fraction)
end

local function paintImage(scene, width, height, elapsed, opacity, reducedMotion)
	local material = scene.material
	if not material or material:IsError() then return end

	local progress = math.Clamp((elapsed - scene.offset) / scene.duration, 0, 1)
	local zoom = reducedMotion and 1 or 1.08 + 0.08 * progress
	local scale = zoom * math.max(width / material:Width(), height / material:Height())
	local w, h = material:Width() * scale, material:Height() * scale
	local shift = reducedMotion and 0 or scene.drift * (w - width) * (progress - 0.5) * 0.52

	surface.SetMaterial(material)
	surface.SetDrawColor(255, 255, 255, math.Round(opacity * 255))
	surface.DrawTexturedRect((width - w) / 2 + shift, (height - h) / 2, w, h)
end

local PANEL = {}

function PANEL:Init()
	self:SetSize(ScrW(), ScrH())
	self:SetZPos(32767)
	self:MakePopup()
	self:MoveToFront()
	self:RequestFocus()
	self.started = RealTime()
	self.reducedMotion = ix.option.Get("disableAnimations", false)
	self.menu = ix.gui.characterMenu

	for _, scene in ipairs(scenes) do
		scene.material = Material("project_sdk/menu/" .. scene.image .. ".jpg", "smooth noclamp")
	end

	local skip = self:Add("DButton")
	skip:SetText("")
	skip:SetCursor("hand")
	skip.DoClick = function() self:Remove() end

	function skip:Paint(width, height)
		local active = self:IsHovered() or self:HasFocus()
		surface.SetDrawColor(active and highlight or background)
		surface.DrawRect(0, 0, width, height)
		surface.SetDrawColor(active and accent or muted)
		surface.DrawOutlinedRect(0, 0, width, height)
		draw.SimpleText("Пропустить   [Пробел]", "ProjectSDKIntroButton", width / 2, height / 2,
			active and accent or text, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	self.skip = skip
	self:InvalidateLayout(true)

	sound.PlayFile(audioPath, "noplay", function(channel)
		if not IsValid(channel) then return end
		if not IsValid(self) then
			channel:Stop()
			return
		end

		channel:SetTime(RealTime() - self.started)
		channel:SetVolume(0.65 * (musicVolume and musicVolume:GetFloat() or 1))
		channel:Play()
		self.channel = channel
	end)
end

function PANEL:PerformLayout(width, height)
	if not IsValid(self.skip) then return end

	local scale = math.Clamp(math.min(width / 1440, height / 900), 0.32, 1.6)
	if fontScale ~= scale then
		fontScale = scale
		surface.CreateFont("ProjectSDKIntroTitle", {font = "Press Start 2P", size = math.Round(50 * scale),
			antialias = false, extended = true})
		surface.CreateFont("ProjectSDKIntroMeta", {font = "Press Start 2P", size = math.max(8, math.Round(14 * scale)),
			antialias = false, extended = true})
		surface.CreateFont("ProjectSDKIntroBody", {font = "Roboto", size = math.max(13, math.Round(25 * scale)),
			weight = 500, extended = true})
		surface.CreateFont("ProjectSDKIntroButton", {font = "Roboto", size = math.max(12, math.Round(17 * scale)),
			weight = 700, extended = true})
	end

	self.scale = scale
	self.margin = math.Round(width * 0.073)
	self.bar = math.max(38, math.Round(height * 0.078))
	self.skip:SetSize(math.max(142, math.Round(220 * scale)), math.min(self.bar - 6, math.max(28, math.Round(36 * scale))))
	self.skip:SetPos(width - self.margin - self.skip:GetWide(), height - (self.bar + self.skip:GetTall()) / 2)
end

function PANEL:OnKeyCodePressed(key)
	if key == KEY_SPACE or key == KEY_ENTER then self:Remove() end
end

function PANEL:OnRemove()
	if IsValid(self.channel) then self.channel:Stop() end
end

function PANEL:Think()
	if self:GetWide() ~= ScrW() or self:GetTall() ~= ScrH() then self:SetSize(ScrW(), ScrH()) end

	local elapsed = RealTime() - self.started
	local reopened = IsValid(ix.gui.characterMenu) and ix.gui.characterMenu ~= self.menu
	if elapsed >= duration or reopened then
		self:Remove()
		return
	end

	local client = LocalPlayer()
	if IsValid(client) and client:Alive() then
		self.wasAlive = true
	elseif self.wasAlive then
		self:Remove()
		return
	end

	if IsValid(self.channel) then
		self.channel:SetVolume(0.65 * smooth((duration - elapsed) / dissolve) * (musicVolume and musicVolume:GetFloat() or 1))
	end
end

function PANEL:Paint(width, height)
	if not self.scale then return end

	local elapsed = RealTime() - self.started
	local index = 1
	for step = 2, #scenes do
		if elapsed >= scenes[step].offset then index = step end
	end

	local scene = scenes[index]
	local age = elapsed - scene.offset
	local fade = self.reducedMotion and 1 or smooth(age / dissolve)
	local previous = scenes[index - 1]
	surface.SetDrawColor(background)
	surface.DrawRect(0, 0, width, height)

	if previous and fade < 1 then
		paintImage(previous, width, height, elapsed, 1, self.reducedMotion)
	end
	paintImage(scene, width, height, elapsed, fade, self.reducedMotion)

	surface.SetDrawColor(8, 11, 16, 63)
	surface.DrawRect(0, 0, width, height)

	local shadeTop = math.Round(height * 0.36)
	local shadeHeight = height - self.bar - shadeTop
	for strip = 0, 23 do
		local y = math.floor(strip * shadeHeight / 24)
		local bottom = math.floor((strip + 1) * shadeHeight / 24)
		surface.SetDrawColor(8, 11, 16, math.Round(215 * (strip / 23) ^ 1.2))
		surface.DrawRect(0, shadeTop + y, width, bottom - y)
	end

	surface.SetDrawColor(background)
	surface.DrawRect(0, 0, width, self.bar)
	surface.DrawRect(0, height - self.bar, width, self.bar)
	draw.SimpleText("НИЖНЕЛЕСОГРАВИЙСК  /  2014", "ProjectSDKIntroMeta", self.margin, self.bar / 2,
		muted, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	local captionFade = self.reducedMotion and 1 or smooth((age - 0.25) / 0.66) * smooth((scene.duration - age) / 0.45)
	local x, y = self.margin, math.Round(height * 0.55)
	local scale = self.scale
	draw.SimpleText(scene.location, "ProjectSDKIntroMeta", x, y, ColorAlpha(accent, math.Round(captionFade * 255)))
	surface.SetDrawColor(ColorAlpha(accent, math.Round(captionFade * 220)))
	surface.DrawRect(x, y + math.Round(24 * scale), math.Round(52 * scale), 1)
	y = y + math.Round(38 * scale)
	draw.SimpleText(scene.title, "ProjectSDKIntroTitle", x, y, ColorAlpha(text, math.Round(captionFade * 255)))

	y = y + math.Round(70 * scale)
	local lineColor = ColorAlpha(text, math.Round(captionFade * 240))
	for _, line in ipairs(scene.lines) do
		for _, wrapped in ipairs(ix.util.WrapText(line, width - x * 2, "ProjectSDKIntroBody")) do
			draw.SimpleText(wrapped, "ProjectSDKIntroBody", x, y, lineColor)
			y = y + math.max(17, math.Round(31 * scale))
		end
	end

	local gap = math.Round(6 * scale)
	local segmentWidth = math.floor((math.min(width * 0.23, 260) - gap * (#scenes - 1)) / #scenes)
	local trackY = math.Round(height - self.bar / 2)
	for _, segment in ipairs(scenes) do
		local fraction = math.Clamp((elapsed - segment.offset) / segment.duration, 0, 1)
		surface.SetDrawColor(65, 75, 85)
		surface.DrawRect(x, trackY, segmentWidth, 2)
		surface.SetDrawColor(accent)
		surface.DrawRect(x, trackY, math.Round(segmentWidth * fraction), 2)
		x = x + segmentWidth + gap
	end

	if not self.reducedMotion then
		local edge = smooth(math.min(elapsed, duration - elapsed) / dissolve)
		surface.SetDrawColor(8, 11, 16, math.Round(255 * (1 - edge)))
		surface.DrawRect(0, 0, width, height)
	end
end

vgui.Register(panelClass, PANEL, "EditablePanel")

local played = false
hook.Add("CharacterLoaded", "ProjectSDKEntryCinematic", function(character)
	local menu = ix.gui.characterMenu
	if played or not character or not IsValid(menu) or not ix.config.Get("intro", true) then return end

	played = true
	timer.Simple(0, function()
		-- Helix closes its menu and releases the cursor on this same event.
		if IsValid(ix.gui.characterMenu) and ix.gui.characterMenu ~= menu then return end
		if IsValid(menu) and IsValid(menu.channel) then
			menu.channel:Stop()
			menu.channel = nil
		end

		ix.gui.projectSDKEntryCinematic = vgui.Create(panelClass)
	end)
end)

hook.Add("CreateMove", "ProjectSDKEntryCinematic", function(command)
	if not IsValid(ix.gui.projectSDKEntryCinematic) then return end

	command:ClearButtons()
	command:ClearMovement()
end)
