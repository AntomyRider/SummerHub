return function(services, config, movement, helper)
	local player = services.Player
	local RunService = services.RunService
	local stealRemote = services.Remotes.steal
	local exitTreadmillRemote = services.Remotes.exitTreadmill

	local eggState = services.Modules.eggState
	local assets = services.Modules.assets
	local areasData = services.Modules.areasData
	local guardsData = services.Modules.guardsData
	local eggRecords = services.Modules.eggRecords
	local areaEggSlotIdentity = services.Modules.areaEggSlotIdentity
	local gameplayBalance = services.Modules.gameplayBalance
	local placedEggRenderer = services.Modules.placedEggRenderer

	local stealRunId = 0
	local placementRunId = 0
	local hatchRunId = 0
	local biomeKgRangeCache = {}

	local Home = {}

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

	function Home.findBestTargetEgg()
		local selectedRanks = config.get("rank", {})
		local rankLookup = {}
		for _, r in ipairs(selectedRanks) do
			rankLookup[r] = true
		end
		local filterByRank = #selectedRanks > 0

		local candidates = {}
		for _, egg in ipairs(Home.getEggs()) do
			if (not filterByRank) or rankLookup[egg.rarity] then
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

	-- Training
	function Home.training()
		local myPlot = movement.getMyPlot()
		if myPlot then
			services.setTask("Training", "Running on treadmill")
			return movement.moveTo(myPlot:FindFirstChild("TreadmillBottom") or myPlot)
		end
		return false
	end

	function Home.exitTraining()
		if not services.State.onTreadmill and not movement.isNearTreadmill() then
			return false
		end

		movement.stopMove()
		local ok, didExit = pcall(function()
			return exitTreadmillRemote:InvokeServer()
		end)

		if ok and didExit then
			services.State.onTreadmill = false
			task.wait(0.2)
			return true
		end

		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if services.State.onTreadmill and humanoid then
			humanoid.Jump = true
			task.wait(0.2)
		end
		return false
	end

	function Home.setAutoTraining(state)
		config.save("autoTraining", state)
		if state then
			if not config.get("autoStealEgg", false) then
				Home.training()
			end
		elseif not config.get("autoStealEgg", false) then
			movement.stopMove()
			services.setTask("Idle", "")
		end
	end

	-- Placement
	function Home.placements(runId, allowMove)
		if movement.isCarryingEgg() then
			return 0
		end

		local _, plotInfo = movement.getMyPlot()
		if not plotInfo or not plotInfo.PetArea or not plotInfo.CenterPoint then
			return 0
		end

		local myEggs = eggState.ReadOwnerEggs(player.UserId)
		if type(myEggs) ~= "table" then
			return 0
		end

		local maxPlaced = (gameplayBalance.EggInventory and gameplayBalance.EggInventory.MAX_PLACED_EGGS) or 30
		local placedCount = 0
		local placedLocalPositions = {}
		local unplaced = {}

		for uid, rec in pairs(myEggs) do
			if type(rec) == "table" then
				if rec.Placement ~= nil then
					placedCount += 1
					if typeof(rec.Placement.LocalCFrame) == "CFrame" then
						table.insert(placedLocalPositions, rec.Placement.LocalCFrame.Position)
					end
				else
					local meta = assets.Directory[rec.AssetCategory]
					local rank = meta and meta.Rarity and meta.Rarity.Rank or 0
					table.insert(unplaced, {
						uid = uid,
						rank = rank,
						weight = Home.getWeightEggs(rec),
					})
				end
			end
		end

		if placedCount >= maxPlaced or #unplaced == 0 then
			return 0
		end

		services.setTask("Placing Eggs", string.format("%d/%d placed", placedCount, maxPlaced))

		local function cancelled()
			if not config.get("autoPlacement", false) then
				return true
			end
			if runId and runId ~= placementRunId then
				return true
			end
			return false
		end

		if not movement.isAtMyPlot() then
			if allowMove == false then
				return 0
			end

			Home.exitTraining()
			if cancelled() then
				return 0
			end

			local startArea = movement.getStartArea()
			if startArea and movement.isInGuardAreas() then
				local atStart = movement.moveToAndWait(startArea, 6, true, cancelled, 25)
				if not atStart or cancelled() then
					return 0
				end
			end

			local atPlot = movement.moveToAndWait(plotInfo.PetArea, 8, true, cancelled, 25)
			if not atPlot or cancelled() or not movement.isAtMyPlot() then
				return 0
			end
		end

		table.sort(unplaced, function(a, b)
			if a.rank ~= b.rank then
				return a.rank > b.rank
			end
			return (a.weight or 0) > (b.weight or 0)
		end)

		local petArea = plotInfo.PetArea
		local centerPoint = plotInfo.CenterPoint
		local halfX = petArea.Size.X * 0.42
		local halfZ = petArea.Size.Z * 0.42
		local surfaceY = petArea.Size.Y * 0.5

		local function pickLocalCFrame()
			local fallback = nil
			for _ = 1, 20 do
				local rx = (math.random() * 2 - 1) * halfX
				local rz = (math.random() * 2 - 1) * halfZ
				local worldPos = (petArea.CFrame * CFrame.new(rx, surfaceY, rz)).Position
				local localCF = centerPoint.CFrame:ToObjectSpace(CFrame.new(worldPos))
				fallback = localCF

				local tooClose = false
				for _, pos in ipairs(placedLocalPositions) do
					local dx = localCF.Position.X - pos.X
					local dz = localCF.Position.Z - pos.Z
					if (dx * dx + dz * dz) < 36 then
						tooClose = true
						break
					end
				end

				if not tooClose then
					return localCF
				end
			end
			return fallback
		end

		local placedNow = 0
		for _, item in ipairs(unplaced) do
			if placedCount >= maxPlaced or cancelled() or not movement.isAtMyPlot() then
				break
			end

			local placed = false
			for _ = 1, 3 do
				local localCF = pickLocalCFrame()
				local okCall, okPlace = pcall(eggState.PlantEgg, item.uid, localCF, 0)
				if okCall and okPlace then
					placed = true
					placedCount += 1
					placedNow += 1
					table.insert(placedLocalPositions, localCF.Position)
					break
				end
				task.wait(0.1)
			end

			if placed then
				task.wait(0.25)
			end
		end

		if placedNow > 0 then
			pcall(placedEggRenderer.Refresh)
		end

		return placedNow
	end

	function Home.stopPlacementLoop()
		placementRunId += 1
	end

	function Home.startPlacementLoop()
		placementRunId += 1
		local myRunId = placementRunId

		task.spawn(function()
			while placementRunId == myRunId and config.get("autoPlacement", false) do
				local stealOn = config.get("autoStealEgg", false)
				local placedNow = Home.placements(myRunId, not stealOn)

				if placedNow > 0 and not stealOn and config.get("autoTraining", false) then
					Home.training()
				end

				task.wait(2)
			end
		end)
	end

	function Home.setAutoPlacement(state)
		config.save("autoPlacement", state)
		if state then
			Home.startPlacementLoop()
		else
			Home.stopPlacementLoop()
		end
	end

	-- Hatch
	function Home.hatchEggs(runId)
		local myEggs = eggState.ReadOwnerEggs(player.UserId)
		if type(myEggs) ~= "table" then
			return 0
		end

		local hatched = 0
		for uid, rec in pairs(myEggs) do
			if runId and (runId ~= hatchRunId or not config.get("autoHatch", false)) then
				break
			end

			if type(rec) == "table" and rec.Placement ~= nil then
				local okReady, isReady = pcall(eggState.IsReadyToHatch, uid)
				if okReady and isReady then
					services.setTask("Hatching Eggs", "Hatching ready eggs")
					local okBegin, began = pcall(eggState.BeginHatch, uid)
					if okBegin and began then
						pcall(eggState.FinishHatch, uid)
						hatched += 1
						task.wait(0.2)
					end
				end
			end
		end

		if hatched > 0 then
			pcall(placedEggRenderer.Refresh)
		end

		return hatched
	end

	function Home.stopHatchLoop()
		hatchRunId += 1
	end

	function Home.startHatchLoop()
		hatchRunId += 1
		local myRunId = hatchRunId

		task.spawn(function()
			while hatchRunId == myRunId and config.get("autoHatch", false) do
				Home.hatchEggs(myRunId)
				task.wait(1.5)
			end
		end)
	end

	function Home.setAutoHatch(state)
		config.save("autoHatch", state)
		if state then
			Home.startHatchLoop()
		else
			Home.stopHatchLoop()
		end
	end

	-- Steal Egg
	local function buildCarryPayload(eggId)
		local slotKey = nil
		if areaEggSlotIdentity and areaEggSlotIdentity.LooksLikeFirstAreaUid(eggId) then
			local rec = eggState.ReadFieldEgg(eggId)
			if rec and rec.AreaId and rec.NestId then
				slotKey = areaEggSlotIdentity.SlotKey(rec.AreaId, rec.NestId)
			end
		end
		return { Uid = eggId, FirstAreaSlotKey = slotKey }
	end

	local function computePickupPoint(eggPos, exitPos, rec)
		local safeDir = Vector3.new(-1, 0, 0)
		if exitPos then
			local flatDelta = Vector3.new(exitPos.X - eggPos.X, 0, exitPos.Z - eggPos.Z)
			if flatDelta.Magnitude > 0.05 then
				safeDir = flatDelta.Unit
			end
		end

		local eggHalfRadius = (rec and typeof(rec.BoundsSize) == "Vector3")
			and (math.max(rec.BoundsSize.X, rec.BoundsSize.Z) * 0.5)
			or 0
		local standOffset = math.clamp(4.6 + eggHalfRadius * 0.35, 4.6, 6.2)
		return eggPos + safeDir * standOffset, safeDir, standOffset
	end

	local function invokeCarryFast(eggId, escapePos, cancelled)
		local payload = buildCarryPayload(eggId)

		if escapePos then
			movement.facePosition(escapePos)
		end

		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and not root.Anchored and root.AssemblyMass < math.huge then
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end

		local carryStateConfirmed = movement.isCarryingEgg()
		local invokeDone = false
		local invokeOk = false
		local invokeReason = nil

		local carryConn = nil
		if not carryStateConfirmed and eggState.CarryChanged and typeof(eggState.CarryChanged.Connect) == "function" then
			carryConn = eggState.CarryChanged:Connect(function(state)
				if type(state) == "table" and state.IsCarrying == true then
					carryStateConfirmed = true
				end
			end)
		end

		task.spawn(function()
			local okCall, okRes, reason = pcall(function()
				return stealRemote:InvokeServer(payload)
			end)
			invokeOk = okCall and (okRes == true)
			if not okCall then
				invokeReason = tostring(okRes)
			elseif type(reason) == "string" then
				invokeReason = reason
			end
			invokeDone = true
		end)

		local deadline = os.clock() + 0.8
		while os.clock() < deadline do
			if movement.isCarryingEgg() then
				carryStateConfirmed = true
			end
			if carryStateConfirmed or invokeDone or (cancelled and cancelled()) then
				break
			end
			RunService.Heartbeat:Wait()
		end

		if carryConn then
			carryConn:Disconnect()
			carryConn = nil
		end

		if movement.isCarryingEgg() then
			carryStateConfirmed = true
		end

		return (carryStateConfirmed or invokeOk), carryStateConfirmed, invokeReason
	end

	function Home.stealEgg(runId)
		local function cancelled()
			return runId ~= stealRunId or not config.get("autoStealEgg", false)
		end

		local startArea = movement.getStartArea()

		if movement.isCarryingEgg() then
			services.setTask("Delivering Egg", "Returning to safe zone")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local exitTarget = movement.getNearestStartAreaPos(root and root.Position) or startArea
			if exitTarget then
				movement.moveToAndWait(exitTarget, 6, false, function()
					return cancelled() or not movement.isCarryingEgg()
				end, 30, {
					noStop = true,
					dodgeTraps = true,
					fastLaunch = true,
				})
			end
			if not cancelled() and movement.isCarryingEgg() then
				movement.returnHome(true, cancelled)
			end
			if not movement.isCarryingEgg() and movement.isInGuardAreas() then
				movement.waitUntilStanding(cancelled)
			end
			return true
		end

		local target = Home.findBestTargetEgg()
		if not target then
			return false
		end

		services.setTask(
			"Stealing " .. tostring(target.rarity) .. " Egg",
			string.format("%s (%.1f kg) • %s", tostring(target.name), target.weight or 0, tostring(target.area))
		)

		Home.exitTraining()
		if cancelled() then
			return false
		end

		if startArea and not movement.isInGuardAreas() then
			local entryPos = movement.getNearestStartAreaPos(target.position) or startArea
			local atStart = movement.moveToAndWait(entryPos, 6, false, cancelled, 20, { noStop = true })
			if not atStart or cancelled() then
				return false
			end
		end

		local function getLiveEggInfo()
			if helper then
				local info = helper.trackEgg(target.eggId)
				return info and info.position or nil, info ~= nil and info.stealable == true, info and info.record or nil
			end
			local rec = eggState.ReadFieldEgg(target.eggId)
			if type(rec) ~= "table" then
				return nil, false, nil
			end
			local pos = typeof(rec.BottomCFrame) == "CFrame" and rec.BottomCFrame.Position or nil
			local stealable = (rec.State == "Slot" or rec.State == "Dropped")
			return pos, stealable, rec
		end

		local startAreaPos = startArea and startArea:GetPivot().Position or nil
		local function resolveExitPos(fromPos)
			return movement.getNearestStartAreaPos(fromPos) or startAreaPos
		end

		local function eggStandTarget()
			local eggPos, _, rec = getLiveEggInfo()
			if not eggPos then
				return nil
			end
			local exitPos = resolveExitPos(eggPos)
			if not exitPos then
				return eggPos
			end
			local standPos = computePickupPoint(eggPos, exitPos, rec)
			return standPos
		end

		local moveOptions = {
			dynamic = true,
			dodgeTraps = false,
			noStop = true,
			canArrive = function()
				local _, stealable = getLiveEggInfo()
				return stealable
			end,
			arriveCheck = function(rootPos, standPos, distToStand, nextStep)
				local eggPos = getLiveEggInfo()
				local refPos = eggPos or standPos
				local distToEgg = Vector3.new(refPos.X - rootPos.X, 0, refPos.Z - rootPos.Z).Magnitude
				if distToEgg <= 7.2 then
					return true, nil
				end
				if distToStand <= math.max(1.8, nextStep) then
					return true, standPos
				end
				return false, nil
			end,
		}

		local arrived = movement.moveToAndWait(eggStandTarget, 1.8, false, function()
			if cancelled() or movement.isCarryingEgg() then
				return true
			end
			if helper then
				return not helper.isEggTrackable(target.eggId)
			end
			return eggState.ReadFieldEgg(target.eggId) == nil
		end, 30, moveOptions)

		if cancelled() then
			return false
		end
		if not arrived and not movement.isCarryingEgg() then
			return true
		end

		local carrySpeed = target.speedInfo and target.speedInfo.carrySpeed or nil
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local rootPos = root and root.Position or target.position
		local exitPos = resolveExitPos(rootPos) or startArea
		local escapeAim = (helper and exitPos and typeof(exitPos) == "Vector3")
			and helper.getDodgePosition(rootPos, exitPos, carrySpeed)
			or exitPos

		local grabbed, sawCarryTrue = false, false
		if movement.isCarryingEgg() then
			grabbed = true
			sawCarryTrue = true
		else
			grabbed, sawCarryTrue = invokeCarryFast(target.eggId, escapeAim, cancelled)
			if not grabbed and not cancelled() then
				local eggPos, stillStealable = getLiveEggInfo()
				if stillStealable and eggPos then
					local closeExit = resolveExitPos(eggPos)
					local _, safeDir = computePickupPoint(eggPos, closeExit, nil)
					local closerPos = eggPos + safeDir * 2.0
					local closerArrived = movement.moveToAndWait(closerPos, 1.5, true, function()
						if cancelled() or movement.isCarryingEgg() then
							return true
						end
						local _, okSteal = getLiveEggInfo()
						return not okSteal
					end, 1.5, { dodgeTraps = false })

					if cancelled() then
						return false
					end
					if closerArrived or movement.isCarryingEgg() then
						if movement.isCarryingEgg() then
							grabbed = true
							sawCarryTrue = true
						else
							root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
							rootPos = root and root.Position or closerPos
							exitPos = resolveExitPos(rootPos) or startArea
							escapeAim = (helper and exitPos and typeof(exitPos) == "Vector3")
								and helper.getDodgePosition(rootPos, exitPos, carrySpeed)
								or exitPos
							grabbed, sawCarryTrue = invokeCarryFast(target.eggId, escapeAim, cancelled)
						end
					end
				end
			end
		end

		if cancelled() then
			return false
		end
		if not grabbed then
			if movement.isInGuardAreas() then
				movement.waitUntilStanding(cancelled)
			end
			return true
		end

		root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		rootPos = root and root.Position or target.position
		exitPos = resolveExitPos(rootPos) or startArea

		if exitPos then
			services.setTask("Delivering " .. tostring(target.rarity) .. " Egg", "Returning to StartArea")
			local escapeStartedAt = os.clock()
			movement.moveToAndWait(exitPos, 6, false, function()
				local carryingNow = movement.isCarryingEgg()
				if carryingNow then
					sawCarryTrue = true
				end
				if cancelled() then
					return true
				end
				if not carryingNow and (sawCarryTrue or (os.clock() - escapeStartedAt) > 0.45) then
					return true
				end
				return false
			end, 30, {
				noStop = true,
				dodgeTraps = true,
				fastLaunch = true,
				maxLaunchSpeed = carrySpeed,
			})
		end

		if not movement.isCarryingEgg() then
			if movement.isInGuardAreas() then
				movement.waitUntilStanding(cancelled)
			end
			return true
		end

		if not cancelled() and movement.isCarryingEgg() then
			movement.returnHome(true, cancelled)
		end

		return true
	end

	function Home.stopStealLoop()
		stealRunId += 1
		movement.stopMove()
		services.setTask("Idle", "")
	end

	function Home.startStealLoop()
		stealRunId += 1
		local myRunId = stealRunId

		task.spawn(function()
			while stealRunId == myRunId and config.get("autoStealEgg", false) do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")

				if not humanoid or humanoid.Health <= 0 then
					task.wait(0.5)
				else
					local didSteal = Home.stealEgg(myRunId)
					if stealRunId ~= myRunId or not config.get("autoStealEgg", false) then
						break
					end

					if config.get("autoPlacement", false) and not movement.isInGuardAreas() and not movement.isCarryingEgg() then
						Home.placements(nil, true)
						if stealRunId ~= myRunId or not config.get("autoStealEgg", false) then
							break
						end
					end

					if not didSteal then
						if config.get("autoTraining", false) then
							Home.training()
						else
							services.setTask("Waiting for Eggs", "No eligible egg available")
						end
						task.wait(1)
					else
						task.wait(0.2)
					end
				end
			end
		end)
	end

	function Home.setAutoSteal(state)
		config.save("autoStealEgg", state)
		if state then
			Home.startStealLoop()
		else
			Home.stopStealLoop()
			if config.get("autoTraining", false) then
				Home.training()
			end
		end
	end

	return Home
end
