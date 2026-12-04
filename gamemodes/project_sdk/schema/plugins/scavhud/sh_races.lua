local med = PLUGIN.medical
local body = {
	{id = "head", label = "scavHead", x = 89, y = 18, w = 42, h = 47},
	{id = "chest", label = "scavChest", x = 75, y = 68, w = 70, h = 52},
	{id = "stomach", label = "scavStomach", x = 80, y = 123, w = 60, h = 40},
	{id = "l_arm", label = "scavLeftArm", x = 149, y = 73, w = 28, h = 87, limb = true},
	{id = "r_arm", label = "scavRightArm", x = 43, y = 73, w = 28, h = 87, limb = true},
	{id = "l_leg", label = "scavLeftLeg", x = 113, y = 168, w = 29, h = 101, limb = true},
	{id = "r_leg", label = "scavRightLeg", x = 78, y = 168, w = 29, h = 101, limb = true}
}
local tail = {id = "tail", label = "scavTail", x = 151, y = 166, w = 34, h = 81,
	silhouette = {{0, 0}, {0.72, 0.13}, {1, 0.52}, {0.85, 0.82}, {0.43, 1}, {0.26, 0.93}, {0.60, 0.58}, {0.22, 0.23}}}
local tailed = {unpack(body)}
tailed[#tailed + 1] = tail
med.parts = tailed -- Общий порядок индексов в протоколе. У человека последний индекс отсутствует.
med.RACE_PROFILES = {
	human = {id = "human", index = 0, accent = "human", parts = body, temp = 366, pulse = 78, blood = 5000,
		rad = {warn = 240000, critical = 700000}, silhouette = {w = 220, h = 284}, panels = {},
		ecg = {{0.14, 25, 0.17}, {0.29, 55, -0.21}, {0.33, 56, 1}, {0.375, 58, -0.29}, {0.56, 12, 0.26}}},
	tailed = {id = "tailed", index = 1, accent = "tailed", parts = tailed, temp = 384, pulse = 94, blood = 4500,
		rad = {warn = 320000, critical = 920000}, silhouette = {w = 214, h = 284}, panels = {"instincts"},
		ecg = {{0.15, 23, 0.23}, {0.27, 55, -0.28}, {0.31, 56, 1.12}, {0.36, 58, -0.32}, {0.51, 15, 0.33}}}
}

function med.Race(id)
	if id == 1 then id = "tailed" end
	return med.RACE_PROFILES[id] or med.RACE_PROFILES.human
end

function med.CharacterRace(character)
	local legacy = character.GetProjectSDKSpecies and character:GetProjectSDKSpecies() or "human"
	return med.Race(character:GetData("race", legacy))
end
