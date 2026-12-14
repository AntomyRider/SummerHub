return function(services, config, home, shop, utils, status, setting, events)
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

	local shopTab = main:addTab({
		title = "Shop",
		icon = "store",
		category = "General",
	})

	local utilsTab = main:addTab({
		title = "Utils",
		icon = "star",
		category = "General",
	})

	local eventsTab = main:addTab({
		title = "Events",
		icon = "compass",
		category = "General",
	})

	local settingTab = main:addTab({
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

	local upgradeSection = shopTab:addSection({
		title = "Upgrade",
	})

	local trailSection = shopTab:addSection({
		title = "Trails",
	})

	local rewardsSection = utilsTab:addSection({
		title = "Rewards",
	})

	local snowStormSection = eventsTab:addSection({
		title = "SnowStorm",
	})

	local christmasSection = eventsTab:addSection({
		title = "Christmas",
	})

	local fpsSection = settingTab:addSection({
		title = "FPS Cap",
	})

	local performanceSection = settingTab:addSection({
		title = "Performance",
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
			shop.setAutoUpgradeHome(state)
		end,
	})

	local autoUpgradeTreadmill = upgradeSection:addToggle("autoUpgradeTreadmill", {
		title = "Auto Upgrade Treadmill",
		description = "Automatically upgrade Treadmill",
		default = config.get("autoUpgradeTreadmill", false),
		callback = function(state)
			shop.setAutoUpgradeTreadmill(state)
		end,
	})

	local autoBuyTrail = trailSection:addToggle("autoBuyTrail", {
		title = "Auto Buy Trail",
		description = "Automatically buy and equip better speed trails when affordable.",
		default = config.get("autoBuyTrail", false),
		callback = function(state)
			shop.setAutoBuyTrail(state)
		end,
	})

	local autoClaimRewards = rewardsSection:addToggle("autoClaimRewards", {
		title = "Auto Claim All Rewards",
		description = "Automatically claim Index, Away Earnings, Group Perk, Battlepass, and Quest rewards.",
		default = config.get("autoClaimRewards", false),
		callback = function(state)
			utils.setAutoClaimRewards(state)
		end,
	})

	local autoSnowStorm = snowStormSection:addToggle("autoSnowStorm", {
		title = "Auto SnowStorm",
		description = "Automatically check/join SnowStorm, find & dig/unlock bunkers, equip Bat/Sword, smash crates, solve puzzles, fight boss, and turn in.",
		default = config.get("autoSnowStorm", false),
		callback = function(state)
			if events and type(events.setAutoSnowStorm) == "function" then
				events.setAutoSnowStorm(state)
			end
		end,
	})

	local autoFarmBell = christmasSection:addToggle("autoFarmBell", {
		title = "Auto Farm Bell",
		description = "Enter Christmas World, patrol unlocked biomes, and fight monsters to farm Cursed Bells while rapidly swapping Bats & Swords.",
		default = config.get("autoFarmBell", false),
		callback = function(state)
			if events and type(events.setAutoFarmBell) == "function" then
				events.setAutoFarmBell(state)
			end
		end,
	})

	local defaultMaxBell = config.get("maxBell", 0)
	local maxBell = christmasSection:addInput("maxBell", {
		title = "Max Bell",
		description = "Stop Auto Farm Bell when Cursed Bells reach this target (0 = unlimited).",
		default = (type(defaultMaxBell) == "number" and defaultMaxBell > 0) and tostring(defaultMaxBell) or "",
		placeholder = "500000",
		finished = true,
		callback = function(value)
			if events and type(events.setMaxBell) == "function" then
				events.setMaxBell(value)
			end
		end,
	})

	local autoAdventCalendar = christmasSection:addToggle("autoAdventCalendar", {
		title = "Auto Advent Calendar",
		description = "Automatically claim daily Advent Calendar rewards and final reward when ready.",
		default = config.get("autoAdventCalendar", false),
		callback = function(state)
			if events and type(events.setAutoAdventCalendar) == "function" then
				events.setAutoAdventCalendar(state)
			end
		end,
	})

	local fpsCapEnabled = fpsSection:addToggle("fpsCapEnabled", {
		title = "Enable FPS Cap",
		description = "Limit client FPS to reduce CPU/GPU usage.",
		default = config.get("fpsCapEnabled", false),
		callback = function(state)
			setting.setFpsCapEnabled(state)
		end,
	})

	local fpsCap = fpsSection:addSlider("fpsCap", {
		title = "FPS Limit",
		description = "Target maximum frames per second.",
		min = 5,
		max = 240,
		rounding = 0,
		suffix = " FPS",
		default = config.get("fpsCap", 60),
		callback = function(value)
			setting.setFpsCap(value)
		end,
	})

	local performanceBoost = performanceSection:addToggle("performanceBoost", {
		title = "Performance Boost",
		description = "Clay graphics, lowest lighting/terrain quality, and disable all effects.",
		default = config.get("performanceBoost", false),
		callback = function(state)
			setting.setPerformanceBoost(state)
		end,
	})

	local hideEggEffects = performanceSection:addToggle("hideEggEffects", {
		title = "Hide Egg Effects",
		description = "Hide all egg particles, trails, lights, orbs, and highlights.",
		default = config.get("hideEggEffects", false),
		callback = function(state)
			setting.setHideEggEffects(state)
		end,
	})

	local blackScreen = performanceSection:addToggle("blackScreen", {
		title = "Black Screen",
		description = "Disable 3D rendering and show a black screen to minimize GPU usage.",
		default = config.get("blackScreen", false),
		callback = function(state)
			setting.setBlackScreen(state)
		end,
	})

	return {
		window = main,
		waitReady = function(timeout)
			if main and type(main.waitUntilReady) == "function" then
				return main:waitUntilReady(timeout)
			end
			local deadline = os.clock() + (tonumber(timeout) or 10)
			while main and main.screenGui and main.screenGui.Parent and os.clock() < deadline do
				local intro = main.screenGui:FindFirstChild("SignatureIntro")
				if not intro and main.main and main.main.Visible then
					return true
				end
				task.wait(0.05)
			end
			return true
		end,
		tabs = {
			status = statusTab,
			home = farm,
			shop = shopTab,
			utils = utilsTab,
			events = eventsTab,
			setting = settingTab,
		},
		sections = {
			statusGrid = statusView.grid,
			farming = farmSection,
			eggs = eggSection,
			selling = sellSection,
			pets = petsSection,
			upgrade = upgradeSection,
			trails = trailSection,
			rewards = rewardsSection,
			snowStorm = snowStormSection,
			christmas = christmasSection,
			fpsCap = fpsSection,
			performance = performanceSection,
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
			autoBuyTrail = autoBuyTrail,
			autoClaimRewards = autoClaimRewards,
			autoSnowStorm = autoSnowStorm,
			autoFarmBell = autoFarmBell,
			maxBell = maxBell,
			autoAdventCalendar = autoAdventCalendar,
			fpsCapEnabled = fpsCapEnabled,
			fpsCap = fpsCap,
			performanceBoost = performanceBoost,
			hideEggEffects = hideEggEffects,
			blackScreen = blackScreen,
		},
	}
end
