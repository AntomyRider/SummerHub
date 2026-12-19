return function(services)
	-- Constants.
	local MIN_BASE_SPEED = 16
	local KNOCKBACK_SPEED_MULT = 1.65
	local MOVER_CLASSES = {
		BodyVelocity = true,
		BodyForce = true,
		BodyThrust = true,
		BodyAngularVelocity = true,
		LinearVelocity = true,
		VectorForce = true,
		AngularVelocity = true,
	}

	-- State.
	local NoKnockback = {}
	local enabled = false
	local charAddedConn = nil
	local descendantConn = nil

	local localPlayer = services.getPlayer()

	local function isKnockbackMover(inst)
		return inst and MOVER_CLASSES[inst.ClassName] == true
	end

	local function removeExternalMovers(character)
		for _, inst in ipairs(character:GetDescendants()) do
			if isKnockbackMover(inst) then
				pcall(inst.Destroy, inst)
			end
		end
	end

	local function stepNoKnockback()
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

		local vel = hrp.AssemblyLinearVelocity
		local horiz = Vector3.new(vel.X, 0, vel.Z)
		local baseSpeed = math.max(humanoid.WalkSpeed, MIN_BASE_SPEED)

		if horiz.Magnitude > baseSpeed * KNOCKBACK_SPEED_MULT then
			local moveDir = humanoid.MoveDirection
			local safeHoriz = moveDir.Magnitude > 0.01 and (moveDir.Unit * baseSpeed) or Vector3.zero
			hrp.AssemblyLinearVelocity = Vector3.new(safeHoriz.X, vel.Y, safeHoriz.Z)
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
	end

	local function bindCharacter(character)
		if descendantConn then
			descendantConn:Disconnect()
			descendantConn = nil
		end
		if not enabled or not character then
			return
		end

		descendantConn = character.DescendantAdded:Connect(function(inst)
			if not enabled then
				return
			end
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.SeatPart ~= nil then
				return
			end
			if isKnockbackMover(inst) then
				pcall(inst.Destroy, inst)
			end
		end)

		removeExternalMovers(character)
	end

	---Enable No Knockback by stripping external force movers and clamping impulse velocity.
	function NoKnockback.enable()
		if enabled then
			return
		end
		enabled = true

		if type(services.setCharacterEventFilter) == "function" then
			services.setCharacterEventFilter("no_knockback", function(action)
				return action == "push"
			end)
		end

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
			services.Threads.spawnLoop("no_knockback", "heartbeat", stepNoKnockback)
		end
	end

	---Disable No Knockback and clean up connections.
	function NoKnockback.disable()
		enabled = false

		if type(services.setCharacterEventFilter) == "function" then
			services.setCharacterEventFilter("no_knockback", nil)
		end

		if services.Threads then
			services.Threads.stop("no_knockback")
		end
		if charAddedConn then
			charAddedConn:Disconnect()
			charAddedConn = nil
		end
		if descendantConn then
			descendantConn:Disconnect()
			descendantConn = nil
		end
	end

	---Toggle No Knockback state.
	function NoKnockback.setEnabled(state)
		if state == true then
			NoKnockback.enable()
		else
			NoKnockback.disable()
		end
	end

	---Return whether No Knockback is currently enabled.
	function NoKnockback.isEnabled()
		return enabled
	end

	---Clean up all connections on shutdown.
	function NoKnockback.destroy()
		NoKnockback.disable()
	end

	return NoKnockback
end
