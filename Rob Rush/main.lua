-- Constants.
local USE_LOCAL = true
local LOCAL_DIR = "Rob Rush/"
local REMOTE_BASE = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/Rob%20Rush/"

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Clean up previous execution when re-running.
if shared and shared.RobRush and type(shared.RobRush.destroy) == "function" then
	pcall(shared.RobRush.destroy)
end

-- Fetch remote source via custom request function with HttpGet fallback.
local function httpGet(url)
	local requestFn = request or http_request or (syn and syn.request)
	if type(requestFn) == "function" then
		local ok, response = pcall(requestFn, {
			Url = url,
			Method = "GET",
		})
		if ok and type(response) == "table" and type(response.Body) == "string" and response.Body ~= "" then
			return response.Body
		end
	end

	return game:HttpGet(url, true)
end

local function import(relPath)
	local src = nil
	if USE_LOCAL and type(isfile) == "function" and type(readfile) == "function" then
		local localPath = LOCAL_DIR .. relPath
		if isfile(localPath) then
			src = readfile(localPath)
		elseif isfile(relPath) then
			src = readfile(relPath)
		end
	end

	if src == nil then
		src = httpGet(REMOTE_BASE .. relPath)
	end

	return assert(loadstring(src, relPath))()
end

local function onInitializeError(err)
	warn("[RobRush] Failed to initialize:", err)
	warn(debug.traceback())
end

local function initializeScript()
	local services = import("core/services.lua")
	local threads = import("core/thread.lua")(services)
	services.Threads = threads
	local config = import("core/config.lua")(services)
	config.load()
	services.Config = config
	local esp = import("functions/esp.lua")(services)
	local recoil = import("functions/recoil.lua")(services)
	local spread = import("functions/spread.lua")(services)
	local tracers = import("functions/tracers.lua")(services)
	local aimbot = import("functions/aimbot.lua")(services)
	local aura = import("functions/aura.lua")(services, tracers)
	local fpsBoost = import("functions/fpsboost.lua")(services)
	local targetHud = import("functions/targethud.lua")(services)
	local autoRoot = import("functions/autoroot.lua")(services)
	local autoSell = import("functions/autosell.lua")(services)
	local itemHud = import("functions/itemhud.lua")(services)
	local instantEquip = import("functions/instantequip.lua")(services)
	local autoEquip = import("functions/autoequip.lua")(services)
	local autoReload = import("functions/autoreload.lua")(services)
	local fireCooldown = import("functions/firecooldown.lua")(services)
	local noStun = import("functions/nostun.lua")(services)
	local noFallDamage = import("functions/nofalldamage.lua")(services)
	local noKnockback = import("functions/noknockback.lua")(services)
	local playerMod = import("functions/player.lua")(services)
	local vehicleFly = import("functions/vehiclefly.lua")(services)
	local vehicleTune = import("functions/vehicletune.lua")(services)

	-- Apply saved config to modules before building the UI.
	esp.setEnabled(config.get("espPlayers", false))
	tracers.setEnabled(config.get("bulletTracers", false))
	recoil.setEnabled(config.get("noRecoil", false))
	spread.setEnabled(config.get("noSpread", false))
	noStun.setEnabled(config.get("noStun", false))
	noFallDamage.setEnabled(config.get("noFallDamage", false))
	noKnockback.setEnabled(config.get("noKnockback", false))
	if config.get("walkSpeed") ~= nil then
		playerMod.setWalkSpeed(config.get("walkSpeed"))
	end
	if config.get("jumpHeight") ~= nil then
		playerMod.setJumpHeight(config.get("jumpHeight"))
	end
	vehicleFly.setSpeed(config.get("vehicleFlySpeed", 100))
	vehicleFly.setEnabled(config.get("vehicleFly", false))
	vehicleTune.setSpeedPercent(config.get("vehicleSpeedBoost", 120))
	vehicleTune.setAccelPercent(config.get("vehicleAccel", 150))
	vehicleTune.setGripPercent(config.get("vehicleGrip", 150))
	vehicleTune.setEnabled(config.get("vehicleTune", false))
	instantEquip.setEnabled(config.get("instantEquip", false))
	autoEquip.setEnabled(config.get("autoEquip", false))
	autoReload.setEnabled(config.get("autoReload", false))
	fireCooldown.setPercent(config.get("fireCooldown", 100))
	aimbot.setLockMode(config.get("aimLockMode", "On Shoot"))
	aimbot.setTargetPart(config.get("aimTargetPart", "Head"))
	aimbot.setFovRadius(config.get("fovRadius", 150))
	aimbot.setShowFov(config.get("showFov", false))
	aimbot.setShowLaser(config.get("showLaser", false))
	aimbot.setEnabled(config.get("silentAim", false))
	aura.setTargetPart(config.get("aimTargetPart", "Head"))
	aura.setRange(config.get("auraRange", 80))
	aura.setPriority(config.get("auraPriority", "Lowest HP"))
	aura.setEnabled(config.get("auraShooting", false))
	targetHud.setEnabled(config.get("showTarget", false))
	fpsBoost.setEnabled(config.get("fpsBoost", false))
	autoRoot.setAutoReplace(config.get("autoReplace", true))
	autoRoot.setAutoHold(config.get("autoHold", false))
	autoRoot.setRange(config.get("rootRange", 8))
	autoRoot.setFilter(config.get("rootFilter", "All"))
	autoRoot.setMinValue(config.get("rootMinValue", 0))
	autoRoot.setEnabled(config.get("autoRoot", false))
	autoSell.setFilter(config.get("sellFilter", "Valuables"))
	autoSell.setKeepLimit("smg", config.get("keepSmgAmmo", 120))
	autoSell.setKeepLimit("ar", config.get("keepArAmmo", 120))
	autoSell.setKeepLimit("pistol", config.get("keepPistolAmmo", 60))
	autoSell.setKeepLimit("sg", config.get("keepSgAmmo", 32))
	autoSell.setKeepLimit("meds", config.get("keepMeds", 3))
	autoSell.setKeepLimit("armor", config.get("keepArmor", 3))
	autoSell.setEnabled(config.get("autoSell", false))
	itemHud.setEnabled(config.get("itemsHud", false))

	local ui = import("ui/ui.lua")(services, esp, recoil, spread, tracers, aimbot, aura, fpsBoost, targetHud, autoRoot, autoSell, itemHud, instantEquip, autoEquip, autoReload, fireCooldown, noStun, noFallDamage, noKnockback, playerMod, vehicleFly, vehicleTune, config, import)

	local function destroy()
		if esp and type(esp.destroy) == "function" then
			esp.destroy()
		end
		if recoil and type(recoil.destroy) == "function" then
			recoil.destroy()
		end
		if spread and type(spread.destroy) == "function" then
			spread.destroy()
		end
		if tracers and type(tracers.destroy) == "function" then
			tracers.destroy()
		end
		if aimbot and type(aimbot.destroy) == "function" then
			aimbot.destroy()
		end
		if aura and type(aura.destroy) == "function" then
			aura.destroy()
		end
		if fpsBoost and type(fpsBoost.destroy) == "function" then
			fpsBoost.destroy()
		end
		if targetHud and type(targetHud.destroy) == "function" then
			targetHud.destroy()
		end
		if autoRoot and type(autoRoot.destroy) == "function" then
			autoRoot.destroy()
		end
		if autoSell and type(autoSell.destroy) == "function" then
			autoSell.destroy()
		end
		if itemHud and type(itemHud.destroy) == "function" then
			itemHud.destroy()
		end
		if instantEquip and type(instantEquip.destroy) == "function" then
			instantEquip.destroy()
		end
		if autoEquip and type(autoEquip.destroy) == "function" then
			autoEquip.destroy()
		end
		if autoReload and type(autoReload.destroy) == "function" then
			autoReload.destroy()
		end
		if fireCooldown and type(fireCooldown.destroy) == "function" then
			fireCooldown.destroy()
		end
		if noStun and type(noStun.destroy) == "function" then
			noStun.destroy()
		end
		if noFallDamage and type(noFallDamage.destroy) == "function" then
			noFallDamage.destroy()
		end
		if noKnockback and type(noKnockback.destroy) == "function" then
			noKnockback.destroy()
		end
		if playerMod and type(playerMod.destroy) == "function" then
			playerMod.destroy()
		end
		if vehicleFly and type(vehicleFly.destroy) == "function" then
			vehicleFly.destroy()
		end
		if vehicleTune and type(vehicleTune.destroy) == "function" then
			vehicleTune.destroy()
		end
		if ui and type(ui.destroy) == "function" then
			ui.destroy()
		end
		if threads and type(threads.destroy) == "function" then
			threads.destroy()
		end
	end

	local instance = {
		services = services,
		threads = threads,
		config = config,
		esp = esp,
		recoil = recoil,
		spread = spread,
		tracers = tracers,
		aimbot = aimbot,
		aura = aura,
		fpsBoost = fpsBoost,
		targetHud = targetHud,
		autoRoot = autoRoot,
		autoSell = autoSell,
		itemHud = itemHud,
		instantEquip = instantEquip,
		autoEquip = autoEquip,
		autoReload = autoReload,
		fireCooldown = fireCooldown,
		noStun = noStun,
		noFallDamage = noFallDamage,
		noKnockback = noKnockback,
		player = playerMod,
		vehicleFly = vehicleFly,
		vehicleTune = vehicleTune,
		ui = ui,
		destroy = destroy,
	}

	if shared then
		shared.RobRush = instance
	end

	return instance
end

local ok, result = xpcall(initializeScript, onInitializeError)
if ok then
	return result
end
