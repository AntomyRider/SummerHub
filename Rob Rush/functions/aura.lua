return function(services, tracers)
	-- Constants.
	local HEAD_CANDIDATES = { "Head", "UpperTorso", "Torso" }
	local BODY_CANDIDATES = { "UpperTorso", "Torso", "LowerTorso", "Head" }
	local FX_FOLDERS = { "RRVfx", "RRInteractFx", "RRAmbient" }
	local SAFE_ATTR_NAMES = {
		"RRSafe",
		"Safe",
		"SafeZone",
		"RRSafeZone",
		"Protected",
		"RRProtected",
		"Invincible",
		"RRInvincible",
		"God",
		"Neutral",
		"RRNeutral",
	}
	local BLOCKED_RR_STATES = {
		Dead = true,
		Hidden = true,
		Arrested = true,
		Safe = true,
	}

	-- State.
	local Aura = {}
	local enabled = false
	local targetPart = "Head"
	local priorityMode = "Lowest HP"
	local range = 80
	local lastShotAt = 0
	local burstIndex = 0
	local lastSfxWeapon = nil
	local lastAutoSound = nil
	local sfxModuleCache = nil

	local localPlayer = services.getPlayer()

	local function hasSafeAttribute(instance)
		if not instance then
			return false
		end
		for _, attrName in ipairs(SAFE_ATTR_NAMES) do
			local value = instance:GetAttribute(attrName)
			if value == true or (type(value) == "number" and value > 0) then
				return true
			end
		end
		return false
	end

	local function isEntitySafe(player, character)
		if character then
			if character:FindFirstChildOfClass("ForceField") then
				return true
			end
			local rrState = character:GetAttribute("RRState")
			if type(rrState) == "string" and BLOCKED_RR_STATES[rrState] then
				return true
			end
			if hasSafeAttribute(character) then
				return true
			end
		end
		if hasSafeAttribute(player) then
			return true
		end
		return false
	end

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

	-- Match GunFeel.cast and CarHit while skipping non-solid/transparent obstacles (hard wall check).
	local function isVisible(origin, targetPos, part, character)
		local filter = {}
		local localChar = services.getCharacter(localPlayer)
		if localChar then
			table.insert(filter, localChar)
		end
		for _, folderName in ipairs(FX_FOLDERS) do
			local folder = services.Workspace:FindFirstChild(folderName)
			if folder then
				table.insert(filter, folder)
			end
		end

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = filter

		local direction = targetPos - origin
		local dist = direction.Magnitude
		if dist <= 0.001 then
			return true, nil, targetPos, part
		end
		local unitDir = direction.Unit
		local carHit = services.getCarHit()
		local gunFeel = services.getGunFeel and services.getGunFeel() or nil
		local castFn = (gunFeel and type(gunFeel.cast) == "function") and gunFeel.cast or nil

		for _ = 1, 16 do
			local result = castFn and castFn(origin, direction, params) or services.Workspace:Raycast(origin, direction, params)
			if not result then
				return true, nil, targetPos, part
			end

			local hitInst = result.Instance
			if not hitInst then
				return true, nil, targetPos, part
			end
			if hitInst:IsDescendantOf(character) then
				return true, nil, targetPos, part
			end
			if hitInst.Name == "HumanoidRootPart" then
				table.insert(filter, hitInst)
				params.FilterDescendantsInstances = filter
				continue
			end

			if carHit then
				local okCar, car, info = pcall(carHit.carOf, hitInst)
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
					if okCast and hitType == "person" and personHit and personHit.Instance and personHit.Instance:IsDescendantOf(character) then
						return true, { car, localOrigin, localDir }, personHit.Position, personHit.Instance
					end
					return false, nil, nil, nil
				end
			end

			local accessory = hitInst:FindFirstAncestorOfClass("Accessory")
			if accessory then
				table.insert(filter, accessory)
				params.FilterDescendantsInstances = filter
				continue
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
			if part and part:IsA("BasePart") then
				local visible, carHitData, hitPos, hitInst = isVisible(origin, part.Position, part, character)
				if visible then
					return part, carHitData, hitPos, hitInst
				end
			end
		end

		return nil, nil, nil, nil
	end

	local function isBetterTarget(candidate, currentBest)
		if not currentBest then
			return true
		end
		if priorityMode == "Lowest HP" then
			if candidate.health ~= currentBest.health then
				return candidate.health < currentBest.health
			end
		end
		return candidate.distance < currentBest.distance
	end

	local function findTarget(origin)
		local localIsPolice = services.getPlayerRole(localPlayer) == "Police"
		local bestStanding = nil
		local bestDowned = nil

		for _, player in ipairs(services.getPlayers()) do
			if isValidTeamTarget(player) then
				local character = services.getCharacter(player)
				local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
				local health = humanoid and humanoid.Health or 0
				local isDowned = health > 0 and services.isPlayerDowned(player) or false
				if health > 0
					and not (localIsPolice and isDowned)
					and not isEntitySafe(player, character) then
					local anchor = character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")
					if anchor and (anchor.Position - origin).Magnitude <= range + 4 then
						local part, carHitData, hitPos, hitInst = resolveVisiblePart(character, origin)
						if part then
							local dist = (part.Position - origin).Magnitude
							if dist <= range then
								local candidate = {
									player = player,
									part = part,
									origin = origin,
									carHit = carHitData,
									hitPos = hitPos or part.Position,
									hitInst = hitInst or part,
									distance = dist,
									health = health,
								}
								if not isDowned then
									if isBetterTarget(candidate, bestStanding) then
										bestStanding = candidate
									end
								elseif isBetterTarget(candidate, bestDowned) then
									bestDowned = candidate
								end
							end
						end
					end
				end
			end
		end

		return bestStanding or bestDowned
	end

	local function getSfxModule()
		if sfxModuleCache then
			return sfxModuleCache
		end
		local weaponsFolder = services.ReplicatedStorage:FindFirstChild("RobRushWeapons")
		local sfxMod = weaponsFolder and weaponsFolder:FindFirstChild("Sfx") or nil
		if sfxMod and sfxMod:IsA("ModuleScript") then
			local ok, mod = pcall(require, sfxMod)
			if ok and type(mod) == "table" then
				sfxModuleCache = mod
				return mod
			end
		end
		return nil
	end

	-- Rob Rush guns have no shoot AnimationTrack; CombatClient drives kick and audio via GunFeel.bodyKick + Sfx.shot.
	local function playShootFeedback(character, cfg, cd, now)
		if lastSfxWeapon == cfg and (now - lastShotAt) <= (cd * 2 + 0.05) then
			burstIndex += 1
		else
			burstIndex = 0
		end
		lastSfxWeapon = cfg

		local gunFeel = services.getGunFeel and services.getGunFeel() or nil
		if gunFeel and type(gunFeel.bodyKick) == "function" then
			pcall(gunFeel.bodyKick, character, cfg, burstIndex)
		end

		if cfg.sfx then
			local sfx = getSfxModule()
			if sfx and type(sfx.shot) == "function" then
				if cfg.mode == "auto" and lastAutoSound and lastAutoSound.Parent then
					lastAutoSound.Volume = lastAutoSound.Volume * 0.5
				end
				local okSfx, snd = pcall(
					sfx.shot,
					cfg,
					nil,
					0.93 + math.random() * 0.14,
					0.97 + math.random() * 0.06
				)
				if okSfx and typeof(snd) == "Instance" and snd:IsA("Sound") then
					lastAutoSound = snd
				end
			end
		end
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
		if isEntitySafe(localPlayer, localChar) then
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
			if type(services.ensureWeaponEquipped) == "function" then
				services.ensureWeaponEquipped()
			end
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

		lastShotAt = (lastShotAt == 0) and now or math.max(lastShotAt + cd, now - cd)

		if target.player and type(services.notifyShotTarget) == "function" then
			services.notifyShotTarget(target.player)
		end

		local shootOrigin = target.origin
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
			combatRemote:FireServer("shoot", shootOrigin, hitPositions, hitParts, carHits)
		else
			combatRemote:FireServer("shoot", shootOrigin, target.hitPos, target.hitInst, target.carHit)
		end

		playShootFeedback(localChar, cfg, cd, now)

		if tracers and type(tracers.draw) == "function" then
			tracers.draw(target.hitPos, shootOrigin)
		end
	end

	---Enable 360-degree Aura Shooting within range.
	function Aura.enable()
		if enabled then
			return
		end
		enabled = true

		if services.Threads then
			services.Threads.spawnLoop("aura_shoot", "heartbeat", stepAura)
		end
	end

	---Disable Aura Shooting.
	function Aura.disable()
		enabled = false
		lastAutoSound = nil
		lastSfxWeapon = nil
		burstIndex = 0
		if services.Threads then
			services.Threads.stop("aura_shoot")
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

	---Set Aura target selection priority ("Lowest HP" or "Closest").
	function Aura.setPriority(mode)
		if mode == "Closest" then
			priorityMode = "Closest"
		else
			priorityMode = "Lowest HP"
		end
	end

	---Clean up connections.
	function Aura.destroy()
		Aura.disable()
	end

	return Aura
end
