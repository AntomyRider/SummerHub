return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local movement = ctx.movement
	local helper = ctx.helper
	local home = ctx.home
	local findPath = ctx.findPath
	local Events = ctx.Events

	local player = services.Player
	local ReplicatedStorage = services.ReplicatedStorage
	local CollectionService = services.CollectionService

	local winterBiome = services.Modules.winterBiome
	local christmasConfig = services.Modules.christmasConfig
	local christmasMonsters = services.Modules.christmasMonsters
	local christmasKit = services.Modules.christmasKit
	local adventCalendarData = services.Modules.adventCalendarData
	local claimAdventCalendar = services.Remotes.claimAdventCalendar
	local saveData = services.Modules.saveData

	local BIOME_ORDER = {
		"NutcrackerKingdom",
		"CandycaneForest",
		"ChristmasVillage",
		"KrampusCastle",
	}

	local BIOME_KEY_TO_DISPLAY = {
		NutcrackerKingdom = "Nutcracker Kingdom",
		CandycaneForest = "Candycane Forest",
		ChristmasVillage = "Christmas Village",
		KrampusCastle = "Krampus Castle",
	}

	local christmasRunId = 0
	local adventRunId = 0
	local patrolIndex = 1

	local function syncActiveHighlight()
		if home and type(home.syncActiveHighlight) == "function" then
			home.syncActiveHighlight()
			return
		end
		if helper and type(helper.setPlayerHighlight) == "function" then
			local active = config.get("autoStealEgg", false)
				or config.get("autoTraining", false)
				or config.get("autoSnowStorm", false)
				or config.get("autoFarmBell", false)
			helper.setPlayerHighlight(active)
		end
	end

	local function getHumanoid()
		local char = player.Character
		return char and char:FindFirstChildOfClass("Humanoid") or nil
	end

	local function getRoot()
		local char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart") or nil
	end

	local function isAlive()
		local hum = getHumanoid()
		local root = getRoot()
		return hum ~= nil and root ~= nil and hum.Health > 0
	end

	--- Returns the player's current Cursed Bells count from Save data.
	function Events.getCursedBells()
		if saveData and type(saveData.Peek) == "function" then
			local okPeek, saved = pcall(saveData.Peek)
			if okPeek and type(saved) == "table" and type(saved.Mining) == "table" then
				local bells = saved.Mining.CursedBells
				if type(bells) == "number" then
					return bells
				end
			end
		end
		return 0
	end

	--- Returns the configured Max Bell target (0 means unlimited).
	function Events.getMaxBell()
		local raw = config.get("maxBell", 0)
		local parsed = type(raw) == "number" and raw or services.parseNumber(tostring(raw or "0"))
		if type(parsed) ~= "number" or parsed < 0 then
			return 0
		end
		return math.floor(parsed)
	end

	--- Parses and saves the Max Bell target (supports numbers and suffixes like "500K").
	function Events.setMaxBell(value)
		local parsed = 0
		if type(value) == "number" then
			parsed = value
		elseif type(value) == "string" and value:gsub("%s+", "") ~= "" then
			parsed = services.parseNumber(value)
		end
		if type(parsed) ~= "number" or parsed < 0 then
			parsed = 0
		end
		parsed = math.floor(parsed)
		config.save("maxBell", parsed)
		return parsed
	end

	local function hasReachedMaxBell()
		local maxBell = Events.getMaxBell()
		if maxBell <= 0 then
			return false, 0, 0
		end
		local currentBells = Events.getCursedBells()
		return currentBells >= maxBell, currentBells, maxBell
	end

	--- Checks whether the player (or given Vector3) is inside ChristmasWorld and returns the zone key & display name.
	function Events.getInZones(pos)
		if helper and type(helper.getInZones) == "function" then
			return helper.getInZones(pos)
		end

		local checkingLocal = (pos == nil)
		if checkingLocal then
			local biomeAttr = (christmasConfig and christmasConfig.BiomeAttribute) or "ChristmasBiome"
			local val = player:GetAttribute(biomeAttr)
			if type(val) == "string" and val ~= "" then
				return true, val, BIOME_KEY_TO_DISPLAY[val] or val
			end
		end

		local checkPos = typeof(pos) == "Vector3" and pos or nil
		if not checkPos then
			local root = getRoot()
			checkPos = root and root.Position or nil
		end

		if checkPos and winterBiome and type(winterBiome.InLane) == "function" then
			local okLane, inLane = pcall(winterBiome.InLane, checkPos)
			if okLane and inLane == true then
				return true, "ChristmasLane", "Christmas World"
			end
		end

		if checkingLocal then
			local insideAttr = (winterBiome and winterBiome.PlayerAttributes and winterBiome.PlayerAttributes.Inside)
				or "InWinterBiome"
			if player:GetAttribute(insideAttr) == true then
				return true, "ChristmasWorld", "Christmas World"
			end
		end

		return false, nil, nil
	end

	local function isInsideChristmasWorld()
		local inside = Events.getInZones()
		return inside == true
	end

	local function isKrampusOpen()
		if winterBiome and type(winterBiome.IsKrampusOpen) == "function" then
			local ok, open = pcall(winterBiome.IsKrampusOpen)
			if ok and type(open) == "boolean" then
				return open
			end
		end
		return workspace:GetAttribute("WinterBiomeKrampusOpen") == true
	end

	local function isEligibleForChristmas()
		if not winterBiome or type(winterBiome.IsEligible) ~= "function" then
			return true
		end
		if saveData and type(saveData.Peek) == "function" then
			local okPeek, saved = pcall(saveData.Peek)
			if okPeek and type(saved) == "table" and type(saved.SpeedPower) == "number" then
				local okElig, elig = pcall(winterBiome.IsEligible, saved.SpeedPower)
				if okElig and type(elig) == "boolean" then
					return elig
				end
			end
		end
		return true
	end

	local function getPortalPosition()
		local portalName = (winterBiome and winterBiome.PortalName) or "WinterBiomePortal"
		local world = workspace:FindFirstChild("World")
		local portal = world and world:FindFirstChild(portalName)
		if portal then
			local hitbox = portal:FindFirstChild("Hitbox")
			if hitbox and hitbox:IsA("BasePart") then
				return hitbox.Position
			end
			local resolved = movement.resolvePath(portal)
			if resolved then
				return resolved
			end
		end
		return Vector3.new(537.3, 76.3, -324)
	end

	local function getBiomePosition(biomeKey)
		local xmasWorld = workspace:FindFirstChild("ChristmasWorld")
		local biomeFolder = xmasWorld and xmasWorld:FindFirstChild(biomeKey)
		if biomeFolder then
			local marker = biomeFolder:FindFirstChild("BiomeMarker", true)
			if marker and marker:IsA("BasePart") then
				return marker.Position
			end
			local bounds = biomeFolder:FindFirstChild("Bounds", true)
			if bounds and bounds:IsA("BasePart") then
				return bounds.Position
			end
		end

		local attrCf = ReplicatedStorage:GetAttribute("MiningBiome" .. tostring(biomeKey))
		if typeof(attrCf) == "CFrame" then
			return attrCf.Position
		elseif typeof(attrCf) == "Vector3" then
			return attrCf
		end

		return nil
	end

	local function getUnlockedBiomeKeys()
		local krampusOpen = isKrampusOpen()
		local list = {}
		local lookup = {}

		for _, key in ipairs(BIOME_ORDER) do
			if key ~= "KrampusCastle" or krampusOpen then
				table.insert(list, key)
				lookup[key] = true
			end
		end

		return list, lookup
	end

	local function walkTo(target, stopRadius, cancelled, timeout, indoors, extraOpts)
		if cancelled and cancelled() then
			return false
		end
		local opts = {
			avoidTreadmills = not indoors,
			dodgeTraps = false,
			noSlide = true,
		}
		if type(extraOpts) == "table" then
			for k, v in pairs(extraOpts) do
				opts[k] = v
			end
		end
		if findPath and type(findPath.moveTo) == "function" then
			return findPath.moveTo(target, stopRadius or 6, cancelled, timeout or 25, opts)
		end
		return movement.moveToAndWait(target, stopRadius or 6, false, cancelled, timeout or 25, opts)
	end

	local function getRuntimeFolder()
		if christmasKit and type(christmasKit.Runtime) == "function" then
			local ok, folder = pcall(christmasKit.Runtime)
			if ok and typeof(folder) == "Instance" then
				return folder
			end
		end
		return workspace:FindFirstChild("ChristmasEventsRuntime")
	end

	--- Returns live ChristmasWorld, biome, and monster telemetry.
	function Events.getChristmasEvents()
		local insideWorld, zoneKey, zoneName = Events.getInZones()
		local eligible = isEligibleForChristmas()
		local krampusOpen = isKrampusOpen()
		local biomeAttr = (christmasConfig and christmasConfig.BiomeAttribute) or "ChristmasBiome"
		local currentBiome = player:GetAttribute(biomeAttr) or zoneKey
		local allowedBiomes = getUnlockedBiomeKeys()

		local points, cursedBells = 0, 0
		if saveData and type(saveData.Peek) == "function" then
			local okPeek, saved = pcall(saveData.Peek)
			if okPeek and type(saved) == "table" then
				if type(saved.ChristmasEvents) == "table" and type(saved.ChristmasEvents.Points) == "number" then
					points = saved.ChristmasEvents.Points
				end
				if type(saved.Mining) == "table" and type(saved.Mining.CursedBells) == "number" then
					cursedBells = saved.Mining.CursedBells
				end
			end
		end

		local monsterCount = 0
		if christmasMonsters and type(christmasMonsters.Count) == "function" then
			local okCount, count = pcall(christmasMonsters.Count)
			if okCount and type(count) == "number" then
				monsterCount = count
			end
		end

		return {
			insideWorld = insideWorld,
			eligible = eligible,
			krampusOpen = krampusOpen,
			currentBiome = currentBiome,
			allowedBiomes = allowedBiomes,
			portalPos = getPortalPosition(),
			points = points,
			cursedBells = cursedBells,
			monsterCount = monsterCount,
		}
	end

	--- Lists currently alive streamed Christmas monsters across unlocked biomes.
	function Events.getChristmasMonsters(allowedLookup)
		if allowedLookup == nil then
			local _, unlockedLookup = getUnlockedBiomeKeys()
			allowedLookup = unlockedLookup
		end
		local root = getRoot()
		local rootPos = root and root.Position or Vector3.zero
		local kindsCfg = christmasConfig and christmasConfig.Kinds or {}
		local runtimeFolder = getRuntimeFolder()
		local results = {}

		if runtimeFolder and christmasMonsters and type(christmasMonsters.Get) == "function" then
			for _, child in ipairs(runtimeFolder:GetChildren()) do
				local monsterId = child:GetAttribute("MonsterId")
				if type(monsterId) == "number" then
					local okGet, model, centerPos = pcall(christmasMonsters.Get, monsterId)
					if okGet and model ~= nil and typeof(centerPos) == "Vector3" and centerPos.Y > -1000 then
						local kind = child.Name:gsub("^Xmas", "")
						local cfg = kindsCfg[kind]
						local biomeKey = cfg and cfg.Biome or nil
						if (not allowedLookup) or (biomeKey == nil) or allowedLookup[biomeKey] then
							local flatDist = Vector3.new(centerPos.X - rootPos.X, 0, centerPos.Z - rootPos.Z).Magnitude
							table.insert(results, {
								id = monsterId,
								kind = kind,
								displayName = (cfg and cfg.DisplayName) or kind,
								biome = biomeKey,
								radius = (cfg and cfg.Radius) or 4,
								model = model,
								position = centerPos,
								dist = flatDist,
							})
						end
					end
				end
			end
		end

		if #results == 0 and (not allowedLookup) and christmasMonsters
			and type(christmasMonsters.Nearest) == "function"
			and type(christmasMonsters.Get) == "function" then
			local okNear, nearestId = pcall(christmasMonsters.Nearest, rootPos, math.huge)
			if okNear and type(nearestId) == "number" then
				local okGet, model, centerPos = pcall(christmasMonsters.Get, nearestId)
				if okGet and model ~= nil and typeof(centerPos) == "Vector3" and centerPos.Y > -1000 then
					local kind = model.Name:gsub("^Xmas", "")
					local cfg = kindsCfg[kind]
					table.insert(results, {
						id = nearestId,
						kind = kind,
						displayName = (cfg and cfg.DisplayName) or kind,
						biome = cfg and cfg.Biome or nil,
						radius = (cfg and cfg.Radius) or 4,
						model = model,
						position = centerPos,
						dist = Vector3.new(centerPos.X - rootPos.X, 0, centerPos.Z - rootPos.Z).Magnitude,
					})
				end
			end
		end

		table.sort(results, function(a, b)
			return (a.dist or math.huge) < (b.dist or math.huge)
		end)

		return results
	end

	--- Walks into WinterBiomePortal to enter ChristmasWorld.
	function Events.enterChristmasWorld(cancelled)
		if isInsideChristmasWorld() then
			return true
		end
		if not isEligibleForChristmas() then
			services.setTask("Christmas: Locked", "Requires 2.5M Speed")
			return false
		end

		if home and type(home.exitTraining) == "function" then
			home.exitTraining()
		end
		if cancelled and cancelled() then
			return false
		end

		local portalPos = getPortalPosition()
		services.setTask("Christmas: Entering World", "Walking to Winter Portal")
		walkTo(portalPos, 2.5, cancelled, 30, false)
		if cancelled and cancelled() then
			return false
		end

		local deadline = os.clock() + 5
		while os.clock() < deadline do
			if isInsideChristmasWorld() or (cancelled and cancelled()) then
				break
			end
			local curRoot = getRoot()
			if curRoot then
				local dist = Vector3.new(portalPos.X - curRoot.Position.X, 0, portalPos.Z - curRoot.Position.Z).Magnitude
				if dist > 1.5 and dist < 20 then
					movement.moveToAndWait(portalPos, 1.5, false, function()
						return isInsideChristmasWorld() or (cancelled and cancelled())
					end, 1.5, { avoidTreadmills = true, dodgeTraps = false, noSlide = true })
				end
			end
			task.wait(0.1)
		end

		return isInsideChristmasWorld()
	end

	--- Engages a live Christmas monster at auto-swing range while rapidly swapping all Bats/Swords.
	function Events.fightChristmasMonster(monster, isStopped)
		if type(monster) ~= "table" or monster.id == nil then
			return false
		end

		local function getLivePos()
			if not christmasMonsters or type(christmasMonsters.Get) ~= "function" then
				return nil
			end
			local okGet, model, centerPos = pcall(christmasMonsters.Get, monster.id)
			if not okGet or model == nil or typeof(centerPos) ~= "Vector3" or centerPos.Y <= -1000 then
				return nil
			end
			return centerPos
		end

		local livePos = getLivePos()
		local root = getRoot()
		if not livePos or not root then
			return false
		end

		services.setTask("Christmas: Fighting", tostring(monster.displayName or monster.kind or "Monster"))

		local cycler = Events.createWeaponCycler and Events.createWeaponCycler() or nil
		local suppressAnims = Events.suppressSwingAnimations
		local engageRadius = math.clamp((monster.radius or 4) + 5.0, 7.5, 11.5)

		local function tickCombat()
			if cycler then
				cycler.step()
			end
			if suppressAnims then
				suppressAnims()
			end
		end

		local function combatCancel()
			if (isStopped and isStopped()) or (not isAlive()) or (not isInsideChristmasWorld()) or (getLivePos() == nil) then
				return true
			end
			local reached = hasReachedMaxBell()
			return reached
		end

		local deadline = os.clock() + 15
		while os.clock() < deadline and not combatCancel() do
			tickCombat()
			livePos = getLivePos()
			root = getRoot()
			if not livePos or not root then
				break
			end

			local flatDist = Vector3.new(livePos.X - root.Position.X, 0, livePos.Z - root.Position.Z).Magnitude
			if flatDist > 16 then
				walkTo(getLivePos, engageRadius, combatCancel, 12, true, {
					dynamic = true,
					onTick = tickCombat,
				})
				task.wait(0.05)
			elseif flatDist > (engageRadius + 2) then
				movement.moveToAndWait(getLivePos, engageRadius, false, combatCancel, 4, {
					dynamic = true,
					avoidTreadmills = false,
					dodgeTraps = false,
					noSlide = true,
					onTick = tickCombat,
				})
				task.wait(0.05)
			else
				movement.facePosition(livePos)
				task.wait(0.05)
			end
		end

		return true
	end

	--- Executes one outer Auto Farm Bell step (enter world, patrol unlocked biomes, fight monsters).
	function Events.autoFarmBellStep(runId)
		local function cancelled()
			return runId ~= christmasRunId or not config.get("autoFarmBell", false)
		end

		if cancelled() or not isAlive() then
			return false
		end

		if services.State.inSnowStorm == true then
			services.State.inChristmas = false
			return false
		end

		local reachedMax, currentBells, maxBell = hasReachedMaxBell()
		if reachedMax then
			if services.State.inChristmas == true then
				services.State.inChristmas = false
				movement.stopMove()
			end
			services.setTask(
				"Christmas: Max Bell Reached",
				string.format("%s / %s Bells", services.formatNumber(currentBells), services.formatNumber(maxBell))
			)
			return false
		end

		local inXmas = Events.getInZones()
		if not inXmas and movement.isCarryingEgg() then
			return false
		end

		services.State.inChristmas = true

		if not inXmas then
			local entered = Events.enterChristmasWorld(cancelled)
			return entered
		end

		local unlockedBiomes, unlockedLookup = getUnlockedBiomeKeys()
		local monsters = Events.getChristmasMonsters(unlockedLookup)

		if #monsters > 0 then
			return Events.fightChristmasMonster(monsters[1], cancelled)
		end

		if #unlockedBiomes == 0 then
			services.setTask("Christmas: Waiting", "No unlocked biomes")
			return false
		end

		patrolIndex = ((patrolIndex - 1) % #unlockedBiomes) + 1
		local biomeKey = unlockedBiomes[patrolIndex]
		patrolIndex = (patrolIndex % #unlockedBiomes) + 1

		local targetPos = getBiomePosition(biomeKey)
		if not targetPos then
			return false
		end

		services.setTask("Christmas: Searching", BIOME_KEY_TO_DISPLAY[biomeKey] or biomeKey)
		walkTo(targetPos, 24, function()
			if cancelled() or not isInsideChristmasWorld() then
				return true
			end
			return #Events.getChristmasMonsters(unlockedLookup) > 0
		end, 20, true)

		return true
	end

	--- Stops the Auto Farm Bell loop and releases movement ownership.
	function Events.stopAutoFarmBellLoop()
		christmasRunId += 1
		services.State.inChristmas = false
		movement.stopMove()
		services.setTask("Idle", "")
		syncActiveHighlight()
	end

	--- Starts the Auto Farm Bell background loop.
	function Events.startAutoFarmBellLoop()
		christmasRunId += 1
		syncActiveHighlight()
		local myRunId = christmasRunId

		task.spawn(function()
			while christmasRunId == myRunId and config.get("autoFarmBell", false) do
				if not isAlive() then
					services.State.inChristmas = false
					task.wait(0.5)
				else
					local didStep = Events.autoFarmBellStep(myRunId)
					if christmasRunId ~= myRunId or not config.get("autoFarmBell", false) then
						break
					end
					if didStep then
						task.wait(0.15)
					else
						task.wait(1.0)
					end
				end
			end
			if christmasRunId == myRunId then
				services.State.inChristmas = false
			end
		end)
	end

	--- Enables or disables Auto Farm Bell and persists config.
	function Events.setAutoFarmBell(state)
		config.save("autoFarmBell", state)
		syncActiveHighlight()
		if state then
			Events.startAutoFarmBellLoop()
		else
			Events.stopAutoFarmBellLoop()
		end
	end

	--- Checks if any Advent Calendar day or final reward is currently claimable.
	function Events.isAdventClaimable()
		if not adventCalendarData or not saveData or type(saveData.Peek) ~= "function" then
			return false, nil
		end

		local okPeek, saved = pcall(saveData.Peek)
		local advSave = okPeek and type(saved) == "table" and saved.AdventCalendar or nil
		if type(advSave) ~= "table" then
			return false, nil
		end

		local dayAttr = adventCalendarData.DayAttribute or "AdventCalendarDay"
		local today = player:GetAttribute(dayAttr)
		if type(today) ~= "number" and type(adventCalendarData.DayAt) == "function" then
			local okDay, computed = pcall(adventCalendarData.DayAt, workspace:GetServerTimeNow())
			if okDay and type(computed) == "number" then
				today = computed
			end
		end
		if type(today) ~= "number" then
			return false, nil
		end

		local totalDays = tonumber(adventCalendarData.Days) or 14
		if type(adventCalendarData.IsClaimable) == "function" then
			for day = 1, totalDays do
				local okClaim, canClaim = pcall(adventCalendarData.IsClaimable, advSave, day, today)
				if okClaim and canClaim == true then
					return true, day
				end
			end
		end

		if type(adventCalendarData.FinalReady) == "function" then
			local okFinal, ready = pcall(adventCalendarData.FinalReady, advSave)
			if okFinal and ready == true then
				return true, "Final"
			end
		end

		return false, nil
	end

	--- Claims an available Advent Calendar reward via RF/AdventCalendar/AskClaim.
	function Events.claimAdventCalendar()
		if not claimAdventCalendar then
			return false, nil
		end
		local claimable, target = Events.isAdventClaimable()
		if not claimable then
			return false, nil
		end
		local okCall, res = pcall(function()
			return claimAdventCalendar:InvokeServer()
		end)
		return (okCall and res == true), target
	end

	--- Stops the Auto Advent Calendar loop.
	function Events.stopAdventCalendarLoop()
		adventRunId += 1
	end

	--- Starts the Auto Advent Calendar background loop.
	function Events.startAdventCalendarLoop()
		adventRunId += 1
		local myRunId = adventRunId

		task.spawn(function()
			while adventRunId == myRunId and config.get("autoAdventCalendar", false) do
				Events.claimAdventCalendar()
				for _ = 1, 30 do
					if adventRunId ~= myRunId or not config.get("autoAdventCalendar", false) then
						break
					end
					task.wait(1)
				end
			end
		end)
	end

	--- Enables or disables Auto Advent Calendar and persists config.
	function Events.setAutoAdventCalendar(state)
		config.save("autoAdventCalendar", state)
		if state then
			Events.startAdventCalendarLoop()
		else
			Events.stopAdventCalendarLoop()
		end
	end
end
