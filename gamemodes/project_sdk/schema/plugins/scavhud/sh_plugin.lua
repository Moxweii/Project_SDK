PLUGIN.name = "ScavHUD"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Терминал наблюдения, личное дело и полевая медицина."

PLUGIN.medical = {}
ix.util.Include("sh_medical.lua")
ix.util.Include("sh_chips.lua")
ix.util.Include("sv_medical.lua")
ix.util.Include("cl_fonts.lua")
ix.util.Include("cl_theme.lua")
ix.util.Include("cl_hud.lua")
ix.util.Include("cl_menu.lua")

if SERVER then resource.AddFile("resource/fonts/PressStart2P-Regular.ttf") end
