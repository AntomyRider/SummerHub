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
	local MAX_REGRAB_ATTEMPTS = 5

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

	local function getRagdollRemaining()
		local endTime = tonumber(player:GetAttribute("RagdollEndTime")) or 0
		if endTime <= 0 then
			return 0
		end
		return math.max(0, endTime - workspace:GetServerTimeNow())
	end

	function Home.stealEgg(runId)
		local function cancelled()
			return runId ~= stealRunId or not config.get("autoStealEgg", false)
		end

		local startArea = movement.getStartArea()

		if movement.isCarryingEgg() then
			services.setTask("Delivering Egg", "Returning to safe zone")
			movement.returnStartArea(function()
				return cancelled() or (not movement.isCarryingEgg() and movement.isInGuardAreas())
			end, {
				useCenter = true,
				snap = true,
				timeout = 30,
				noStop = false,
				fastLaunch = true,
			})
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

		if startArea then
			local atStart = movement.returnStartArea(cancelled, {
				useCenter = true,
				snap = true,
				timeout = 20,
				noStop = true,
			})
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
		local function resolveExitPos()
			return startAreaPos
		end

		local payload = buildCarryPayload(target.eggId)

		for attempt = 1, MAX_REGRAB_ATTEMPTS do
			if cancelled() then
				return false
			end

			local grabConfirmedByRemote = false
			local grabConfirmedByState = movement.isCarryingEgg()
			local grabPhaseActive = true
			local lastFireAt = 0
			local inFlight = 0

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

			local arrived = movement.moveToAndWait(eggTarget, true, function()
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
				if exitPos then
					movement.facePosition(exitPos)
				end
				if root and not root.Anchored and root.AssemblyMass < math.huge then
					root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
				end

				local holdDeadline = os.clock() + HOLD_GRAB_TIMEOUT + math.min(getRagdollRemaining(), 10)
				while os.clock() < holdDeadline do
					if isGrabbed() or cancelled() then
						break
					end
					local livePos, stillStealable = getLiveEggInfo()
					if not stillStealable or not livePos then
						break
					end
					local ragdollRem = getRagdollRemaining()
					if ragdollRem > 0 then
						holdDeadline = math.max(holdDeadline, os.clock() + HOLD_GRAB_TIMEOUT + math.min(ragdollRem, 10))
					end
					if ragdollRem <= 0.15 then
						local c = player.Character
						local r = c and c:FindFirstChild("HumanoidRootPart")
						tryRapidFire(r and r.Position or rootPos, livePos)
					end
					RunService.Heartbeat:Wait()
				end
			end

			cleanupCarryConn()

			if cancelled() then
				return false
			end
			if not isGrabbed() then
				if helper and type(helper.cancelKnockback) == "function" then
					helper.cancelKnockback()
				end
				if movement.isInGuardAreas() then
					movement.waitUntilStanding(cancelled)
				end
				if attempt < MAX_REGRAB_ATTEMPTS and not cancelled() and helper and helper.isEggTrackable(target.eggId) then
					services.setTask("Re-grabbing " .. tostring(target.rarity) .. " Egg", tostring(target.name))
					continue
				end
				return true
			end

			local carrySpeed = target.speedInfo and target.speedInfo.carrySpeed or nil
			local sawCarryTrue = grabConfirmedByState or movement.isCarryingEgg()

			if startArea then
				services.setTask("Delivering " .. tostring(target.rarity) .. " Egg", "Returning to StartArea")
				local escapeStartedAt = os.clock()
				movement.returnStartArea(function()
					local carryingNow = movement.isCarryingEgg()
					if carryingNow then
						sawCarryTrue = true
					end
					if cancelled() then
						return true
					end
					if not carryingNow and movement.isInGuardAreas() and (sawCarryTrue or (os.clock() - escapeStartedAt) > 0.5) then
						return true
					end
					return false
				end, {
					useCenter = true,
					snap = true,
					timeout = 30,
					noStop = false,
					fastLaunch = true,
					maxLaunchSpeed = carrySpeed,
				})
			end

			if cancelled() then
				return false
			end

			if not movement.isCarryingEgg() then
				if movement.isInGuardAreas() then
					if helper and type(helper.cancelKnockback) == "function" then
						helper.cancelKnockback()
					end
					movement.waitUntilStanding(cancelled)
					local canRegrab = (helper and helper.isEggTrackable(target.eggId))
						or (not helper and eggState.ReadFieldEgg(target.eggId) ~= nil)
					if not cancelled() and attempt < MAX_REGRAB_ATTEMPTS and canRegrab then
						services.setTask("Re-grabbing " .. tostring(target.rarity) .. " Egg", tostring(target.name))
						continue
					end
				end
				return true
			end

			return true
		end

		return true
	end

	function Home.stopStealLoop()
		stealRunId += 1
		movement.stopMove()
		if helper and type(helper.setAntiKnockback) == "function" then
			helper.setAntiKnockback(false)
		end
		services.setTask("Idle", "")
		syncActiveHighlight()
	end

	function Home.startStealLoop()
		stealRunId += 1
		syncActiveHighlight()
		if helper and type(helper.setAntiKnockback) == "function" then
			helper.setAntiKnockback(true)
		end
		local myRunId = stealRunId

		task.spawn(function()
			while stealRunId == myRunId and config.get("autoStealEgg", false) do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")

				if not humanoid or humanoid.Health <= 0 then
					task.wait(0.5)
				elseif services.isEventActive() then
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
