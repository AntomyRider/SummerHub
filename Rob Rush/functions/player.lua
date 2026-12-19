return function(services)
	-- Constants.
	local FALLBACK_WALK_SPEED = 13
	local FALLBACK_JUMP_HEIGHT = 6.9
	local FALLBACK_JUMP_POWER = 19.64

	-- State.
	local PlayerMod = {}
	local speedEnabled = false
	local jumpEnabled = false
	local defaultsCaptured = false
	local defaultWalkSpeed = FALLBACK_WALK_SPEED
	local defaultJumpHeight = FALLBACK_JUMP_HEIGHT
	local defaultJumpPower = FALLBACK_JUMP_POWER
	local defaultUseJumpPower = true
	local walkSpeed = FALLBACK_WALK_SPEED
	local jumpHeight = FALLBACK_JUMP_HEIGHT
	local charAddedConn = nil
	local stateConn = nil
	local animatePatch = nil
	local patchedCharacter = nil

	local localPlayer = services.getPlayer()

	local function captureDefaults(humanoid)
		if defaultsCaptured or not humanoid then
			return
		end

		defaultsCaptured = true
		defaultWalkSpeed = (humanoid.WalkSpeed > 0) and humanoid.WalkSpeed or FALLBACK_WALK_SPEED
		defaultJumpHeight = (humanoid.JumpHeight > 0) and humanoid.JumpHeight or FALLBACK_JUMP_HEIGHT
		defaultJumpPower = (humanoid.JumpPower > 0) and humanoid.JumpPower or FALLBACK_JUMP_POWER
		defaultUseJumpPower = humanoid.UseJumpPower

		if walkSpeed == FALLBACK_WALK_SPEED then
			walkSpeed = math.floor(defaultWalkSpeed + 0.5)
		end
		if jumpHeight == FALLBACK_JUMP_HEIGHT then
			jumpHeight = math.floor(defaultJumpHeight * 10 + 0.5) / 10
		end
	end

	local initialHumanoid = services.getHumanoid()
	if initialHumanoid then
		captureDefaults(initialHumanoid)
	end

	local function copyNumbers(tbl)
		local out = {}
		for k, v in pairs(tbl) do
			if type(v) == "number" then
				out[k] = v
			end
		end
		return out
	end

	-- Locate Animate's RenderStepped upvalue tables (jump physics + locomotion speeds).
	local function getAnimatePatch(character)
		if animatePatch and patchedCharacter == character then
			return animatePatch
		end

		animatePatch = nil
		patchedCharacter = character

		if not character or type(getconnections) ~= "function" or not services.RunService then
			return nil
		end

		local ok, conns = pcall(getconnections, services.RunService.RenderStepped)
		if not ok or type(conns) ~= "table" then
			return nil
		end

		local jumpTable = nil
		local speedTables = {}

		for _, conn in ipairs(conns) do
			local fn = conn.Function
			if type(fn) == "function" then
				local src = debug.info(fn, "s")
				if type(src) == "string" and string.find(src, "Animate", 1, true) then
					for i = 1, 80 do
						local okUp, val = pcall(debug.getupvalue, fn, i)
						if not okUp then
							break
						end
						if type(val) == "table" then
							if type(val.V0) == "number" and type(val.M) == "number" and type(val.GRAVITY) == "number" then
								jumpTable = {
									tbl = val,
									origV0 = val.V0,
								}
							elseif type(val.jog) == "number" and type(val.sprint) == "number" and val.jog > 1 then
								table.insert(speedTables, {
									tbl = val,
									orig = copyNumbers(val),
								})
							end
						end
					end
					if jumpTable or #speedTables > 0 then
						break
					end
				end
			end
		end

		if not jumpTable and #speedTables == 0 then
			return nil
		end

		animatePatch = {
			jump = jumpTable,
			speeds = speedTables,
		}
		return animatePatch
	end

	local function getEffectiveGravity(patch)
		if patch and patch.jump and patch.jump.tbl then
			local g = patch.jump.tbl.GRAVITY * patch.jump.tbl.M
			if g > 1 then
				return g
			end
		end
		return (services.Workspace and services.Workspace.Gravity) or 196.2
	end

	local function getTargetJumpVelocity(patch)
		local gravity = getEffectiveGravity(patch)
		return math.sqrt(2 * gravity * jumpHeight)
	end

	local function applySpeedPatch(character)
		local patch = getAnimatePatch(character)
		if not patch then
			return
		end

		for _, entry in ipairs(patch.speeds) do
			local tbl = entry.tbl
			local orig = entry.orig
			if speedEnabled then
				local baseJog = (orig.jog and orig.jog > 0) and orig.jog or FALLBACK_WALK_SPEED
				local ratio = walkSpeed / baseJog
				for key, origVal in pairs(orig) do
					tbl[key] = origVal * ratio
				end
			else
				for key, origVal in pairs(orig) do
					tbl[key] = origVal
				end
			end
		end

		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		if humanoid and humanoid.SeatPart == nil then
			humanoid.WalkSpeed = speedEnabled and walkSpeed or defaultWalkSpeed
		end
	end

	local function applyJumpPatch(character)
		local patch = getAnimatePatch(character)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil

		if patch and patch.jump and patch.jump.tbl then
			local jtbl = patch.jump.tbl
			if jumpEnabled then
				local targetVy = getTargetJumpVelocity(patch)
				jtbl.V0 = targetVy / math.max(jtbl.M, 0.001)
				if humanoid then
					humanoid.UseJumpPower = true
					humanoid.JumpPower = targetVy
					humanoid.JumpHeight = jumpHeight
				end
			else
				jtbl.V0 = patch.jump.origV0
				if humanoid then
					humanoid.UseJumpPower = defaultUseJumpPower
					humanoid.JumpPower = patch.jump.origV0 * jtbl.M
					humanoid.JumpHeight = defaultJumpHeight
				end
			end
			return
		end

		if humanoid then
			if jumpEnabled then
				local targetVy = getTargetJumpVelocity(nil)
				humanoid.UseJumpPower = true
				humanoid.JumpPower = targetVy
				humanoid.JumpHeight = jumpHeight
			elseif defaultsCaptured then
				humanoid.UseJumpPower = defaultUseJumpPower
				humanoid.JumpPower = defaultJumpPower
				humanoid.JumpHeight = defaultJumpHeight
			end
		end
	end

	local function applyJumpVelocity(character, hrp)
		if not hrp then
			return
		end
		local patch = getAnimatePatch(character)
		local targetVy = getTargetJumpVelocity(patch)
		local vel = hrp.AssemblyLinearVelocity
		if vel.Y < targetVy * 0.95 then
			hrp.AssemblyLinearVelocity = Vector3.new(vel.X, targetVy, vel.Z)
		end
	end

	local function bindCharacter(character)
		if stateConn then
			stateConn:Disconnect()
			stateConn = nil
		end
		animatePatch = nil
		patchedCharacter = nil

		if not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if not humanoid then
			return
		end
		if not defaultsCaptured then
			captureDefaults(humanoid)
		end

		-- Re-apply patches after Animate initializes its RenderStepped callback.
		task.defer(function()
			if character.Parent and (speedEnabled or jumpEnabled) then
				if speedEnabled then
					applySpeedPatch(character)
				end
				if jumpEnabled then
					applyJumpPatch(character)
				end
			end
		end)
		task.delay(0.6, function()
			if character.Parent and (speedEnabled or jumpEnabled) then
				if speedEnabled then
					applySpeedPatch(character)
				end
				if jumpEnabled then
					applyJumpPatch(character)
				end
			end
		end)

		stateConn = humanoid.StateChanged:Connect(function(_, newState)
			if not jumpEnabled or humanoid.SeatPart ~= nil then
				return
			end
			if newState == Enum.HumanoidStateType.Jumping then
				local hrp = character:FindFirstChild("HumanoidRootPart")
				applyJumpVelocity(character, hrp)
				task.defer(function()
					if jumpEnabled and humanoid.Health > 0 and humanoid.SeatPart == nil then
						applyJumpVelocity(character, character:FindFirstChild("HumanoidRootPart"))
					end
				end)
			end
		end)
	end

	local function syncBindings()
		services.customWalkSpeed = speedEnabled and walkSpeed or nil

		local character = services.getCharacter()
		if character then
			applySpeedPatch(character)
			applyJumpPatch(character)
		end

		if speedEnabled or jumpEnabled then
			if localPlayer and not charAddedConn then
				charAddedConn = localPlayer.CharacterAdded:Connect(function(newChar)
					bindCharacter(newChar)
				end)
			end
			if character and not stateConn then
				bindCharacter(character)
			end
			return
		end

		if stateConn then
			stateConn:Disconnect()
			stateConn = nil
		end
		if charAddedConn then
			charAddedConn:Disconnect()
			charAddedConn = nil
		end
	end

	---Return the game character's default WalkSpeed (rounded).
	function PlayerMod.getDefaultSpeed()
		local humanoid = services.getHumanoid()
		if humanoid and not defaultsCaptured then
			captureDefaults(humanoid)
		end
		return math.floor(defaultWalkSpeed + 0.5)
	end

	---Return the game character's default JumpHeight (rounded to 1 decimal).
	function PlayerMod.getDefaultJumpHeight()
		local humanoid = services.getHumanoid()
		if humanoid and not defaultsCaptured then
			captureDefaults(humanoid)
		end
		return math.floor(defaultJumpHeight * 10 + 0.5) / 10
	end

	---Enable or disable custom WalkSpeed.
	function PlayerMod.setSpeedEnabled(state)
		local nextState = state == true
		if speedEnabled == nextState then
			return
		end
		speedEnabled = nextState
		syncBindings()
	end

	---Set custom WalkSpeed (clamped between 8 and 100).
	function PlayerMod.setWalkSpeed(value)
		local num = tonumber(value)
		if num then
			walkSpeed = math.clamp(num, 8, 100)
			if speedEnabled then
				services.customWalkSpeed = walkSpeed
				local character = services.getCharacter()
				if character then
					applySpeedPatch(character)
				end
			end
		end
	end

	---Enable or disable custom JumpHeight.
	function PlayerMod.setJumpEnabled(state)
		local nextState = state == true
		if jumpEnabled == nextState then
			return
		end
		jumpEnabled = nextState
		syncBindings()
	end

	---Set custom JumpHeight in studs (clamped between 4 and 100).
	function PlayerMod.setJumpHeight(value)
		local num = tonumber(value)
		if num then
			jumpHeight = math.clamp(num, 4, 100)
			if jumpEnabled then
				local character = services.getCharacter()
				if character then
					applyJumpPatch(character)
				end
			end
		end
	end

	---Restore default movement values and stop active listeners.
	function PlayerMod.destroy()
		PlayerMod.setSpeedEnabled(false)
		PlayerMod.setJumpEnabled(false)
	end

	return PlayerMod
end
