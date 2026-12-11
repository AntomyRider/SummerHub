return function(services, config, home, utils, movement)
	local uiLib = loadstring(game:HttpGet("https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/UI/Ios.lua", true))()
	local saveData = services.Modules.saveData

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

	local statusGrid = statusTab:addGrid({
		title = "Status",
		columns = 2,
		gap = 10,
		cardHeight = 78,
	})

	local moneyCard = statusGrid:addCard("money", {
		label = "MONEY",
		value = "$0",
		mono = true,
		icon = "trophy",
		span = 1,
	})

	local speedCard = statusGrid:addCard("speed", {
		label = "SPEED",
		value = "0.0",
		mono = true,
		icon = "flame",
		span = 1,
	})

	local taskCard = statusGrid:addCard("task", {
		label = "TASK",
		value = "Idle",
		subtext = "Standing by",
		dot = true,
		dotColor = Color3.fromRGB(48, 209, 88),
		icon = "activity",
		span = 2,
		height = 84,
		wrap = true,
	})

	task.spawn(function()
		local green = Color3.fromRGB(48, 209, 88)
		local amber = Color3.fromRGB(245, 158, 11)
		local blue = Color3.fromRGB(59, 130, 246)

		while main.screenGui and main.screenGui.Parent do
			local profile = saveData.Peek()
			local money = type(profile) == "table" and tonumber(profile.Money) or 0
			moneyCard:setValue("$" .. services.formatNumber(money))

			local spd = movement and movement.getMySpeed and movement.getMySpeed() or 0
			speedCard:setValue(string.format("%.1f", spd))
			speedCard:setSubText(services.State.onTreadmill and "On Treadmill" or "")

			local taskName = services.State.currentTask or "Idle"
			local taskDetail = services.State.taskDetail or ""
			local dotColor = blue
			if taskName == "Idle" then
				dotColor = green
			elseif taskName == "Training" or taskName == "Waiting for Eggs" then
				dotColor = amber
			end

			taskCard:setValue(taskName)
			taskCard:setSubText(taskDetail ~= "" and taskDetail or "Standing by")
			taskCard:setDot(dotColor)

			task.wait(0.5)
		end
	end)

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
			statusGrid = statusGrid,
			farming = farmSection,
			eggs = eggSection,
			selling = sellSection,
			pets = petsSection,
			upgrade = upgradeSection,
		},
		controls = {
			money = moneyCard,
			speed = speedCard,
			task = taskCard,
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
