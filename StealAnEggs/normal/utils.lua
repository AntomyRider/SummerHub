return function(services, config)
	local assets = services.Modules.assets
	local saveData = services.Modules.saveData
	local basesData = services.Modules.basesData
	local treadmillsData = services.Modules.treadmillsData

	local sellSelectionRemote = services.Remotes.sellSelection
	local upgradeHomeRemote = services.Remotes.upgradeHome
	local upgradeTreadmillRemote = services.Remotes.upgradeTreadmill

	local sellRunId = 0
	local upgradeHomeRunId = 0
	local upgradeTreadmillRunId = 0

	local Utils = {}

	-- Selling
	function Utils.sellPets(runId)
		local selectedRanks = config.get("sellRank", {})
		if #selectedRanks == 0 then
			return 0
		end

		local profile = saveData.Peek()
		if type(profile) ~= "table" or type(profile.Inventory) ~= "table" then
			return 0
		end

		local rankLookup = {}
		for _, r in ipairs(selectedRanks) do
			rankLookup[r] = true
		end

		local equippedSet = {}
		if type(profile.EquippedAssets) == "table" then
			for _, uid in ipairs(profile.EquippedAssets) do
				equippedSet[uid] = true
			end
		end

		local toSell = {}
		for uid, item in pairs(profile.Inventory) do
			if type(item) == "table"
				and not equippedSet[uid]
				and item.IsFavorite ~= true
				and item.InFuse ~= true
			then
				local meta = item.Category and assets.Directory[item.Category]
				local rarity = meta and meta.Rarity and meta.Rarity.DisplayName
				if rarity and rankLookup[rarity] then
					table.insert(toSell, uid)
				end
			end
		end

		if #toSell == 0 then
			return 0
		end

		for i = 1, #toSell, 512 do
			if runId and (runId ~= sellRunId or not config.get("autoSell", false)) then
				break
			end
			local batch = {}
			table.move(toSell, i, math.min(i + 511, #toSell), 1, batch)
			sellSelectionRemote:FireServer({
				Assets = batch,
				Eggs = {},
			})
			task.wait(0.25)
		end

		return #toSell
	end

	function Utils.stopSellLoop()
		sellRunId += 1
	end

	function Utils.startSellLoop()
		sellRunId += 1
		local myRunId = sellRunId

		task.spawn(function()
			while sellRunId == myRunId and config.get("autoSell", false) do
				Utils.sellPets(myRunId)
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoSell(state)
		config.save("autoSell", state)
		if state then
			Utils.startSellLoop()
		else
			Utils.stopSellLoop()
		end
	end

	-- Upgrade Home
	function Utils.upgradeHome()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end

		local level = profile.BaseUpgradeLevel or 0
		local maxLevel = basesData.GetMaxBaseLevel()
		if level >= maxLevel then
			return false, "Max level"
		end

		local nextCfg = basesData.GetBaseConfigFor(level + 1)
		if not nextCfg or type(nextCfg.Cost) ~= "number" then
			return false, "No next tier"
		end

		if (profile.Money or 0) < nextCfg.Cost then
			return false, "Not enough money"
		end

		upgradeHomeRemote:FireServer()
		return true
	end

	function Utils.stopUpgradeHomeLoop()
		upgradeHomeRunId += 1
	end

	function Utils.startUpgradeHomeLoop()
		upgradeHomeRunId += 1
		local myRunId = upgradeHomeRunId
		task.spawn(function()
			while upgradeHomeRunId == myRunId and config.get("autoUpgradeHome", false) do
				Utils.upgradeHome()
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoUpgradeHome(state)
		config.save("autoUpgradeHome", state)
		if state then
			Utils.startUpgradeHomeLoop()
		else
			Utils.stopUpgradeHomeLoop()
		end
	end

	-- Upgrade Treadmill
	function Utils.upgradeTreadmill()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end

		local level = profile.TreadmillUpgradeLevel or 0
		local nextCfg = treadmillsData.GetByUpgradeLevel(level + 1)
		if not nextCfg or type(nextCfg._id) ~= "string" then
			return false, "Max level"
		end

		if (profile.Money or 0) < (nextCfg.Price or math.huge) then
			return false, "Not enough money"
		end

		local okCall, okUpgrade, err = pcall(function()
			return upgradeTreadmillRemote:InvokeServer(nextCfg._id)
		end)

		if okCall and okUpgrade == true then
			return true
		end
		return false, err or "Upgrade failed"
	end

	function Utils.stopUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
	end

	function Utils.startUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
		local myRunId = upgradeTreadmillRunId
		task.spawn(function()
			while upgradeTreadmillRunId == myRunId and config.get("autoUpgradeTreadmill", false) do
				Utils.upgradeTreadmill()
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoUpgradeTreadmill(state)
		config.save("autoUpgradeTreadmill", state)
		if state then
			Utils.startUpgradeTreadmillLoop()
		else
			Utils.stopUpgradeTreadmillLoop()
		end
	end

	return Utils
end
