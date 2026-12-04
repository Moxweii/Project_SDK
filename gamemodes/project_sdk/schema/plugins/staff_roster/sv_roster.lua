local roster = ix.staffRoster
local key = roster.dataKey
ix.log.AddType("wagtailAppointment", function(actor, id, label)
    return string.format("%s / назначение #%d / %s", actor:Name(), id, label)
end)
for _, name in ipairs({"sdkStaffOpen", "sdkStaffInspect", "sdkStaffRecord", "sdkStaffApply"}) do
    util.AddNetworkString(name)
end

local function activeCharacter(id)
    local character = ix.char.loaded[id]
    if not character then return end
    local owner = character:GetPlayer()
    if IsValid(owner) and owner:GetCharacter() == character then return character end
end

local function sendRecord(admin, character)
    local data = character:GetData(key, {})
    net.Start("sdkStaffRecord")
    net.WriteUInt(character:GetID(), 32)
    net.WriteUInt(data.version or 0, 32)
    net.WriteString(data.department or "")
    net.WriteString(data.job or "")
    net.WriteString(data.rank or "")
    net.Send(admin)
end

function roster.Open(admin)
    net.Start("sdkStaffOpen")
    net.Send(admin)
end

net.Receive("sdkStaffInspect", function(_, admin)
    if not roster.CanManage(admin) then return end
    local character = activeCharacter(net.ReadUInt(32))
    if not character then return admin:Notify("Персонаж вышел или сменился.") end
    if not admin:IsAdmin() then
        local _, class = roster.GetAssignment(admin:GetCharacter())
        local data = character:GetData(key, {})
        if character == admin:GetCharacter() or (data.department and not roster.authority[class.uniqueID][data.department]) then return end
    end
    sendRecord(admin, character)
end)

local function saveRecord(character, department, job, rank)
    local previous = character:GetData(key, {})
    local data = {
        version = (previous.version or 0) + 1,
        department = department, job = job, rank = rank
    }
    character:SetData(key, data)
    character:Save()
end

-- Respect native Helix admin transfers and CharSetClass as well as this panel.
local applying = {}
function PLUGIN:CharacterVarChanged(character, field, old, value)
    if applying[character] then return end
    local data = character:GetData(key, {})
    if field == "faction" then
        local _, current = roster.GetAssignment(character)
        if old == value and current then return end
        local faction = ix.faction.Get(value)
        local job = faction and faction.entryJob and roster.GetJob(faction.entryJob)
        if job and job.faction ~= value then job = nil end
        if old == value and not job then return end
        local oldClass = character:GetClass()
        if old ~= value then
            character:SetData("city78RegistryGrade", nil, true)
            character:SetData("city78RegistryApprovals", nil, true)
        end
        applying[character] = true
        if oldClass or job then character:SetClass(job and job.index or nil) end
        applying[character] = nil
        saveRecord(character, job and job.department, job and job.uniqueID)
        if job and oldClass ~= job.index then
            hook.Run("PlayerJoinedClass", character:GetPlayer(), job.index, oldClass)
            character:GetPlayer():Notify("Начальная должность: " .. job.name)
        end
    elseif field == "class" then
        local job = ix.class.list[value]
        if job and job.department and job.faction == character:GetFaction() then
            if data.job ~= job.uniqueID or data.department ~= job.department then
                saveRecord(character, job.department, job.uniqueID,
                    data.department == job.department and data.rank or nil)
            end
        elseif data.job then
            saveRecord(character, data.department, nil, data.rank)
        end
    end
end

function PLUGIN:PlayerLoadedCharacter(client, character)
    local data = character:GetData(key, {})
    local job = roster.GetJob(data.job)
    if job and job.department == data.department and job.faction == character:GetFaction() then
        character:SetClass(job.index)
    end
end

net.Receive("sdkStaffApply", function(_, admin)
    if not roster.CanManage(admin) then return end
    local character = activeCharacter(net.ReadUInt(32))
    if not character then return admin:Notify("Персонаж вышел или сменился.") end
    local version = net.ReadUInt(32)
    local departmentID = net.ReadString()
    local jobID = net.ReadString()
    local rank = string.Trim(net.ReadString())
    local previous = character:GetData(key, {})
    if not admin:IsAdmin() and (rank:utf8lower() == "оснкш" or (previous.rank or ""):utf8lower() == "оснкш") then
        return admin:Notify("Звание ОСНКШ меняет администратор.")
    end
    if (previous.version or 0) ~= version then
        sendRecord(admin, character)
        return admin:Notify("Назначение уже изменилось. Проверьте обновлённую карточку.")
    end

    local department = roster.departments[departmentID]
    local job = roster.GetJob(jobID)
    if departmentID ~= "" and not department then return end
    if jobID ~= "" and (not job or job.department ~= departmentID) then return end
    if not department and (job or rank ~= "") then return end
    if #rank > 120 or rank:find("%c") then return admin:Notify("Недопустимое звание.") end
    local faction = ix.faction.Get(department and department.faction or "resident")
    if not faction or (job and job.faction ~= faction.index) then return end
    if not roster.CanAssign(admin, character, departmentID ~= "" and departmentID, job) then
        return admin:Notify("Вы не можете выдать это назначение.")
    end

    local oldClass = character:GetClass()
    local newClass = job and job.index
    applying[character] = true
    if character:GetFaction() ~= faction.index then
        character:SetData("city78RegistryGrade", nil, true)
        character:SetData("city78RegistryApprovals", nil, true)
        character:SetFaction(faction.index)
    end
    if oldClass ~= newClass then character:SetClass(newClass) end
    applying[character] = nil
    saveRecord(character, department and departmentID, job and jobID, rank ~= "" and rank or nil)
    if newClass and newClass ~= oldClass then
        hook.Run("PlayerJoinedClass", character:GetPlayer(), newClass, oldClass)
    end
    local summary = department and department.name or "Жители"
    if job then summary = summary .. " · " .. job.name end
    if rank ~= "" then summary = summary .. " · " .. rank end
    character:GetPlayer():Notify("Ваше назначение: " .. summary)
    admin:Notify(character:GetName() .. " — " .. summary)
    ix.log.Add(admin, "wagtailAppointment", character:GetID(), summary)
    sendRecord(admin, character)
end)
