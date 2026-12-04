PLUGIN.name = "Ведомственный реестр"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Терминалы КВД, ГИК и ГСР с учётом сигнала чипов."

ix.cityRegistry = {
	entity = "ix_city78_registry", state = "wagtailRegistryState", input = "wagtailRegistryInput",
	roles = {"kvd", "gik", "gsr"}, titles = {"КВД", "ГИК", "ГСР"},
	width = 560, height = 334, scale = 0.077, distance = 144, entries = 48,
	status = {"В сети", "Слабый сигнал", "Потеря сигнала", "Отключён", "Вне карты", "Утрачен"},
	colors = {Color(220, 163, 138), Color(149, 202, 207), Color(211, 188, 132)}
}
local registry = ix.cityRegistry
ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")

function registry.Surface(entity)
	local angles = entity:GetAngles()
	local position = entity:GetPos() + angles:Forward() * 18 + angles:Right() * 22 + angles:Up() * 66
	angles:RotateAroundAxis(angles:Up(), 90)
	angles:RotateAroundAxis(angles:Forward(), 76)
	return position, angles
end
