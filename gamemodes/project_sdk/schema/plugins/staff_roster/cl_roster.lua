local roster = ix.staffRoster

function PLUGIN:CreateCharacterInfo(panel)
    panel.sdkStaffRows = {}
    for _, label in ipairs({"Подразделение", "Должность", "Звание / квалификация"}) do
        local row = panel:Add("ixListRow")
        row:SetList(panel.list)
        row:Dock(TOP)
        row:SetLabelText(label)
        panel.sdkStaffRows[#panel.sdkStaffRows + 1] = row
    end
end

function PLUGIN:CanCreateCharacterInfo(suppress)
    -- Our job row also represents an enrolled character without a profession.
    suppress.class = true
end

function PLUGIN:UpdateCharacterInfo(panel, character)
    if not IsValid(panel) or not panel.sdkStaffRows then return end
    local data = character:GetData(roster.dataKey, {})
    local department = roster.departments[data.department]
    local job = ix.class.Get(character:GetClass())
    local values = {department and department.name or "Нет", job and job.name or "Не назначена",
        data.rank or "Не присвоено"}
    for i, row in ipairs(panel.sdkStaffRows) do
        row:SetText(values[i])
        row:SizeToContents()
    end
end

local editor
local function field(frame, label, kind)
    local caption = frame:Add("DLabel")
    caption:Dock(TOP)
    caption:SetText(label)
    local input = frame:Add(kind)
    input:Dock(TOP)
    input:SetTall(28)
    input:DockMargin(0, 0, 0, 6)
    return input
end

net.Receive("sdkStaffOpen", function()
    if IsValid(editor) then editor:Remove() end
    local frame = vgui.Create("DFrame")
    editor = frame
    frame:SetTitle("Служебные назначения")
    frame:SetSize(math.min(540, ScrW()), 365)
    frame:Center()
    frame:MakePopup()
    frame:DockPadding(12, 32, 12, 10)
    local target = field(frame, "Активный персонаж", "DComboBox")
    for _, client in ipairs(player.GetAll()) do
        local char = client:GetCharacter()
        if char then target:AddChoice(char:GetName() .. "  (#" .. char:GetID() .. ")", char:GetID()) end
    end
    local department = field(frame, "Подразделение", "DComboBox")
    local jobs = field(frame, "Профессия", "DComboBox")
    local rank = field(frame, "Звание или квалификация", "DTextEntry")
    rank:SetPlaceholderText("Например: механик 4-го разряда")
    local apply = frame:Add("DButton")
    apply:Dock(BOTTOM)
    apply:SetText("Сохранить назначение")
    apply:SetEnabled(false)

    local function populateJobs(dept, selected)
        jobs:Clear()
        frame.job = selected or ""
        local choice = jobs:AddChoice("Без профессии", "")
        for _, job in ipairs(ix.class.list) do
            if job.department == dept then
                local id = jobs:AddChoice(job.name, job.uniqueID)
                if job.uniqueID == selected then choice = id end
            end
        end
        jobs:ChooseOptionID(choice)
        jobs:SetEnabled(dept ~= "")
        rank:SetEnabled(dept ~= "")
    end
    department.OnSelect = function(_, _, _, dept)
        frame.department = dept
        rank:SetText("")
        populateJobs(dept, "")
    end
    jobs.OnSelect = function(_, _, _, id) frame.job = id end
    target.OnSelect = function(_, _, _, id)
        frame.target = id
        frame.version = nil
        apply:SetEnabled(false)
        net.Start("sdkStaffInspect")
        net.WriteUInt(id, 32)
        net.SendToServer()
    end
    function frame:LoadRecord(version, dept, job, title)
        department:Clear()
        local choice = department:AddChoice("Снять назначение · Жители", "")
        for id, entry in SortedPairs(roster.departments) do
            local name = ix.faction.Get(entry.faction).name .. " / " .. entry.name
            local option = department:AddChoice(name, id)
            if id == dept then choice = option end
        end
        department:ChooseOptionID(choice)
        populateJobs(dept, job)
        rank:SetText(title)
        self.version = version
        apply:SetEnabled(true)
    end
    apply.DoClick = function()
        if not frame.version or not frame.target then return end
        net.Start("sdkStaffApply")
        net.WriteUInt(frame.target, 32)
        net.WriteUInt(frame.version, 32)
        net.WriteString(frame.department or "")
        net.WriteString(frame.job or "")
        net.WriteString(rank:GetValue())
        net.SendToServer()
    end
end)

net.Receive("sdkStaffRecord", function()
    local id = net.ReadUInt(32)
    if not IsValid(editor) or editor.target ~= id then return end
    local version = net.ReadUInt(32)
    local dept = net.ReadString()
    local job = net.ReadString()
    local rank = net.ReadString()
    editor:LoadRecord(version, dept, job, rank)
end)
