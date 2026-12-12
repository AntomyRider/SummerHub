return function(services, movement, helper)
	local Player = services.Player
	local PathfindingService = services.PathfindingService
	local CollectionService = services.CollectionService

	local DEFAULT_AGENT_PARAMS = {
		AgentRadius = 2.2,
		AgentHeight = 5,
		AgentCanJump = true,
		AgentCanClimb = false,
		WaypointSpacing = 6,
	}

	local STUCK_WINDOW = 0.85
	local STUCK_MIN_MOVE = 1.5
	local REPATH_TARGET_SHIFT = 10

	local FindPath = {}

	local function getHumanoid()
		local char = Player and Player.Character
		return char and char:FindFirstChildOfClass("Humanoid") or nil
	end

	local function getRoot()
		local char = Player and Player.Character
		return char and char:FindFirstChild("HumanoidRootPart") or nil
	end

	local function buildExcludeList(extraIgnore)
		local exclude = {}
		local char = Player and Player.Character
		if char then
			table.insert(exclude, char)
		end

		for _, folderName in ipairs({ "BountyFx", "Transient", "AreaEggSlotsClient", "ChristmasEventsRuntime" }) do
			local inst = workspace:FindFirstChild(folderName)
			if inst then
				table.insert(exclude, inst)
			end
		end

		if CollectionService then
			for _, tagged in ipairs(CollectionService:GetTagged("BatAutoSwing")) do
				table.insert(exclude, tagged)
			end
		end

		if type(extraIgnore) == "table" then
			for _, inst in ipairs(extraIgnore) do
				if typeof(inst) == "Instance" then
					table.insert(exclude, inst)
				end
			end
		elseif typeof(extraIgnore) == "Instance" then
			table.insert(exclude, extraIgnore)
		end

		return exclude
	end

	local function hasClearLine(fromPos, toPos, ignoreInstances)
		if typeof(fromPos) ~= "Vector3" or typeof(toPos) ~= "Vector3" then
			return false
		end

		local flatDelta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
		local flatDist = flatDelta.Magnitude
		if flatDist <= 2 then
			return true
		end
		if flatDist > 140 or math.abs(toPos.Y - fromPos.Y) > 5 then
			return false
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.RespectCanCollide = true
		rayParams.FilterDescendantsInstances = buildExcludeList(ignoreInstances)

		local heights = { 1.5, 3.2 }
		for _, yOff in ipairs(heights) do
			local origin = Vector3.new(fromPos.X, fromPos.Y + yOff, fromPos.Z)
			local dest = Vector3.new(toPos.X, toPos.Y + yOff, toPos.Z)
			local dir = dest - origin
			if dir.Magnitude > 2.5 then
				local hit = workspace:Raycast(origin, dir, rayParams)
				if hit and hit.Distance < (dir.Magnitude - 2.5) then
					return false
				end
			end
		end

		return true
	end

	local function cloneAgentParams(custom)
		local params = {}
		for k, v in pairs(DEFAULT_AGENT_PARAMS) do
			params[k] = v
		end
		if type(custom) == "table" then
			for k, v in pairs(custom) do
				params[k] = v
			end
		end
		return params
	end

	--- Computes a list of waypoints between two points, using a fast direct check when unobstructed.
	function FindPath.compute(fromPos, toPos, options)
		local hasOpts = type(options) == "table"
		local startPos = movement.resolvePath(fromPos)
		local goalPos = movement.resolvePath(toPos)
		if not startPos or not goalPos then
			return nil, "InvalidTarget"
		end

		local forcePath = hasOpts and options.forcePath == true
		local ignore = hasOpts and options.ignore or nil
		if not forcePath and hasClearLine(startPos, goalPos, ignore) then
			return {
				{ Position = goalPos, Action = Enum.PathWaypointAction.Walk },
			}, "Direct"
		end

		if PathfindingService then
			local agentParams = cloneAgentParams(hasOpts and options.agentParams or nil)
			local okCreate, path = pcall(PathfindingService.CreatePath, PathfindingService, agentParams)
			if okCreate and path then
				local okCompute = pcall(path.ComputeAsync, path, startPos, goalPos)
				if okCompute and (path.Status == Enum.PathStatus.Success or path.Status == Enum.PathStatus.ClosestNoPath) then
					local raw = path:GetWaypoints()
					local out = {}
					local total = #raw
					for idx, wp in ipairs(raw) do
						local flat = Vector3.new(wp.Position.X - startPos.X, 0, wp.Position.Z - startPos.Z).Magnitude
						if idx == total or flat >= 3 or wp.Action == Enum.PathWaypointAction.Jump then
							table.insert(out, {
								Position = wp.Position,
								Action = wp.Action,
							})
						end
					end
					if #out > 0 then
						return out, path.Status.Name
					end
				end
			end
		end

		return {
			{ Position = goalPos, Action = Enum.PathWaypointAction.Walk },
		}, "Fallback"
	end

	--- Moves the character toward a target using computed waypoints with stuck recovery and dynamic repathing.
	function FindPath.moveTo(target, stopRadius, cancelled, timeout, options)
		local hasOpts = type(options) == "table"
		local avoidTreadmills = not (hasOpts and options.avoidTreadmills == false)
		local dodgeTraps = hasOpts and options.dodgeTraps == true
		local finalNoStop = hasOpts and options.noStop == true
		local onTickOpt = hasOpts and options.onTick or nil
		local agentParams = hasOpts and options.agentParams or nil
		local ignore = hasOpts and options.ignore or nil

		local goalStopRadius = stopRadius or 5
		local deadline = timeout and (os.clock() + timeout) or nil
		local forcePath = false

		local function isDoneCancelled()
			if cancelled and cancelled() then
				return true
			end
			if deadline and os.clock() >= deadline then
				return true
			end
			local hum = getHumanoid()
			local root = getRoot()
			return not hum or not root or hum.Health <= 0
		end

		while not isDoneCancelled() do
			local root = getRoot()
			local humanoid = getHumanoid()
			local goalPos = movement.resolvePath(target)
			if not root or not humanoid or not goalPos then
				return false
			end

			local initialFlat = Vector3.new(goalPos.X - root.Position.X, 0, goalPos.Z - root.Position.Z).Magnitude
			if initialFlat <= goalStopRadius then
				return true
			end

			local waypoints = FindPath.compute(root.Position, goalPos, {
				forcePath = forcePath,
				agentParams = agentParams,
				ignore = ignore,
			})
			forcePath = false

			if not waypoints or #waypoints == 0 then
				return false
			end

			local needsRepath = false
			local totalWaypoints = #waypoints

			for idx, wp in ipairs(waypoints) do
				if isDoneCancelled() then
					return false
				end

				if wp.Action == Enum.PathWaypointAction.Jump then
					humanoid.Jump = true
				end

				local isLast = (idx == totalWaypoints)
				local wpRadius = isLast and goalStopRadius or 3.2
				local remainingTime = deadline and math.max(0.25, deadline - os.clock()) or 12
				local wpTimeout = isLast and remainingTime or math.min(remainingTime, 6)

				local lastProgressPos = root.Position
				local lastProgressAt = os.clock()

				local function wpTick(curPos, destPos, dist, dt)
					if onTickOpt then
						onTickOpt(curPos, destPos, dist, dt)
					end
					if (curPos - lastProgressPos).Magnitude >= STUCK_MIN_MOVE then
						lastProgressPos = curPos
						lastProgressAt = os.clock()
					elseif (os.clock() - lastProgressAt) >= STUCK_WINDOW then
						needsRepath = true
						forcePath = true
						if humanoid and humanoid.Parent and humanoid.Health > 0 then
							humanoid.Jump = true
						end
					end
					if type(target) == "function" or (hasOpts and options.dynamic == true) then
						local latestGoal = movement.resolvePath(target)
						if latestGoal and (latestGoal - goalPos).Magnitude > REPATH_TARGET_SHIFT then
							needsRepath = true
						end
					end
				end

				local arrived = movement.moveToAndWait(wp.Position, wpRadius, false, function()
					return isDoneCancelled() or needsRepath
				end, wpTimeout, {
					noStop = (not isLast) or finalNoStop,
					cancelNoStop = true,
					avoidTreadmills = avoidTreadmills,
					dodgeTraps = dodgeTraps,
					noSlide = true,
					onTick = wpTick,
				})

				if isDoneCancelled() then
					return false
				end
				if needsRepath then
					break
				end
				if isLast then
					if arrived then
						return true
					end
					local liveGoal = movement.resolvePath(target)
					local curRoot = getRoot()
					if liveGoal and curRoot then
						local rem = Vector3.new(liveGoal.X - curRoot.Position.X, 0, liveGoal.Z - curRoot.Position.Z).Magnitude
						if rem <= goalStopRadius + 1 then
							return true
						end
					end
					needsRepath = true
					forcePath = true
					break
				end
			end

			if not needsRepath then
				local liveGoal = movement.resolvePath(target)
				local curRoot = getRoot()
				if liveGoal and curRoot then
					local rem = Vector3.new(liveGoal.X - curRoot.Position.X, 0, liveGoal.Z - curRoot.Position.Z).Magnitude
					if rem <= goalStopRadius then
						return true
					end
				end
				return false
			end

			task.wait(0.05)
		end

		return false
	end

	return FindPath
end
