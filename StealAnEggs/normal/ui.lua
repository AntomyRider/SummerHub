return function(services, config, home, utils, status)
	local uiLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/UI/Ios.lua", true))()

	local function selectedMapToList(selectedMap)
		local selected = {}
		for name, isSelected in pairs(selectedMap) do
			if isSelected then
				table.insert(selected, name)
			end
		end
		return selected
	end

	local main = uiLib:createWindow({
		title = "Summer Hub",
		icon = "124076689637243",
	})

	local statusTab = main:addTab({
		title = "Status",
		icon = "activity",
		category = "General",
	})

	local farm = main:addTab({
		title = "Home",
		icon = "home",
		category = "General",
	})

	local utilsTab = main:addTab({
		title = "Utils",
		icon = "star",
		category = "General",
	})

	local setting = main:addTab({
		title = "Setting",
		icon = "settings",
		category = "General",
	})

	local statusView = status.mount(statusTab, main)

	local farmSection = farm:addSection({
		title = "Farming",
	})

	local eggSection = farm:addSection({
		title = "Eggs",
	})

	local sellSection = utilsTab:addSection({
		title = "Selling",
	})

	local petsSection = utilsTab:addSection({
		title = "Pets",
	})

	local upgradeSection = utilsTab:addSection({
		title = "Upgrade",
	})

	local autoStealEgg = farmSection:addToggle("autoStealEgg", {
		title = "Auto Steal Egg",
		description = "Automatically steal eggs that meet the specified conditions and return to deliver them.",
		default = config.get("autoStealEgg", false),
		callback = function(state)
			home.setAutoSteal(state)
		end,
	})

	local rank = farmSection:addDropdown("rank", {
		title = "Select Rank Eggs",
		values = services.Constants.RANK,
		default = config.get("rank", {}),
		multi = true,
		callback = function(selectedMap)
			config.save("rank", selectedMapToList(selectedMap))
		end,
	})

	local autoTraining = farmSection:addToggle("autoTraining", {
		title = "Auto Training",
		description = "Automatically run on the treadmill to increase Speed.",
		default = config.get("autoTraining", false),
		callback = function(state)
			home.setAutoTraining(state)
		end,
	})

	local autoPlacement = eggSection:addToggle("autoPlacement", {
		title = "Auto Placement",
		description = "Automatically place eggs from inventory onto the Plot",
		default = config.get("autoPlacement", false),
		callback = function(state)
			home.setAutoPlacement(state)
		end,
	})

	local autoHatch = eggSection:addToggle("autoHatch", {
		title = "Auto Hatch",
		description = "Automatically hatch fully grown eggs.",
		default = config.get("autoHatch", false),
		callback = function(state)
			home.setAutoHatch(state)
		end,
	})

	local autoSell = sellSection:addToggle("autoSell", {
		title = "Auto Sell",
		description = "Automatic Selling System",
		default = config.get("autoSell", false),
		callback = function(state)
			utils.setAutoSell(state)
		end,
	})

	local sellRank = sellSection:addDropdown("sellRank", {
		title = "Select Sell Rank",
		values = services.Constants.RANK,
		default = config.get("sellRank", {}),
		multi = true,
		callback = function(selectedMap)
			config.save("sellRank", selectedMapToList(selectedMap))
		end,
	})

	local autoBestPets = petsSection:addToggle("autoBestPets", {
		title = "Auto Best Pets",
		description = "Automatically equip best pets when a higher value pet is found.",
		default = config.get("autoBestPets", false),
		callback = function(state)
			utils.setAutoBestPets(state)
		end,
	})

	local autoUpgradeHome = upgradeSection:addToggle("autoUpgradeHome", {
		title = "Auto Upgrade Home",
		description = "Automatically upgrade home",
		default = config.get("autoUpgradeHome", false),
		callback = function(state)
			utils.setAutoUpgradeHome(state)
		end,
	})

	local autoUpgradeTreadmill = upgradeSection:addToggle("autoUpgradeTreadmill", {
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
			status = statusTab,
			home = farm,
			utils = utilsTab,
			setting = setting,
		},
		sections = {
			statusGrid = statusView.grid,
			farming = farmSection,
			eggs = eggSection,
			selling = sellSection,
			pets = petsSection,
			upgrade = upgradeSection,
		},
		controls = {
			status = statusView.cards,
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
