return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Shop = ctx.Shop

	local saveData = services.Modules.saveData
	local basesData = services.Modules.basesData
	local treadmillsData = services.Modules.treadmillsData

	local upgradeHomeRemote = services.Remotes.upgradeHome
	local upgradeTreadmillRemote = services.Remotes.upgradeTreadmill

	local upgradeHomeRunId = 0
	local upgradeTreadmillRunId = 0

	-- Upgrade Home
	function Shop.upgradeHome()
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

	function Shop.stopUpgradeHomeLoop()
		upgradeHomeRunId += 1
	end

	function Shop.startUpgradeHomeLoop()
		upgradeHomeRunId += 1
		local myRunId = upgradeHomeRunId
		task.spawn(function()
			while upgradeHomeRunId == myRunId and config.get("autoUpgradeHome", false) do
				Shop.upgradeHome()
				task.wait(3)
			end
		end)
	end

	function Shop.setAutoUpgradeHome(state)
		config.save("autoUpgradeHome", state)
		if state then
			Shop.startUpgradeHomeLoop()
		else
			Shop.stopUpgradeHomeLoop()
		end
	end

	-- Upgrade Treadmill
	function Shop.upgradeTreadmill()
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

	function Shop.stopUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
	end

	function Shop.startUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
		local myRunId = upgradeTreadmillRunId
		task.spawn(function()
			while upgradeTreadmillRunId == myRunId and config.get("autoUpgradeTreadmill", false) do
				Shop.upgradeTreadmill()
				task.wait(3)
			end
		end)
	end

	function Shop.setAutoUpgradeTreadmill(state)
		config.save("autoUpgradeTreadmill", state)
		if state then
			Shop.startUpgradeTreadmillLoop()
		else
			Shop.stopUpgradeTreadmillLoop()
		end
	end
end
