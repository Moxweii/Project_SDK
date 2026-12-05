local social = ix.wagtailSocial
local invited, outgoing, rounds, stress = {}, {}, {}, {}
local lastContact, lastExercise = {}, {}
local serial, tickAt = 0, 0

util.AddNetworkString(social.input)
util.AddNetworkString(social.update)

local function id()
	serial = (serial % 1048575) + 1
	return serial
end

local function character(client)
	local char = IsValid(client) and client:IsPlayer() and client:Alive() and not client:IsRestricted() and client:GetCharacter()
	if char and client:InVehicle() then return end
	return char
end

local function closeEnough(actor, target)
	if actor:GetPos():DistToSqr(target:GetPos()) > social.range ^ 2 then return false end
	local trace = util.TraceLine({start = actor:EyePos(), endpos = target:WorldSpaceCenter(), filter = actor, mask = MASK_SHOT})
	return not trace.Hit or trace.Entity == target
end

local function healthStatus(char)
	local plugin = ix.plugin.Get("scavhud")
	return plugin and plugin.medical and plugin.medical.Get(char)
end

local function canContact(actor, target)
	local a, b = character(actor), character(target)
	if not a or not b or actor == target or not closeEnough(actor, target) then return end
	local h1, h2 = healthStatus(a), healthStatus(b)
	return (not h1 or h1.conscious > 0) and (not h2 or h2.conscious > 0)
end

local function set(client, data, amount)
	data.level = math.Clamp(amount, 0, 100)
	local shown = math.Round(data.level)
	if shown ~= data.shown then
		data.shown = shown
		client:SetLocalVar("wagtailStress", shown)
		data.character:SetData("wagtailStress", shown, true)
	end
end

local function load(client, char)
	local data = stress[client]
	if not data or data.character ~= char then
		data = {character = char}
		stress[client] = data
		set(client, data, tonumber(char:GetData("wagtailStress", 15)) or 15)
	end
	return data
end

local function message(client, action, handle)
	net.Start(social.update)
	net.WriteUInt(action, 2)
	net.WriteUInt(handle, 20)
end

local function clearInvite(request)
	if not request then return end
	invited[request.target], outgoing[request.actor] = nil, nil
end

local function ask(actor, target, choice)
	local now = CurTime()
	if not canContact(actor, target) or outgoing[actor] or invited[target] or now < (lastContact[actor] or 0) then return end
	lastContact[actor] = now + 10
	local request = {id = id(), actor = actor, target = target, choice = choice,
		from = actor:GetCharacter(), to = target:GetCharacter(), limit = now + social.requestTime}
	invited[target], outgoing[actor] = request, request
	message(target, 0, request.id)
	net.WriteString(request.from:GetName():utf8sub(1, 38))
	net.WriteBool(choice == 2)
	net.Send(target)
	actor:Notify("Предложение отправлено.")
end

local function answer(target, handle, accepted)
	local request = invited[target]
	if not request or request.id ~= handle then return end
	clearInvite(request)
	local actor = request.actor
	if not accepted or CurTime() >= request.limit or not canContact(actor, target)
		or actor:GetCharacter() ~= request.from or target:GetCharacter() ~= request.to then return end
	local a, b = load(actor, request.from), load(target, request.to)
	local now = CurTime()
	if now >= (a.supportAt or 0) and now >= (b.supportAt or 0) then
		a.supportAt, b.supportAt = now + 30, now + 30
		set(actor, a, a.level - 9)
		set(target, b, b.level - 13)
	end
	local hugging = request.choice == 1
	if PLAYERANIMEVENT_CUSTOM_GESTURE then
		local gesture = hugging and ACT_GMOD_GESTURE_ITEM_PLACE or ACT_GMOD_GESTURE_WAVE
		if gesture then
			actor:DoAnimationEvent(PLAYERANIMEVENT_CUSTOM_GESTURE, gesture)
			if hugging then target:DoAnimationEvent(PLAYERANIMEVENT_CUSTOM_GESTURE, gesture) end
		end
	end
	actor:Notify(hugging and ("Вы обнимаетесь с " .. request.to:GetName() .. ".")
		or ("Вы ласково гладите " .. request.to:GetName() .. "."))
	target:Notify(hugging and (request.from:GetName() .. " обнимает вас.")
		or (request.from:GetName() .. " ласково гладит вас."))
end

function social.Begin(client)
	local char = character(client)
	local now = CurTime()
	if not char or rounds[client] or now < (lastExercise[client] or 0) then return end
	local health = healthStatus(char)
	if health and health.conscious <= 0 then return end
	local data = load(client, char)
	local round = {id = id(), character = char, data = data, start = now + 0.8, used = {}, hits = 0}
	round.finish = round.start + social.cycle * social.rounds
	rounds[client] = round
	lastExercise[client] = now + 22
	message(client, 1, round.id)
	net.WriteFloat(round.start)
	net.Send(client)
end

local function finish(client, round)
	rounds[client] = nil
	if not IsValid(client) then return end
	if character(client) == round.character then
		set(client, round.data, round.data.level - 3 - round.hits * 6)
	end
	message(client, 2, round.id)
	net.WriteUInt(round.hits, 2)
	net.Send(client)
end

net.Receive(social.input, function(length, client)
	if length < 2 then return end
	local action = net.ReadUInt(2)
	if action == 0 and length == 3 + MAX_EDICT_BITS then
		local target = net.ReadEntity()
		ask(client, target, net.ReadBool() and 2 or 1)
	elseif action == 1 and length == 23 then
		answer(client, net.ReadUInt(20), net.ReadBool())
	elseif action == 2 and length == 2 then
		social.Begin(client)
	elseif action == 3 and length == 22 then
		local key = net.ReadUInt(20)
		local round = rounds[client]
		if not round or round.id ~= key or character(client) ~= round.character then return end
		local elapsed = CurTime() - round.start
		local step = math.floor(elapsed / social.cycle)
		if step < 0 or step >= social.rounds or round.used[step] then return end
		round.used[step] = true
		if math.abs(elapsed % social.cycle - social.moment) <= social.tolerance then round.hits = round.hits + 1 end
	end
end)

local function inHands(client)
	local weapon = client:GetActiveWeapon()
	return IsValid(weapon) and weapon:GetPrimaryAmmoType() >= 0
end

function PLUGIN:StartCommand(client, command)
	local data = stress[client]
	if data and data.character == client:GetCharacter() and CurTime() < (data.lowerUntil or 0) then
		command:RemoveKey(IN_ATTACK)
		command:RemoveKey(IN_ATTACK2)
	end
end

local function stressGain(char)
	local traits = ix.wagtailTraits
	return traits and 1 - 0.07 * traits.Offset(char, "composure") or 1
end

function PLUGIN:PostEntityTakeDamage(client, damage, applied)
	local data = stress[client]
	if applied and data and client:Alive() then
		local amount = damage:GetDamage()
		if amount > 1 then set(client, data, data.level + math.min(18, amount * 0.31) * stressGain(data.character)) end
	end
end

local sampleAt = 0
function PLUGIN:Think()
	local now = CurTime()
	if now < tickAt then return end
	tickAt = now + 0.25
	for client, round in pairs(rounds) do
		if now >= round.finish or character(client) ~= round.character then finish(client, round) end
	end
	for _, request in pairs(invited) do
		if now >= request.limit then clearInvite(request) end
	end
	if now < sampleAt then return end
	sampleAt = now + 4
	for _, client in player.Iterator() do
		local char = character(client)
		if char then
			local data = load(client, char)
			local health = healthStatus(char)
			local pressure = 0
			if health then
				if health.pain > 36 or health.loss > 0 then pressure = pressure + 1.65 end
				if health.water < 27 or health.food < 22 then pressure = pressure + 1.25 end
				if health.survival and health.survival.cold > 47 then pressure = pressure + 1.25 end
			end
			set(client, data, data.level + pressure * stressGain(char) - 0.75)
			if data.level >= 86 and now >= (data.nextAlert or 0) then
				data.nextAlert = now + 55
				if inHands(client) then
					data.lowerUntil = now + 6
					client:SetWepRaised(false)
				end
				client:Notify("Руки дрожат. В C-меню доступно упражнение «Самообладание».")
			end
		end
	end
end

function PLUGIN:PlayerDisconnected(client)
	clearInvite(invited[client])
	clearInvite(outgoing[client])
	rounds[client], stress[client], lastContact[client], lastExercise[client] = nil, nil, nil, nil
end

function PLUGIN:FilterCharacterSyncData(_, payload)
	if not payload.data or payload.data.wagtailStress == nil then return end
	local data = table.Copy(payload.data)
	data.wagtailStress = nil
	payload.data = data
end
