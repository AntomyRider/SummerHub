return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local movement = ctx.movement
	local Home = ctx.Home

	local player = services.Player
	local eggState = services.Modules.eggState
	local assets = services.Modules.assets
	local gameplayBalance = services.Modules.gameplayBalance
	local placedEggRenderer = services.Modules.placedEggRenderer

	local placementRunId = 0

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
				if services.State.inSnowStorm ~= true then
					local stealOn = config.get("autoStealEgg", false)
					local hasPendingSteal = stealOn and (Home.findBestTargetEgg() ~= nil)
					if not hasPendingSteal then
						local placedNow = Home.placements(myRunId, not stealOn)

						if placedNow > 0 and not stealOn and config.get("autoTraining", false) then
							Home.training()
						end
					end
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
end
