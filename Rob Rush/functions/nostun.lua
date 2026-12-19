return function(services)
	-- Constants.
	local MIN_WALK_SPEED = 16
	local DEFAULT_JUMP_POWER = 50
	local DEFAULT_JUMP_HEIGHT = 7.2
	local STUN_STATES = {
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Physics,
		Enum.HumanoidStateType.GettingUp,
	}
	local CC_ATTR_PATTERNS = {
		"stun",
		"tase",
		"ragdoll",
		"knocked",
		"frozen",
		"freeze",
		"rooted",
		"paralyz",
		"shock",
		"cuff",
		"flash",
		"blind",
		"dizzy",
	}
	local COLLAPSE_ANIM_IDS = {
		["92884452310069"] = true, -- Man_Knock_Car_Fall
		["103611557469479"] = true, -- Man_Falling_Forward
		["112199398182860"] = true, -- Man_Falling_B
		["131431128120533"] = true, -- Man_Falling_ToKnock_F
		["104268151673237"] = true, -- Man_Falling_ToKnock_B
	}

	-- State.
	local NoStun = {}
	local enabled = false
	local connections = {}
	local charConnections = {}
	local boundCharacter = nil
	local boundHumanoid = nil

	local localPlayer = services.getPlayer()

	local function isCcAttribute(attrName)
		local lowered = string.lower(tostring(attrName))
		for _, pattern in ipairs(CC_ATTR_PATTERNS) do
			if string.find(lowered, pattern, 1, true) then
				return true
			end
		end
		return false
	end

	local function clearCcAttributes(instance)
		if not instance then
			return
		end
		local okAttrs, attrs = pcall(instance.GetAttributes, instance)
		if not okAttrs or type(attrs) ~= "table" then
			return
		end
		for attrName, value in pairs(attrs) do
			if value ~= nil and value ~= false and isCcAttribute(attrName) then
				pcall(instance.SetAttribute, instance, attrName, nil)
			end
		end
	end

	local function setStunStatesEnabled(humanoid, stateEnabled)
		if not humanoid then
			return
		end
		for _, stateType in ipairs(STUN_STATES) do
			pcall(humanoid.SetStateEnabled, humanoid, stateType, stateEnabled)
		end
	end

	local function isBlockedState(stateType)
		for _, blocked in ipairs(STUN_STATES) do
			if stateType == blocked then
				return true
			end
		end
		return false
	end

	-- Restore Motor6D joints and remove ragdoll BallSocketConstraints.
	local function fixRagdollJoints(character)
		for _, inst in ipairs(character:GetDescendants()) do
			if inst:IsA("Motor6D") then
				if not inst.Enabled then
					inst.Enabled = true
				end
			elseif inst:IsA("BallSocketConstraint") then
				pcall(inst.Destroy, inst)
			end
		end
	end

	-- Remove flashbang / tase screen overlays in Lighting.
	local function clearVisualStunEffects()
		local lighting = services.Lighting
		if not lighting then
			return
		end
		for _, inst in ipairs(lighting:GetChildren()) do
			if inst:IsA("BlurEffect") and inst.Enabled and inst.Size > 0 then
				inst.Enabled = false
			elseif inst:IsA("ColorCorrectionEffect") and inst.Enabled and inst.Brightness > 0.35 then
				inst.Brightness = 0
			end
		end
	end

	-- Stop active Rob Rush collapse/fall animations if one started before enabling.
	local function stopCollapseTracks(humanoid)
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator") or nil
		if not animator then
			return
		end
		local ok, tracks = pcall(animator.GetPlayingAnimationTracks, animator)
		if not ok or type(tracks) ~= "table" then
			return
		end
		for _, track in ipairs(tracks) do
			local anim = track and track.Animation
			local animId = anim and tostring(anim.AnimationId) or ""
			local numericId = string.match(animId, "%d+")
			if numericId and COLLAPSE_ANIM_IDS[numericId] then
				pcall(track.Stop, track, 0)
			end
		end
	end

	local function enforceNoStun()
		if not enabled then
			return
		end

		local character = services.getCharacter()
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		if not character or not humanoid or humanoid.Health <= 0 then
			return
		end

		clearCcAttributes(localPlayer)
		clearCcAttributes(character)
		clearVisualStunEffects()

		if humanoid.SeatPart ~= nil then
			return
		end

		setStunStatesEnabled(humanoid, false)
		pcall(humanoid.SetStateEnabled, humanoid, Enum.HumanoidStateType.Jumping, true)
		stopCollapseTracks(humanoid)

		local currentState = humanoid:GetState()
		if isBlockedState(currentState) then
			pcall(humanoid.ChangeState, humanoid, Enum.HumanoidStateType.Running)
		end

		if humanoid.PlatformStand then
			humanoid.PlatformStand = false
		end
		if not humanoid.AutoRotate then
			humanoid.AutoRotate = true
		end
		if humanoid.WalkSpeed < MIN_WALK_SPEED then
			humanoid.WalkSpeed = MIN_WALK_SPEED
		end
		if humanoid.UseJumpPower then
			if humanoid.JumpPower <= 0 then
				humanoid.JumpPower = DEFAULT_JUMP_POWER
			end
		elseif humanoid.JumpHeight <= 0 then
			humanoid.JumpHeight = DEFAULT_JUMP_HEIGHT
		end

		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and hrp.Anchored then
			hrp.Anchored = false
		end
	end

	local function clearCharConnections()
		for _, conn in ipairs(charConnections) do
			conn:Disconnect()
		end
		table.clear(charConnections)
	end

	local function bindCharacter(character)
		clearCharConnections()
		boundCharacter = character
		boundHumanoid = nil

		if not enabled or not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if not humanoid or not enabled then
			return
		end
		boundHumanoid = humanoid

		setStunStatesEnabled(humanoid, false)
		fixRagdollJoints(character)

		table.insert(charConnections, humanoid.StateChanged:Connect(function(_, newState)
			if not enabled or humanoid.SeatPart ~= nil then
				return
			end
			if isBlockedState(newState) then
				pcall(humanoid.ChangeState, humanoid, Enum.HumanoidStateType.Running)
			end
		end))

		table.insert(charConnections, character.AttributeChanged:Connect(function(attrName)
			if enabled and isCcAttribute(attrName) and character:GetAttribute(attrName) ~= nil then
				pcall(character.SetAttribute, character, attrName, nil)
			end
		end))

		table.insert(charConnections, character.DescendantAdded:Connect(function(inst)
			if not enabled or humanoid.SeatPart ~= nil then
				return
			end
			if inst:IsA("BallSocketConstraint") then
				pcall(inst.Destroy, inst)
			end
		end))

		enforceNoStun()
	end

	---Enable all-in-one No Stun (no ragdoll, tase, freeze, slow, or flash effects).
	function NoStun.enable()
		if enabled then
			return
		end
		enabled = true

		if type(services.setCharacterEventFilter) == "function" then
			services.setCharacterEventFilter("no_stun", function(action, _, lethal)
				if action == "launch" or action == "knockcar" or action == "arrestfall" then
					if action == "launch" and lethal ~= true then
						local charEvent = services.getCharacterEvent and services.getCharacterEvent() or nil
						if charEvent then
							task.defer(function()
								pcall(charEvent.FireServer, charEvent, "up")
							end)
						end
					end
					return true
				end
				return false
			end)
		end

		if localPlayer then
			table.insert(connections, localPlayer.AttributeChanged:Connect(function(attrName)
				if enabled and isCcAttribute(attrName) and localPlayer:GetAttribute(attrName) ~= nil then
					pcall(localPlayer.SetAttribute, localPlayer, attrName, nil)
				end
			end))

			table.insert(connections, localPlayer.CharacterAdded:Connect(function(character)
				bindCharacter(character)
			end))

			local currentChar = services.getCharacter()
			if currentChar then
				bindCharacter(currentChar)
			end
		end

		if services.Threads then
			services.Threads.spawnLoop("no_stun", "heartbeat", enforceNoStun)
		end
	end

	---Disable No Stun and restore humanoid states and connections.
	function NoStun.disable()
		enabled = false

		if type(services.setCharacterEventFilter) == "function" then
			services.setCharacterEventFilter("no_stun", nil)
		end

		if services.Threads then
			services.Threads.stop("no_stun")
		end

		clearCharConnections()
		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)

		local humanoid = boundHumanoid or services.getHumanoid()
		if humanoid then
			setStunStatesEnabled(humanoid, true)
		end
		boundCharacter = nil
		boundHumanoid = nil
	end

	---Toggle No Stun state.
	function NoStun.setEnabled(state)
		if state == true then
			NoStun.enable()
		else
			NoStun.disable()
		end
	end

	---Return whether No Stun is currently enabled.
	function NoStun.isEnabled()
		return enabled
	end

	---Clean up all connections and restore states.
	function NoStun.destroy()
		NoStun.disable()
	end

	return NoStun
end
