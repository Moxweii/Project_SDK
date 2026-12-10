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
		location = "РОЛЕВАЯ ИГРА ПО HALF-LIFE 2", title = "Project: Wagtail",
		lines = {"Нижнелесогравийск · 2014"}
	}
}

local audioPath = "sound/project_sdk/entry.mp3"
local musicVolume = GetConVar("volume")
local background = Color(8, 11, 16)
local text = Color(248, 243, 230)
local muted = Color(184, 197, 200)
local accent = Color(241, 181, 108)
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

local cinematic = {}
cinematic.__index = cinematic

function cinematic.New(menu)
	return setmetatable({menu = menu}, cinematic)
end

function cinematic:Start()
	if self.playback then return end

	self.playback = {}
	self.reducedMotion = ix.option.Get("disableAnimations", false)

	for _, scene in ipairs(scenes) do
		if not scene.material or scene.material:IsError() then
			scene.material = Material("project_sdk/menu/" .. scene.image .. ".jpg", "smooth noclamp")
		end
	end
end

function cinematic:StartAudio(playback)
	sound.PlayFile(audioPath, "noplay", function(channel)
		if not IsValid(channel) then return end
		if self.playback ~= playback then
			channel:Stop()
			return
		end

		channel:SetTime(RealTime() - playback.started)
		channel:SetVolume(0.65 * (musicVolume and musicVolume:GetFloat() or 1))
		channel:Play()
		playback.channel = channel
	end)
end

function cinematic:Layout(width, height)
	local scale = math.Clamp(math.min(width / 1440, height / 900), 0.32, 1.6)
	if fontScale ~= scale then
		fontScale = scale
		surface.CreateFont("ProjectSDKIntroTitle", {font = "Press Start 2P", size = math.Round(50 * scale),
			antialias = false, extended = true})
		surface.CreateFont("ProjectSDKIntroMeta", {font = "Press Start 2P", size = math.max(8, math.Round(14 * scale)),
			antialias = false, extended = true})
		surface.CreateFont("ProjectSDKIntroBody", {font = "Roboto", size = math.max(13, math.Round(25 * scale)),
			weight = 500, extended = true})
	end

	self.scale = scale
	self.margin = math.Round(width * 0.073)
	self.bar = math.max(38, math.Round(height * 0.078))
end

function cinematic:Stop(closing)
	local playback = self.playback
	if not playback then return end

	self.playback = nil
	if IsValid(playback.channel) then playback.channel:Stop() end
	if not closing and IsValid(playback.pausedMusic) then playback.pausedMusic:Play() end
end

function cinematic:Think()
	local playback = self.playback
	if not playback or not playback.started then return end

	local music = self.menu.channel
	if IsValid(music) and music ~= playback.pausedMusic then
		music:Pause()
		playback.pausedMusic = music
	end

	local remaining = duration - (RealTime() - playback.started)
	if IsValid(playback.channel) then
		playback.channel:SetVolume(0.65 * smooth(remaining / dissolve) * (musicVolume and musicVolume:GetFloat() or 1))
	end

	return remaining <= 0
end

function cinematic:Paint(width, height)
	local playback = self.playback
	if not playback.started then
		playback.started = RealTime()
		self:StartAudio(playback)
	end

	local elapsed = RealTime() - playback.started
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

return cinematic
