return function(services)
	-- Constants.
	local FALL_CHECK_THRESHOLD = -35
	local MAX_SAFE_FALL_VELOCITY = -32
	local FORCE_CLAMP_THRESHOLD = -45
	local GROUND_RAY_DISTANCE = 14
	local SAFE_DROP_HEIGHT = 1e9
	local SAFE_EXIT_SPEED_THRESHOLD = 12
	local SAFE_EXIT_BRAKE_FRAMES = 3

	-- State.
	local NoFallDamage = {}
	local enabled = false
	local charAddedConn = nil
	local stateConn = nil
	local fallAttrConn = nil
	local boundHumanoid = nil
	local origFallSafeDrop = nil
	local hasOrigFallSafeDrop = false
	local suppressedFallConns = {}
	local exitHookInstalled = false
	local oldNamecall = nil
	local isExitingSafely = false

	local localPlayer = services.getPlayer()

	local function getCurrentCar()
		local humanoid = services.getHumanoid()
		local seat = humanoid and humanoid.SeatPart or nil
		if not seat or not seat:IsA("BasePart") then
			return nil, nil, nil
		end

		local car = seat.Parent
		if not car or not car:IsA("Model") then
			return nil, nil, nil
		end

		local chassis = car:FindFirstChild("Chassis") or car.PrimaryPart or seat
		if not chassis or not chassis:IsA("BasePart") then
			return nil, nil, nil
		end

		return car, chassis, humanoid
	end

	-- Brake the car to zero velocity across a few Heartbeat frames before sending leave.
	local function performSafeExit(remote, args)
		if isExitingSafely then
			return
		end
		isExitingSafely = true

		local _, chassis, humanoid = getCurrentCar()
		if chassis then
			local flyVel = chassis:FindFirstChild("RobRush_VehicleFly_Vel")
			for _ = 1, SAFE_EXIT_BRAKE_FRAMES do
				if flyVel and flyVel:IsA("LinearVelocity") then
					flyVel.VectorVelocity = Vector3.zero
				end
				chassis.AssemblyLinearVelocity = Vector3.zero
				chassis.AssemblyAngularVelocity = Vector3.zero
				if services.RunService then
					services.RunService.Heartbeat:Wait()
				else
					task.wait()
				end
			end
		end

		pcall(remote.FireServer, remote, table.unpack(args))

		local hrp = services.getRootPart()
		if hrp and humanoid then
			local deadline = os.clock() + 0.5
			while os.clock() < deadline and humanoid.SeatPart ~= nil do
				if services.RunService then
					services.RunService.Heartbeat:Wait()
				else
					task.wait()
				end
			end
			if hrp.Parent then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
			end
		end

		isExitingSafely = false
	end

	local function ensureExitHook()
		if exitHookInstalled or type(hookmetamethod) ~= "function" then
			return
		end
		local getMethodFn = (type(getnamecallmethod) == "function") and getnamecallmethod or nil
		if not getMethodFn then
			return
		end
		exitHookInstalled = true

		local checkCallerFn = (type(checkcaller) == "function") and checkcaller or function()
			return false
		end

		oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
			if enabled and not isExitingSafely and not checkCallerFn() then
				local method = getMethodFn()
				if method == "FireServer" and typeof(self) == "Instance" then
					local name = self.Name
					if name == "CarExtra" or name == "CarAction" then
						local args = { ... }
						if args[1] == "leave" then
							local _, chassis = getCurrentCar()
							if chassis and chassis.AssemblyLinearVelocity.Magnitude > SAFE_EXIT_SPEED_THRESHOLD then
								task.spawn(performSafeExit, self, args)
								return nil
							end
						end
					end
				end
			end

			return oldNamecall(self, ...)
		end)
	end

	local function suppressFallClientHeartbeat()
		if type(getconnections) ~= "function" then
			return
		end
		local ok, conns = pcall(getconnections, services.RunService.Heartbeat)
		if not ok or type(conns) ~= "table" then
			return
		end
		for _, conn in ipairs(conns) do
			local fn = conn.Function
			if conn.Enabled and type(fn) == "function" and type(conn.Disable) == "function" then
				local src = debug.info(fn, "s")
				if type(src) == "string" and string.find(src, "FallClient", 1, true) then
					if pcall(conn.Disable, conn) then
						table.insert(suppressedFallConns, conn)
					end
				end
			end
		end
	end

	local function restoreFallClientHeartbeat()
		for _, conn in ipairs(suppressedFallConns) do
			if conn and type(conn.Enable) == "function" then
				pcall(conn.Enable, conn)
			end
		end
		table.clear(suppressedFallConns)
	end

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

	---Enable No Fall Damage by suppressing FallClient and clamping terminal vertical velocity.
	function NoFallDamage.enable()
		if enabled then
			return
		end
		enabled = true

		local charFolder = services.getCharacterFolder and services.getCharacterFolder() or nil
		if charFolder then
			if not hasOrigFallSafeDrop then
				origFallSafeDrop = charFolder:GetAttribute("FallSafeDrop")
				hasOrigFallSafeDrop = true
			end
			pcall(charFolder.SetAttribute, charFolder, "FallSafeDrop", SAFE_DROP_HEIGHT)
			fallAttrConn = charFolder:GetAttributeChangedSignal("FallSafeDrop"):Connect(function()
				if enabled and charFolder:GetAttribute("FallSafeDrop") ~= SAFE_DROP_HEIGHT then
					pcall(charFolder.SetAttribute, charFolder, "FallSafeDrop", SAFE_DROP_HEIGHT)
				end
			end)
		end

		suppressFallClientHeartbeat()
		ensureExitHook()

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
		if fallAttrConn then
			fallAttrConn:Disconnect()
			fallAttrConn = nil
		end

		local charFolder = services.getCharacterFolder and services.getCharacterFolder() or nil
		if charFolder and hasOrigFallSafeDrop then
			pcall(charFolder.SetAttribute, charFolder, "FallSafeDrop", origFallSafeDrop)
			origFallSafeDrop = nil
			hasOrigFallSafeDrop = false
		end

		restoreFallClientHeartbeat()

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
