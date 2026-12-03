PLUGIN.name = "Служебные назначения"
PLUGIN.author = "Project SDK"
PLUGIN.description = "Ручное зачисление персонажей в подразделения, выдача профессий и званий."

ix.staffRoster = {}
local roster = ix.staffRoster
roster.dataKey = "projectSDKAssignment"
roster.departments = {
    gik = {name = "ГИК", faction = "gs"},
    kvd = {name = "КВД", faction = "gs"},
    kpgb = {name = "КПГБ", faction = "gs"},
    schop = {name = "СЧОП", faction = "gs"},
    ms = {name = "МС", faction = "gs"},
    bsms = {name = "БСМС", faction = "gs"},
    nkt = {name = "НКТ", faction = "gsr"},
    nkz = {name = "НКЗ", faction = "gsr"},
    ors = {name = "ОРС", faction = "gsr"},
    gph = {name = "ГПХ", faction = "gsr"},
    vdk = {name = "Штаб ВДК", faction = "vdk"},
    bg = {name = "БГ", faction = "vdk"},
    ogb = {name = "ОГБ", faction = "vdk"},
    osp = {name = "ОСП", faction = "vdk"},
    council = {name = "Совет стаи", faction = "pack"},
    ld = {name = "Лесной дозор", faction = "pack"},
    pa = {name = "Промысловая артель", faction = "pack"},
    sh = {name = "Служба ходоков", faction = "pack"},
    camp = {name = "Поселение стаи", faction = "pack"},
}

function roster.GetJob(id)
    for _, job in ipairs(ix.class.list) do
        if job.department and job.uniqueID == id then return job end
    end
end

ix.command.Add("StaffPanel", {
    description = "Открыть назначения активных персонажей.",
    adminOnly = true,
    OnRun = function(self, client)
        if IsValid(client) and client:IsAdmin() then roster.Open(client) end
    end
})

ix.util.Include("sv_roster.lua")
ix.util.Include("cl_roster.lua")
