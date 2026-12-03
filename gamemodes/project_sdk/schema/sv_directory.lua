util.AddNetworkString("sdkDirectoryRequest")
util.AddNetworkString("sdkDirectory")
net.Receive("sdkDirectoryRequest", function(_, client)
    local viewer = client:GetCharacter()
    if not viewer or (client.sdkDirectoryTime or 0) > CurTime() then return end
    client.sdkDirectoryTime = CurTime() + 1
    local group = viewer:GetFaction()
    local members = {}
    for _, other in player.Iterator() do
        local char = other:GetCharacter()
        if char and char:GetFaction() == group then
            local data = char:GetData(ix.staffRoster.dataKey, {})
            local dept = ix.staffRoster.departments[data.department]
            local job = ix.class.Get(char:GetClass())
            local known = viewer == char or (viewer.DoesRecognize and viewer:DoesRecognize(char:GetID()))
            members[#members + 1] = {known and char:GetName() or "Незнакомец",
                dept and dept.name or "—", job and job.name or "Без должности", other:Ping()}
        end
    end
    table.sort(members, function(a, b)
        if a[2] == b[2] then return a[1] < b[1] end
        return a[2] < b[2]
    end)
    net.Start("sdkDirectory")
    net.WriteUInt(viewer:GetID(), 32)
    net.WriteUInt(group, 16)
    net.WriteUInt(player.GetCount(), 16)
    net.WriteUInt(#members, 16)
    for _, row in ipairs(members) do
        net.WriteString(row[1])
        net.WriteString(row[2])
        net.WriteString(row[3])
        net.WriteUInt(math.Clamp(row[4], 0, 65535), 16)
    end
    net.Send(client)
end)
