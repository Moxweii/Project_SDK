local med = PLUGIN.medical
local game = med.extraction
local sessions, participants = {}, {}
local cooldown = setmetatable({}, {__mode = "k"})
local nextID = 0
local loaded = true
local outcomes = {"успех", "провал", "отмена", "отказ пациента", "время истекло"}

util.AddNetworkString(game.input)
util.AddNetworkString(game.output)

ix.log.AddType("scavExtraction", function(_, id, doctor, patient, place, outcome, complication)
	return string.format("Извлечение #%d · %s UTC · врач #%d · пациент #%d · %s · %s%s",
		id, os.date("!%Y-%m-%d %H:%M:%S"), doctor, patient, place, outcome,
		complication and " · игровое осложнение" or "")
end)

local function audit(session, phase, complication)
	ix.log.Add(IsValid(session.doctor) and session.doctor or nil, "scavExtraction", session.id,
		session.doctorChar:GetID(), session.patientChar:GetID(), session.place, phase, complication)
end

local function beginMessage(event, session)
	net.Start(game.output)
	net.WriteUInt(event, 3)
	net.WriteUInt(session.id, 32)
end

local function kitOwned(character, kit)
	local inventory = character:GetInventory()
	return inventory and kit and ix.item.instances[kit.id] == kit and inventory:GetItems()[kit.id] == kit
end

local function procedureValid(session)
	local doctor, patient = session.doctor, session.patient
	if not IsValid(doctor) or not IsValid(patient) or doctor:GetCharacter() ~= session.doctorChar
		or patient:GetCharacter() ~= session.patientChar or not med.CanInteract(doctor, patient, "extract")
		or med.Get(session.patientChar).conscious <= 0 or med.HasTreatment(doctor) or med.HasTreatment(patient)
		or (med.Scanning and (med.Scanning(doctor) or med.Scanning(patient)))
		or not med.CanExtractChip(doctor, session.doctorChar)
		or not kitOwned(session.doctorChar, session.kit)
		or hook.Run("CanPlayerInteractItem", doctor, "scavTreat", session.kit) == false then return false end
	local code, status = med.ReadChip(session.patientChar)
	return code == session.code and status == session.status
		and session.patientChar:GetData("scavChip") == session.record
end

local function finish(session, result, complication)
	sessions[session.id] = nil
	participants[session.doctor], participants[session.patient] = nil, nil
	for _, client in ipairs({session.doctor, session.patient}) do
		if IsValid(client) then
			beginMessage(game.result, session)
			net.WriteUInt(result, 3)
			net.WriteBool(complication == true)
			net.Send(client)
		end
	end
	audit(session, outcomes[result], complication)
end

local function fail(session, result)
	local complication = session.route ~= nil and session.complication == true
	if complication then
		local health = med.Get(session.patientChar)
		local part = health.parts.head
		part.bleed = math.max(part.bleed, 1)
		part.bandage = false
		health.pain = math.min(100, health.pain + 8)
	end
	finish(session, result, complication)
end

function med.ExtractionBusy(client)
	return participants[client] ~= nil
end

function med.CancelExtraction(client)
	local session = participants[client]
	if session then finish(session, 3) end
end

function med.ExtractionTick(now)
	for _, session in pairs(sessions) do
		if not procedureValid(session) then
			finish(session, 3)
		elseif now >= session.deadline then
			fail(session, 5)
		end
	end
end

function med.CloseExtractions()
	loaded = false
	for _, session in pairs(sessions) do finish(session, 3) end
end

local function request(doctor, patient, now)
	if now < (cooldown[doctor] or 0) then return end
	cooldown[doctor] = now + 3
	if not IsValid(patient) or not patient:IsPlayer() or doctor == patient
		or participants[doctor] or participants[patient] then return end
	local doctorChar, patientChar = doctor:GetCharacter(), patient:GetCharacter()
	if not doctorChar or not patientChar or not med.CanInteract(doctor, patient, "extract") then return end

	local code, status = med.ReadChip(patientChar)
	local model = med.chips[code]
	if not model or (model.id ~= "g1" and model.id ~= "bio") or status == med.chipStatus.removed then
		doctor:NotifyLocalized("scavExtractChipDenied")
		return
	end
	local inventory = doctorChar:GetInventory()
	local kit
	if inventory then
		for _, item in pairs(inventory:GetItems()) do
			if item.uniqueID == "scav_surgical" then kit = item break end
		end
	end
	local session = {doctor = doctor, patient = patient, doctorChar = doctorChar, patientChar = patientChar,
		kit = kit, code = code, status = status, record = patientChar:GetData("scavChip")}
	if not procedureValid(session) then doctor:NotifyLocalized("scavExtractDoctorDenied") return end

	nextID = nextID % 4294967295 + 1
	session.id, session.deadline = nextID, now + 18
	session.place = _G.game.GetMap() .. " / " .. tostring(patient:GetPos())
	sessions[nextID], participants[doctor], participants[patient] = session, session, session
	audit(session, "запрос согласия")

	beginMessage(game.invite, session)
	net.WriteString(doctorChar:GetName())
	net.Send(patient)
	beginMessage(game.waiting, session)
	net.WriteBool(false)
	net.Send(doctor)
end

local function writeIndicators(session)
	local health = med.Get(session.patientChar)
	local _, status = med.ReadChip(session.patientChar)
	local signal = med.ChipSignal(status, CurTime(), session.patientChar:GetID())
	local available = med.DisplayMode(signal, "ecg") == "numeric"
	net.WriteBool(available)
	if available then net.WriteUInt(math.Round(health.pulse), 8) end
	net.WriteUInt(med.Race(health.race).index, 1)
end

local function start(session, complication, now)
	local duration = math.Clamp(math.Round(ix.config.Get("scavExtractionTime", 25)), 10, 60)
	session.deadline, session.complication = now + duration, complication
	session.errors = math.Clamp(math.Round(ix.config.Get("scavExtractionErrors", 2)), 0, 5)
	session.route, session.step, session.sequence = {}, 1, 0
	session.nextMove = now + game.minInterval
	local row = math.random(2, game.rows - 1)
	for col = 1, game.columns do
		session.route[col] = (row - 1) * game.columns + col
		row = math.Clamp(row + math.random(-1, 1), 2, game.rows - 1)
	end

	beginMessage(game.start, session)
	net.WriteUInt(duration, 6)
	net.WriteUInt(session.errors, 3)
	for _, cell in ipairs(session.route) do net.WriteUInt(cell, 6) end
	writeIndicators(session)
	net.Send(session.doctor)
	beginMessage(game.waiting, session)
	net.WriteBool(true)
	net.Send(session.patient)
	audit(session, "согласие получено")
end

local function move(session, sequence, cell, now)
	if sequence ~= session.sequence + 1 or cell < 1 or cell > game.rows * game.columns
		or now < session.nextMove then return end
	session.sequence = sequence
	session.nextMove = now + game.minInterval
	if cell == session.route[session.step] then
		session.step = session.step + 1
	else
		session.errors = session.errors - 1
	end
	if session.errors < 0 then fail(session, 2) return end
	if session.step > #session.route then
		if not med.SetChip(session.doctor, session.patientChar, "none", "removed") then finish(session, 3) return end
		session.kit:Remove()
		finish(session, 1)
		if med.StoreExtractedChip then
			med.StoreExtractedChip(session.doctor, session.patientChar, med.chips[session.code], session.status == med.chipStatus.damaged)
		end
		return
	end
	beginMessage(game.progress, session)
	net.WriteUInt(sequence, 8)
	net.WriteUInt(session.step, 4)
	net.WriteUInt(session.errors, 3)
	writeIndicators(session)
	net.Send(session.doctor)
end

net.Receive(game.input, function(length, client)
	if not loaded or length < 2 then return end
	local action, now = net.ReadUInt(2), CurTime()
	if action == game.request then
		if length == 2 + MAX_EDICT_BITS then request(client, net.ReadEntity(), now) end
		return
	end
	if length < 34 then return end
	local session = participants[client]
	if not session or session.id ~= net.ReadUInt(32) then return end
	if action == game.abort and length == 34 then
		finish(session, client == session.patient and not session.route and 4 or 3)
		return
	end
	if action == game.consent and length == 35 and client == session.patient and not session.route then
		if not procedureValid(session) then finish(session, 3)
		elseif now >= session.deadline then finish(session, 5)
		else start(session, net.ReadBool(), now) end
	elseif action == game.move and length == 48 and client == session.doctor and session.route then
		if not procedureValid(session) then finish(session, 3)
		elseif now >= session.deadline then fail(session, 5)
		else move(session, net.ReadUInt(8), net.ReadUInt(6), now) end
	end
end)

ix.command.Add("ChipAbort", {
	description = "Остановить текущую сцену извлечения чипа.",
	OnRun = function(_, client) med.CancelExtraction(client) end
})
