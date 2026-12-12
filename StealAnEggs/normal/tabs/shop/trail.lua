return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Shop = ctx.Shop

	local saveData = services.Modules.saveData
	local trailsData = services.Modules.trailsData

	local buyTrailRemote = services.Remotes.buyTrail
	local equipTrailRemote = services.Remotes.equipTrail

	local buyTrailRunId = 0

	-- Auto Buy Trail
	function Shop.buyBestTrail()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end
		if not trailsData or type(trailsData.Directory) ~= "table" then
			return false, "No trails data"
		end

		local owned = type(profile.TrailInventory) == "table" and profile.TrailInventory or {}
		local equipped = profile.EquippedTrail
		local money = tonumber(profile.Money) or 0

		local shopTrails = {}
		for _, cfg in pairs(trailsData.Directory) do
			if type(cfg) == "table" and cfg.DisplayInShop == true and type(cfg.Price) == "number" then
				table.insert(shopTrails, cfg)
			end
		end

		table.sort(shopTrails, function(a, b)
			local multA = a.SpeedMultiplier or 0
			local multB = b.SpeedMultiplier or 0
			if multA ~= multB then
				return multA > multB
			end
			return (a.Price or 0) > (b.Price or 0)
		end)

		local bestOwned = nil
		for _, cfg in ipairs(shopTrails) do
			if owned[cfg._id] == true or equipped == cfg._id then
				bestOwned = cfg
				break
			end
		end

		local bestBuyable = nil
		for _, cfg in ipairs(shopTrails) do
			if owned[cfg._id] ~= true and money >= cfg.Price then
				if not bestOwned or (cfg.SpeedMultiplier or 0) > (bestOwned.SpeedMultiplier or 0) then
					bestBuyable = cfg
				end
				break
			end
		end

		if bestBuyable then
			local okCall, okBuy, err = pcall(function()
				return buyTrailRemote:InvokeServer(bestBuyable._id)
			end)
			if okCall and okBuy == true then
				if equipTrailRemote then
					pcall(function()
						return equipTrailRemote:InvokeServer(bestBuyable._id)
					end)
				end
				return true, bestBuyable._id
			end
			return false, err or "Buy trail failed"
		elseif bestOwned and equipped ~= bestOwned._id and equipTrailRemote then
			local okCall, okEquip = pcall(function()
				return equipTrailRemote:InvokeServer(bestOwned._id)
			end)
			return okCall and okEquip == true, bestOwned._id
		end

		return false, "No better affordable trail"
	end

	function Shop.stopBuyTrailLoop()
		buyTrailRunId += 1
	end

	function Shop.startBuyTrailLoop()
		buyTrailRunId += 1
		local myRunId = buyTrailRunId
		task.spawn(function()
			while buyTrailRunId == myRunId and config.get("autoBuyTrail", false) do
				Shop.buyBestTrail()
				task.wait(3)
			end
		end)
	end

	function Shop.setAutoBuyTrail(state)
		local enabled = state == true
		config.save("autoBuyTrail", enabled)
		if enabled then
			Shop.startBuyTrailLoop()
		else
			Shop.stopBuyTrailLoop()
		end
	end
end
