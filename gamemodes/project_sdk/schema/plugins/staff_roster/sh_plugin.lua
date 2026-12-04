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

ix.util.Include("sh_catalog.lua")

-- Руководители назначают подчинённых своего подразделения. ГИК подтверждает
-- руководство городских ведомств, КВД назначает сотрудников подчинённых служб.
local authority = {
    gik_chair = {"gik","kvd","kpgb","schop","ms","bsms","nkt","nkz","ors","gph"},
    kvd_commissar = {"kvd","kpgb","schop","ms","bsms"},
    kpgb_chair = {"kpgb"}, schop_chief = {"schop"}, ms_chief = {"ms"}, bsms_chief = {"bsms"},
    nkt_commissar = {"nkt"}, nkz_commissar = {"nkz"}, ors_chief = {"ors"}, gph_chief = {"gph"},
    vdk_chair = {"vdk","bg","ogb","osp"}, bg_commander = {"bg"}, ogb_chief = {"ogb"}, osp_chief = {"osp"},
    council_chief = {"council","ld","pa","sh","camp"}, ld_chief = {"ld"}, pa_foreman = {"pa"}, sh_senior = {"sh"}
}
roster.authority = {}
for job, departments in pairs(authority) do
    local allowed = {}
    for _, department in ipairs(departments) do allowed[department] = true end
    roster.authority[job] = allowed
end

function roster.GetAssignment(character)
    local data = character:GetData(roster.dataKey, {})
    if not istable(data) then return {} end
    local class = ix.class.Get(character:GetClass())
    local sameFaction = class and class.faction == character:GetFaction()
    if sameFaction and class.department and (not data.job or class.uniqueID == data.job) then
        return data, class
    end
    return data
end

function roster.CanManage(client)
    if not IsValid(client) then return false end
    if client:IsAdmin() then return true end
    local character = client:GetCharacter()
    if not character then return false end
    local _, class = roster.GetAssignment(character)
    return class and roster.authority[class.uniqueID] ~= nil
end

function roster.CanAssign(client, character, department, job)
    if client:IsAdmin() then return true end
    local actor = client:GetCharacter()
    if not actor or actor == character or not department or not job then return false end
    local _, class = roster.GetAssignment(actor)
    local allowed = class and roster.authority[class.uniqueID]
    if not allowed or not allowed[department] or job.uniqueID == class.uniqueID then return false end
    local _, current = roster.GetAssignment(character)
    -- Служебное руководство и перевод чужого сотрудника остаются за назначившим ведомством.
    if current and (not allowed[current.department] or current.uniqueID == class.uniqueID) then return false end
    local faction = character:GetFaction()
    if not current and faction ~= ix.faction.GetIndex("resident")
        and faction ~= ix.faction.GetIndex(roster.departments[department].faction) then return false end
    if roster.authority[job.uniqueID] then
        return class.uniqueID == "gik_chair" and department ~= "gik" and department ~= "schop"
    end
    return true
end

function roster.GetJob(id)
    for _, job in ipairs(ix.class.list) do
        if job.department and job.uniqueID == id then return job end
    end
end

ix.command.Add("StaffPanel", {
    description = "Открыть назначения активных персонажей.",
    OnRun = function(self, client)
        if roster.CanManage(client) then roster.Open(client) else return "Нет полномочий для назначения." end
    end
})

ix.util.Include("sv_roster.lua")
ix.util.Include("cl_roster.lua")
