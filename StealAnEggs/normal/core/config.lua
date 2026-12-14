return function(services)
	local http = services.HttpService
	local player = services.Player

	local ConFolder = "SummerHub"
	local ConPath = ConFolder .. "/" .. player.Name .. ".json"

	local defaultCon = {
		autoStealEgg = false,
		autoTraining = false,
		autoPlacement = false,
		autoHatch = false,
		autoSell = false,
		autoBestPets = false,
		autoUpgradeHome = false,
		autoUpgradeTreadmill = false,
		fpsCapEnabled = false,
		fpsCap = 60,
		performanceBoost = false,
		hideEggEffects = false,
		blackScreen = false,
		autoBuyTrail = false,
		autoClaimRewards = false,
		autoSnowStorm = false,
		autoFarmBell = false,
		maxBell = 0,
		autoAdventCalendar = false,
		sellRank = {},
		rank = {},
	}

	local conCache = nil

	local function copyTable(tbl)
		local out = {}
		for k, v in pairs(tbl) do
			out[k] = type(v) == "table" and copyTable(v) or v
		end
		return out
	end

	local Config = {}

	function Config.runAutoStart(autoStart)
		if type(autoStart) ~= "table" then
			return
		end
		for key, fn in pairs(autoStart) do
			if Config.get(key) == true and type(fn) == "function" then
				fn()
			end
		end
	end

	function Config.load(autoStart)
		local cfg = copyTable(defaultCon)
		if type(isfile) == "function" and type(readfile) == "function" and isfile(ConPath) then
			local okRead, raw = pcall(readfile, ConPath)
			if okRead and type(raw) == "string" and raw ~= "" then
				local okDecode, decoded = pcall(http.JSONDecode, http, raw)
				if okDecode and type(decoded) == "table" then
					for k, v in pairs(decoded) do
						cfg[k] = v
					end
				end
			end
		end
		conCache = cfg

		if type(autoStart) == "table" then
			Config.runAutoStart(autoStart)
		end

		return cfg
	end

	function Config.get(key, defaultValue)
		if not conCache then
			Config.load()
		end
		if key == nil then
			return conCache
		end
		local value = conCache[key]
		if value == nil then
			return defaultValue
		end
		return value
	end

	function Config.save(keyOrTable, value)
		if not conCache then
			Config.load()
		end
		if type(keyOrTable) == "table" then
			for k, v in pairs(keyOrTable) do
				conCache[k] = v
			end
		elseif keyOrTable ~= nil then
			conCache[keyOrTable] = value
		end
		if type(writefile) ~= "function" then
			return false
		end
		if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(ConFolder) then
			pcall(makefolder, ConFolder)
		end
		local okEncode, encoded = pcall(http.JSONEncode, http, conCache)
		if not okEncode then
			return false
		end
		return pcall(writefile, ConPath, encoded)
	end

	return Config
end
