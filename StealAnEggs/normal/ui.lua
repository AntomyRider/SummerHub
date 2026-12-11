return function(services, config, home, utils)
	local uiLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/AntomyRider/Terminal-Hub/refs/heads/main/Terminal/UI/IOS.luau", true))()

	local function selectedMapToList(selectedMap)
		local selected = {}
		for name, isSelected in pairs(selectedMap) do
			if isSelected then
				table.insert(selected, name)
			end
		end
		return selected
	end

	local main = uiLib:CreateWindow({
		title = "Summer Hub",
		icon = "124076689637243",
	})

	local farm = main:AddTab({
		title = "Home",
		icon = "home",
		category = "General",
	})

	local utilsTab = main:AddTab({
		title = "Utils",
		icon = "star",
		category = "General",
	})

	local setting = main:AddTab({
		title = "Setting",
		icon = "settings",
		category = "General",
	})

	local farmSection = farm:AddSection({
		title = "Farming",
	})

	local eggSection = farm:AddSection({
		title = "Eggs",
	})

	local sellSection = utilsTab:AddSection({
		title = "Selling",
	})

	local petsSection = utilsTab:AddSection({
		title = "Pets",
	})

	local upgradeSection = utilsTab:AddSection({
		title = "Upgrade",
	})

	local autoStealEgg = farmSection:AddToggle("autoStealEgg", {
		title = "Auto Steal Egg",
		description = "Automatically steal eggs that meet the specified conditions and return to deliver them.",
		default = config.get("autoStealEgg", false),
		callback = function(state)
			home.setAutoSteal(state)
		end,
	})

	local rank = farmSection:AddDropdown("rank", {
		title = "Select Rank Eggs",
		values = services.Constants.RANK,
		default = config.get("rank", {}),
		multi = true,
		callback = function(selectedMap)
			config.save("rank", selectedMapToList(selectedMap))
		end,
	})

	local autoTraining = farmSection:AddToggle("autoTraining", {
		title = "Auto Training",
		description = "Automatically run on the treadmill to increase Speed.",
		default = config.get("autoTraining", false),
		callback = function(state)
			home.setAutoTraining(state)
		end,
	})

	local autoPlacement = eggSection:AddToggle("autoPlacement", {
		title = "Auto Placement",
		description = "Automatically place eggs from inventory onto the Plot",
		default = config.get("autoPlacement", false),
		callback = function(state)
			home.setAutoPlacement(state)
		end,
	})

	local autoHatch = eggSection:AddToggle("autoHatch", {
		title = "Auto Hatch",
		description = "Automatically hatch fully grown eggs.",
		default = config.get("autoHatch", false),
		callback = function(state)
			home.setAutoHatch(state)
		end,
	})

	local autoSell = sellSection:AddToggle("autoSell", {
		title = "Auto Sell",
		description = "Automatic Selling System",
		default = config.get("autoSell", false),
		callback = function(state)
			utils.setAutoSell(state)
		end,
	})

	local sellRank = sellSection:AddDropdown("sellRank", {
		title = "Select Sell Rank",
		values = services.Constants.RANK,
		default = config.get("sellRank", {}),
		multi = true,
		callback = function(selectedMap)
			config.save("sellRank", selectedMapToList(selectedMap))
		end,
	})

	local autoBestPets = petsSection:AddToggle("autoBestPets", {
		title = "Auto Best Pets",
		description = "Automatically equip best pets when a higher value pet is found.",
		default = config.get("autoBestPets", false),
		callback = function(state)
			utils.setAutoBestPets(state)
		end,
	})

	local autoUpgradeHome = upgradeSection:AddToggle("autoUpgradeHome", {
		title = "Auto Upgrade Home",
		description = "Automatically upgrade home",
		default = config.get("autoUpgradeHome", false),
		callback = function(state)
			utils.setAutoUpgradeHome(state)
		end,
	})

	local autoUpgradeTreadmill = upgradeSection:AddToggle("autoUpgradeTreadmill", {
		title = "Auto Upgrade Treadmill",
		description = "Automatically upgrade Treadmill",
		default = config.get("autoUpgradeTreadmill", false),
		callback = function(state)
			utils.setAutoUpgradeTreadmill(state)
		end,
	})

	return {
		window = main,
		tabs = {
			home = farm,
			utils = utilsTab,
			setting = setting,
		},
		sections = {
			farming = farmSection,
			eggs = eggSection,
			selling = sellSection,
			pets = petsSection,
			upgrade = upgradeSection,
		},
		controls = {
			autoStealEgg = autoStealEgg,
			rank = rank,
			autoTraining = autoTraining,
			autoPlacement = autoPlacement,
			autoHatch = autoHatch,
			autoSell = autoSell,
			sellRank = sellRank,
			autoBestPets = autoBestPets,
			autoUpgradeHome = autoUpgradeHome,
			autoUpgradeTreadmill = autoUpgradeTreadmill,
		},
	}
end
