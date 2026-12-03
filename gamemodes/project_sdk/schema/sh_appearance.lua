-- Character creation uses model paths as stable identities across client/server mounts.
local packs = {
    ["3846127058"] = "tailed", ["3644298612"] = "tailed",
    ["2924927318"] = "human", ["2925579200"] = "human", ["2574913778"] = "human"
}
if SERVER then
    for id in pairs(packs) do resource.AddWorkshop(id) end
end

local cache
local faces = {male_07 = true, male_09 = true, female_01 = true}
local civilianModels = {}
for _, face in ipairs({"male_07", "male_09", "female_01"}) do
    civilianModels[#civilianModels + 1] = "models/humans/group01/" .. face .. ".mdl"
end
civilianModels[#civilianModels + 1] = "models/humans/group02/female_01.mdl"
-- The stock faction step renders a random preview before the model picker opens.
function Schema:InitializedPlugins()
    for _, faction in pairs(ix.faction.teams) do
        faction.models = civilianModels
    end
end
local function selectedFace(path)
    local basename = path:lower():match("([^/]+)%.mdl$") or ""
    local face = basename:match("(female_%d+)") or basename:match("(male_%d+)")
    return faces[face]
end
local function catalogue()
    if cache then return cache end
    cache = {human = {}, tailed = {}}
    -- Built-in civilians keep registration available on a vanilla installation.
    for i, path in ipairs(civilianModels) do
        if file.Exists(path, "GAME") then cache.human[path] = "Городская одежда · " .. i end
    end
    for _, addon in ipairs(engine.GetAddons()) do
        local species = packs[tostring(addon.wsid)]
        if species and addon.mounted then
            for label, path in pairs(player_manager.AllValidModels()) do
                if (species == "tailed" or selectedFace(path)) and file.Exists(path, addon.title) and file.Exists(path, "GAME") then
                    cache[species][path:lower()] = label
                end
            end
        end
    end
    return cache
end
hook.Add("OnReloaded", "SDKRefreshModels", function() cache = nil end)

local function matchesSex(species, path, sex)
    if sex ~= "male" and sex ~= "female" then return false end
    if species == "tailed" then return true end
    return (path:find("female_", 1, true) ~= nil) == (sex == "female")
end

ix.char.RegisterVar("sdkSex", {
    bNoDisplay = true, bNotModifiable = true,
    OnValidate = function(_, value)
        if value ~= "male" and value ~= "female" then return false, "Выберите пол персонажа." end
    end,
    OnAdjust = function(_, _, _, value, adjusted)
        adjusted.data = adjusted.data or {}
        adjusted.data.sdkSex = value
    end
})

ix.char.RegisterVar("sdkAppearance", {
    bNoDisplay = true,
    bNotModifiable = true,
    OnValidate = function(_, value, payload)
        local models = catalogue()[payload.projectSDKSpecies]
        if not isstring(value) or not models or not models[value] or not matchesSex(payload.projectSDKSpecies, value, payload.sdkSex) then
            return false, "Выберите доступную модель персонажа."
        end
    end
})

function Schema:AdjustCreationPayload(client, payload, adjusted)
    adjusted.model = payload.sdkAppearance
end

function Schema:CanPlayerCreateCharacter(client, payload)
    if SERVER then
        local allowed, reason = self:CheckAdmission(client)
        if allowed == false then return false, reason end
    end
    if payload.faction ~= ix.faction.GetIndex("resident") then return false, "Новый персонаж начинает жителем." end
    if not isstring(payload.name) or not payload.name:Trim():match("^%S+%s+%S+$") then
        return false, "Введите имя и фамилию через пробел."
    end
    if not isstring(payload.description) or not payload.description:Trim():find("%S") then
        return false, "Заполните описание внешности."
    end
end

if CLIENT then
    -- The native numeric model field is initialized by the faction selector. Replace
    -- its widget, keeping Helix's faction validation and creation protocol intact.
    local model = ix.char.vars.model
    model.ShouldDisplay = function() return true end
    model.OnDisplay = function(_, container, payload)
        local box = container:Add("DPanel")
        box:Dock(TOP)
        box:SetTall(64)
        box.Paint = nil
        local sex = box:Add("DComboBox")
        sex:Dock(TOP)
        sex:SetTall(30)
        sex:SetValue("Выберите пол")
        sex:AddChoice("Мужской", "male")
        sex:AddChoice("Женский", "female")
        local appearance = box:Add("DComboBox")
        appearance:Dock(BOTTOM)
        appearance:SetTall(30)
        local function preview(path)
            payload:Set("sdkAppearance", path)
            local wizard = container:GetParent():GetParent()
            for _, panel in ipairs({wizard.factionModel, wizard.descriptionModel, wizard.attributesModel}) do
                if IsValid(panel) then panel:SetModel(path) end
            end
        end
        appearance.OnSelect = function(_, _, _, path) preview(path) end
        local wizard = container:GetParent():GetParent()
        wizard.sdkSetModelSpecies = function(id)
            local selected = payload.projectSDKSpecies == id and payload.sdkAppearance
            if not IsValid(appearance) then return end
            payload:Set("sdkAppearance", nil)
            appearance:Clear()
            if not payload.sdkSex then
                appearance:SetValue("Сначала выберите пол")
                return
            end
            local first, match
            for path, label in SortedPairs(catalogue()[id]) do
                if matchesSex(id, path, payload.sdkSex) then
                    local choice = appearance:AddChoice(label, path)
                    first = first or choice
                    if selected == path then match = choice end
                end
            end
            if first then
                appearance:ChooseOptionID(match or first)
            else
                appearance:SetValue("Модели вида не установлены")
                local wizard = container:GetParent():GetParent()
                if IsValid(wizard.descriptionModel) then wizard.descriptionModel:SetModel("models/error.mdl") end
            end
        end
        sex.OnSelect = function(_, _, _, value)
            payload:Set("sdkSex", value)
            if payload.projectSDKSpecies then wizard.sdkSetModelSpecies(payload.projectSDKSpecies) end
        end
        if payload.sdkSex then sex:ChooseOptionID(payload.sdkSex == "male" and 1 or 2) end
        return box
    end

    local setupName = ix.char.vars.name.OnPostSetup
    ix.char.vars.name.OnPostSetup = function(self, panel, payload)
        setupName(self, panel, payload)
        panel:SetPlaceholderText("Имя Фамилия")
    end
end
