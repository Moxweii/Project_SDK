local rules = ix.wagtailWinter.tracks
local boot = Material("project_sdk/weather/bootprint")
local groove = Material("project_sdk/weather/tailgroove")
local visible, color = {}, Color(255, 255, 255)

local function rectangle(center, forward, right, length, width)
	local long, wide = forward * length, right * width
	return {center + long - wide, center + long + wide, center - long + wide, center - long - wide}
end

net.Receive(rules.channel, function()
	local count = net.ReadUInt(6)
	if count > rules.visible then return end
	local rows = {}
	for index = 1, count do
		local position, normal = net.ReadVector(), net.ReadNormal()
		local yaw, deadline, tail = net.ReadUInt(9) * 360 / 512, net.ReadFloat(), net.ReadBool()
		local flat = Angle(0, yaw, 0):Forward()
		local forward = (flat - normal * flat:Dot(normal)):GetNormalized()
		local right = forward:Cross(normal)
		local center = position + normal * 0.19
		local row = {untilTime = deadline, sole = rectangle(center, forward, right, 7.7, 3.9)}
		if tail then row.tail = rectangle(center - forward * 12 + right * 3, forward, right, 14, 2.8) end
		rows[index] = row
	end
	visible = rows
end)

local function drawMark(quad)
	render.DrawQuad(quad[1], quad[2], quad[3], quad[4], color)
end

function PLUGIN:PostDrawTranslucentRenderables(depth, sky)
	if depth or sky or #visible == 0 then return end
	local now = CurTime()
	render.SetMaterial(boot)
	for _, row in ipairs(visible) do
		if row.untilTime > now then
			color.a = 203 * math.Clamp((row.untilTime - now) / 22, 0, 1)
			drawMark(row.sole)
		end
	end
	render.SetMaterial(groove)
	for _, row in ipairs(visible) do
		if row.tail and row.untilTime > now then
			color.a = 155 * math.Clamp((row.untilTime - now) / 22, 0, 1)
			drawMark(row.tail)
		end
	end
end
