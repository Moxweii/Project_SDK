local currency = ix.currency
local balanceKey = "wagtailKopeks"
-- Тарифы плагинов вычисляются при загрузке, до sh_schema.lua.
if currency.Set then currency.Set("₽", "рубль", "рубли", currency.model) end
currency.cashLimit = 21474836.47
currency.balanceLimit = 2147483647.99

function currency.ToMinor(amount)
	if type(amount) ~= "number" or amount ~= amount or math.abs(amount) > 9000000000000 then return end
	local cents = math.floor(math.abs(amount) * 100 + 0.50000001)
	return amount < 0 and -cents or cents
end

function currency.FromMinor(cents) return cents / 100 end

function currency.RoundAmount(amount)
	local cents = currency.ToMinor(amount)
	return cents and currency.FromMinor(cents)
end

function currency.ParseAmount(input)
	if type(input) ~= "string" then return currency.RoundAmount(input) end
	input = input:match("^%s*(.-)%s*$")
	if #input > 16 then return end
	local whole, fractional = input:match("^(%d+)[,.](%d%d?)$")
	if not whole then
		whole = input:match("^(%d+)$")
		if not whole then return end
	end
	if #whole > 13 then return end
	local cents = tonumber(whole) * 100
	if fractional then cents = cents + tonumber(fractional) * (#fractional == 1 and 10 or 1) end
	if cents > 900000000000000 then return end
	return currency.FromMinor(cents)
end

function currency.Get(amount)
	local cents = currency.ToMinor(tonumber(amount)) or 0
	local absolute = math.abs(cents)
	return string.format("%s%d,%02d ₽", cents < 0 and "-" or "", math.floor(absolute / 100), absolute % 100)
end

-- Целые рубли остаются в штатной колонке Helix. Остаток сохраняется в той же записи.
function currency.EncodeBalance(amount, data)
	local cents = currency.ToMinor(amount) or 0
	local whole = math.floor(cents / 100)
	local payload = {}
	if type(data) == "table" then
		for key, value in pairs(data) do payload[key] = value end
	end
	local remainder = cents - whole * 100
	payload[balanceKey] = remainder ~= 0 and remainder or nil
	return whole, payload
end

function currency.DecodeBalance(whole, data)
	whole = tonumber(whole) or 0
	local cents = data and data[balanceKey]
	if type(cents) == "number" and cents >= 0 and cents < 100 and cents == math.floor(cents) then
		whole = (math.floor(whole) * 100 + cents) / 100
	end
	if data then data[balanceKey] = nil end
	return whole
end
