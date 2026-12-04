local med = PLUGIN.medical

-- Порядок записей является частью сетевого формата, в базе хранятся строковые коды.
med.chips = {
	{id = "g1", mark = "УЧИ-Г1", name = "scavChipG1"},
	{id = "g2", mark = "УЧИ-Г2", name = "scavChipG2"},
	{id = "bio", mark = "УЧИ-Б", name = "scavChipBio"},
	{id = "s1", mark = "СЧ-1", name = "scavChipS1"},
	{id = "s2", mark = "СЧ-2", name = "scavChipS2"},
	{id = "s3", mark = "СЧ-3", name = "scavChipS3"}
}
local codes = {}
for index, chip in ipairs(med.chips) do codes[chip.id] = index end

med.chipStatus = {removed = 0, active = 1, locked = 2, jammed = 3}
med.chipLabels = {
	[0] = "scavNoChip", "scavChipActive", "scavChipLocked", "scavChipJammed"
}

function med.StarterChip(species)
	return species == "tailed" and "bio" or "g1"
end

function med.ChipOperational(state)
	return state and med.chips[state.chipType] ~= nil and state.chipStatus == med.chipStatus.active
end

function med.ChipLabel(state)
	local chip = med.chips[state.chipType]
	local status = L(med.chipLabels[state.chipStatus] or med.chipLabels[0])
	if not chip or state.chipStatus == med.chipStatus.removed then return status end
	return L("scavChipDescription", chip.mark, L(chip.name), status)
end

if not SERVER then return end

function med.ReadChip(character)
	local record = character:GetData("scavChip")
	if istable(record) then
		local code, status = codes[record.id], med.chipStatus[record.status]
		if code and status then return code, status end
		return 0, med.chipStatus.removed
	end
	if character:GetData("medicalChip", false) == true then
		return codes[med.StarterChip(character:GetProjectSDKSpecies())], med.chipStatus.active
	end
	return 0, med.chipStatus.removed
end

function PLUGIN:AdjustCreationPayload(_, _, adjusted)
	-- Helix сохраняет чип вместе с расой в первой записи персонажа.
	adjusted.data = adjusted.data or {}
	adjusted.data.scavChip = {id = med.StarterChip(adjusted.data.projectSDKSpecies), status = "active"}
end

ix.log.AddType("scavChipChanged", function(actor, id, model, status)
	return string.format("%s изменил чип персонажа #%d (%s, %s).", actor:Name(), id, model, status)
end)

function med.SetChip(actor, character, id, status)
	if id == "default" then id = med.StarterChip(character:GetProjectSDKSpecies()) end
	if id == "none" then
		local installed = med.chips[med.ReadChip(character)]
		id, status = installed and installed.id or "none", "removed"
	end
	if (not codes[id] and id ~= "none") or med.chipStatus[status] == nil then return false end
	character:SetData("scavChip", {id = id, status = status}, true)
	character:Save()
	ix.log.Add(actor, "scavChipChanged", character:GetID(), id, status)
	return true
end

ix.command.Add("ChipSet", {
	description = "@scavChipSet", adminOnly = true,
	arguments = {ix.type.character, ix.type.string, bit.bor(ix.type.string, ix.type.optional)},
	OnRun = function(_, client, character, id, status)
		id, status = id:lower(), status and status:lower() or "active"
		client:NotifyLocalized(med.SetChip(client, character, id, status) and "scavChipUpdated" or "scavChipInvalid")
	end
})
