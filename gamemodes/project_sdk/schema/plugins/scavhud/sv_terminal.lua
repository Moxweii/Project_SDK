local med = PLUGIN.medical
local terminal = med.terminal
local participants, reports, cooldown, hitQueue = {}, {}, {}, {}
local serial = 0

for _, key in ipairs({"request", "update", "journal", "hit"}) do util.AddNetworkString(terminal[key]) end

ix.log.AddType("scavScanResult", function(client, patient, result)
	return string.format("%s / сканирование персонажа #%d / %s.", client:Name(), patient, result)
end)

-- Досье принадлежит персонажу. Медицинские цифры в журнал не записываются.
function med.RecordTerminalEvent(character, key, part)
	local event = terminal.eventIDs[key]
	if not character or not event then return end
	local index = 0
	for i, entry in ipairs(med.parts) do
		if entry.id == part then index = i break end
	end
	local journal = character:GetData("scavJournal", {})
	local last = journal[#journal]
	local now = os.time()
	if last and last.event == event and last.part == index and now - last.time < 3 then return index end
	local gameDate = ix.date and ix.date.current
	journal[#journal + 1] = {
		time = now, at = gameDate and math.floor(ix.date.Get():spanseconds()) or nil, event = event, part = index,
		label = gameDate and ix.date.GetFormatted("%d.%m.%Y %H:%M") or os.date("%H:%M", now)
	}
	if #journal > terminal.journalLimit then table.remove(journal, 1) end
	character:SetData("scavJournal", journal, true)
	return index
end

function med.TerminalInjury(client, character, kind, part, amount)
	local index = med.RecordTerminalEvent(character, kind, part)
	if index and index > 0 then
		local pending = hitQueue[client]
		if not pending or pending.character ~= character then
			pending = {character = character, mask = 0}
			hitQueue[client] = pending
		end
		pending.mask = bit.bor(pending.mask, bit.lshift(1, index - 1))
	end
	if kind == "radiation" or amount < 28 or (part ~= "head" and part ~= "chest") then return end
	local code, status = med.ReadChip(character)
	if status == med.chipStatus.active and med.chips[code] and med.SetChip(client, character, med.chips[code].id, "damaged") then
		med.RecordTerminalEvent(character, "chipDamage")
		client:NotifyLocalized("scavChipDamaged")
	end
end

local function hasScanner(character)
	local inventory = character and character:GetInventory()
	return inventory and inventory:HasItem("scav_medscanner")
end

local function permitted(doctor, patient)
	return med.CanInteract(doctor, patient, "scan") and hasScanner(doctor:GetCharacter())
		and not med.HasTreatment(doctor) and not med.HasTreatment(patient)
		and not (med.ExtractionBusy and (med.ExtractionBusy(doctor) or med.ExtractionBusy(patient)))
end

local function valid(session)
	return IsValid(session.doctor) and IsValid(session.patient)
		and session.doctor:GetCharacter() == session.doctorChar and session.patient:GetCharacter() == session.patientChar
		and permitted(session.doctor, session.patient)
end

local function send(client, event, session, other)
	if not IsValid(client) then return end
	net.Start(terminal.update)
	net.WriteUInt(event, 3)
	net.WriteUInt(session.id, 32)
	if event == 0 then net.WriteEntity(other) end
	if event == 2 then net.WriteFloat(session.deadline) end
	net.Send(client)
end

local function finish(session, success)
	participants[session.doctor], participants[session.patient] = nil, nil
	if success then
		reports[session.doctor] = {patient = session.patient, doctorChar = session.doctorChar,
			patientChar = session.patientChar, expires = CurTime() + terminal.reportTime}
		med.RecordTerminalEvent(session.patientChar, "scan")
	end
	if IsValid(session.doctor) then
		ix.log.Add(session.doctor, "scavScanResult", session.patientChar:GetID(), success and "отчёт выдан" or "прервано")
	end
	send(session.doctor, success and 3 or 4, session)
	send(session.patient, success and 5 or 4, session)
end

function med.ScanAuthorized(doctor, patient)
	local report = reports[doctor]
	return report and report.patient == patient and CurTime() < report.expires
		and doctor:GetCharacter() == report.doctorChar and patient:GetCharacter() == report.patientChar
		and hasScanner(report.doctorChar)
end

function med.Scanning(client)
	return participants[client] ~= nil
end

function med.CancelScan(client)
	if participants[client] then finish(participants[client], false) end
	reports[client], cooldown[client], hitQueue[client] = nil, nil, nil
	for doctor, report in pairs(reports) do
		if report.patient == client then reports[doctor] = nil end
	end
end

function med.TerminalServerTick(now)
	for client, pending in pairs(hitQueue) do
		if IsValid(client) and client:GetCharacter() == pending.character then
			net.Start(terminal.hit)
			net.WriteUInt(pending.character:GetID(), 32)
			net.WriteUInt(pending.mask, 8)
			net.Send(client)
		end
		hitQueue[client] = nil
	end
	for client, session in pairs(participants) do
		if session.doctor == client then
			if not valid(session) then
				finish(session, false)
			elseif now >= session.deadline then
				finish(session, session.started == true)
			end
		end
	end
	for doctor, report in pairs(reports) do
		if not IsValid(doctor) or not IsValid(report.patient) or not med.ScanAuthorized(doctor, report.patient)
			or not med.CanInteract(doctor, report.patient, "examine") then reports[doctor] = nil end
	end
end

function med.CloseTerminalScans()
	for _, session in pairs(participants) do finish(session, false) end
	table.Empty(reports)
	table.Empty(cooldown)
end

local function request(client, patient)
	if patient == client or participants[client] or participants[patient] or not permitted(client, patient) then
		client:NotifyLocalized("scavScanDenied")
		return
	end
	serial = (serial % 4294967295) + 1
	local session = {id = serial, doctor = client, patient = patient, doctorChar = client:GetCharacter(),
		patientChar = patient:GetCharacter(), deadline = CurTime() + terminal.consentTime}
	participants[client], participants[patient] = session, session
	send(patient, 0, session, client)
	send(client, 1, session)
end

net.Receive(terminal.request, function(length, client)
	if length < 2 then return end
	local action = net.ReadUInt(2)
	if action == 0 and length == 2 + MAX_EDICT_BITS then
		if CurTime() < (cooldown[client] or 0) then return end
		cooldown[client] = CurTime() + 2
		request(client, net.ReadEntity())
	elseif length == 34 then
		local session = participants[client]
		if not session or net.ReadUInt(32) ~= session.id then return end
		if action == 2 then finish(session, false) return end
		if action ~= 1 or session.started or client ~= session.patient then return end
		if not valid(session) or CurTime() >= session.deadline then finish(session, false) return end
		session.started, session.deadline = true, CurTime() + terminal.scanTime
		send(session.doctor, 2, session)
		send(session.patient, 2, session)
	end
end)

net.Receive(terminal.journal, function(length, client)
	if length ~= 0 or CurTime() < (client.ixScavJournalAt or 0) then return end
	local character = client:GetCharacter()
	if not character then return end
	client.ixScavJournalAt = CurTime() + 1
	local journal, rows = character:GetData("scavJournal", {}), {}
	for index = #journal, math.max(1, #journal - terminal.journalLimit + 1), -1 do
		local row = journal[index]
		if terminal.eventLabels[row.event] and type(row.label) == "string" then
			rows[#rows + 1] = {at = row.at or 0, index = #rows, date = row.label, event = row.event, part = row.part}
		end
	end
	local city, ledger = ix.wagtailCity, character:GetData("wagtailCity")
	local history = city and city.CivicDate and type(ledger) == "table" and ledger.log
	if type(history) == "table" then
		for index = #history, math.max(1, #history - terminal.civicJournalLimit + 1), -1 do
			local row = history[index]
			if type(row.detail) == "string" and type(row.at) == "number" then
				rows[#rows + 1] = {at = row.at, index = #rows, date = city.CivicDate(row.at), civic = row.detail}
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.at == b.at then return a.index < b.index end
		return a.at > b.at
	end)
	net.Start(terminal.journal)
	net.WriteUInt(character:GetID(), 32)
	net.WriteUInt(#rows, 6)
	for _, row in ipairs(rows) do
		net.WriteString(row.date)
		net.WriteBool(row.civic ~= nil)
		if row.civic then
			net.WriteString(row.civic)
		else
			net.WriteUInt(row.event, 5)
			net.WriteUInt(row.part or 0, 4)
		end
	end
	net.Send(client)
end)

ix.command.Add("ScanAbort", {
	description = "Остановить медицинское сканирование.",
	OnRun = function(_, client)
		local session = participants[client]
		if session then finish(session, false) end
	end
})

function med.StoreExtractedChip(doctor, character, chip, damaged)
	local inventory = doctor:GetCharacter():GetInventory()
	local data = {module = chip.id, worn = damaged == true}
	local added, reason
	if inventory then added, reason = inventory:Add("scav_chipmodule", 1, data) end
	if not added and (not inventory or reason == "noFit") then
		ix.item.Spawn("scav_chipmodule", doctor:GetPos() + Vector(0, 0, 18), nil, nil, data)
	end
	med.RecordTerminalEvent(character, "chipOut")
end

function med.ImplantTerminalChip(client, item)
	local character = IsValid(client) and client:Alive() and client:GetCharacter()
	local inventory = character and character:GetInventory()
	local kit = inventory and inventory:HasItem("scav_surgical")
	local module = item:GetData("module")
	local hasModule = inventory and inventory:GetItems()[item:GetID()] == item
	if not hasModule or not kit or med.Scanning(client) or med.HasTreatment(client)
		or med.ExtractionBusy(client) or med.Get(character).conscious <= 0
		or hook.Run("CanPlayerInteractItem", client, "scavTreat", kit) == false
		or module ~= med.StarterChip(med.CharacterRace(character).id)
		or select(2, med.ReadChip(character)) ~= med.chipStatus.removed then
		client:NotifyLocalized("scavModuleDenied")
		return false
	end
	if not med.SetChip(client, character, module, item:GetData("worn") and "damaged" or "active") then return false end
	kit:Remove()
	med.RecordTerminalEvent(character, "chipIn")
	return true
end
