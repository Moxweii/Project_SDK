PLUGIN.name = "ScavHUD"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Терминал наблюдения, личное дело и полевая медицина."

PLUGIN.medical = {}
ix.util.Include("sh_races.lua")
ix.util.Include("sh_medical.lua")
ix.util.Include("sh_survival.lua")
ix.util.Include("sh_chips.lua")
ix.util.Include("sh_chip.lua")
ix.util.Include("sh_extraction.lua")
ix.util.Include("sh_terminal.lua")
ix.util.Include("sh_arrest.lua")
ix.util.Include("sv_medical.lua")
ix.util.Include("sv_survival.lua")
ix.util.Include("sv_extraction.lua")
ix.util.Include("sv_terminal.lua")
ix.util.Include("sv_arrest.lua")
ix.util.Include("cl_theme.lua")
ix.util.Include("cl_fonts.lua")
ix.util.Include("cl_terminal.lua")
ix.util.Include("cl_arrest.lua")
ix.util.Include("cl_hud.lua")
ix.util.Include("cl_menu.lua")
ix.util.Include("cl_inventory.lua")
ix.util.Include("cl_extraction.lua")
ix.util.Include("cl_context.lua")

if SERVER then
	resource.AddFile("resource/fonts/PressStart2P-Regular.ttf")
	resource.AddFile("materials/project_sdk/ui/vignette.png")
	resource.AddFile("sound/project_sdk/scavhud/hum.wav")
	resource.AddFile("sound/project_sdk/scavhud/tape.wav")
	resource.AddFile("sound/project_sdk/scavhud/heartbeat.wav")
end
