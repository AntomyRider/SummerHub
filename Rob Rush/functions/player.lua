return function(services)
	-- Constants.
	local FALLBACK_WALK_SPEED = 12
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

	local function stepPlayerMods()
		if not speedEnabled and not jumpEnabled then
			return
		end

		local character = services.getCharacter()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		if not humanoid or humanoid.Health <= 0 then
			return
		end
		if not defaultsCaptured then
			captureDefaults(humanoid)
		end
		if humanoid.SeatPart ~= nil then
			return
		end

		if speedEnabled then
			humanoid.WalkSpeed = walkSpeed
		end

		if jumpEnabled then
			local gravity = (services.Workspace and services.Workspace.Gravity) or 196.2
			local targetJumpPower = math.sqrt(2 * gravity * jumpHeight)
			humanoid.UseJumpPower = true
			humanoid.JumpPower = targetJumpPower
			humanoid.JumpHeight = jumpHeight
		end
	end

	local function syncLoop()
		if speedEnabled or jumpEnabled then
			if localPlayer and not charAddedConn then
				charAddedConn = localPlayer.CharacterAdded:Connect(function(character)
					local humanoid = character:WaitForChild("Humanoid", 3)
					if humanoid and not defaultsCaptured then
						captureDefaults(humanoid)
					end
				end)
			end
			if services.Threads then
				services.Threads.spawnLoop("player_mods", "heartbeat", stepPlayerMods)
			end
			return
		end

		if services.Threads then
			services.Threads.stop("player_mods")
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

		if not speedEnabled then
			local humanoid = services.getHumanoid()
			if humanoid and defaultsCaptured then
				humanoid.WalkSpeed = defaultWalkSpeed
			end
		end

		syncLoop()
	end

	---Set custom WalkSpeed (clamped between 8 and 100).
	function PlayerMod.setWalkSpeed(value)
		local num = tonumber(value)
		if num then
			walkSpeed = math.clamp(num, 8, 100)
		end
	end

	---Enable or disable custom JumpHeight.
	function PlayerMod.setJumpEnabled(state)
		local nextState = state == true
		if jumpEnabled == nextState then
			return
		end
		jumpEnabled = nextState

		if not jumpEnabled then
			local humanoid = services.getHumanoid()
			if humanoid and defaultsCaptured then
				humanoid.UseJumpPower = defaultUseJumpPower
				humanoid.JumpPower = defaultJumpPower
				humanoid.JumpHeight = defaultJumpHeight
			end
		end

		syncLoop()
	end

	---Set custom JumpHeight in studs (clamped between 4 and 100).
	function PlayerMod.setJumpHeight(value)
		local num = tonumber(value)
		if num then
			jumpHeight = math.clamp(num, 4, 100)
		end
	end

	---Restore default movement values and stop active loops.
	function PlayerMod.destroy()
		PlayerMod.setSpeedEnabled(false)
		PlayerMod.setJumpEnabled(false)
	end

	return PlayerMod
end
