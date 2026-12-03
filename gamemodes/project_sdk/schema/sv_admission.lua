local bank = include("sv_admission_questions.lua")
local key = "project_sdk_admission_v1"
util.AddNetworkString("sdkAdmission")
util.AddNetworkString("sdkAdmissionAction")

local function record(client)
    if not client.sdkAdmissionRecord then
        client.sdkAdmissionRecord = util.JSONToTable(client:GetPData(key, "{}")) or {}
    end
    return client.sdkAdmissionRecord
end

local function save(client, state)
    if not client:SetPData(key, util.TableToJSON(state)) then
        client:Notify("Не удалось сохранить допуск. Повторите попытку.")
        return false
    end
    client.sdkAdmissionRecord = state
    return true
end

function Schema:CheckAdmission(client)
    if not record(client).passed then return false, "Сначала пройдите вводный тест." end
end

function Schema:CanPlayerUseCharacter(client)
    return self:CheckAdmission(client)
end

local function shuffled(size)
    local ids = {}
    for i = 1, size do ids[i] = i end
    for i = size, 2, -1 do
        local j = math.random(i)
        ids[i], ids[j] = ids[j], ids[i]
    end
    return ids
end

local function newAttempt()
    local pool, questions = shuffled(#bank), {}
    for i = 1, 10 do
        questions[i] = {id = pool[i], order = shuffled(3)}
    end
    return {questions = questions, token = math.random(1, 16777215)}
end

local function respond(client, state, completed)
    local reply = {passed = state.passed, completed = completed, score = state.score,
        wait = math.max(0, (state.retryAt or 0) - os.time())}
    if state.questions then
        reply.token = state.token
        reply.questions = {}
        for i, q in ipairs(state.questions) do
            local card = bank[q.id]
            local options = {}
            for j, index in ipairs(q.order) do options[j] = card[index + 1] end
            reply.questions[i] = {text = card[1], options = options}
        end
    end
    net.Start("sdkAdmission")
    net.WriteTable(reply)
    net.Send(client)
end

net.Receive("sdkAdmissionAction", function(_, client)
    local action = net.ReadUInt(2)
    local state = record(client)
    client.sdkAdmissionNext = client.sdkAdmissionNext or {}
    if (client.sdkAdmissionNext[action] or 0) > RealTime() then return end
    client.sdkAdmissionNext[action] = RealTime() + 0.15
    if not state.passed and (state.retryAt or 0) <= os.time() then
        if action == 1 and not state.questions then
            local attempt = newAttempt()
            if save(client, attempt) then state = attempt end
        elseif action == 2 and state.questions and state.token == net.ReadUInt(24) then
            local score = 0
            for _, q in ipairs(state.questions) do
                local choice = net.ReadUInt(2)
                if not q.order[choice] then return respond(client, state) end
                if q.order[choice] == 1 then score = score + 1 end
            end
            local result = {score = score, passed = score >= 8}
            if not result.passed then result.retryAt = os.time() + 900 end
            if save(client, result) then return respond(client, result, true) end
        end
    end
    respond(client, state)
end)
