return function(services, helper)
	local player = services.Player
	local RunService = services.RunService
	local plot = services.Modules.plot
	local eggState = services.Modules.eggState
	local speedProjection = services.Modules.speedProjection
	local treadmillUtil = services.Modules.treadmillUtil

	local moveConn = nil
	local moveToken = 0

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

		local isDynamic = type(target) == "function" or (type(options) == "table" and options.dynamic == true)
		local canArriveFn = type(options) == "table" and options.canArrive or nil

		local function shouldDodgeTraps()
			if not helper then
				return false
			end
			if type(options) == "table" and options.dodgeTraps ~= nil then
				return options.dodgeTraps == true
			end
			return Movement.isCarryingEgg()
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
			Movement.stopMove(resolveSafeSnap(pos))
			if onArrived then
				task.spawn(onArrived)
			end
			return true
		end

		local initialMovePos = pos
		if shouldDodgeTraps() then
			initialMovePos = helper.getDodgePosition(root.Position, pos, humanoid.WalkSpeed)
		end
		humanoid:MoveTo(initialMovePos)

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
			local canArrive = (canArriveFn == nil) or (canArriveFn() == true)
			if canArrive and dist <= math.max(stopRadius, nextStep) then
				Movement.stopMove(resolveSafeSnap(pos))
				if onArrived then
					task.spawn(onArrived)
				end
				return
			end

			local movePos = pos
			if shouldDodgeTraps() then
				movePos = helper.getDodgePosition(root.Position, pos, humanoid.WalkSpeed)
			end
			humanoid:MoveTo(movePos)
		end)

		return true
	end

	function Movement.moveToAndWait(target, stopRadius, snap, shouldCancel, timeout, options)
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
				Movement.stopMove()
				return false
			end
			if deadline and os.clock() >= deadline then
				Movement.stopMove()
				return false
			end
			task.wait(0.05)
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

	function Movement.isInGuardAreas()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return false
		end

		local world = workspace:FindFirstChild("World")
		local areas = world and world:FindFirstChild("Areas")
		if not areas then
			return false
		end

		local guardAreas = areas:FindFirstChild("GuardAreas")
		if guardAreas then
			for _, areaModel in ipairs(guardAreas:GetChildren()) do
				local bounds = areaModel:FindFirstChild("Bounds")
				if bounds and bounds:IsA("BasePart") then
					local rel = bounds.CFrame:PointToObjectSpace(root.Position)
					if math.abs(rel.X) <= bounds.Size.X * 0.5 and math.abs(rel.Z) <= bounds.Size.Z * 0.5 then
						return true, areaModel.Name
					end
				end
			end
		end

		local sepLine = areas:FindFirstChild("SeparationLine")
		if sepLine and sepLine:IsA("BasePart") and root.Position.X >= sepLine.Position.X then
			return true, nil
		end

		return false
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

	function Movement.returnHome(waitForDelivery, shouldCancel)
		local myPlot = Movement.getMyPlot()
		if not myPlot then
			return false
		end

		local homePoint = myPlot:FindFirstChild("SpawnPoint") or myPlot
		if waitForDelivery then
			return Movement.moveToAndWait(homePoint, 4, true, function()
				if shouldCancel and shouldCancel() then
					return true
				end
				return not Movement.isCarryingEgg()
			end, 30)
		end

		return Movement.moveTo(homePoint)
	end

	return Movement
end
