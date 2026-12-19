return function(services)
	-- Constants.
	local ROOT_FOLDER = "Summer"
	local GAME_FOLDER = "Summer/Rob Rush"

	local httpService = services.HttpService
	local localPlayer = services.getPlayer and services.getPlayer() or services.Player
	local playerName = (localPlayer and localPlayer.Name) or "Default"
	local configPath = GAME_FOLDER .. "/" .. playerName .. ".json"

	local defaultConfig = {
		espPlayers = false,
		bulletTracers = false,
		noRecoil = false,
		noSpread = false,
		noStun = false,
		noFallDamage = false,
		noKnockback = false,
		vehicleFly = false,
		vehicleFlySpeed = 100,
		vehicleTune = false,
		vehicleSpeedBoost = 120,
		vehicleAccel = 150,
		vehicleGrip = 150,
		instantEquip = false,
		autoEquip = false,
		autoReload = false,
		fireCooldown = 100,
		silentAim = false,
		aimLockMode = "On Shoot",
		aimTargetPart = "Head",
		showFov = false,
		showTarget = false,
		showLaser = false,
		fovRadius = 150,
		auraShooting = false,
		auraRange = 80,
		auraPriority = "Lowest HP",
		fpsBoost = false,
		itemsHud = false,
		autoRoot = false,
		autoSell = false,
		sellFilter = "Valuables",
		keepSmgAmmo = 120,
		keepArAmmo = 120,
		keepPistolAmmo = 60,
		keepSgAmmo = 32,
		keepMeds = 3,
		keepArmor = 3,
		autoReplace = true,
		autoHold = false,
		rootRange = 8,
		rootFilter = "All",
		rootMinValue = 0,
	}

	-- State.
	local Config = {}
	local configCache = nil

	local function copyTable(tbl)
		local out = {}
		for k, v in pairs(tbl) do
			out[k] = type(v) == "table" and copyTable(v) or v
		end
		return out
	end

	local function ensureFolders()
		if type(isfolder) ~= "function" or type(makefolder) ~= "function" then
			return
		end
		if not isfolder(ROOT_FOLDER) then
			pcall(makefolder, ROOT_FOLDER)
		end
		if not isfolder(GAME_FOLDER) then
			pcall(makefolder, GAME_FOLDER)
		end
	end

	---Load saved configuration from Summer/Rob Rush/<playerName>.json.
	function Config.load()
		local cfg = copyTable(defaultConfig)
		if type(isfile) == "function" and type(readfile) == "function" and isfile(configPath) then
			local okRead, raw = pcall(readfile, configPath)
			if okRead and type(raw) == "string" and raw ~= "" then
				local okDecode, decoded = pcall(httpService.JSONDecode, httpService, raw)
				if okDecode and type(decoded) == "table" then
					for k, v in pairs(decoded) do
						cfg[k] = v
					end
				end
			end
		end
		configCache = cfg
		return cfg
	end

	---Return a cached config value (or the full config table when key is nil).
	function Config.get(key, defaultValue)
		if not configCache then
			Config.load()
		end
		if key == nil then
			return configCache
		end
		local value = configCache[key]
		if value == nil then
			return defaultValue
		end
		return value
	end

	---Update one or more config keys and persist them to disk.
	function Config.save(keyOrTable, value)
		if not configCache then
			Config.load()
		end

		if type(keyOrTable) == "table" then
			for k, v in pairs(keyOrTable) do
				configCache[k] = v
			end
		elseif keyOrTable ~= nil then
			configCache[keyOrTable] = value
		end

		if type(writefile) ~= "function" then
			return false
		end

		ensureFolders()

		local okEncode, encoded = pcall(httpService.JSONEncode, httpService, configCache)
		if not okEncode then
			return false
		end
		return pcall(writefile, configPath, encoded)
	end

	---Reset all settings to defaults and persist to disk.
	function Config.reset()
		configCache = copyTable(defaultConfig)
		return Config.save()
	end

	---Return the config file path for the current player.
	function Config.getPath()
		return configPath
	end

	return Config
end
