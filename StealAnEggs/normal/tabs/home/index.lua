return function(services, config, movement, helper, import)
	local player = services.Player
	local eggState = services.Modules.eggState
	local assets = services.Modules.assets
	local areasData = services.Modules.areasData
	local guardsData = services.Modules.guardsData
	local eggRecords = services.Modules.eggRecords
	local gameplayBalance = services.Modules.gameplayBalance

	local biomeKgRangeCache = {}

	local Home = {}

	local function syncActiveHighlight()
		if helper and type(helper.setPlayerHighlight) == "function" then
			local active = config.get("autoStealEgg", false)
				or config.get("autoTraining", false)
				or config.get("autoSnowStorm", false)
				or config.get("autoFarmBell", false)
			helper.setPlayerHighlight(active)
		end
	end
	Home.syncActiveHighlight = syncActiveHighlight

	function Home.getAreaMinSpeed(areaId)
		local cfg = areasData.Directory[areaId]
		local guardCfg = cfg and cfg.GuardId and guardsData.Directory[cfg.GuardId] or nil
		local guardWalkSpeed = guardCfg and guardCfg.WalkSpeed or nil

		local guardAreas = workspace:FindFirstChild("World")
			and workspace.World:FindFirstChild("Areas")
			and workspace.World.Areas:FindFirstChild("GuardAreas")
		local areaModel = guardAreas and guardAreas:FindFirstChild(areaId)
		local sign = areaModel and areaModel:FindFirstChild("RequiredSpeedSign")

		local speedText = nil
		if sign then
			for _, d in ipairs(sign:GetDescendants()) do
				if d:IsA("TextLabel") and d.Name == "Speed" and d.Text ~= "" then
					speedText = d.Text
					break
				end
			end
		end

		local escapeAttr = areaModel and areaModel:GetAttribute("GuardEscapeSpeeds")
		local escapeWalkSpeed = (typeof(escapeAttr) == "Vector2" and escapeAttr.Y) or guardWalkSpeed
		return {
			minSpeed = speedText and services.parseNumber(speedText) or 0,
			minSpeedText = speedText,
			guardSpeed = guardWalkSpeed,
			escapeSpeed = escapeWalkSpeed,
		}
	end

	function Home.getWeightEggs(target)
		local function calcKg(category, scale)
			if type(category) ~= "string" or type(scale) ~= "number" then
				return 0
			end
			local ok, kg = pcall(eggRecords.WeightKgForScale, category, scale)
			return ok and kg or 0
		end
		if type(target) == "string" then
			local rec = eggState.ReadFieldEgg(target)
			return rec and calcKg(rec.AssetCategory, rec.AssetScale) or 0
		end
		if type(target) == "table" then
			local category = target.AssetCategory or target.name
			local scale = target.AssetScale or target.scale
			if (not category or not scale) and (target.Uid or target.eggId) then
				local rec = eggState.ReadFieldEgg(target.Uid or target.eggId)
				if rec then
					category = rec.AssetCategory
					scale = rec.AssetScale
				end
			end
			return calcKg(category, scale)
		end
		local snapshot = eggState.ReadFieldEggs()
		local result = {}
		for _, egg in ipairs(snapshot.Records) do
			table.insert(result, {
				eggId = egg.Uid,
				area = egg.AreaId,
				name = egg.AssetCategory,
				scale = egg.AssetScale,
				weight = calcKg(egg.AssetCategory, egg.AssetScale),
			})
		end

		table.sort(result, function(a, b)
			return a.weight > b.weight
		end)

		return result
	end

	function Home.getEggs()
		local snapshot = eggState.ReadFieldEggs()
		local result = {}
		for _, egg in ipairs(snapshot.Records) do
			if egg.State ~= "Claimed" and not (egg.State == "Carried" and egg.CarrierUserId == player.UserId) then
				local meta = assets.Directory[egg.AssetCategory]
				local rarity = meta and meta.Rarity and meta.Rarity.DisplayName or "Unknown"
				local rank = meta and meta.Rarity and meta.Rarity.Rank or 0
				local livePos = helper and helper.getEggPosition(egg.Uid)
				local worldType, isEvent, worldName = nil, false, nil
				if helper and type(helper.currentWorlds) == "function" then
					worldType, isEvent, worldName = helper.currentWorlds(egg)
				end
				table.insert(result, {
					area = egg.AreaId,
					name = egg.AssetCategory,
					rarity = rarity,
					rank = rank,
					scale = egg.AssetScale,
					weight = Home.getWeightEggs(egg),
					position = livePos or egg.BottomCFrame.Position,
					eggId = egg.Uid,
					state = egg.State,
					world = worldType,
					isEvent = isEvent,
					worldName = worldName,
				})
			end
		end
		return result
	end

	function Home.getAreas()
		local guardAreas = workspace:FindFirstChild("World")
			and workspace.World:FindFirstChild("Areas")
			and workspace.World.Areas:FindFirstChild("GuardAreas")
		local list = {}
		for id, cfg in pairs(areasData.Directory) do
			local ok, order = pcall(areasData.GetProgressionOrder, cfg)
			local model = guardAreas and guardAreas:FindFirstChild(id) or nil

			table.insert(list, {
				id = id,
				name = cfg.DisplayName or id,
				order = (ok and order) or 999,
				config = cfg,
				model = model,
				bounds = model and model:FindFirstChild("Bounds") or nil,
				exitPoint = model and model:FindFirstChild("ClosestExitPoint") or nil,
			})
		end
		table.sort(list, function(a, b)
			return a.order < b.order
		end)
		return list
	end

	function Home.getBiomeEggKgRange(areaId)
		if biomeKgRangeCache[areaId] then
			return biomeKgRangeCache[areaId]
		end

		local areaCfg = areasData.Directory[areaId]
		local minKg, maxKg = math.huge, 0

		if areaCfg and areaCfg.DropTable then
			for _, entry in ipairs(areaCfg.DropTable) do
				local meta = assets.Directory[entry[1]]
				local kg = meta and meta.Egg and meta.Egg.WeightKg
				if type(kg) == "number" then
					if kg < minKg then minKg = kg end
					if kg > maxKg then maxKg = kg end
				end
			end
		end

		if minKg == math.huge then
			minKg, maxKg = 1, 10
		end

		local range = { min = minKg * 0.8, max = maxKg * 3 }
		biomeKgRangeCache[areaId] = range
		return range
	end

	function Home.calSpeed(egg, margin)
		if type(egg) ~= "table" or not egg.area then
			return nil
		end
		local penalty = gameplayBalance.CarryPenalty
		local minMalus = penalty.MIN_MALUS_RATIO or 0.04
		local maxMalus = (penalty.MAX_CARRY_SLOWDOWN_BY_BIOME and penalty.MAX_CARRY_SLOWDOWN_BY_BIOME[egg.area])
			or penalty.MAX_CARRY_SLOWDOWN
			or 0.33
		local curvePower = penalty.CURVE_POWER or 1.2

		local meta = assets.Directory[egg.name]
		local baseEggKg = (meta and meta.Egg and meta.Egg.WeightKg) or 1
		local scale = egg.scale or 1
		local effectiveKg = baseEggKg * math.max(scale, 0.002)

		local range = Home.getBiomeEggKgRange(egg.area)
		local alpha = math.clamp((effectiveKg - range.min) / math.max(range.max - range.min, 0.001), 0, 1)

		local slowdown = minMalus + (maxMalus - minMalus) * (alpha ^ curvePower)
		local baseSpeed = movement.getMySpeed()
		local carrySpeed = baseSpeed * (1 - slowdown)
		local worstSpeed = baseSpeed * (1 - maxMalus)

		local areaSpeed = Home.getAreaMinSpeed(egg.area)
		local escapeSpeed = areaSpeed.escapeSpeed or areaSpeed.guardSpeed or 0
		local reqSpeed = escapeSpeed * (margin or 1.05)

		return {
			canSteal = escapeSpeed > 0 and carrySpeed >= reqSpeed,
			safeWorstCase = escapeSpeed > 0 and worstSpeed >= reqSpeed,
			baseSpeed = baseSpeed,
			carrySpeed = carrySpeed,
			worstSpeed = worstSpeed,
			requiredSpeed = reqSpeed,
			slowdown = slowdown,
			maxSlowdown = maxMalus,
		}
	end

	function Home.findBestTargetEgg(worldFilter)
		local selectedRanks = config.get("rank", {})
		local rankLookup = {}
		for _, r in ipairs(selectedRanks) do
			rankLookup[r] = true
		end
		local filterByRank = #selectedRanks > 0

		local hasWorldCheck = helper and type(helper.currentWorlds) == "function"
		local targetWorld = worldFilter
		if targetWorld == nil and hasWorldCheck then
			targetWorld = helper.currentWorlds()
		end

		local candidates = {}
		for _, egg in ipairs(Home.getEggs()) do
			local eggWorld = egg.world or (hasWorldCheck and helper.currentWorlds(egg) or nil)
			local worldMatches = (targetWorld == nil) or (eggWorld == targetWorld)
			if worldMatches and ((not filterByRank) or rankLookup[egg.rarity]) then
				local check = Home.calSpeed(egg)
				if check and check.canSteal then
					egg.speedInfo = check
					table.insert(candidates, egg)
				end
			end
		end

		table.sort(candidates, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return (a.weight or 0) > (b.weight or 0)
		end)

		return candidates[1]
	end

	local ctx = {
		services = services,
		config = config,
		movement = movement,
		helper = helper,
		Home = Home,
		syncActiveHighlight = syncActiveHighlight,
	}

	import("tabs/home/training.lua")(ctx)
	import("tabs/home/placement.lua")(ctx)
	import("tabs/home/hatch.lua")(ctx)
	import("tabs/home/steal.lua")(ctx)

	return Home
end
