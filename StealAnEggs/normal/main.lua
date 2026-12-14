local USE_LOCAL = false
local LOCAL_DIR = "StealAnEggs/normal/"
local REMOTE_BASE = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/StealAnEggs/normal/"

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local MODULE_FILES = {
	"core/services.lua",
	"core/config.lua",
	"core/helper.lua",
	"core/movement.lua",
	"core/findPath.lua",
	"tabs/home/index.lua",
	"tabs/home/training.lua",
	"tabs/home/placement.lua",
	"tabs/home/hatch.lua",
	"tabs/home/steal.lua",
	"tabs/shop/index.lua",
	"tabs/shop/upgrade.lua",
	"tabs/shop/trail.lua",
	"tabs/utils/index.lua",
	"tabs/utils/pets.lua",
	"tabs/utils/rewards.lua",
	"tabs/events/index.lua",
	"tabs/events/snowstorm.lua",
	"tabs/events/christmas.lua",
	"tabs/setting/index.lua",
	"tabs/setting/effects.lua",
	"tabs/setting/performance.lua",
	"ui/status.lua",
	"ui/ui.lua",
}

local sourceCache = {}
local fetchErrors = {}

local function preload(files)
	if USE_LOCAL then
		return
	end
	local remaining = #files
	if remaining == 0 then
		return
	end
	for _, relPath in ipairs(files) do
		task.spawn(function()
			local ok, res = pcall(game.HttpGet, game, REMOTE_BASE .. relPath, true)
			if ok and type(res) == "string" and res ~= "" then
				sourceCache[relPath] = res
			else
				fetchErrors[relPath] = res or "empty response"
			end
			remaining -= 1
		end)
	end
	while remaining > 0 do
		task.wait()
	end
end

preload(MODULE_FILES)

local function import(relPath)
	local src = sourceCache[relPath]
	if src == nil then
		if fetchErrors[relPath] ~= nil then
			error("Failed to fetch " .. relPath .. ": " .. tostring(fetchErrors[relPath]))
		end
		if USE_LOCAL and type(isfile) == "function" and type(readfile) == "function" and isfile(LOCAL_DIR .. relPath) then
			src = readfile(LOCAL_DIR .. relPath)
		else
			src = game:HttpGet(REMOTE_BASE .. relPath, true)
		end
		sourceCache[relPath] = src
	end
	return assert(loadstring(src, relPath))()
end

local services = import("core/services.lua")
local config = import("core/config.lua")(services)
config.load()

local helper = import("core/helper.lua")(services)
if type(helper.startSlowRunAnim) == "function" then
	helper.startSlowRunAnim()
end
local movement = import("core/movement.lua")(services, helper)
local findPath = import("core/findPath.lua")(services, movement, helper)
local home = import("tabs/home/index.lua")(services, config, movement, helper, import)
local shop = import("tabs/shop/index.lua")(services, config, import)
local utils = import("tabs/utils/index.lua")(services, config, import)
local events = import("tabs/events/index.lua")(services, config, movement, helper, home, findPath, import)
local status = import("ui/status.lua")(services, movement)
local setting = import("tabs/setting/index.lua")(services, config, import)
local ui = import("ui/ui.lua")(services, config, home, shop, utils, status, setting, events)

if ui and type(ui.waitReady) == "function" then
	ui.waitReady(10)
end

config.runAutoStart({
	autoHatch = home.startHatchLoop,
	autoPlacement = home.startPlacementLoop,
	autoStealEgg = home.startStealLoop,
	autoSell = utils.startSellLoop,
	autoBestPets = utils.startBestPetsLoop,
	autoUpgradeHome = shop.startUpgradeHomeLoop,
	autoUpgradeTreadmill = shop.startUpgradeTreadmillLoop,
	autoBuyTrail = shop.startBuyTrailLoop,
	autoClaimRewards = utils.startClaimRewardsLoop,
	autoSnowStorm = events.startSnowStormLoop,
	autoFarmBell = events.startAutoFarmBellLoop,
	autoAdventCalendar = events.startAdventCalendarLoop,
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
	findPath = findPath,
	home = home,
	shop = shop,
	utils = utils,
	events = events,
	status = status,
	setting = setting,
	ui = ui,
}
