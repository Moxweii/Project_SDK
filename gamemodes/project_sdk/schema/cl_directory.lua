-- Reuse the Helix TAB menu so inventory, the personal file and other tabs remain accessible.
hook.Add("CreateMenuButtons", "ixScoreboard", function(tabs)
    tabs.scoreboard = {
        bDefault = true,
        Create = function(_, container)
            local title = container:Add("DLabel")
            title:Dock(TOP)
            title:SetTall(46)
            title:SetFont("ixMediumFont")
            local search = container:Add("DTextEntry")
            search:Dock(TOP)
            search:SetTall(30)
            search:SetPlaceholderText("Поиск по имени, подразделению или должности")
            local list = container:Add("DListView")
            list:Dock(FILL)
            list:AddColumn("Персонаж")
            list:AddColumn("Подразделение")
            list:AddColumn("Должность")
            list:AddColumn("Пинг"):SetFixedWidth(55)
            local nextRequest = 0
            local rows = {}
            local viewer, faction
            local function render()
                list:Clear()
                local needle = search:GetValue():utf8lower()
                for _, row in ipairs(rows) do
                    if table.concat(row, " "):utf8lower():find(needle, 1, true) then list:AddLine(unpack(row)) end
                end
            end
            search:SetUpdateOnType(true)
            search.OnValueChange = render
            container.Think = function()
                local char = LocalPlayer():GetCharacter()
                local id, group = char and char:GetID(), char and char:GetFaction()
                if id ~= viewer or group ~= faction then
                    rows = {}
                    render()
                    viewer, faction, nextRequest = id, group, 0
                end
                if not char or RealTime() < nextRequest or not container:IsVisible() then return end
                nextRequest = RealTime() + 1.5
                net.Start("sdkDirectoryRequest")
                net.SendToServer()
            end
            Schema.sdkDirectory = function(id, group, total, members)
                if not IsValid(list) then return end
                local char = LocalPlayer():GetCharacter()
                if not char or char:GetID() ~= id or char:GetFaction() ~= group then return end
                title:SetText(GetHostName() .. "   ·   " .. total .. "/" .. game.MaxPlayers())
                rows = members
                render()
            end
        end
    }
end)

net.Receive("sdkDirectory", function()
    local id, group = net.ReadUInt(32), net.ReadUInt(16)
    local total, count = net.ReadUInt(16), net.ReadUInt(16)
    local rows = {}
    for i = 1, count do rows[i] = {net.ReadString(), net.ReadString(), net.ReadString(), tostring(net.ReadUInt(16))} end
    if Schema.sdkDirectory then Schema.sdkDirectory(id, group, total, rows) end
end)
