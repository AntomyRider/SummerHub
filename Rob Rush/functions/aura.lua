return function(services, tracers)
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

	-- Police skips Police and Civilian; Criminal has no team exclusions.
	local function isValidTeamTarget(player)
		if not player or player == localPlayer then
			return false
		end

		local localRole = services.getPlayerRole(localPlayer)
		local targetRole = services.getPlayerRole(player)
		if localRole == "Police" and (targetRole == "Police" or targetRole == "Civilian") then
			return false
		end

		return true
	end

	-- Match GunFeel.cast and CarHit so targets inside cars are shootable through glass.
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
		local dist = direction.Magnitude
		if dist <= 0.001 then
			return true, nil, part.Position, part
		end
		local unitDir = direction.Unit
		local carHit = services.getCarHit()

		for _ = 1, 8 do
			local result = services.Workspace:Raycast(origin, direction, params)
			if not result then
				return true, nil, part.Position, part
			end
			if result.Instance and result.Instance.Name == "HumanoidRootPart" then
				table.insert(filter, result.Instance)
				params.FilterDescendantsInstances = filter
				continue
			end
			if result.Instance and result.Instance:IsDescendantOf(character) then
				return true, nil, part.Position, part
			end

			if carHit and result.Instance then
				local okCar, car, info = pcall(carHit.carOf, result.Instance)
				if okCar and car and car:FindFirstChild("Chassis") then
					local chassisCF = car.Chassis.CFrame
					local localOrigin = chassisCF:PointToObjectSpace(origin)
					local localDir = chassisCF:VectorToObjectSpace(unitDir)
					local okCast, hitType, _, personHit = pcall(
						carHit.cast,
						car,
						info,
						chassisCF,
						localOrigin,
						localDir,
						dist + 2,
						localChar
					)
					if okCast then
						if hitType == "person" and personHit and personHit.Instance and personHit.Instance:IsDescendantOf(character) then
							return true, { car, localOrigin, localDir }, personHit.Position, personHit.Instance
						elseif hitType == "body" then
							return false, nil, nil, nil
						end
					end

					table.insert(filter, car)
					params.FilterDescendantsInstances = filter
					continue
				end
			end

			return false, nil, nil, nil
		end

		return false, nil, nil, nil
	end

	local function resolveVisiblePart(character, origin)
		if not character then
			return nil, nil, nil, nil
		end

		local candidates = (targetPart == "Head") and HEAD_CANDIDATES or BODY_CANDIDATES
		for _, name in ipairs(candidates) do
			local part = character:FindFirstChild(name)
			if part then
				local visible, carHitData, hitPos, hitInst = isVisible(origin, part, character)
				if visible then
					return part, carHitData, hitPos, hitInst
				end
			end
		end

		return nil, nil, nil, nil
	end

	local function findTarget(origin)
		local localIsPolice = services.getPlayerRole(localPlayer) == "Police"
		local bestStanding = nil
		local bestStandingDist = range
		local bestDowned = nil
		local bestDownedDist = range

		for _, player in ipairs(services.getPlayers()) do
			if isValidTeamTarget(player) then
				local character = services.getCharacter(player)
				local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
				local health = humanoid and humanoid.Health or 0
				local isDowned = health > 0 and services.isPlayerDowned(player) or false
				if health > 0 and not (localIsPolice and isDowned) then
					local part, carHitData, hitPos, hitInst = resolveVisiblePart(character, origin)
					if part then
						local dist = (part.Position - origin).Magnitude
						if dist <= range then
							if not isDowned then
								if dist <= bestStandingDist then
									bestStandingDist = dist
									bestStanding = {
										player = player,
										part = part,
										carHit = carHitData,
										hitPos = hitPos or part.Position,
										hitInst = hitInst or part,
										distance = dist,
									}
								end
							elseif dist <= bestDownedDist then
								bestDownedDist = dist
								bestDowned = {
									player = player,
									part = part,
									carHit = carHitData,
									hitPos = hitPos or part.Position,
									hitInst = hitInst or part,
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

		if target.player and type(services.notifyShotTarget) == "function" then
			services.notifyShotTarget(target.player)
		end

		local pellets = cfg.pellets or 1
		if pellets > 1 then
			local hitPositions = {}
			local hitParts = {}
			local carHits = {}
			for i = 1, pellets do
				hitPositions[i] = target.hitPos
				hitParts[i] = target.hitInst
				carHits[i] = target.carHit or false
			end
			combatRemote:FireServer("shoot", origin, hitPositions, hitParts, carHits)
		else
			combatRemote:FireServer("shoot", origin, target.hitPos, target.hitInst, target.carHit)
		end

		if tracers and type(tracers.draw) == "function" then
			tracers.draw(target.hitPos, origin)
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
			range = math.clamp(num, 20, 400)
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
