local activeGate
local rules = {
    "Используй сведения, которые персонаж получил в игре. Discord, трансляции, TAB и история другого персонажа не дают игровых знаний.",
    "При первой встрече спроси имя. Через F2 можно представиться лично, шёпотом или громко. Знакомство действует в одну сторону.",
    "Обычные речь и голос слышны рядом. /f и фракционный голос доступны своей фракции. /VoiceFaction переключает голос. /b — местный OOC, // — общий OOC.",
    "В /me опиши своё действие, в /do — наблюдаемую деталь. /todo реплика*действие сочетает слова с жестом. В спорной ситуации согласуйте одну попытку /try и учитывайте её результат.",
    "Оставляй другому игроку возможность ответить. Не определяй чужие мысли, чувства и поступки. При техническом сбое согласуйте продолжение в /b.",
    "Новый персонаж — житель. Укажи имя, фамилию и видимую внешность. Происхождение не определяет должность. Подразделение, профессию и звание выдаёт администрация отдельно.",
    "О судьбе Москвы нет подтверждённых сведений. Отличай слухи от того, чему персонаж был свидетелем. Споры игроков и решения персонажей разбирай отдельно."
}
local function send(action, token, answers)
    net.Start("sdkAdmissionAction")
    net.WriteUInt(action, 2)
    if answers then
        net.WriteUInt(token, 24)
        for i = 1, 10 do net.WriteUInt(answers[i], 2) end
    end
    net.SendToServer()
end

function Schema:OpenAdmission(menu, done)
    local gate = vgui.Create("EditablePanel", menu)
    gate:Dock(FILL)
    gate:SetZPos(32000)
    gate:MoveToFront()
    gate:SetMouseInputEnabled(true)
    gate:SetKeyboardInputEnabled(true)
    gate:RequestFocus()
    activeGate = gate
    local bg = Material("project_sdk/menu/factory.jpg", "smooth")
    gate.Paint = function(_, w, h)
        surface.SetDrawColor(155, 155, 155)
        surface.SetMaterial(bg)
        surface.DrawTexturedRect(0, 0, w, h)
        surface.SetDrawColor(9, 15, 21, 208)
        surface.DrawRect(0, 0, w, h)
    end
    local sheet = gate:Add("DPanel")
    sheet:DockPadding(20, 16, 20, 16)
    sheet:SetBackgroundColor(Color(19, 26, 32, 250))
    gate.PerformLayout = function(_, w, h)
        sheet:SetSize(math.min(760, w - 32), math.min(560, h - 88))
        sheet:Center()
    end
    local footer = gate:Add("DPanel")
    footer:Dock(BOTTOM)
    footer:DockPadding(12, 2, 0, 0)
    footer:SetTall(40)
    footer.Paint = nil
    local body = sheet:Add("DScrollPanel")
    body:Dock(FILL)
    local state, page, position, answers, untilTime, pending = {}, "loading", 1, {}, 0, 0
    local render
    local function button(parent, title, fn, side)
        local b = parent:Add("DButton")
        b:Dock(side or TOP)
        b:SetText(title)
        b:SetFont("DermaDefaultBold")
        b:SetTall(38)
        b:DockMargin(0, 1, 6, 5)
        b.DoClick = fn
        return b
    end
    local function line(value, font)
        local label = body:Add("DLabel")
        label:Dock(TOP)
        label:DockMargin(0, 4, 6, 9)
        label:SetFont(font or "DermaDefaultBold")
        label:SetTextColor(color_white)
        label:SetWrap(true)
        label:SetAutoStretchVertical(true)
        label:SetText(value)
    end
    local function request(action)
        if pending > RealTime() then return end
        pending = RealTime() + 2
        send(action, state.token, action == 2 and answers or nil)
    end
    render = function()
        body:Clear()
        body:GetVBar():SetScroll(0)
        footer:Clear()
        local function toggleRules()
            if page == "rules" then page = state.questions and "quiz" or "welcome" else page = "rules" end
            render()
        end
        button(footer, page == "rules" and "Назад" or "Правила", toggleRules, LEFT):SetWide(84)
        for _, title in ipairs({"Сайт правил · WIP", "Discord · WIP"}) do
            local link = button(footer, title, function() end, LEFT)
            link:SetWide(106)
            link:SetEnabled(false)
        end
        if page == "rules" then
            line("Правила игры", "DermaLarge")
            for _, rule in ipairs(rules) do line(rule) end
        elseif page == "loading" then
            line("Проверяем допуск…", "DermaLarge")
        elseif page == "quiz" then
            local q = state.questions[position]
            line("Вопрос " .. position .. " из 10", "DermaLarge")
            line(q.text, "DermaDefaultBold")
            for i, option in ipairs(q.options) do
                local choice = button(body, "", function() answers[position] = i render() end)
                local label = choice:Add("DLabel")
                label:Dock(FILL)
                label:DockMargin(12, 2, 6, 2)
                label:SetMouseInputEnabled(false)
                label:SetWrap(true)
                label:SetTextColor(color_black)
                label:SetText((answers[position] == i and "●  " or "○  ") .. option)
                choice:SetTall(48)
            end
            if position > 1 then button(body, "Предыдущий вопрос", function() position = position - 1 render() end) end
            button(body, position == 10 and "Завершить тест" or "Следующий вопрос", function()
                if position == 10 then request(2) else position = position + 1 render() end
            end):SetEnabled(answers[position] ~= nil)
        else
            line("Нижнелесогравийск · 2014", "DermaLarge")
            line("После Войны разрыва связи город на Алтае живёт по советскому распорядку. Люди и Хвостатые учатся, работают и встречаются в одних дворах. Ты начинаешь здесь жителем.")
            if state.score then line("Прошлая попытка: " .. state.score .. " из 10. Нужно минимум 8.") end
            line("Прочитай правила перед началом. Начав тест, ты подтверждаешь согласие с ними. В тесте 10 вопросов. После неудачной попытки повтор доступен через 15 минут.")
            local start = button(body, "Начать тест", function() request(1) end)
            start.Think = function(b)
                local remaining = math.max(0, math.ceil(untilTime - RealTime()))
                b:SetEnabled(remaining == 0 and pending <= RealTime())
                b:SetText(remaining > 0 and string.format("Повтор через %02d:%02d", math.floor(remaining / 60), remaining % 60) or "Начать тест")
            end
        end
    end
    gate.receive = function(reply)
        if reply.passed then
            gate:Remove()
            if reply.completed then chat.AddText(Color(160, 210, 164), "Тест пройден: " .. reply.score .. " из 10.") end
            done(reply.completed)
            return
        end
        if reply.token ~= state.token then position, answers = 1, {} end
        pending, state = 0, reply
        untilTime = RealTime() + (reply.wait or 0)
        page = reply.questions and "quiz" or "welcome"
        render()
    end
    gate.Think = function()
        if not state.wait and pending <= RealTime() then request(0) end
    end
    render()
    request(0)
end

function Schema:AddAdmissionLinks(menu)
    local holder = vgui.Create("DPanel", menu)
    holder.Paint = nil
    holder:SetSize(245, 24)
    holder:SetZPos(31000)
    holder.Think = function(self)
        local onMain = menu.mainPanel:IsMouseInputEnabled()
        local bottom = onMain and math.max(38, math.Round(64 * math.min(menu:GetWide() / 1440, menu:GetTall() / 900))) or 0
        self:SetPos(12, menu:GetTall() - bottom - 26)
    end
    for _, title in ipairs({"Правила · WIP", "Discord · WIP"}) do
        local label = holder:Add("DLabel")
        label:Dock(LEFT)
        label:SetWide(108)
        label:SetText(title)
    end
end

net.Receive("sdkAdmission", function()
    local reply = net.ReadTable()
    if IsValid(activeGate) then activeGate.receive(reply) end
end)
