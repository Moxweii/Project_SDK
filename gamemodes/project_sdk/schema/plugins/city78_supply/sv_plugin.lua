local PLUGIN = PLUGIN

local roleKey = "city78SupplyRole"
local roles = {
	medic = "медик",
	warehouse = "кладовщик",
	courier = "курьер"
}
local statusNames = {
	open = "открыта",
	reserved = "зарезервирована",
	issued = "выдана",
	arrived = "доставлена",
	received = "принята",
	cancelled = "отменена",
	closed = "закрыта без приёмки"
}

local function requireRole(client, role)
	local character = client:GetCharacter()

	if not character then
		return nil, "Войдите в игру за персонажа."
	end

	if character:GetData(roleKey) ~= role then
		return nil, "Для этого действия нужна роль «" .. roles[role] .. "»."
	end

	return character
end

local function validQuantity(quantity)
	return quantity >= 1 and quantity <= 100 and quantity == math.floor(quantity)
end

local function describe(order)
	return string.format("Накладная № %d · упаковок: %d · %s", order.id, order.quantity, statusNames[order.status])
end

function PLUGIN:LoadData()
	self.supply = self:GetData({stock = 8, received = 0, orders = {}}, false, true)
end

function PLUGIN:SaveData()
	if self.supply then
		self:SetData(self.supply, false, true)
	end
end

function PLUGIN:GetReservedStock()
	local reserved = 0

	for _, order in ipairs(self.supply.orders) do
		if order.status == "reserved" then
			reserved = reserved + order.quantity
		end
	end

	return reserved
end

function PLUGIN:FindOrder(id, expectedStatus)
	if id >= 1 and id <= #self.supply.orders and id == math.floor(id) then
		local order = self.supply.orders[id]

		if expectedStatus and order.status ~= expectedStatus then
			return nil, describe(order) .. ". Требуемое состояние: " .. statusNames[expectedStatus] .. "."
		end

		return order
	end

	return nil, "Накладная с таким номером не найдена."
end

function PLUGIN:UpdateOrder(order, status)
	order.status = status
	order.updatedAt = os.time()
	self:SaveData()

	return describe(order)
end

function PLUGIN:AssignRole(_, character, role)
	role = role:lower()

	if role ~= "none" and not roles[role] then
		return "Доступные роли: medic, warehouse, courier, none."
	end

	character:SetData(roleKey, roles[role] and role)

	local player = character:GetPlayer()
	if IsValid(player) then
		player:Notify("Роль снабжения: " .. (roles[role] or "без роли") .. ".")
	end

	return character:GetName() .. " · " .. (roles[role] or "без роли")
end

function PLUGIN:Restock(_, quantity)
	if not validQuantity(quantity) then return "Укажите целое количество от 1 до 100." end

	self.supply.stock = self.supply.stock + quantity
	self:SaveData()

	return string.format("Склад пополнен на %d. На складе: %d.", quantity, self.supply.stock)
end

function PLUGIN:Request(client, quantity)
	local character, message = requireRole(client, "medic")
	if not character then return message end
	if not validQuantity(quantity) then return "Укажите целое количество от 1 до 100." end

	local orders = self.supply.orders
	local order = {
		id = #orders + 1,
		quantity = quantity,
		requestedBy = character:GetID(),
		createdAt = os.time()
	}

	orders[order.id] = order
	return self:UpdateOrder(order, "open")
end

function PLUGIN:Reserve(client, id)
	local character, message = requireRole(client, "warehouse")
	if not character then return message end

	local order, errorMessage = self:FindOrder(id, "open")
	if not order then return errorMessage end

	local available = self.supply.stock - self:GetReservedStock()
	if available < order.quantity then
		return string.format("Свободный остаток: %d. Нужно: %d.", available, order.quantity)
	end

	order.reservedBy = character:GetID()
	return self:UpdateOrder(order, "reserved")
end

function PLUGIN:Issue(client, id, courier)
	local character, message = requireRole(client, "warehouse")
	if not character then return message end

	local order, errorMessage = self:FindOrder(id, "reserved")
	if not order then return errorMessage end
	if courier:GetData(roleKey) ~= "courier" then return "У выбранного персонажа нет роли курьера." end

	self.supply.stock = self.supply.stock - order.quantity
	order.issuedBy = character:GetID()
	order.courier = courier:GetID()
	return self:UpdateOrder(order, "issued")
end

function PLUGIN:Deliver(client, id)
	local character, message = requireRole(client, "courier")
	if not character then return message end

	local order, errorMessage = self:FindOrder(id, "issued")
	if not order then return errorMessage end
	if order.courier ~= character:GetID() then return "Эта партия выдана другому курьеру." end

	return self:UpdateOrder(order, "arrived")
end

function PLUGIN:Receive(client, id)
	local character, message = requireRole(client, "medic")
	if not character then return message end

	local order, errorMessage = self:FindOrder(id, "arrived")
	if not order then return errorMessage end

	order.receivedBy = character:GetID()
	self.supply.received = self.supply.received + order.quantity
	return self:UpdateOrder(order, "received")
end

function PLUGIN:Cancel(client, id)
	local character, message = requireRole(client, "medic")
	if not character then return message end

	local order, errorMessage = self:FindOrder(id)
	if not order then return errorMessage end
	if order.requestedBy ~= character:GetID() then return "Отменить заявку может её автор." end
	if order.status ~= "open" and order.status ~= "reserved" then return describe(order) .. "." end

	return self:UpdateOrder(order, "cancelled")
end

function PLUGIN:Close(client, id)
	local order, message = self:FindOrder(id)
	if not order then return message end

	local status
	if order.status == "open" or order.status == "reserved" then
		status = "cancelled"
	elseif order.status == "issued" or order.status == "arrived" then
		status = "closed"
	else
		return describe(order) .. "."
	end

	local character = client:GetCharacter()
	order.closedBy = character and character:GetID()
	return self:UpdateOrder(order, status)
end

function PLUGIN:ShowOrder(_, id)
	local order, message = self:FindOrder(id)
	return order and describe(order) or message
end

function PLUGIN:ShowStatus(client)
	local supply = self.supply
	local reserved = self:GetReservedStock()
	client:Notify(string.format("Склад: %d шт. · свободно: %d · резерв: %d · больница приняла: %d.",
		supply.stock, supply.stock - reserved, reserved, supply.received))

	for id = #supply.orders, math.max(1, #supply.orders - 4), -1 do
		client:Notify(describe(supply.orders[id]))
	end
end
