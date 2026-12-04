PLUGIN.name = "Общение и самочувствие"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Добровольные жесты поддержки и восстановление самообладания."

ix.wagtailSocial = {
	input = "wagtailSocialInput", update = "wagtailSocialUpdate",
	range = 88, requestTime = 18, rounds = 3, cycle = 3.2, moment = 2.0, tolerance = 0.62,
	names = {"Обнять", "Погладить"}
}
ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")

ix.command.Add("Breathe", {
	description = "Открыть упражнение на восстановление самообладания.",
	OnRun = function(_, client) ix.wagtailSocial.Begin(client) end
})
