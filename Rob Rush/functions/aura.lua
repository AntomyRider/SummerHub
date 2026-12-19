return function(services, tracers)
	-- Constants.
	local HEAD_CANDIDATES = { "Head", "UpperTorso", "Torso" }
	local BODY_CANDIDATES = { "UpperTorso", "Torso", "LowerTorso", "Head" }
	local FX_FOLDERS = { "RRVfx", "RRInteractFx", "RRAmbient" }
	local SHOOT_ANIM_PATTERNS = { "shoot", "fire", "shot", "recoil", "attack" }
	local IGNORE_ANIM_PATTERNS = {
		"reload",
		"equip",
		"unequip",
		"draw",
		"holster",
		"idle",
		"hold",
		"aim",
		"ads",
		"walk",
		"run",
		"sprint",
		"crouch",
		"inspect",
	}
	local MANUAL_SHOT_WINDOW = 0.25

	-- State.
	local Aura = {}
	local enabled = false
	local targetPart = "Head"
	local priorityMode = "Lowest HP"
	local range = 80
	local lastShotAt = 0
	local boundAnimator = nil
	local charAddedConn = nil
	local animPlayedConn = nil
	local trackCache = {}
	local searchedWeapons = {}
	local capturedAnimIds = {}
	local lastManualShotAt = 0
	local isPlayingAuraAnim = false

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
				if health > 0 and not (localIsPolice and isDowned) then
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

	-- Normalize numbers, asset strings, or Animation instances into an rbxassetid string.
	local function normalizeAnimId(value)
		if typeof(value) == "Instance" and value:IsA("Animation") then
			return value.AnimationId ~= "" and value.AnimationId or nil
		end
		if type(value) == "number" and value >= 100000 then
			return "rbxassetid://" .. tostring(math.floor(value))
		end
		if type(value) == "string" then
			if string.match(value, "^rbxassetid://%d+") or string.match(value, "^https?://.*id=%d+") then
				return value
			end
			if string.match(value, "^%d+$") and (tonumber(value) or 0) >= 100000 then
				return "rbxassetid://" .. value
			end
		end
		return nil
	end

	local function matchesAny(text, patterns)
		local lowered = string.lower(tostring(text))
		for _, pat in ipairs(patterns) do
			if string.find(lowered, pat, 1, true) then
				return true
			end
		end
		return false
	end

	local function isShootName(name)
		return matchesAny(name, SHOOT_ANIM_PATTERNS) and not matchesAny(name, IGNORE_ANIM_PATTERNS)
	end

	local function isActionPriority(priority)
		return priority == Enum.AnimationPriority.Action
			or priority == Enum.AnimationPriority.Action2
			or priority == Enum.AnimationPriority.Action3
			or priority == Enum.AnimationPriority.Action4
	end

	-- Recursively inspect weapon config tables for a shoot animation ID.
	local function findAnimIdInConfig(tbl, depth)
		if type(tbl) ~= "table" or depth > 3 then
			return nil
		end

		for key, value in pairs(tbl) do
			if type(key) == "string" then
				if isShootName(key) then
					local animId = normalizeAnimId(value)
					if animId then
						return animId
					end
				end
				if type(value) == "table" then
					local lowered = string.lower(key)
					if isShootName(key) or string.find(lowered, "anim", 1, true) then
						local nested = findAnimIdInConfig(value, depth + 1)
						if nested then
							return nested
						end
					end
				end
			end
		end

		return nil
	end

	-- Search character, camera, and weapon folders for a matching Animation instance.
	local function findAnimIdInHierarchy(character, weapon)
		local loweredWeapon = type(weapon) == "string" and string.lower(weapon) or nil
		local roots = {
			character,
			services.Workspace.CurrentCamera,
			services.ReplicatedStorage:FindFirstChild("RobRushWeapons"),
			services.ReplicatedStorage:FindFirstChild("RobRushCharacter"),
		}

		local fallbackId = nil
		for _, root in ipairs(roots) do
			if root then
				for _, inst in ipairs(root:GetDescendants()) do
					if inst:IsA("Animation") and inst.AnimationId ~= "" and isShootName(inst.Name) then
						if loweredWeapon and string.find(string.lower(inst:GetFullName()), loweredWeapon, 1, true) then
							return inst.AnimationId
						end
						if not fallbackId then
							fallbackId = inst.AnimationId
						end
					end
				end
			end
		end

		return fallbackId
	end

	-- Scan GC tables for an already-loaded shoot AnimationTrack when hierarchy/config lack one.
	local function findTrackInGc(weapon)
		if type(getgc) ~= "function" then
			return nil
		end

		local ok, objects = pcall(getgc, true)
		if not ok or type(objects) ~= "table" then
			return nil
		end

		local loweredWeapon = type(weapon) == "string" and string.lower(weapon) or nil
		local fallbackTrack = nil

		for _, obj in ipairs(objects) do
			if type(obj) == "table" then
				local tableMentionsWeapon = false
				if loweredWeapon then
					for _, val in pairs(obj) do
						if type(val) == "string" and string.find(string.lower(val), loweredWeapon, 1, true) then
							tableMentionsWeapon = true
							break
						end
					end
				end

				for key, val in pairs(obj) do
					if typeof(val) == "Instance" and val:IsA("AnimationTrack") then
						local anim = val.Animation
						if anim and anim.AnimationId ~= "" and (isShootName(key) or isShootName(val.Name)) then
							local trackMentionsWeapon = loweredWeapon
								and string.find(string.lower(val.Name), loweredWeapon, 1, true) ~= nil
							if tableMentionsWeapon or trackMentionsWeapon then
								return val
							end
							if not fallbackTrack then
								fallbackTrack = val
							end
						end
					end
				end
			end
		end

		return fallbackTrack
	end

	local function loadTrackFromId(animator, animId)
		if not animator or type(animId) ~= "string" or animId == "" then
			return nil
		end

		local anim = Instance.new("Animation")
		anim.AnimationId = animId

		local okLoad, track = pcall(animator.LoadAnimation, animator, anim)
		if not okLoad or not track then
			return nil
		end

		pcall(function()
			track.Priority = Enum.AnimationPriority.Action
		end)
		return track
	end

	local function unbindAnimator()
		if animPlayedConn then
			animPlayedConn:Disconnect()
			animPlayedConn = nil
		end
		boundAnimator = nil
		table.clear(trackCache)
		table.clear(searchedWeapons)
	end

	-- Listen to AnimationPlayed around manual shots to capture the exact shoot AnimationId per weapon.
	local function bindAnimator(character)
		unbindAnimator()
		if not enabled or not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if not humanoid then
			return
		end

		local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid
		boundAnimator = animator

		if not animator:IsA("Animator") then
			return
		end

		animPlayedConn = animator.AnimationPlayed:Connect(function(track)
			if not enabled or isPlayingAuraAnim then
				return
			end
			if (os.clock() - lastManualShotAt) > MANUAL_SHOT_WINDOW then
				return
			end
			if not track or not track.Animation or track.Animation.AnimationId == "" then
				return
			end
			if not (isActionPriority(track.Priority) or isShootName(track.Name)) then
				return
			end

			local currentWeapon = character:GetAttribute("Weapon")
			if type(currentWeapon) ~= "string" or currentWeapon == "" then
				return
			end

			local animId = track.Animation.AnimationId
			capturedAnimIds[currentWeapon] = animId

			local cached = trackCache[currentWeapon]
			if not cached or cached.animId ~= animId then
				local loaded = loadTrackFromId(animator, animId)
				if loaded then
					trackCache[currentWeapon] = {
						track = loaded,
						animId = animId,
						fromCapture = true,
					}
				end
			end
		end)
	end

	-- Resolve and play the weapon's shoot animation when Aura fires.
	local function playShootAnimation(character, humanoid, weapon, cfg)
		local animator = humanoid:FindFirstChildOfClass("Animator") or humanoid
		if animator ~= boundAnimator and character then
			bindAnimator(character)
			animator = humanoid:FindFirstChildOfClass("Animator") or humanoid
		end

		local capturedId = capturedAnimIds[weapon]
		if capturedId and (not trackCache[weapon] or trackCache[weapon].animId ~= capturedId) then
			local loaded = loadTrackFromId(animator, capturedId)
			if loaded then
				trackCache[weapon] = {
					track = loaded,
					animId = capturedId,
					fromCapture = true,
				}
			end
		end

		if not trackCache[weapon] and not searchedWeapons[weapon] then
			searchedWeapons[weapon] = true

			local animId = findAnimIdInConfig(cfg, 0) or findAnimIdInHierarchy(character, weapon)
			local track = animId and loadTrackFromId(animator, animId) or nil

			if not track then
				local gcTrack = findTrackInGc(weapon)
				if gcTrack then
					local gcAnimId = gcTrack.Animation and gcTrack.Animation.AnimationId or nil
					if gcAnimId and gcAnimId ~= "" then
						animId = gcAnimId
						track = loadTrackFromId(animator, gcAnimId) or gcTrack
					else
						track = gcTrack
					end
				end
			end

			if track then
				trackCache[weapon] = {
					track = track,
					animId = animId or "",
					fromCapture = false,
				}
			end
		end

		local entry = trackCache[weapon]
		if not entry or not entry.track then
			return
		end

		isPlayingAuraAnim = true
		pcall(function()
			if entry.track.IsPlaying then
				entry.track:Stop(0)
			end
			entry.track:Play(0.03, 1, 1)
		end)
		isPlayingAuraAnim = false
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

		playShootAnimation(localChar, localHum, weapon, cfg)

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

		if type(services.setComputeShotHook) == "function" then
			services.setComputeShotHook("aura_anim", {
				priority = 40,
				after = function()
					lastManualShotAt = os.clock()
				end,
			})
		end

		if localPlayer then
			charAddedConn = localPlayer.CharacterAdded:Connect(function(character)
				bindAnimator(character)
			end)
			local currentChar = services.getCharacter()
			if currentChar then
				bindAnimator(currentChar)
			end
		end

		if services.Threads then
			services.Threads.spawnLoop("aura_shoot", "heartbeat", stepAura)
		end
	end

	---Disable Aura Shooting.
	function Aura.disable()
		enabled = false
		if type(services.setComputeShotHook) == "function" then
			services.setComputeShotHook("aura_anim", nil)
		end
		if charAddedConn then
			charAddedConn:Disconnect()
			charAddedConn = nil
		end
		unbindAnimator()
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
