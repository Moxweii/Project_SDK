local city, ui = ix.wagtailCity, ix.wagtailServiceUI
local key = "wagtailGuide"
ix.lang.AddTable("russian", {optWagtailGuide = "Показывать маршрут «Первый день»",
	optdWagtailGuide = "Следующий адрес виден во время прохождения городской памятки."})
ix.option.Add(key, ix.type.bool, true, {category = "appearance"})

local previous, title, direction
local nextDistance = 0
hook.Add("HUDPaint", "WagtailFirstDayGuide", function()
	local client = LocalPlayer()
	if not IsValid(client) or not client:Alive() or not ix.option.Get(key, true)
		or IsValid(ix.gui.menu) or IsValid(ix.gui.characterMenu) or city.HasActiveWorldScreen() then return end
	local guide, char = client:GetLocalVar(key), client:GetCharacter()
	if not guide or not char or guide.id ~= char:GetID() then return end
	local now = RealTime()
	if previous ~= guide then
		title = string.format("ПЕРВЫЙ ДЕНЬ  ·  %d ИЗ %d", guide.step, guide.total)
		nextDistance, previous = 0, guide
	end
	if now >= nextDistance then
		local delta = guide.point - client:GetPos()
		local meters = math.floor(delta:Length() * 0.01905 + 0.5)
		local angle = math.AngleDifference(delta:Angle().y, client:EyeAngles().y)
		local arrow = math.abs(angle) < 28 and "↑" or math.abs(angle) > 155 and "↓" or angle > 0 and "←" or "→"
		direction = meters <= 3 and "Вы на месте"
			or string.format("%s   %s  ·  %d м", arrow, guide.label, meters)
		nextDistance = now + 0.15
	end
	local x, y = ui.Scale(24), ui.Scale(86)
	local w, h = ui.Scale(320), ui.Scale(62)
	local colors = ui.color
	ui.Rect(x, y, w, h, colors.panel)
	ui.Rect(x, y, 2, h, colors.accent)
	draw.SimpleText(title, ui.font.small, x + ui.Scale(13), y + ui.Scale(8), colors.accent)
	draw.SimpleText(direction, ui.font.strong, x + ui.Scale(13), y + ui.Scale(28), colors.text)
end)
