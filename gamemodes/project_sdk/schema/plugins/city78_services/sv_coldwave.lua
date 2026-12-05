local city = ix.wagtailCity
local cfg = city.config
local rules = cfg.coldWave
local function title() return Schema.wagtailColdWave.forecast[1] end

local function announce(message)
	city.Post(nil, message, false)
	city.Journal("Погода", message)
	for _, client in player.Iterator() do
		if client:GetCharacter() then client:Notify(message) end
	end
end

function city.IsColdWave(now)
	local wave = city.state.coldWave
	now = now or city.Now()
	return wave.starts and now >= wave.starts and now < wave.ends or false
end

function city.SyncColdWave(now)
	local active = city.IsColdWave(now)
	if GetGlobalBool("wagtailColdWave", false) ~= active then SetGlobalBool("wagtailColdWave", active) end
end

local function schedule(wave, starts)
	wave.starts, wave.ends, wave.next = starts, starts + rules.duration * cfg.day, nil
	announce("Метеосводка · «" .. title() .. "» с " .. city.CivicDate(starts)
		.. ". Семь игровых суток мороза. Запасайтесь углём и проверяйте котлы.")
end

function city.PlanColdWave()
	local wave, now = city.state.coldWave, city.Now()
	if wave.starts and now < wave.ends then return "Похолодание уже объявлено." end
	wave.lastDay = nil
	schedule(wave, now + 3600)
	return "Метеосводка опубликована. Мороз начнётся через игровой час."
end

local function finish(now, message)
	city.state.coldWave = {next = now + rules.interval * cfg.day}
	city.SyncColdWave(now)
	announce(message)
end

function city.CancelColdWave()
	if not city.state.coldWave.starts then return "Объявленного похолодания нет." end
	finish(city.Now(), "Метеосводка · режим сильного мороза отменён.")
	return "Похолодание отменено."
end

function city.TickColdWave(now)
	local wave = city.state.coldWave
	if wave.ends and now >= wave.ends then
		finish(now, "Метеосводка · «" .. title() .. "» закончился. Баня и занятия возобновляют работу.")
		return
	end
	if not wave.starts then
		if not wave.next then
			wave.next = now + rules.first * cfg.day
			city.Changed()
		elseif now >= wave.next - rules.warning * cfg.day then
			local starts = math.max(now + 3600, wave.next)
			schedule(wave, starts)
		end
	elseif city.IsColdWave(now) then
		local day = math.floor((now - wave.starts) / cfg.day)
		if day > (wave.lastDay or -1) then
			local elapsed = day - (wave.lastDay or -1)
			if not wave.lastDay then announce("Начался «" .. title() .. "». −35 °C. Баня и занятия приостановлены.") end
			wave.lastDay = day
			city.state.unrest = math.min(100, city.state.unrest + elapsed * rules.unrest)
			city.Changed()
		end
	end
	city.SyncColdWave(now)
end

function city.ColdWaveNotice()
	local wave = city.state.coldWave
	local now = city.Now()
	if city.IsColdWave(now) then
		return "«" .. title() .. "» · −35 °C · до " .. city.CivicDate(wave.ends) .. ". Баня закрыта."
	end
	if wave.starts and now < wave.starts then
		return "Метеопредупреждение · «" .. title() .. "» с " .. city.CivicDate(wave.starts) .. "."
	end
end

function city.BathClosure()
	if city.IsColdWave() then return "Баня закрыта на время сильных морозов." end
	local hour = city.Hour()
	if hour < 8 or hour >= 21 then return "Баня открыта с 08:00 до 21:00." end
	if city.state.infrastructure.water < 15 then return "Баня закрыта из-за водоснабжения." end
end
