ix.config.SetDefault("allowVoice", true)
ix.config.SetDefault("scoreboardRecognition", true)

local function sameFaction(a, b)
    return a ~= nil and b ~= nil and a:GetFaction() == b:GetFaction()
end

if CLIENT then
    local ooc = {ooc = true, looc = true, sdkb = true}
    local function resetChat()
        local chatbox = ix.plugin.Get("chatbox")
        if chatbox and IsValid(chatbox.panel) then chatbox:CreateChat() end
    end
    function Schema:CharacterLoaded()
        resetChat()
    end
    function Schema:CharacterVarChanged(character, key)
        if key == "faction" and character == LocalPlayer():GetCharacter() then resetChat() end
    end

    function Schema:PlayerStartVoice(speaker)
        local panel = vgui.GetControlTable("VoiceNotify")
        if not panel or panel.sdkRecognition then return end
        panel.sdkRecognition = true
        local setText = panel.SetText
        function panel:SetText(text)
            if IsValid(self.ply) then text = hook.Run("GetCharacterName", self.ply) or text end
            setText(self, text)
        end
    end
    function Schema:SetupDefaultChatTabs(panel, saved)
        if saved and saved.OOC then
            saved["Вне роли"] = saved["Вне роли"] or saved.OOC
            saved.OOC = nil
        end
        if saved and not table.IsEmpty(saved) and not (table.Count(saved) == 1 and saved[L("chat")] and table.IsEmpty(saved[L("chat")])) then return end
        local rp, outside, faction = {}, {}, {}
        for id in pairs(ix.chat.classes) do
            rp[id] = ooc[id] or id == "sdkfaction"
            outside[id] = not ooc[id]
            faction[id] = id ~= "sdkfaction"
        end
        panel:AddTab("РП", rp)
        panel:AddTab("Вне роли", outside)
        panel:AddTab("Фракция", faction)
        panel:SetActiveTab("РП")
        return true
    end

    function Schema:FormatChatTabInput(tab, text)
        if text:Trim():match("^[/%.%[]") then return end
        if tab == "Фракция" then return "/f " .. text end
        if tab == "Вне роли" or tab == "OOC" then return "// " .. text end
        if tab == "РП" then
            local mode = LocalPlayer():GetLocalVar("scavVoice", 2)
            if mode == 1 then return "/w " .. text end
            if mode == 3 then return "/y " .. text end
        end
    end
end

function Schema:InitializedChatClasses()
    local range = ix.config.Get("chatRange", 280)
    local function author(speaker, channel)
        return hook.Run("GetCharacterName", speaker, channel) or speaker:Name()
    end
    if CLIENT then
        CHAT_RECOGNIZED = CHAT_RECOGNIZED or {}
        for _, id in ipairs({"sdktry", "sdktodo", "sdkfaction", "roll"}) do CHAT_RECOGNIZED[id] = true end
    end
    ix.chat.Register("sdkdo", {
        prefix = "/do", CanHear = range * 2,
        OnChatAdd = function(_, _, text) chat.AddText(Color(185, 204, 222), "[Обстановка] " .. text) end
    })
    ix.chat.Register("sdktry", {
        prefix = "/try", CanHear = range * 2,
        OnChatAdd = function(_, speaker, text, _, data)
            chat.AddText(Color(212, 185, 147), author(speaker, "sdktry") .. " " .. text,
                data.success and Color(133, 213, 154) or Color(235, 151, 146),
                data.success and " [удачно]" or " [неудачно]")
        end
    })
    ix.chat.Register("sdktodo", {
        prefix = "/todo", CanHear = range,
        CanSay = function(_, client, text)
            if not client:Alive() then return false end
            if not text:match("^%s*[^*]*%S%s*%*%s*%S[^*]*$") or select(2, text:gsub("%*", "")) ~= 1 then
                client:Notify("Формат: /todo реплика*действие")
                return false
            end
        end,
        OnChatAdd = function(_, speaker, text)
            local words, action = text:match("^([^*]+)%*(.+)$")
            if words then chat.AddText(color_white, author(speaker, "sdktodo") .. ": «" .. words:Trim() .. "» — " .. action:Trim()) end
        end
    })
    ix.chat.Register("sdkfaction", {
        prefix = "/f", description = "Связь со своей фракцией",
        CanHear = function(_, speaker, listener) return sameFaction(speaker:GetCharacter(), listener:GetCharacter()) end,
        OnChatAdd = function(_, speaker, text)
            chat.AddText(Color(170, 200, 223), "[Фракция] " .. author(speaker, "sdkfaction") .. ": ", color_white, text)
        end
    })
    -- Keep Helix's OOC cooldowns and configured proximity.
    local looc = ix.chat.classes.looc
    local function ooc(label)
        return function(_, speaker, text)
            if IsValid(speaker) then chat.AddText(Color(191, 190, 193), label .. " " .. speaker:SteamName() .. ": ", color_white, text) end
        end
    end
    looc.OnChatAdd = ooc("[LOOC]")
    ix.chat.Register("sdkb", {prefix = "/b", CanSay = looc.CanSay, CanHear = range, OnChatAdd = looc.OnChatAdd})
    ix.chat.classes.ooc.OnChatAdd = ooc("[Вне роли]")
    if ix.chat.classes.roll then
        ix.chat.classes.roll.OnChatAdd = function(self, speaker, text, _, data)
            chat.AddText(self.color, "** " .. author(speaker, "roll") .. " выбрасывает " .. text .. " из " .. (data.max or 100))
        end
    end
end

if SERVER then
    function Schema:PlayerMessageSend(speaker, channel, text, anonymous, receivers, raw, data)
        if channel == "sdktry" then data.success = math.random(2) == 1 end
        if channel == "me" then
            text = text:gsub("%.+$", "")
            return text:utf8sub(1, 1):utf8lower() .. text:utf8sub(2)
        elseif channel == "sdkdo" then
            text = text:gsub("[.!?]+$", "")
            return text:utf8sub(1, 1):utf8upper() .. text:utf8sub(2) .. "."
        end
    end

end

ix.command.Add("VoiceFaction", {
        description = "Переключить голос между локальным и фракционным каналами.",
        OnRun = function(_, client)
            local character = client:GetCharacter()
            if not character then return end
            local group = character:GetFaction()
            local radio = client.sdkRadio
            if radio and radio.id == character:GetID() and radio.group == group then
                client.sdkRadio = nil
                return "Голос: рядом."
            end
            client.sdkRadio = {id = character:GetID(), group = group}
            return "Голос: фракция."
        end
    })
if SERVER then
    function Schema:PlayerCanHearPlayersVoice(listener, speaker)
        local a, b = speaker:GetCharacter(), listener:GetCharacter()
        if not a or not b or not speaker:Alive() or not ix.config.Get("allowVoice") then return false end
        local radio = speaker.sdkRadio
        if radio and radio.id == a:GetID() and radio.group == a:GetFaction() then return sameFaction(a, b), false end
        local mode = speaker:GetLocalVar("scavVoice", 2)
        local factor = mode == 1 and 0.4 or mode == 3 and 1.65 or 1
        return speaker:EyePos():DistToSqr(listener:EyePos()) <= (ix.config.Get("voiceDistance", 600) * factor)^2, true
    end
end

ix.command.Add("ScavVoice", {
    description = "Установить громкость местной речи от 1 до 3.",
    arguments = ix.type.number,
    OnRun = function(_, client, mode)
        if not client:GetCharacter() or not ix.config.Get("allowVoice", true) or mode % 1 ~= 0 or mode < 1 or mode > 3 then return end
        if client:GetLocalVar("scavVoice", 2) ~= mode then client:SetLocalVar("scavVoice", mode) end
    end
})
