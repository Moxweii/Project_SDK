local med = PLUGIN.medical
med.signals = {none = 0, ok = 1, damaged = 2, offline = 3}

-- Матрица одинакова на сервере и при отображении. Прибор даёт независимый доступ только к дозе.
local mode = {
	ok = {ecg = "numeric", blood = "numeric", pulse = "numeric", temperature = "numeric",
		saturation = "numeric", radiation = "numeric", hp = "numeric", weight = "numeric",
		time = "numeric", prefix = "descriptive", vitals = "numeric"},
	damaged = {ecg = "numeric", blood = "descriptive", pulse = "numeric", temperature = "descriptive",
		saturation = "descriptive", radiation = "hidden", hp = "descriptive", weight = "descriptive",
		time = "hidden", prefix = "descriptive", vitals = "descriptive"},
	none = {ecg = "hidden", blood = "descriptive", pulse = "descriptive", temperature = "descriptive",
		saturation = "descriptive", radiation = "hidden", hp = "descriptive", weight = "descriptive",
		time = "hidden", prefix = "hidden", vitals = "descriptive"}
}
mode.offline = mode.none
med.chipModes = mode
local names = {[0] = "none", "ok", "damaged", "offline"}

function med.DisplayMode(signal, metric, dosimeter)
	if metric == "radiation" and dosimeter then return "numeric" end
	return (mode[names[signal]] or mode.none)[metric] or "hidden"
end

function med.ChipSignal(status, now, id)
	if status == med.chipStatus.active then return med.signals.ok end
	if status == med.chipStatus.damaged then
		return (now + id % 9) % 9 < 2 and med.signals.offline or med.signals.damaged
	end
	if status == med.chipStatus.locked or status == med.chipStatus.jammed then return med.signals.offline end
	return med.signals.none
end

med.telemetryGroups = {
	blood = "blood", loss = "blood", pulse = "pulse", sys = "pulse", dia = "pulse",
	temp = "temperature", spo = "saturation", breath = "saturation", dose = "radiation",
	pain = "vitals", conscious = "vitals", food = "vitals", water = "vitals",
	toxins = "vitals", infection = "vitals", condition = "vitals"
}

-- Килограммы передаются владельцу с шагом в десятую только при полной телеметрии.
local carryBase = 65536
function med.CarryLoad(character, items)
	local total = 0
	for _, item in pairs(items) do
		total = total + math.max(0, tonumber(item.GetWeight and item:GetWeight() or item.weight) or 0)
	end
	local configured = hook.Run("ScavHUDGetCarryLimit", character)
	local base = tonumber(configured) or tonumber(character:GetData("maxCarryWeight")) or 25
	local traits = ix.wagtailTraits
	local bonus = traits and traits.Offset(character, "strength") * 2.5 or 0
	return total, math.max(1, base + bonus)
end

function med.EncodeLoad(character, items, signal, total, limit)
	if total == nil then total, limit = med.CarryLoad(character, items) end
	if med.DisplayMode(signal, "weight") ~= "numeric" then return total > limit * 0.67 and 1 or 0 end
	local weight = math.Clamp(math.Round(total * 10), 0, carryBase - 1)
	return weight + math.Clamp(math.Round(limit * 10), 1, carryBase - 1) * carryBase
end

function med.LoadLabel(state)
	if not state or state.load == nil then return L("scavMissing") end
	if med.DisplayMode(state.signal, "weight") ~= "numeric" then
		return L(state.load == 1 and "scavWeightHeavy" or "scavWeightLight")
	end
	local weight, limit = (state.load % carryBase) / 10, math.floor(state.load / carryBase) / 10
	return L("scavKilos", weight, limit), weight > limit
end
