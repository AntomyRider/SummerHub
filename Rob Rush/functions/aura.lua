return function(services)
	-- Constants.
	local HEAD_CANDIDATES = { "Head", "UpperTorso", "Torso", "LowerTorso" }
	local BODY_CANDIDATES = { "UpperTorso", "Torso", "LowerTorso", "Head" }

	-- State.
	local Aura = {}
	local enabled = false
	local targetPart = "Head"
	local range = 80
	local heartbeatConn = nil
	local lastShotAt = 0

	local localPlayer = services.getPlayer()

	-- Police skips Police; Criminal has no team exclusions.
	local function isValidTeamTarget(player)
		if not player or player == localPlayer then
			return false
		end

		local localRole = services.getPlayerRole(localPlayer)
		local targetRole = services.getPlayerRole(player)
		if localRole == "Police" and targetRole == "Police" then
			return false
		end

		return true
	end

	-- Match GunFeel.cast by skipping HumanoidRootPart hits during wall checks.
	local function isVisible(origin, part, character)
		local filter = {}
		local localChar = services.getCharacter(localPlayer)
		if localChar then
			table.insert(filter, localChar)
		end

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = filter

		local direction = part.Position - origin
		for _ = 1, 8 do
			local result = services.Workspace:Raycast(origin, direction, params)
			if not result then
				return true
			end
			if result.Instance and result.Instance.Name == "HumanoidRootPart" then
				table.insert(filter, result.Instance)
				params.FilterDescendantsInstances = filter
				continue
			end
			return result.Instance and result.Instance:IsDescendantOf(character)
		end

		return false
	end

	local function resolveVisiblePart(character, origin)
		if not character then
			return nil
		end

		local candidates = (targetPart == "Head") and HEAD_CANDIDATES or BODY_CANDIDATES
		for _, name in ipairs(candidates) do
			local part = character:FindFirstChild(name)
			if part and isVisible(origin, part, character) then
				return part
			end
		end

		return nil
	end

	local function findTarget(origin)
		local bestStanding = nil
		local bestStandingDist = range
		local bestDowned = nil
		local bestDownedDist = range

		for _, player in ipairs(services.getPlayers()) do
			if isValidTeamTarget(player) then
				local character = services.getCharacter(player)
				local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
				local health = humanoid and humanoid.Health or 0
				if health > 0 then
					local part = resolveVisiblePart(character, origin)
					if part then
						local dist = (part.Position - origin).Magnitude
						if dist <= range then
							if health > 1 then
								if dist <= bestStandingDist then
									bestStandingDist = dist
									bestStanding = {
										player = player,
										part = part,
										distance = dist,
									}
								end
							elseif dist <= bestDownedDist then
								bestDownedDist = dist
								bestDowned = {
									player = player,
									part = part,
									distance = dist,
								}
							end
						end
					end
				end
			end
		end

		return bestStanding or bestDowned
	end

	local function stepAura()
		if not enabled then
			return
		end

		local localChar = services.getCharacter()
		local localHum = services.getHumanoid()
		if not localChar or not localHum or localHum.Health <= 0 then
			return
		end

		local config = services.getWeaponConfig()
		local combatRemote = services.getCombatRemote()
		if not config or not combatRemote then
			return
		end

		local weapon = localChar:GetAttribute("Weapon")
		local cfg = weapon and config[weapon] or nil
		if type(cfg) ~= "table" or cfg.kind ~= "gun" then
			return
		end

		local cd = (cfg.rr and cfg.rr.cd) or (60 / math.max(cfg.rpm or 600, 1))
		local now = os.clock()
		if now - lastShotAt < cd then
			return
		end

		local slot = (localPlayer:GetAttribute("RREq_weapon_1") == weapon) and 1 or 0
		local mag = localPlayer:GetAttribute("RRMag_" .. slot) or 0
		local wear = localPlayer:GetAttribute("RRWear_" .. slot) or 0
		if mag <= 0 or wear >= 3 then
			return
		end

		local localHead = localChar:FindFirstChild("Head")
		local hrp = localChar:FindFirstChild("HumanoidRootPart")
		local origin = (localHead and localHead.Position)
			or (hrp and hrp.Position + Vector3.new(0, 1.5, 0))
		if not origin then
			return
		end

		local target = findTarget(origin)
		if not target then
			return
		end

		lastShotAt = now

		local pellets = cfg.pellets or 1
		if pellets > 1 then
			local hitPositions = {}
			local hitParts = {}
			local carHits = {}
			for i = 1, pellets do
				hitPositions[i] = target.part.Position
				hitParts[i] = target.part
				carHits[i] = false
			end
			combatRemote:FireServer("shoot", origin, hitPositions, hitParts, carHits)
		else
			combatRemote:FireServer("shoot", origin, target.part.Position, target.part, nil)
		end
	end

	---Enable 360-degree Aura Shooting within range.
	function Aura.enable()
		if enabled then
			return
		end
		enabled = true

		if not heartbeatConn then
			heartbeatConn = services.RunService.Heartbeat:Connect(stepAura)
		end
	end

	---Disable Aura Shooting.
	function Aura.disable()
		enabled = false
		if heartbeatConn then
			heartbeatConn:Disconnect()
			heartbeatConn = nil
		end
	end

	---Toggle Aura Shooting state.
	function Aura.setEnabled(state)
		if state == true then
			Aura.enable()
		else
			Aura.disable()
		end
	end

	---Return whether Aura Shooting is currently enabled.
	function Aura.isEnabled()
		return enabled
	end

	---Set maximum Aura Shooting range in studs.
	function Aura.setRange(value)
		local num = tonumber(value)
		if num then
			range = math.clamp(num, 20, 200)
		end
	end

	---Sync Aura target limb ("Head" or "Body").
	function Aura.setTargetPart(partName)
		if partName == "Body" then
			targetPart = "Body"
		else
			targetPart = "Head"
		end
	end

	---Clean up connections.
	function Aura.destroy()
		Aura.disable()
	end

	return Aura
end
