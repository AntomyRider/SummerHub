return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local movement = ctx.movement
	local helper = ctx.helper
	local Home = ctx.Home
	local syncActiveHighlight = ctx.syncActiveHighlight

	local player = services.Player
	local RunService = services.RunService
	local stealRemote = services.Remotes.steal
	local eggState = services.Modules.eggState
	local areaEggSlotIdentity = services.Modules.areaEggSlotIdentity

	local PREFIRE_RANGE = 50
	local PREFIRE_INTERVAL = 0.05
	local MAX_INFLIGHT_STEALS = 6
	local HOLD_GRAB_TIMEOUT = 0.9

	local stealRunId = 0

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

	local function computeCloseTarget(eggPos, exitPos)
		local safeDir = Vector3.new(-1, 0, 0)
		if exitPos then
			local flatDelta = Vector3.new(exitPos.X - eggPos.X, 0, exitPos.Z - eggPos.Z)
			if flatDelta.Magnitude > 0.05 then
				safeDir = flatDelta.Unit
			end
		end
		return eggPos + safeDir * 1.5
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

		local grabConfirmedByRemote = false
		local grabConfirmedByState = movement.isCarryingEgg()
		local grabPhaseActive = true
		local lastFireAt = 0
		local inFlight = 0
		local payload = buildCarryPayload(target.eggId)

		local carryConn = nil
		if not grabConfirmedByState and eggState.CarryChanged and typeof(eggState.CarryChanged.Connect) == "function" then
			carryConn = eggState.CarryChanged:Connect(function(state)
				if type(state) == "table" and state.IsCarrying == true then
					grabConfirmedByState = true
				end
			end)
		end

		local function cleanupCarryConn()
			grabPhaseActive = false
			if carryConn then
				carryConn:Disconnect()
				carryConn = nil
			end
		end

		local function isGrabbed()
			if not grabConfirmedByState and movement.isCarryingEgg() then
				grabConfirmedByState = true
			end
			return grabConfirmedByState or grabConfirmedByRemote
		end

		local function tryRapidFire(rootPos, eggPos)
			if not grabPhaseActive or isGrabbed() or cancelled() then
				return false
			end
			if not movement.isInGuardAreas() then
				return false
			end
			local _, stealable = getLiveEggInfo()
			if not stealable then
				return false
			end
			local flatDist = Vector3.new(eggPos.X - rootPos.X, 0, eggPos.Z - rootPos.Z).Magnitude
			if flatDist > PREFIRE_RANGE then
				return false
			end
			local now = os.clock()
			if (now - lastFireAt) < PREFIRE_INTERVAL or inFlight >= MAX_INFLIGHT_STEALS then
				return false
			end
			lastFireAt = now
			inFlight += 1
			task.spawn(function()
				local okCall, okRes = pcall(function()
					return stealRemote:InvokeServer(payload)
				end)
				inFlight -= 1
				if grabPhaseActive and okCall and okRes == true then
					grabConfirmedByRemote = true
				end
			end)
			return true
		end

		local eggTarget = function()
			local eggPos = getLiveEggInfo()
			if not eggPos then
				return nil
			end
			return computeCloseTarget(eggPos, resolveExitPos(eggPos))
		end

		local moveOptions = {
			dynamic = true,
			dodgeTraps = false,
			noStop = true,
			cancelNoStop = true,
			canArrive = function()
				local _, stealable = getLiveEggInfo()
				return stealable
			end,
			onTick = function(rootPos)
				local eggPos = getLiveEggInfo()
				if eggPos then
					tryRapidFire(rootPos, eggPos)
				end
			end,
		}

		local arrived = movement.moveToAndWait(eggTarget, 2.0, true, function()
			if cancelled() or isGrabbed() then
				return true
			end
			if helper then
				return not helper.isEggTrackable(target.eggId)
			end
			return eggState.ReadFieldEgg(target.eggId) == nil
		end, 30, moveOptions)

		if cancelled() then
			cleanupCarryConn()
			return false
		end
		if not arrived and not isGrabbed() then
			cleanupCarryConn()
			return true
		end

		if not isGrabbed() and arrived then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local rootPos = root and root.Position or target.position
			local exitPos = resolveExitPos(rootPos)
			local escapeAim = (helper and exitPos and typeof(exitPos) == "Vector3")
				and helper.getDodgePosition(rootPos, exitPos, target.speedInfo and target.speedInfo.carrySpeed)
				or exitPos
			if escapeAim then
				movement.facePosition(escapeAim)
			end
			if root and not root.Anchored and root.AssemblyMass < math.huge then
				root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
			end

			local holdDeadline = os.clock() + HOLD_GRAB_TIMEOUT
			while os.clock() < holdDeadline do
				if isGrabbed() or cancelled() then
					break
				end
				local livePos, stillStealable = getLiveEggInfo()
				if not stillStealable or not livePos then
					break
				end
				local c = player.Character
				local r = c and c:FindFirstChild("HumanoidRootPart")
				tryRapidFire(r and r.Position or rootPos, livePos)
				RunService.Heartbeat:Wait()
			end
		end

		cleanupCarryConn()

		if cancelled() then
			return false
		end
		if not isGrabbed() then
			if movement.isInGuardAreas() then
				movement.waitUntilStanding(cancelled)
			end
			return true
		end

		local carrySpeed = target.speedInfo and target.speedInfo.carrySpeed or nil
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local rootPos = root and root.Position or target.position
		local exitPos = resolveExitPos(rootPos) or startArea
		local sawCarryTrue = grabConfirmedByState or movement.isCarryingEgg()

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
				if not carryingNow and (sawCarryTrue or (os.clock() - escapeStartedAt) > 0.5) then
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
		syncActiveHighlight()
	end

	function Home.startStealLoop()
		stealRunId += 1
		syncActiveHighlight()
		local myRunId = stealRunId

		task.spawn(function()
			while stealRunId == myRunId and config.get("autoStealEgg", false) do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")

				if not humanoid or humanoid.Health <= 0 then
					task.wait(0.5)
				elseif services.State.inSnowStorm == true then
					task.wait(0.5)
				else
					local didSteal = Home.stealEgg(myRunId)
					if stealRunId ~= myRunId or not config.get("autoStealEgg", false) then
						break
					end

					local hasMoreEggs = Home.findBestTargetEgg() ~= nil
					if not hasMoreEggs and config.get("autoPlacement", false) and not movement.isInGuardAreas() and not movement.isCarryingEgg() then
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
		syncActiveHighlight()
		if state then
			Home.startStealLoop()
		else
			Home.stopStealLoop()
			if config.get("autoTraining", false) then
				Home.training()
			end
		end
	end
end
