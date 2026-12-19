return function(services)
	-- Constants.
	local FALL_CHECK_THRESHOLD = -35
	local MAX_SAFE_FALL_VELOCITY = -32
	local FORCE_CLAMP_THRESHOLD = -45
	local GROUND_RAY_DISTANCE = 14

	-- State.
	local NoFallDamage = {}
	local enabled = false
	local charAddedConn = nil
	local stateConn = nil
	local boundHumanoid = nil

	local localPlayer = services.getPlayer()

	local function hasGroundBelow(character, hrp)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		params.IgnoreWater = false

		local result = services.Workspace:Raycast(hrp.Position, Vector3.new(0, -GROUND_RAY_DISTANCE, 0), params)
		return result ~= nil
	end

	local function stepNoFallDamage()
		if not enabled then
			return
		end

		local character = services.getCharacter()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		local hrp = character and character:FindFirstChild("HumanoidRootPart") or nil
		if not character or not humanoid or not hrp or humanoid.Health <= 0 then
			return
		end
		if humanoid.SeatPart ~= nil then
			return
		end

		pcall(humanoid.SetStateEnabled, humanoid, Enum.HumanoidStateType.FallingDown, false)

		local vel = hrp.AssemblyLinearVelocity
		if vel.Y < FALL_CHECK_THRESHOLD then
			if vel.Y < FORCE_CLAMP_THRESHOLD or hasGroundBelow(character, hrp) then
				hrp.AssemblyLinearVelocity = Vector3.new(vel.X, MAX_SAFE_FALL_VELOCITY, vel.Z)
			end
		end
	end

	local function bindCharacter(character)
		if stateConn then
			stateConn:Disconnect()
			stateConn = nil
		end
		boundHumanoid = nil

		if not enabled or not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if not humanoid or not enabled then
			return
		end
		boundHumanoid = humanoid

		pcall(humanoid.SetStateEnabled, humanoid, Enum.HumanoidStateType.FallingDown, false)

		stateConn = humanoid.StateChanged:Connect(function(_, newState)
			if not enabled or humanoid.SeatPart ~= nil then
				return
			end
			if newState == Enum.HumanoidStateType.FallingDown then
				pcall(humanoid.ChangeState, humanoid, Enum.HumanoidStateType.Running)
			end
		end)
	end

	---Enable No Fall Damage by clamping terminal vertical velocity before landing.
	function NoFallDamage.enable()
		if enabled then
			return
		end
		enabled = true

		if localPlayer then
			charAddedConn = localPlayer.CharacterAdded:Connect(function(character)
				bindCharacter(character)
			end)
			local currentChar = services.getCharacter()
			if currentChar then
				bindCharacter(currentChar)
			end
		end

		if services.Threads then
			services.Threads.spawnLoop("no_fall_damage", "heartbeat", stepNoFallDamage)
		end
	end

	---Disable No Fall Damage and restore FallingDown state.
	function NoFallDamage.disable()
		enabled = false

		if services.Threads then
			services.Threads.stop("no_fall_damage")
		end
		if charAddedConn then
			charAddedConn:Disconnect()
			charAddedConn = nil
		end
		if stateConn then
			stateConn:Disconnect()
			stateConn = nil
		end

		local humanoid = boundHumanoid or services.getHumanoid()
		if humanoid then
			pcall(humanoid.SetStateEnabled, humanoid, Enum.HumanoidStateType.FallingDown, true)
		end
		boundHumanoid = nil
	end

	---Toggle No Fall Damage state.
	function NoFallDamage.setEnabled(state)
		if state == true then
			NoFallDamage.enable()
		else
			NoFallDamage.disable()
		end
	end

	---Return whether No Fall Damage is currently enabled.
	function NoFallDamage.isEnabled()
		return enabled
	end

	---Clean up connections and restore states.
	function NoFallDamage.destroy()
		NoFallDamage.disable()
	end

	return NoFallDamage
end
