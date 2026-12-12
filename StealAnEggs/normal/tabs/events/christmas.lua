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
	local saveData = services.Modules.saveData

	local BIOME_ORDER = {
		"NutcrackerKingdom",
		"CandycaneForest",
		"ChristmasVillage",
		"KrampusCastle",
	}

	local BIOME_DISPLAY_TO_KEY = {
		["Nutcracker Kingdom"] = "NutcrackerKingdom",
		["Candycane Forest"] = "CandycaneForest",
		["Christmas Village"] = "ChristmasVillage",
		["Krampus Castle"] = "KrampusCastle",
	}

	local BIOME_KEY_TO_DISPLAY = {
		NutcrackerKingdom = "Nutcracker Kingdom",
		CandycaneForest = "Candycane Forest",
		ChristmasVillage = "Christmas Village",
		KrampusCastle = "Krampus Castle",
	}

	local christmasRunId = 0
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
				or config.get("autoChristmasMonsters", false)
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

	local function isInsideChristmasWorld()
		local insideAttr = (winterBiome and winterBiome.PlayerAttributes and winterBiome.PlayerAttributes.Inside)
			or "InWinterBiome"
		return player:GetAttribute(insideAttr) == true
	end

	local function isKrampusOpen()
		if winterBiome and type(winterBiome.IsKrampusOpen) == "function" then
			local ok, open = pcall(winterBiome.IsKrampusOpen)
			if ok and type(open) == "boolean" then
				return open
			end
		end
		return ReplicatedStorage:GetAttribute("WinterBiomeKrampusOpen") == true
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

	local function getAllowedBiomeKeys()
		local krampusOpen = isKrampusOpen()
		local selected = config.get("christmasBiomes", {})
		local list = {}
		local seen = {}

		if type(selected) == "table" and #selected > 0 then
			for _, label in ipairs(selected) do
				local key = BIOME_DISPLAY_TO_KEY[label] or label
				if BIOME_KEY_TO_DISPLAY[key] and not seen[key] then
					if key ~= "KrampusCastle" or krampusOpen then
						seen[key] = true
						table.insert(list, key)
					end
				end
			end
		end

		if #list == 0 then
			for _, key in ipairs(BIOME_ORDER) do
				if key ~= "KrampusCastle" or krampusOpen then
					table.insert(list, key)
				end
			end
		end

		local lookup = {}
		for _, key in ipairs(list) do
			lookup[key] = true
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

	local function isOrbitBlocked(fromPos, toPos)
		if typeof(fromPos) ~= "Vector3" or typeof(toPos) ~= "Vector3" then
			return false
		end
		local flatDir = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
		if flatDir.Magnitude <= 0.1 then
			return false
		end
		local exclude = {}
		local char = player.Character
		if char then
			table.insert(exclude, char)
		end
		for _, folderName in ipairs({ "ChristmasEventsRuntime", "BountyFx", "Transient" }) do
			local folder = workspace:FindFirstChild(folderName)
			if folder then
				table.insert(exclude, folder)
			end
		end
		if CollectionService then
			for _, tagged in ipairs(CollectionService:GetTagged("BatAutoSwing")) do
				table.insert(exclude, tagged)
			end
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.RespectCanCollide = true
		rayParams.FilterDescendantsInstances = exclude

		local probe = flatDir.Unit * math.min(5.5, flatDir.Magnitude)
		return workspace:Raycast(Vector3.new(fromPos.X, fromPos.Y + 2, fromPos.Z), probe, rayParams) ~= nil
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
		local insideWorld = isInsideChristmasWorld()
		local eligible = isEligibleForChristmas()
		local krampusOpen = isKrampusOpen()
		local biomeAttr = (christmasConfig and christmasConfig.BiomeAttribute) or "ChristmasBiome"
		local currentBiome = player:GetAttribute(biomeAttr)
		local allowedBiomes = getAllowedBiomeKeys()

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

	--- Lists currently alive streamed Christmas monsters, filtered by allowed biome keys when provided.
	function Events.getChristmasMonsters(allowedLookup)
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

	--- Circles around a live Christmas monster at auto-swing range while rapidly swapping all Bats/Swords.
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

		local function tickCombat()
			if cycler then
				cycler.step()
			end
			if suppressAnims then
				suppressAnims()
			end
		end

		local flatDist = Vector3.new(livePos.X - root.Position.X, 0, livePos.Z - root.Position.Z).Magnitude
		if flatDist > 16 then
			walkTo(getLivePos, 10, function()
				return (isStopped and isStopped()) or (not isAlive()) or (not isInsideChristmasWorld()) or (getLivePos() == nil)
			end, 14, true, {
				dynamic = true,
				onTick = tickCombat,
			})

			livePos = getLivePos()
			root = getRoot()
			if not livePos or not root or (isStopped and isStopped()) or (not isAlive()) or (not isInsideChristmasWorld()) then
				return true
			end
		end

		local orbitRadius = math.clamp((monster.radius or 4) + 5.0, 7.5, 11.5)
		local orbitAngle = math.atan2(root.Position.Z - livePos.Z, root.Position.X - livePos.X)
		local orbitDir = 1
		local lastFlipAt = 0
		local lastTickAt = os.clock()

		tickCombat()

		local function orbitTargetFn()
			local curRoot = getRoot()
			local hum = getHumanoid()
			local mPos = getLivePos()
			if not curRoot or not hum or hum.Health <= 0 or not mPos then
				return nil
			end

			local now = os.clock()
			local dt = math.clamp(now - lastTickAt, 1 / 120, 0.1)
			lastTickAt = now

			local walkSpeed = math.max(28, hum.WalkSpeed)
			local angularSpeed = math.clamp((walkSpeed * 0.65) / orbitRadius, 2.2, 4.0)
			orbitAngle += orbitDir * angularSpeed * dt

			local desired = Vector3.new(
				mPos.X + math.cos(orbitAngle) * orbitRadius,
				curRoot.Position.Y,
				mPos.Z + math.sin(orbitAngle) * orbitRadius
			)
			if isOrbitBlocked(curRoot.Position, desired) and (now - lastFlipAt) > 0.35 then
				orbitDir = -orbitDir
				lastFlipAt = now
				orbitAngle += orbitDir * angularSpeed * dt * 2
				desired = Vector3.new(
					mPos.X + math.cos(orbitAngle) * orbitRadius,
					curRoot.Position.Y,
					mPos.Z + math.sin(orbitAngle) * orbitRadius
				)
			end
			return desired
		end

		local function orbitCancel()
			if (isStopped and isStopped()) or (not isAlive()) or (not isInsideChristmasWorld()) then
				return true
			end
			local mPos = getLivePos()
			local curRoot = getRoot()
			if not mPos or not curRoot then
				return true
			end
			local d = Vector3.new(mPos.X - curRoot.Position.X, 0, mPos.Z - curRoot.Position.Z).Magnitude
			return d > 28
		end

		movement.moveToAndWait(orbitTargetFn, 0.5, false, orbitCancel, 12, {
			dynamic = true,
			avoidTreadmills = false,
			dodgeTraps = false,
			noSlide = true,
			noStop = true,
			cancelNoStop = true,
			canArrive = function()
				return false
			end,
			onTick = tickCombat,
		})

		return true
	end

	--- Executes one outer Christmas monster-farming step (enter world, patrol biomes, orbit-kill monsters).
	function Events.christmasStep(runId)
		local function cancelled()
			return runId ~= christmasRunId or not config.get("autoChristmasMonsters", false)
		end

		if cancelled() or not isAlive() then
			return false
		end

		if services.State.inSnowStorm == true then
			services.State.inChristmas = false
			return false
		end

		if not isInsideChristmasWorld() and movement.isCarryingEgg() then
			return false
		end

		services.State.inChristmas = true

		if not isInsideChristmasWorld() then
			local entered = Events.enterChristmasWorld(cancelled)
			return entered
		end

		local allowedBiomes, allowedLookup = getAllowedBiomeKeys()
		local monsters = Events.getChristmasMonsters(allowedLookup)

		if #monsters > 0 then
			return Events.fightChristmasMonster(monsters[1], cancelled)
		end

		if #allowedBiomes == 0 then
			services.setTask("Christmas: Waiting", "No unlocked biomes selected")
			return false
		end

		patrolIndex = ((patrolIndex - 1) % #allowedBiomes) + 1
		local biomeKey = allowedBiomes[patrolIndex]
		patrolIndex = (patrolIndex % #allowedBiomes) + 1

		local targetPos = getBiomePosition(biomeKey)
		if not targetPos then
			return false
		end

		services.setTask("Christmas: Searching", BIOME_KEY_TO_DISPLAY[biomeKey] or biomeKey)
		walkTo(targetPos, 24, function()
			if cancelled() or not isInsideChristmasWorld() then
				return true
			end
			return #Events.getChristmasMonsters(allowedLookup) > 0
		end, 20, true)

		return true
	end

	--- Stops the Auto Christmas Monsters loop and releases movement ownership.
	function Events.stopChristmasLoop()
		christmasRunId += 1
		services.State.inChristmas = false
		movement.stopMove()
		services.setTask("Idle", "")
		syncActiveHighlight()
	end

	--- Starts the Auto Christmas Monsters background loop.
	function Events.startChristmasLoop()
		christmasRunId += 1
		syncActiveHighlight()
		local myRunId = christmasRunId

		task.spawn(function()
			while christmasRunId == myRunId and config.get("autoChristmasMonsters", false) do
				if not isAlive() then
					services.State.inChristmas = false
					task.wait(0.5)
				else
					local didStep = Events.christmasStep(myRunId)
					if christmasRunId ~= myRunId or not config.get("autoChristmasMonsters", false) then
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

	--- Enables or disables Auto Christmas Monsters and persists config.
	function Events.setAutoChristmasMonsters(state)
		config.save("autoChristmasMonsters", state)
		syncActiveHighlight()
		if state then
			Events.startChristmasLoop()
		else
			Events.stopChristmasLoop()
		end
	end
end
