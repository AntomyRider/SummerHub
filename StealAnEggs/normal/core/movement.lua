return function(services, helper)
	local player = services.Player
	local RunService = services.RunService
	local plot = services.Modules.plot
	local eggState = services.Modules.eggState
	local speedProjection = services.Modules.speedProjection
	local treadmillUtil = services.Modules.treadmillUtil

	local moveConn = nil
	local moveToken = 0

	local function isHumanoidRecovering(humanoid)
		if not humanoid or humanoid.Health <= 0 or humanoid.PlatformStand then
			return true
		end
		local state = humanoid:GetState()
		return state == Enum.HumanoidStateType.Ragdoll
			or state == Enum.HumanoidStateType.Physics
			or state == Enum.HumanoidStateType.FallingDown
	end

	local function applyTraction(character, humanoid, root, movePos, maxSpeed, dt, allowTaper, dist)
		if not character or not humanoid or not root then
			return
		end
		if root.Anchored or isHumanoidRecovering(humanoid) or root.AssemblyMass >= math.huge then
			return
		end
		if character:GetAttribute("IsTrapped") == true then
			return
		end

		local vel = root.AssemblyLinearVelocity
		if humanoid.FloorMaterial == Enum.Material.Air or math.abs(vel.Y) >= 8 then
			return
		end

		local flatDelta = Vector3.new(movePos.X - root.Position.X, 0, movePos.Z - root.Position.Z)
		local flatDist = flatDelta.Magnitude
		if flatDist <= 0.05 then
			return
		end

		local dir = flatDelta / flatDist
		local targetSpeed = humanoid.WalkSpeed
		if type(maxSpeed) == "number" and maxSpeed > 0 then
			targetSpeed = math.min(targetSpeed, maxSpeed)
		end
		if allowTaper and type(dist) == "number" and dist < targetSpeed * 0.08 then
			targetSpeed = math.min(targetSpeed, math.max(16, dist / math.max(dt or (1 / 60), 1 / 60)))
		end

		root.AssemblyLinearVelocity = Vector3.new(dir.X * targetSpeed, vel.Y, dir.Z * targetSpeed)

		local look = root.CFrame.LookVector
		if (look.X * dir.X + look.Z * dir.Z) < 0.7 then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
		end
	end

	local Movement = {}

	function Movement.getMySpeed()
		local okProj, projected = pcall(speedProjection.ReadProjected)
		if okProj and type(projected) == "number" and projected > 0 then
			local okWs, ws = pcall(treadmillUtil.SpeedPowerToWalkSpeed, projected)
			if okWs and type(ws) == "number" and ws > 0 then
				return ws
			end
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		return humanoid and humanoid.WalkSpeed or 0
	end

	function Movement.isCarryingEgg()
		local ok, state = pcall(eggState.ReadCarryState)
		return ok and type(state) == "table" and state.IsCarrying == true
	end

	function Movement.resolvePath(target)
		if target == nil then
			return nil
		end
		local t = typeof(target)

		if t == "Vector3" then
			return target
		elseif t == "CFrame" or t == "RaycastResult" then
			return target.Position
		elseif t == "Instance" then
			if target:IsA("Player") then
				return Movement.resolvePath(target.Character)
			elseif target:IsA("Humanoid") then
				return Movement.resolvePath(target.RootPart or target.Parent)
			elseif target:IsA("Attachment") then
				return target.WorldPosition
			elseif target:IsA("PVInstance") then
				return target:GetPivot().Position
			elseif target:IsA("CFrameValue") then
				return target.Value.Position
			elseif target:IsA("Vector3Value") then
				return target.Value
			elseif target:IsA("ObjectValue") then
				return Movement.resolvePath(target.Value)
			else
				local part = target:FindFirstChild("HumanoidRootPart")
					or target:FindFirstChild("Handle")
					or target:FindFirstChildWhichIsA("BasePart", true)
				return part and part:GetPivot().Position or nil
			end
		elseif t == "table" then
			if typeof(target.GetPivot) == "function" then
				local ok, pivot = pcall(target.GetPivot, target)
				if ok then
					return Movement.resolvePath(pivot)
				end
			end
			if target.CFrame ~= nil or target.cframe ~= nil then
				return Movement.resolvePath(target.CFrame or target.cframe)
			end
			if target.Position ~= nil or target.position ~= nil then
				return Movement.resolvePath(target.Position or target.position)
			end
			local x = target.X or target.x or target[1]
			local y = target.Y or target.y or target[2]
			local z = target.Z or target.z or target[3]
			if type(x) == "number" and type(y) == "number" and type(z) == "number" then
				return Vector3.new(x, y, z)
			end
		elseif t == "function" then
			return Movement.resolvePath(target())
		end

		return nil
	end

	function Movement.clearMove()
		moveToken += 1
		if moveConn then
			moveConn:Disconnect()
			moveConn = nil
		end
	end

	function Movement.facePosition(pos)
		local targetPos = Movement.resolvePath(pos)
		if not targetPos then
			return false
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or root.Anchored or character:GetAttribute("IsTrapped") == true or isHumanoidRecovering(humanoid) then
			return false
		end

		local dx = targetPos.X - root.Position.X
		local dz = targetPos.Z - root.Position.Z
		if dx * dx + dz * dz > 0.01 then
			root.CFrame = CFrame.lookAt(root.Position, Vector3.new(targetPos.X, root.Position.Y, targetPos.Z))
		end
		return true
	end

	function Movement.launchToward(pos, maxSpeed)
		local targetPos = Movement.resolvePath(pos)
		if not targetPos then
			return false
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or root.Anchored or character:GetAttribute("IsTrapped") == true or isHumanoidRecovering(humanoid) then
			return false
		end

		local delta = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z)
		if delta.Magnitude <= 0.05 then
			return false
		end

		local dir = delta.Unit
		root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)

		local speed = humanoid.WalkSpeed
		if type(maxSpeed) == "number" and maxSpeed > 0 then
			speed = math.min(speed, maxSpeed)
		end

		if root.AssemblyMass < math.huge then
			root.AssemblyLinearVelocity = Vector3.new(dir.X * speed, root.AssemblyLinearVelocity.Y, dir.Z * speed)
		end

		humanoid:MoveTo(targetPos)
		return true
	end

	function Movement.stopMove(snapPos)
		moveToken += 1
		if moveConn then
			moveConn:Disconnect()
			moveConn = nil
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")

		if root then
			if snapPos then
				root.CFrame = CFrame.new(snapPos.X, root.Position.Y, snapPos.Z) * root.CFrame.Rotation
			end
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end

		if humanoid and root then
			humanoid:MoveTo(root.Position)
			humanoid:Move(Vector3.zero)
		end
	end

	function Movement.moveTo(target, stopRadius, snap, onArrived, options)
		local pos = Movement.resolvePath(target)
		if not pos then
			return false
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not humanoid or not root or humanoid.Health <= 0 then
			return false
		end

		stopRadius = stopRadius or 2
		if snap == nil then
			snap = true
		end

		local hasOptions = type(options) == "table"
		local isDynamic = type(target) == "function" or (hasOptions and options.dynamic == true)
		local canArriveFn = hasOptions and options.canArrive or nil
		local noStop = hasOptions and options.noStop == true
		local noSlide = not (hasOptions and options.noSlide == false)
		local avoidTreadmills = not (hasOptions and options.avoidTreadmills == false)
		local fastLaunch = hasOptions and options.fastLaunch == true
		local maxLaunchSpeed = hasOptions and options.maxLaunchSpeed or nil
		local onTick = hasOptions and options.onTick or nil

		local function shouldDodgeTraps()
			if not helper then
				return false
			end
			if hasOptions and options.dodgeTraps ~= nil then
				return options.dodgeTraps == true
			end
			return Movement.isCarryingEgg()
		end

		local function shouldAvoidTreadmills()
			if not helper or type(helper.isNot) ~= "function" then
				return false
			end
			if not avoidTreadmills then
				return false
			end
			return not Movement.isInGuardAreas()
		end

		local function resolveSafeSnap(targetPos)
			if not snap then
				return nil
			end
			if shouldDodgeTraps() and helper.isPointInTrap(targetPos) then
				return nil
			end
			return targetPos
		end

		local function finishArrival(snapPos)
			if noStop then
				Movement.clearMove()
				if snapPos then
					root.CFrame = CFrame.new(snapPos.X, root.Position.Y, snapPos.Z) * root.CFrame.Rotation
				end
			else
				Movement.stopMove(snapPos)
			end
			if onArrived then
				task.spawn(onArrived)
			end
		end

		moveToken += 1
		local myToken = moveToken
		if moveConn then
			moveConn:Disconnect()
			moveConn = nil
		end

		local function getFlatDist(targetPos)
			local rPos = root.Position
			return Vector3.new(targetPos.X - rPos.X, 0, targetPos.Z - rPos.Z).Magnitude
		end

		local initialCanArrive = (canArriveFn == nil) or (canArriveFn() == true)
		if initialCanArrive and getFlatDist(pos) <= stopRadius then
			finishArrival(resolveSafeSnap(pos))
			return true
		end

		local initialMovePos = pos
		if shouldDodgeTraps() then
			initialMovePos = helper.getDodgePosition(root.Position, pos, humanoid.WalkSpeed)
		end
		if shouldAvoidTreadmills() then
			initialMovePos = helper.isNot(root.Position, initialMovePos, humanoid.WalkSpeed)
		end
		if fastLaunch then
			Movement.launchToward(initialMovePos, maxLaunchSpeed)
		else
			if noSlide then
				applyTraction(character, humanoid, root, initialMovePos, nil, 1 / 60, (not noStop) and (initialMovePos == pos), getFlatDist(pos))
			end
			humanoid:MoveTo(initialMovePos)
		end
		local launchUntil = fastLaunch and (os.clock() + 0.15) or 0

		moveConn = RunService.Heartbeat:Connect(function(dt)
			if moveToken ~= myToken then
				return
			end
			if not character.Parent or not root.Parent or humanoid.Health <= 0 then
				Movement.stopMove()
				return
			end

			if isDynamic then
				local nextPos = Movement.resolvePath(target)
				if not nextPos then
					Movement.stopMove()
					return
				end
				pos = nextPos
			end

			local dist = getFlatDist(pos)
			local nextStep = humanoid.WalkSpeed * math.clamp(dt, 1 / 60, 0.1) * 1.2
			if onTick then
				onTick(root.Position, pos, dist, dt)
				if moveToken ~= myToken then
					return
				end
			end

			local canArrive = (canArriveFn == nil) or (canArriveFn() == true)
			if canArrive and dist <= math.max(stopRadius, nextStep) then
				finishArrival(resolveSafeSnap(pos))
				return
			end

			local movePos = pos
			if shouldDodgeTraps() then
				movePos = helper.getDodgePosition(root.Position, pos, humanoid.WalkSpeed)
			end
			if shouldAvoidTreadmills() then
				movePos = helper.isNot(root.Position, movePos, humanoid.WalkSpeed)
			end
			local speedCap = (fastLaunch and os.clock() < launchUntil) and maxLaunchSpeed or nil
			if noSlide or speedCap ~= nil then
				applyTraction(character, humanoid, root, movePos, speedCap, dt, (not noStop) and (movePos == pos), dist)
			end
			humanoid:MoveTo(movePos)
		end)

		return true
	end

	function Movement.moveToAndWait(target, stopRadius, snap, shouldCancel, timeout, options)
		local cancelNoStop = type(options) == "table" and options.cancelNoStop == true
		local arrived = false
		local started = Movement.moveTo(target, stopRadius, snap, function()
			arrived = true
		end, options)
		if not started then
			return false
		end

		local myToken = moveToken
		local deadline = timeout and (os.clock() + timeout) or nil

		while not arrived and moveConn ~= nil and moveToken == myToken do
			if shouldCancel and shouldCancel() then
				if cancelNoStop then
					Movement.clearMove()
				else
					Movement.stopMove()
				end
				return false
			end
			if deadline and os.clock() >= deadline then
				Movement.stopMove()
				return false
			end
			RunService.Heartbeat:Wait()
		end

		return arrived
	end

	function Movement.getMyPlot()
		local info = plot.ResolvePlot(player)
		if info and info.PlotFolder then
			return info.PlotFolder, info
		end
		local slot = plot.ResolveLocalSlot()
		if slot then
			return workspace.Plots:FindFirstChild(tostring(slot)), nil
		end
		return nil, nil
	end

	function Movement.isAtMyPlot()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return false
		end

		local ok, inside = pcall(plot.ContainsLocalPoint, root.Position)
		if ok and type(inside) == "boolean" then
			return inside
		end

		local _, plotInfo = Movement.getMyPlot()
		if plotInfo and plotInfo.PetArea then
			local dist = Vector3.new(
				plotInfo.PetArea.Position.X - root.Position.X,
				0,
				plotInfo.PetArea.Position.Z - root.Position.Z
			).Magnitude
			return dist <= 55
		end

		return false
	end

	function Movement.getStartArea()
		local world = workspace:FindFirstChild("World")
		local areas = world and world:FindFirstChild("Areas")
		return areas and areas:FindFirstChild("StartArea") or nil
	end

	function Movement.getNearestStartAreaPos(fromPos)
		local startArea = Movement.getStartArea()
		if not startArea then
			return nil
		end

		local saCF = startArea:GetPivot()
		local resolvedFrom = fromPos and Movement.resolvePath(fromPos) or nil
		if not resolvedFrom then
			return saCF.Position
		end

		local saSize = startArea:IsA("BasePart") and startArea.Size or startArea:GetExtentsSize()
		local rel = saCF:PointToObjectSpace(resolvedFrom)
		local halfSpan = math.max(0, saSize.X * 0.5 - 8)
		local clampedX = math.clamp(rel.X, -halfSpan, halfSpan)
		return (saCF * CFrame.new(clampedX, 0, 0)).Position
	end

	local function isPointInGuardAreas(pos)
		if typeof(pos) ~= "Vector3" then
			return false, nil
		end

		local world = workspace:FindFirstChild("World")
		local areas = world and world:FindFirstChild("Areas")
		if not areas then
			return false, nil
		end

		local guardAreas = areas:FindFirstChild("GuardAreas")
		if guardAreas then
			for _, areaModel in ipairs(guardAreas:GetChildren()) do
				local bounds = areaModel:FindFirstChild("Bounds")
				if bounds and bounds:IsA("BasePart") then
					local rel = bounds.CFrame:PointToObjectSpace(pos)
					if math.abs(rel.X) <= bounds.Size.X * 0.5 and math.abs(rel.Z) <= bounds.Size.Z * 0.5 then
						return true, areaModel.Name
					end
				end
			end
		end

		local sepLine = areas:FindFirstChild("SeparationLine")
		if sepLine and sepLine:IsA("BasePart") and pos.X >= sepLine.Position.X then
			return true, nil
		end

		return false, nil
	end

	function Movement.isInGuardAreas()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return false
		end

		return isPointInGuardAreas(root.Position)
	end

	function Movement.isInSafeZone()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or humanoid.Health <= 0 or not root then
			return false
		end

		if Movement.isInGuardAreas() then
			return false
		end

		if (helper and type(helper.getInZones) == "function" and helper.getInZones() == true)
			or player:GetAttribute("InWinterBiome") == true then
			return false
		end

		local bountyHuntState = services.Modules and services.Modules.bountyHuntState
		if bountyHuntState and type(bountyHuntState.Inside) == "function" then
			local okIn, inside = pcall(bountyHuntState.Inside)
			if okIn and inside == true then
				return false
			end
		end

		return true
	end

	function Movement.tpInSafeZone(target)
		if not Movement.isInSafeZone() or Movement.isCarryingEgg() then
			return false
		end

		local pos = Movement.resolvePath(target)
		if not pos or isPointInGuardAreas(pos) then
			return false
		end

		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid or not root or humanoid.Health <= 0 then
			return false
		end
		if root.Anchored or character:GetAttribute("IsTrapped") == true or isHumanoidRecovering(humanoid) then
			return false
		end

		Movement.clearMove()
		local y = (math.abs(pos.Y - root.Position.Y) <= 8) and root.Position.Y or (pos.Y + 3)
		root.CFrame = CFrame.new(pos.X, y, pos.Z) * root.CFrame.Rotation
		if root.AssemblyMass < math.huge then
			root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end

		return true
	end

	function Movement.isNearTreadmill()
		local myPlot = Movement.getMyPlot()
		local pad = myPlot and myPlot:FindFirstChild("TreadmillBottom")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not pad or not root then
			return false
		end
		return Vector3.new(pad.Position.X - root.Position.X, 0, pad.Position.Z - root.Position.Z).Magnitude <= 12
	end

	function Movement.waitUntilStanding(cancelled)
		local deadline = os.clock() + 6
		while os.clock() < deadline do
			if cancelled and cancelled() then
				return false
			end
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if not humanoid or humanoid.Health <= 0 then
				return false
			end
			local state = humanoid:GetState()
			local ragdolled = humanoid.PlatformStand
				or state == Enum.HumanoidStateType.Physics
				or state == Enum.HumanoidStateType.Ragdoll
				or state == Enum.HumanoidStateType.FallingDown
			if not ragdolled then
				return true
			end
			task.wait(0.1)
		end
		return true
	end

	function Movement.returnStartArea(waitForDelivery, shouldCancel, options)
		local startArea = Movement.getStartArea()
		if not startArea then
			return false
		end

		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local hasOpts = type(options) == "table"
		local exitTarget = (hasOpts and options.target) or Movement.getNearestStartAreaPos(root and root.Position) or startArea

		if waitForDelivery then
			local sawCarryTrue = (hasOpts and options.sawCarryTrue == true) or Movement.isCarryingEgg()
			local escapeStartedAt = os.clock()
			Movement.moveToAndWait(exitTarget, 0, false, function()
				local carryingNow = Movement.isCarryingEgg()
				if carryingNow then
					sawCarryTrue = true
				end
				if shouldCancel and shouldCancel() then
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
				maxLaunchSpeed = hasOpts and options.maxLaunchSpeed or nil,
				canArrive = function()
					return (not Movement.isInGuardAreas()) or (not Movement.isCarryingEgg())
				end,
			})

			if not (shouldCancel and shouldCancel()) and Movement.isCarryingEgg() then
				if Movement.isInGuardAreas() then
					Movement.moveToAndWait(startArea, 0, false, function()
						return (shouldCancel and shouldCancel()) or not Movement.isCarryingEgg()
					end, 10, {
						noStop = false,
						dodgeTraps = true,
					})
				end
				if not (shouldCancel and shouldCancel()) and Movement.isCarryingEgg() then
					Movement.stopMove()
					local waitDeadline = os.clock() + 1.5
					while os.clock() < waitDeadline do
						if (shouldCancel and shouldCancel()) or not Movement.isCarryingEgg() then
							break
						end
						RunService.Heartbeat:Wait()
					end
				end
			end

			return not Movement.isCarryingEgg()
		end

		if Movement.isInSafeZone() and not Movement.isCarryingEgg() and not (hasOpts and options.allowTp == false) then
			if Movement.tpInSafeZone(exitTarget) then
				return true
			end
		end

		local stopRadius = (hasOpts and options.stopRadius) or 0
		local snap = not (hasOpts and options.snap == false)
		local timeout = (hasOpts and options.timeout) or 25
		return Movement.moveToAndWait(exitTarget, stopRadius, snap, shouldCancel, timeout, options)
	end

	function Movement.returnHome(waitForArrival, shouldCancel, options)
		local myPlot = Movement.getMyPlot()
		if not myPlot then
			return false
		end

		local hasOpts = type(options) == "table"
		local homePoint = (hasOpts and options.target) or myPlot:FindFirstChild("SpawnPoint") or myPlot

		if Movement.isInSafeZone() and not Movement.isCarryingEgg() and not (hasOpts and options.allowTp == false) then
			if Movement.tpInSafeZone(homePoint) then
				return true
			end
		end

		if waitForArrival then
			local stopRadius = (hasOpts and options.stopRadius) or 4
			local snap = not (hasOpts and options.snap == false)
			local timeout = (hasOpts and options.timeout) or 30
			return Movement.moveToAndWait(homePoint, stopRadius, snap, shouldCancel, timeout, options)
		end

		return Movement.moveTo(homePoint, hasOpts and options.stopRadius or nil, hasOpts and options.snap or nil, nil, options)
	end

	return Movement
end
