local med = PLUGIN.medical
local states = setmetatable({}, {__mode = "k"})
local clients = {}
local hits = {}
local fieldCount = #med.fields
local maskSize = fieldCount + #med.parts
local rangeSquared = 128 ^ 2
local actionRate = 0.5
local active = true

for _, name in pairs(med.channels) do util.AddNetworkString(name) end

local function session(client)
	local value = clients[client]
	if not value then
		value = {own = {}, other = {}}
		clients[client] = value
	end
	return value
end

function med.Get(character)
	if not character then return end
	local state = states[character]
	if not state then
		state = med.New(character:GetData("medical"), med.CharacterRace(character).id)
		states[character] = state
		-- Сохранение штатным механизмом Helix. Живые изменения идут отдельными пакетами.
		character:SetData("medical", state, true)
	end
	return state
end

local function notify(client, phrase, ...)
	client:NotifyLocalized(phrase, ...)
end

local function getPatient(client)
	if not IsValid(client) or not client:IsPlayer() or not client:Alive() then return end
	return client:GetCharacter()
end

local function accessible(client, target)
	if client == target then return true end
	if client:GetPos():DistToSqr(target:GetPos()) > rangeSquared then return false end
	local trace = util.TraceLine({start = client:EyePos(), endpos = target:WorldSpaceCenter(), filter = client, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == target
end

local function permitted(client, target, action)
	local character = getPatient(client)
	return character and getPatient(target) and med.Get(character).conscious > 0 and accessible(client, target)
		and (client == target or hook.Run("CanPlayerInteractEntity", client, target, "scavInspect") ~= false)
		and hook.Run("ScavHUDCanInteract", client, target, action) ~= false
end

med.CanInteract = permitted

function med.HasTreatment(client)
	return (med.IsResuscitating and med.IsResuscitating(client)) or (clients[client] and clients[client].action ~= nil)
		or (ix.wagtailWinter and ix.wagtailWinter.IsBusy and ix.wagtailWinter.IsBusy(client))
		or (ix.wagtailCity and ix.wagtailCity.Busy and ix.wagtailCity.Busy(client))
end

-- Helix обычно синхронизирует всю таблицу GetData владельцу при входе.
function PLUGIN:FilterCharacterSyncData(_, payload)
	if not payload.data or (payload.data.medical == nil and payload.data.scavJournal == nil) then return end
	local filtered = {}
	for key, value in pairs(payload.data) do
		if key ~= "medical" and key ~= "scavJournal" then filtered[key] = value end
	end
	payload.data = filtered
end

local function devicesIn(items)
	local dosimeter, devices = false, 0
	for _, item in pairs(items) do
		if item.uniqueID == "scav_dosimeter" then dosimeter = true end
		if item.uniqueID == "scav_tonometer" then devices = bit.bor(devices, 1) end
		if item.uniqueID == "scav_pda" then devices = bit.bor(devices, 2) end
	end
	return dosimeter, devices
end

local empty = {}
local function mobility(state, loadFactor)
	return math.Round(med.MoveFactor(state) * (loadFactor or 1) * 100)
end

local function delta(character, state, sent, visual, viewer, now, owner)
	local id, profile = character:GetID(), med.Race(state.race)
	local code, status = med.ReadChip(character)
	local signal = visual and med.signals.none or med.ChipSignal(status, now, id)
	local inventory = not visual and viewer:GetCharacter():GetInventory()
	local items = inventory and inventory:GetItems() or empty
	local dosimeter, devices = devicesIn(items)
	local weight, limit, loadFactor
	if owner then
		weight, limit = med.CarryLoad(character, items)
		loadFactor = 1 - math.Clamp((weight / limit - 1) * 0.30, 0, 0.35)
		local current = session(viewer)
		current.loadCharacter, current.loadFactor = character, loadFactor
	end
	local mask = 0
	if sent.id ~= id or sent.visual ~= visual or sent.signal ~= signal or sent.dosimeter ~= dosimeter
		or sent.race ~= profile.index or sent.devices ~= devices then
		table.Empty(sent)
		sent.id, sent.visual, sent.signal, sent.dosimeter, sent.race, sent.devices = id, visual, signal, dosimeter, profile.index, devices
	end
	if not visual then
		local symptoms = med.SymptomMask(state, owner and viewer:GetLocalVar("stm", 100) or 100)
		local instinct = #profile.panels > 0 and (state.conscious <= 0 or state.pain >= 48) and 2
			or #profile.panels > 0 and (state.pain >= 15 or state.loss > 0) and 1 or 0
		local derived = {chipType = code, chipStatus = status, symptoms = symptoms,
			motion = mobility(state, loadFactor), instinct = instinct,
			load = owner and med.EncodeLoad(character, items, signal, weight, limit) or 0,
			wellbeing = med.EncodeSurvival and med.EncodeSurvival(state, med.DisplayMode(signal, "vitals") == "numeric") or 0}
		for i, field in ipairs(med.fields) do
			local key = field[1]
			local group = med.telemetryGroups[key]
			if (not group or med.DisplayMode(signal, group, dosimeter) == "numeric")
				and ((key ~= "motion" and key ~= "load") or owner)
				and (key ~= "instinct" or owner and #profile.panels > 0)
				and (not med.terminal or (key ~= "sys" and key ~= "dia") or med.HasTerminalDevice(sent, "tonometer")) then
				local value = math.Clamp(math.Round(derived[key] or state[key]), 0, 2 ^ field[2] - 1)
				if value ~= sent[i] then
					sent[i] = value
					mask = bit.bor(mask, bit.lshift(1, i - 1))
				end
			end
		end
	end
	local showHP = not visual and med.DisplayMode(signal, "hp") == "numeric"
	for i, definition in ipairs(profile.parts) do
		local value = med.PartCode(state.parts[definition.id], not showHP, not visual and not showHP)
		local index = fieldCount + i
		if value ~= sent[index] then
			sent[index] = value
			mask = bit.bor(mask, bit.lshift(1, index - 1))
		end
	end
	-- LuaJIT bit.* обрабатывает старший бит маски как знаковый.
	return mask < 0 and mask + 4294967296 or mask
end

local function writeDelta(target, sent, mask, observing)
	net.WriteBool(observing)
	net.WriteUInt(sent.id, 32)
	net.WriteEntity(target)
	net.WriteBool(sent.visual)
	net.WriteUInt(sent.signal, 2)
	net.WriteBool(sent.dosimeter)
	net.WriteUInt(sent.race, 1)
	if med.terminal then net.WriteUInt(sent.devices, 2) end
	net.WriteUInt(mask, maskSize)
	for i, field in ipairs(med.fields) do
		if bit.band(mask, bit.lshift(1, i - 1)) ~= 0 then net.WriteUInt(sent[i], field[2]) end
	end
	for i = 1, #med.parts do
		local index = fieldCount + i
		if bit.band(mask, bit.lshift(1, index - 1)) ~= 0 then net.WriteUInt(sent[index], med.partBits) end
	end
end

local function forgetObservation(state)
	state.target, state.targetID = nil, nil
	table.Empty(state.other)
	state.observationCleared = true
end

local function diagnostic(client, target, char)
	local allowed = hook.Run("ScavHUDCanDiagnose", client, target)
	if allowed ~= nil then return allowed == true end
	if med.ScanAuthorized then return med.ScanAuthorized(client, target) end
	if char:GetAttribute("medical", 0) >= 35 then return true end
	local inv = char:GetInventory()
	return inv and not not inv:HasItem("scav_medscanner")
end

local function itemIn(character, item)
	local inv = character:GetInventory()
	if not inv or not item or ix.item.instances[item.id] ~= item then return false end
	return inv:GetItems()[item.id] == item
end

local function clearAction(client, state, canceled)
	local action = state.action
	if not action then return end
	state.action = nil
	if IsValid(client) then
		client:SetAction(nil, nil, nil, action.start, action.finish)
		if canceled then notify(client, "scavCancel") end
	end
end

local function actionTarget(client, action)
	local character = getPatient(client)
	local patient = getPatient(action.target)
	if character ~= action.character or patient ~= action.patient or not patient then return end
	local method = action.provision and "consume" or "treat"
	if action.provision and client:IsRestricted() then return end
	if client:GetPos():DistToSqr(action.position) > 40 ^ 2 or not permitted(client, action.target, method) then return end
	if not itemIn(character, action.item) then return end
	return med.Get(patient)
end

local function finishConsumption(client, state, action, health)
	local item, provision = action.item, action.provision
	local portions = med.GetPortions(item, provision)
	if portions == 0 or not med.CanConsume(health, provision)
		or hook.Run("CanPlayerInteractItem", client, "scavConsume", item) == false then
		clearAction(client, state, true)
		return
	end
	clearAction(client, state)
	local freshness
	if ix.wagtailCity and ix.wagtailCity.FoodProvision then
		provision, freshness = ix.wagtailCity.FoodProvision(item, provision)
	end
	if portions == 1 then item:Remove() else item:SetData("portions", portions - 1) end
	med.ApplyProvisions(health, provision)
	notify(client, med.consumptionDone[provision.kind or "eat"])
	if freshness == 2 then client:Notify("Продукт оказался испорчен. Появилось недомогание.") end
end

local function updateAction(client, state, now)
	local action = state.action
	if not action then return end
	local health = actionTarget(client, action)
	if not health then clearAction(client, state, true) return end
	if now < action.finish then return end
	if action.provision then finishConsumption(client, state, action, health) return end

	local part = health.parts[action.part]
	if not action.treatment.can(health, part, action.part)
		or hook.Run("CanPlayerInteractItem", client, "scavTreat", action.item) == false then
		clearAction(client, state, true)
		return
	end
	clearAction(client, state)
	-- Предмет списывается только после повторной проверки владения, дистанции и состояния раны.
	action.item:Remove()
	action.treatment.apply(health, part, now)
	if med.RecordTerminalEvent then
		med.RecordTerminalEvent(action.target:GetCharacter(), action.item.uniqueID == "scav_tourniquet" and "tourniquet" or "treatment", action.part)
	end
	action.character:UpdateAttrib("medical", action.target == client and 0.1 or 0.25)
	if action.treatment.engineHealth then
		action.target:SetHealth(math.min(action.target:GetMaxHealth(), action.target:Health() + action.treatment.engineHealth))
	end
	notify(client, "scavDone")
	if client ~= action.target then notify(action.target, "scavDone") end
end

function med.BeginConsumption(client, item)
	local character = getPatient(client)
	local provision = item and med.provisions[item.uniqueID]
	if not active or not character or not provision then return end
	local state = session(client)
	local now = CurTime()
	if med.HasTreatment(client) or now < (state.nextAction or 0) then return end
	state.nextAction = now + actionRate
	if client:IsRestricted() or not permitted(client, client, "consume")
		or (med.ExtractionBusy and med.ExtractionBusy(client)) or (med.Scanning and med.Scanning(client))
		or not itemIn(character, item) or med.GetPortions(item, provision) == 0
		or hook.Run("CanPlayerInteractItem", client, "scavConsume", item) == false then
		notify(client, "scavConsumptionDenied")
		return
	end
	if not med.CanConsume(med.Get(character), provision) then notify(client, "scavFull") return end
	local kind = provision.kind or "eat"
	local duration = kind == "eat" and 4 or 3
	state.action = {item = item, target = client, character = character, patient = character,
		provision = provision, position = client:GetPos(), start = now, finish = now + duration}
	client:SetAction("@" .. med.consumptionActions[kind], duration)
end

function med.BeginTreatment(client, target, item, partIndex)
	if not active then return end
	if med.Scanning and (med.Scanning(client) or med.Scanning(target)) then return end
	if med.ExtractionBusy and (med.ExtractionBusy(client) or med.ExtractionBusy(target)) then return end
	local state = session(client)
	local now = CurTime()
	if now < (state.nextAction or 0) or med.HasTreatment(client) or (med.IsResuscitating and med.IsResuscitating(target)) then return end
	state.nextAction = now + actionRate
	local character = getPatient(client)
	local patient = getPatient(target)
	local definition = med.parts[partIndex]
	local treatment = item and med.treatments[item.uniqueID]
	if not character or not patient or not permitted(client, target, "treat")
		or not definition or not treatment or not itemIn(character, item)
		or hook.Run("CanPlayerInteractItem", client, "scavTreat", item) == false then
		notify(client, "scavDenied")
		return
	end
	local health, id = med.Get(patient), definition.id
	if not health.parts[id] or not treatment.can(health, health.parts[id], id) then
		notify(client, "scavDenied")
		return
	end
	state.action = {item = item, target = target, character = character, patient = patient,
		treatment = treatment, part = id, position = client:GetPos(), start = now, finish = now + treatment.time}
	client:SetAction("@scavAction", treatment.time)
end

net.Receive(med.channels.treat, function(length, client)
	if not active or length ~= MAX_EDICT_BITS + 36 then return end
	local target = net.ReadEntity()
	local id = net.ReadUInt(32)
	local part = net.ReadUInt(4)
	med.BeginTreatment(client, target, ix.item.instances[id], part)
end)

net.Receive(med.channels.inspect, function(length, client)
	if not active or length ~= MAX_EDICT_BITS then return end
	local state = session(client)
	local target = net.ReadEntity()
	if not IsValid(target) then
		state.target, state.targetID = nil, nil
		table.Empty(state.other)
		return
	end
	local now = CurTime()
	if now < (state.nextRequest or 0) then return end
	state.nextRequest = now + actionRate
	if not permitted(client, target, "examine") or target == client then
		if state.target then forgetObservation(state) end
		return
	end
	state.target, state.targetID = target, target:GetCharacter():GetID()
	state.observationCleared = nil
	table.Empty(state.other)
end)

net.Receive(med.channels.resync, function(length, client)
	if not active or length ~= 0 or not client:GetCharacter() then return end
	local state = session(client)
	local now = CurTime()
	if now < (state.nextResync or 0) then return end
	state.nextResync = now + 2
	table.Empty(state.own)
end)

local hitgroups = {
	[HITGROUP_HEAD] = "head", [HITGROUP_CHEST] = "chest", [HITGROUP_STOMACH] = "stomach",
	[HITGROUP_LEFTARM] = "l_arm", [HITGROUP_RIGHTARM] = "r_arm",
	[HITGROUP_LEFTLEG] = "l_leg", [HITGROUP_RIGHTLEG] = "r_leg"
}

function PLUGIN:ScalePlayerDamage(client, group, damage)
	hits[client] = {tick = engine.TickCount(), attacker = damage:GetAttacker(), part = hitgroups[group]}
end

function PLUGIN:PostEntityTakeDamage(client, damage, applied)
	if not applied or not IsValid(client) or not client:IsPlayer() then return end
	local character = client:GetCharacter()
	local amount = damage:GetDamage()
	if not character or amount <= 0 then return end
	local state = session(client)
	-- Периодический урон от обезвоживания не прерывает попытку выпить.
	if state.medicalDamage then return end
	clearAction(client, state, true)
	local health = med.Get(character)
	local hit = hits[client]
	hits[client] = nil
	local part = hit and hit.tick == engine.TickCount() and hit.attacker == damage:GetAttacker() and hit.part or "chest"
	if health.parts.tail and damage.GetDamagePosition and (part == "chest" or part == "stomach") then
		local point = damage:GetDamagePosition()
		if point:LengthSqr() > 0 then
			local offset = client:WorldToLocal(point)
			if offset.x < -11 and math.abs(offset.y) < 14 and offset.z >= 18 and offset.z <= 43 then part = "tail" end
		end
	end
	local kind = "blunt"
	if damage:IsDamageType(DMG_RADIATION) then
		kind, part = "radiation", nil
		health.dose = math.min(20000000, health.dose + amount * 8500)
	elseif damage:IsDamageType(DMG_FALL) then
		kind, part = "fall", "l_leg"
		med.Hurt(health, "l_leg", amount * 0.75, "fall")
		med.Hurt(health, "r_leg", amount * 0.75, "fall")
	elseif damage:IsDamageType(DMG_BLAST) then
		kind, part = "blast", "chest"
		med.Hurt(health, "chest", amount, "blast")
		med.Hurt(health, "stomach", amount * 0.5, "blast")
	elseif damage:IsDamageType(DMG_BURN) or damage:IsDamageType(DMG_SLOWBURN) then
		kind = "burn"
		med.Hurt(health, part, amount, kind)
	elseif damage:IsBulletDamage() or damage:IsDamageType(DMG_SLASH) then
		kind = "penetrating"
		med.Hurt(health, part, amount, kind)
	else
		med.Hurt(health, part, amount, "blunt")
	end
	if med.TerminalInjury then
		med.TerminalInjury(client, character, kind, part, amount)
		if kind == "fall" then med.TerminalInjury(client, character, kind, "r_leg", amount) end
		if kind == "blast" then med.TerminalInjury(client, character, kind, "stomach", amount) end
	end
end

local function tickBody(client, state, health, now)
	local profile = med.Race(health.race)
	if med.TickSurvival then med.TickSurvival(client, state, health, now) end
	med.Step(health, 1, now)
	if med.ApplySurvivalVitals then med.ApplySurvivalVitals(health) end
	if health.blood < profile.blood * 0.3 then client:Kill() return end
	local rArm, lArm = health.parts.r_arm, health.parts.l_arm
	if (rArm.fracture and not rArm.splint) or (lArm.fracture and not lArm.splint) then
		client:ViewPunch(Angle(math.Rand(-0.55, 0.55), math.Rand(-0.7, 0.7), 0))
	elseif health.pain > 58 then
		local shake = (health.pain - 55) * 0.018
		client:ViewPunch(Angle(math.Rand(-shake, shake), math.Rand(-shake, shake), 0))
	end
	local stomach = health.survival and health.survival.stomach or 0
	local vomiting = health.dose >= profile.rad.critical or stomach >= 32
	if (health.dose >= profile.rad.warn or stomach >= 22) and now >= (state.nextNausea or 0) then
		state.nextNausea = now + (vomiting and 24 or 38)
		notify(client, vomiting and "scavVomit" or "scavNausea")
		if vomiting then
			if med.RecordTerminalEvent and med.terminal.eventIDs.vomit then med.RecordTerminalEvent(client:GetCharacter(), "vomit") end
			health.water = math.max(0, health.water - 3)
			client:ViewPunch(Angle(3, 0, 0))
			if PLAYERANIMEVENT_FLINCH_HEAD then client:DoAnimationEvent(PLAYERANIMEVENT_FLINCH_HEAD) end
		end
	end
	local thermal, survival = med.thermal, health.survival
	local extreme = thermal and survival and (survival.cold >= thermal.lethalCold and not survival.penal
		or survival.heat >= thermal.lethalHeat)
	if health.dose >= profile.rad.critical or health.food <= 0 or health.water <= 0 or extreme
		or health.infection >= 85 then
		state.medicalDamage = true
		client:TakeDamage(health.dose >= 1500000 and 4 or 1, game.GetWorld(), game.GetWorld())
		state.medicalDamage = nil
	elseif health.infection < 30 and health.food > 40 and health.water > 40
		and (not health.survival or (health.survival.respiratory < 32 and stomach < 32)) then
		local traits = ix.wagtailTraits
		local resilience = traits and 1 + 0.075 * traits.Offset(client:GetCharacter(), "toughness") or 1
		local healing = 0.09 * (1 - health.infection / 35) * resilience
		for _, part in pairs(health.parts) do
			if part.bleed == 0 and not part.fracture and not part.burn and not part.frost then
				part.hp = math.min(100, part.hp + healing)
				if part.hp >= 100 then part.bruise = false end
			end
		end
	end
end

local nextUpdate = 0
function PLUGIN:Think()
	local now = CurTime()
	if now < nextUpdate then return end
	nextUpdate = now + actionRate
	if med.ExtractionTick then med.ExtractionTick(now) end
	if med.TerminalServerTick then med.TerminalServerTick(now) end
	if med.TickArrests then med.TickArrests(now) end
	for _, client in player.Iterator() do
		local character = client:GetCharacter()
		local state = session(client)
		if character then
			local health = med.Get(character)
			if client:Alive() and health.dead == 0 and now >= (state.nextBody or 0) then
				state.nextBody = now + 1
				tickBody(client, state, health, now)
			end
			health.condition = math.Clamp(client:Health() * 100 / math.max(1, client:GetMaxHealth()), 0, 100)
			updateAction(client, state, now)
			local ownMask = delta(character, health, state.own, false, client, now, true)
			local otherMask = 0

			if state.target then
				local target = state.target
				local patient = getPatient(target)
				if not patient or patient:GetID() ~= state.targetID or not permitted(client, target, "examine") then
					forgetObservation(state)
				else
					otherMask = delta(patient, med.Get(patient), state.other, not diagnostic(client, target, character), client, now, false)
				end
			end

			local count = (ownMask ~= 0 and 1 or 0) + ((otherMask ~= 0 or state.observationCleared) and 1 or 0)
			if count > 0 then
				net.Start(med.channels.state)
				net.WriteUInt(count, 2)
				if ownMask ~= 0 then writeDelta(client, state.own, ownMask, false) end
				if otherMask ~= 0 then
					writeDelta(state.target, state.other, otherMask, true)
				elseif state.observationCleared then
					net.WriteBool(true)
					net.WriteUInt(0, 32)
					state.observationCleared = nil
				end
				net.Send(client)
			end
		end
	end
end

function PLUGIN:SetupMove(client, movement)
	local character = client:GetCharacter()
	local current = clients[client]
	local loadFactor = current and current.loadCharacter == character and current.loadFactor
	local factor = mobility(med.Get(character), loadFactor) / 100
	if factor >= 1 then return end
	movement:SetMaxClientSpeed(movement:GetMaxClientSpeed() * factor)
	movement:SetMaxSpeed(movement:GetMaxSpeed() * factor)
end

function PLUGIN:StartCommand(client, command)
	local health = med.Get(client:GetCharacter())
	if health and health.dead == 0 and health.conscious <= 0 then
		command:ClearMovement()
		command:ClearButtons()
	end
end

function PLUGIN:PlayerDeath(client)
	if med.OpenArrest then med.OpenArrest(client, client:GetCharacter()) end
	if med.CancelExtraction then med.CancelExtraction(client) end
	if med.CancelScan then med.CancelScan(client) end
	local health = med.Get(client:GetCharacter())
	if health then health.dead, health.conscious, health.pulse, health.condition = 1, 0, 0, 0 end
	local state = clients[client]
	if state then clearAction(client, state, true) end
end

function PLUGIN:PlayerSpawn(client)
	if med.CloseArrest then med.CloseArrest(client) end
	local character = client:GetCharacter()
	local health = med.Get(character)
	if health and health.dead == 1 then
		states[character] = med.New(nil, med.CharacterRace(character).id)
		character:SetData("medical", states[character], true)
	end
end

function PLUGIN:PlayerLoadedCharacter(client)
	if med.CloseArrest then med.CloseArrest(client) end
	if med.CancelExtraction then med.CancelExtraction(client) end
	if med.CancelScan then med.CancelScan(client) end
	local state = session(client)
	clearAction(client, state)
	table.Empty(state.own)
	if state.target then forgetObservation(state) end
	state.nextBody, state.nextNausea, state.nextCough = nil, nil, nil
	state.nextShelterCheck, state.conditionMask = nil, nil
	state.nextColdNotice, state.nextShiver, state.nextColdCall, state.calledMedical = nil, nil, nil, nil
	state.wearCheck, state.winterBodyID, state.winterTailID = nil, nil, nil
end

function PLUGIN:PlayerDisconnected(client)
	if med.CloseArrest then med.CloseArrest(client) end
	if med.CancelExtraction then med.CancelExtraction(client) end
	if med.CancelScan then med.CancelScan(client) end
	clients[client], hits[client] = nil, nil
end

function PLUGIN:OnUnload()
	if med.CloseAllArrests then med.CloseAllArrests() end
	active = false
	if med.CloseExtractions then med.CloseExtractions() end
	if med.CloseTerminalScans then med.CloseTerminalScans() end
	for client, state in pairs(clients) do clearAction(client, state) end
	table.Empty(clients)
	table.Empty(hits)
end

local editable = {
	blood = 5000, temp = 450, pulse = 220, dose = 20000000, food = 100, water = 100,
	pain = 100, toxins = 100, infection = 100, conscious = 100, spo = 100, chip = 1
}

ix.command.Add("MedSet", {
	description = "@scavMedSet", adminOnly = true, arguments = {ix.type.character, ix.type.string, ix.type.number},
	OnRun = function(_, client, character, field, value)
		field = field:lower()
		if not editable[field] or not IsValid(character:GetPlayer()) then notify(client, "scavInvalid") return end
		if field == "chip" then
			local current = med.chips[med.ReadChip(character)]
			med.SetChip(client, character, value < 1 and "none" or (current and current.id or "default"), "active")
			notify(client, "scavChipUpdated")
			return
		end
		local health = med.Get(character)
		if field == "temp" then value = value * 10 end
		health[field] = math.Clamp(value, field == "temp" and 250 or 0, field == "blood" and med.Race(health.race).blood or editable[field])
		notify(client, "scavUpdated")
	end
})
ix.command.Add("MedHeal", {
	description = "@scavMedHeal", adminOnly = true, arguments = ix.type.character,
	OnRun = function(_, client, character)
		local target = character:GetPlayer()
		if not IsValid(target) or not target:Alive() then notify(client, "scavInvalid") return end
		states[character] = med.New(nil, med.CharacterRace(character).id)
		character:SetData("medical", states[character], true)
		target:SetHealth(target:GetMaxHealth())
		notify(client, "scavUpdated")
	end
})
ix.command.Add("MedInfo", {
	description = "@scavMedInfo", adminOnly = true, arguments = ix.type.character,
	OnRun = function(_, client, character)
		local h = med.Get(character)
		notify(client, "scavAdmin", character:GetName(), math.Round(h.blood), math.Round(h.pulse), h.temp / 10, math.Round(h.dose))
	end
})
