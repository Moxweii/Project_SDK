local med = PLUGIN.medical
local game = {
	input = "scavChipExtractionInput", output = "scavChipExtractionV2",
	request = 0, consent = 1, move = 2, abort = 3,
	invite = 0, waiting = 1, start = 2, progress = 3, result = 4,
	columns = 8, rows = 5, minInterval = 0.18,
	outcomes = {"scavExtractDone", "scavExtractFailed", "scavExtractCanceled", "scavExtractDeclined", "scavExtractExpired"}
}
med.extraction = game

ix.config.Add("scavExtractionTime", 25, "Время на прохождение маршрута извлечения чипа.", nil,
	{data = {min = 10, max = 60}, category = "ScavHUD"})
ix.config.Add("scavExtractionErrors", 2, "Допустимые ошибки по игровому маршруту.", nil,
	{data = {min = 0, max = 5}, category = "ScavHUD"})

function med.CanExtractChip(client, character)
	local allowed = hook.Run("ScavHUDCanExtractChip", client, character)
	if allowed ~= nil then return allowed == true end
	local job = character.GetClass and ix.class.Get(character:GetClass())
	return job and job.uniqueID == "nkz_doctor"
end
