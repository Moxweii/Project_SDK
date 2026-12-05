Schema.name = "Project SDK"
Schema.description = "Нижнелесогравийск · Алтайский край, 2014 год"
Schema.disableBusiness = true

ix.option.SetDefault("language", "russian")
ix.config.SetDefault("year", 2014)
ix.config.SetDefault("secondsPerMinute", 5)
ix.config.SetDefault("allowBusiness", false)
ix.currency.Set("₽", "рубль", "рубли", ix.currency.model)

function Schema:InitializedConfig()
	ix.config.stored.allowBusiness.hidden = true
end

function ix.currency.Get(amount)
	return tostring(amount) .. " " .. ix.currency.symbol
end

ix.util.Include("sh_species.lua")
ix.util.Include("sh_weather.lua")
ix.util.Include("sh_mainmenu.lua")

ix.util.Include("sh_appearance.lua")
ix.util.Include("sh_profile.lua")
ix.util.Include("sh_communications.lua")
ix.util.Include("cl_directory.lua")
ix.util.Include("sv_directory.lua")
ix.util.Include("cl_spawnitems.lua")
ix.util.Include("sv_spawnitems.lua")
