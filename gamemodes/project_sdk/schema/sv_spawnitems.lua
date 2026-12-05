local category = "wagtail_items"
local nextSpawn = setmetatable({}, {__mode = "k"})

cleanup.Register(category)

concommand.Add("wagtail_spawn_item", function(client, _, args)
	if not IsValid(client) or not client:IsPlayer() or not client:IsAdmin()
		or not client:Alive() or client:IsRestricted() then return end

	local character = client:GetCharacter()
	local id = args[1]
	local item = id and ix.item.list[id]
	if not character or #args ~= 1 or not item or item.isBase then return end
	if (nextSpawn[client] or 0) > CurTime() or hook.Run("PlayerSpawnSENT", client, "ix_item") == false then return end

	local position = client:GetItemDropPos()
	if not util.IsInWorld(position) then return end
	nextSpawn[client] = CurTime() + 0.35

	-- Используем обычный предмет Helix, чтобы он подбирался и сохранялся как игровой предмет.
	ix.item.Spawn(id, position, function(instance, entity)
		if not IsValid(entity) or not IsValid(client) or not client:IsAdmin()
			or client:GetCharacter() ~= character or not client:Alive() or client:IsRestricted() then
			instance:Remove()
			return
		end

		hook.Run("PlayerSpawnedSENT", client, entity)
		client:AddCleanup(category, entity)
		undo.Create("WagtailItem")
			undo.AddEntity(entity)
			undo.SetPlayer(client)
			undo.Finish()
	end)
end)
