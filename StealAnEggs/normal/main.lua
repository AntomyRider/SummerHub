local USE_LOCAL = false
local LOCAL_DIR = "StealAnEggs/normal/"
local REMOTE_BASE = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/StealAnEggs/normal/"

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local function import(fileName)
	local src
	if USE_LOCAL and type(isfile) == "function" and type(readfile) == "function" and isfile(LOCAL_DIR .. fileName) then
		src = readfile(LOCAL_DIR .. fileName)
	else
		src = game:HttpGet(REMOTE_BASE .. fileName, true)
	end
	return assert(loadstring(src, fileName))()
end

local services = import("services.lua")
local config = import("config.lua")(services)
config.load()

local helper = import("helper.lua")(services)
local movement = import("movement.lua")(services, helper)
local home = import("home.lua")(services, config, movement, helper)
local utils = import("utils.lua")(services, config)
local status = import("status.lua")(services, movement)
local setting = import("setting.lua")(services, config)
local ui = import("ui.lua")(services, config, home, utils, status, setting)

if ui and type(ui.waitReady) == "function" then
	ui.waitReady(10)
end

config.runAutoStart({
	autoHatch = home.startHatchLoop,
	autoPlacement = home.startPlacementLoop,
	autoStealEgg = home.startStealLoop,
	autoSell = utils.startSellLoop,
	autoBestPets = utils.startBestPetsLoop,
	autoUpgradeHome = utils.startUpgradeHomeLoop,
	autoUpgradeTreadmill = utils.startUpgradeTreadmillLoop,
	autoBuyTrail = utils.startBuyTrailLoop,
	autoClaimRewards = utils.startClaimRewardsLoop,
	fpsCapEnabled = setting.applyFpsCap,
	performanceBoost = setting.startPerformanceBoost,
	hideEggEffects = setting.startHideEggEffects,
	blackScreen = setting.startBlackScreen,
	autoTraining = function()
		if not config.get("autoStealEgg", false) then
			home.training()
		end
	end,
})

return {
	services = services,
	config = config,
	helper = helper,
	movement = movement,
	home = home,
	utils = utils,
	status = status,
	setting = setting,
	ui = ui,
}
