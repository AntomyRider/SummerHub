return function(services)
	local Players = services.Players
	local Player = services.Player
	local ReplicatedStorage = services.ReplicatedStorage
	local RunService = services.RunService
	local modules = services.Modules or {}
	local eggState = modules.eggState
	local areasData = modules.areasData
	local winterBiome = modules.winterBiome
	local christmasConfig = modules.christmasConfig

	local TRAP_PADDING = 3.2
	local TREADMILL_PADDING = 2.2
	local OUTER_LANE_EXTRA = 1.5
	local LANE_LOCK_DURATION = 0.65
	local BAND_DEPTH = 28
	local DOFF_COOLDOWN = 0.35
	local SLOW_RUN_ANIM_SPEED = 1.6

	local trapLaneState = { sign = nil, time = 0 }
	local treadmillLaneState = { sign = nil, time = 0 }
	local lastDoffTime = 0
	local doffingTreadmill = false

	local HIGHLIGHT_NAME = "SummerHubActiveHighlight"
	local HIGHLIGHT_OUTLINE_COLOR = Color3.fromRGB(0, 110, 255)
	local HIGHLIGHT_FILL_COLOR = Color3.fromRGB(115, 205, 255)
	local HIGHLIGHT_OUTLINE_TRANSPARENCY = 0
	local HIGHLIGHT_FILL_TRANSPARENCY = 0.78
	local highlightActive = false
	local playerHighlight = nil
	local charAddedConn = nil
	local slowAnimConn = nil
	local cachedAnimChar = nil
	local cachedAnimator = nil

	local CHRISTMAS_BIOME_KEYS = {
		"NutcrackerKingdom",
		"CandycaneForest",
		"ChristmasVillage",
		"KrampusCastle",
	}

	local CHRISTMAS_BIOME_DISPLAY = {
		NutcrackerKingdom = "Nutcracker Kingdom",
		CandycaneForest = "Candycane Forest",
		ChristmasVillage = "Christmas Village",
		KrampusCastle = "Krampus Castle",
		StartingArea = "Starting Area",
	}

	local WINTER_EVENT_AREA_SET = {
		["Nutcracker Kingdom"] = true,
		["Candycane Forest"] = true,
		["Christmas Village"] = true,
		["Krampus Castle"] = true,
		NutcrackerKingdom = true,
		CandycaneForest = true,
		ChristmasVillage = true,
		KrampusCastle = true,
	}

	local function getEventWorldName()
		return (winterBiome and winterBiome.MapName) or "ChristmasWorld"
	end

	local function getGuardAreaModel(areaId)
		local world = workspace:FindFirstChild("World")
		local areas = world and world:FindFirstChild("Areas")
		local guardAreas = areas and areas:FindFirstChild("GuardAreas")
		return guardAreas and guardAreas:FindFirstChild(areaId) or nil
	end

	local function isEventAreaId(areaId)
		if type(areaId) ~= "string" or areaId == "" then
			return false, nil
		end
		if winterBiome and type(winterBiome.AreaIds) == "table" then
			for _, id in ipairs(winterBiome.AreaIds) do
				if id == areaId then
					return true, getEventWorldName()
				end
			end
		end
		if WINTER_EVENT_AREA_SET[areaId] then
			return true, getEventWorldName()
		end
		local areaModel = getGuardAreaModel(areaId)
		local attrName = (winterBiome and winterBiome.AreaAttribute) or "WinterBiome"
		if areaModel and areaModel:GetAttribute(attrName) == true then
			return true, getEventWorldName()
		end
		return false, nil
	end

	local function isKnownNormalAreaId(areaId)
		if type(areaId) ~= "string" or areaId == "" then
			return false
		end
		if areasData and areasData.Directory and areasData.Directory[areaId] ~= nil then
			return true
		end
		return getGuardAreaModel(areaId) ~= nil
	end

	local cachedXmasWorld = nil
	local cachedXmasCf = nil
	local cachedXmasSize = nil

	local Helper = {}

	-- Trap Dodging (Lane-Based Pre-Shift)
	function Helper.getPlayerTraps()
		local transient = workspace:FindFirstChild("Transient")
		if not transient then
			return {}
		end

		local traps = {}
		local myName = Player and Player.Name or ""

		for _, child in ipairs(transient:GetChildren()) do
			if child.Name == "PlayerTrap" then
				local owner = child:GetAttribute("Owner")
				local active = child:GetAttribute("TrapActive")
				if owner ~= myName and active ~= true then
					local hitbox = child:FindFirstChild("Hitbox")
					local pos, size = nil, nil

					if hitbox and hitbox:IsA("BasePart") then
						pos = hitbox.Position
						size = hitbox.Size
					elseif child:IsA("BasePart") then
						pos = child.Position
						size = child.Size
					elseif child:IsA("Model") then
						local ok, cf, sz = pcall(child.GetBoundingBox, child)
						if ok and cf and sz then
							pos = cf.Position
							size = sz
						end
					end

					if pos and size then
						local radius = Vector2.new(size.X, size.Z).Magnitude * 0.5 + TRAP_PADDING
						table.insert(traps, {
							trap = child,
							hitbox = hitbox or child,
							position = pos,
							radius = radius,
						})
					end
				end
			end
		end

		return traps
	end

	function Helper.isPointInTrap(pos, traps, extraMargin)
		if not pos then
			return false, nil
		end
		local list = traps or Helper.getPlayerTraps()
		local extra = extraMargin or 0
		local px, pz = pos.X, pos.Z

		for _, t in ipairs(list) do
			local dx = px - t.position.X
			local dz = pz - t.position.Z
			if math.sqrt(dx * dx + dz * dz) < (t.radius + extra) then
				return true, t
			end
		end

		return false, nil
	end

	local function findSafeLaneForObstacles(fromPos, targetPos, obstacles, laneState)
		if not fromPos or not targetPos then
			return nil
		end

		local delta = Vector2.new(targetPos.X - fromPos.X, targetPos.Z - fromPos.Z)
		local dist = delta.Magnitude
		if dist < 1 then
			return nil
		end

		local D = delta / dist
		local P = Vector2.new(-D.Y, D.X)
		if #obstacles == 0 then
			if laneState.sign ~= nil and (os.clock() - laneState.time) > LANE_LOCK_DURATION then
				laneState.sign = nil
			end
			return nil
		end

		local aheadObstacles = {}
		local nearestBlocking = nil
		local nearestBlockingAlong = math.huge
		local insideObstacle = nil

		for _, t in ipairs(obstacles) do
			local rel = Vector2.new(t.position.X - fromPos.X, t.position.Z - fromPos.Z)
			local along = rel:Dot(D)
			local lateral = rel:Dot(P)

			if rel.Magnitude < t.radius then
				insideObstacle = t
			end

			if along > -t.radius and along < (dist + t.radius * 0.5) then
				table.insert(aheadObstacles, {
					trap = t,
					along = along,
					lateral = lateral,
				})
				if math.abs(lateral) < t.radius and along < dist and along < nearestBlockingAlong then
					nearestBlockingAlong = along
					nearestBlocking = t
				end
			end
		end

		if not nearestBlocking and not insideObstacle then
			if laneState.sign ~= nil and (os.clock() - laneState.time) > LANE_LOCK_DURATION then
				laneState.sign = nil
			end
			return nil
		end

		local function pickBestLane(subset)
			if #subset == 0 then
				return 0, 0, dist
			end

			local intervals = {}
			local minAlong = math.huge
			local maxAlong = -math.huge

			for _, item in ipairs(subset) do
				local r = item.trap.radius
				table.insert(intervals, {
					lo = item.lateral - r,
					hi = item.lateral + r,
				})
				if item.along - r < minAlong then
					minAlong = item.along - r
				end
				if item.along + r > maxAlong then
					maxAlong = item.along + r
				end
			end

			table.sort(intervals, function(a, b)
				return a.lo < b.lo
			end)

			local merged = { intervals[1] }
			for i = 2, #intervals do
				local cur = intervals[i]
				local prev = merged[#merged]
				if cur.lo <= prev.hi then
					if cur.hi > prev.hi then
						prev.hi = cur.hi
					end
				else
					table.insert(merged, cur)
				end
			end

			local candidates = {}
			for i = 1, #merged - 1 do
				table.insert(candidates, {
					u = (merged[i].hi + merged[i + 1].lo) * 0.5,
					isGap = true,
				})
			end
			table.insert(candidates, {
				u = merged[1].lo - OUTER_LANE_EXTRA,
				isGap = false,
			})
			table.insert(candidates, {
				u = merged[#merged].hi + OUTER_LANE_EXTRA,
				isGap = false,
			})

			local now = os.clock()
			local lockValid = laneState.sign ~= nil and (now - laneState.time) <= LANE_LOCK_DURATION
			local bestCandidate = candidates[1]
			local bestScore = math.huge

			for _, c in ipairs(candidates) do
				local score = math.abs(c.u)
				if c.isGap then
					score -= 1.0
				end
				if lockValid then
					local sign = c.u >= 0 and 1 or -1
					if sign == laneState.sign then
						score -= 2.5
					end
				end
				if score < bestScore then
					bestScore = score
					bestCandidate = c
				end
			end

			return bestCandidate.u, minAlong, maxAlong
		end

		local bestU, minAlong, maxAlong = pickBestLane(aheadObstacles)
		if math.abs(bestU) > 35 and nearestBlocking then
			local bandSubset = {}
			for _, item in ipairs(aheadObstacles) do
				if item.along <= nearestBlockingAlong + BAND_DEPTH then
					table.insert(bandSubset, item)
				end
			end
			if #bandSubset > 0 then
				bestU, minAlong, maxAlong = pickBestLane(bandSubset)
			end
		end

		laneState.sign = bestU >= 0 and 1 or -1
		laneState.time = os.clock()

		return {
			laneOffset = bestU,
			dir = D,
			perp = P,
			dist = dist,
			minAlong = minAlong,
			maxAlong = maxAlong,
			nearestBlockingAlong = nearestBlockingAlong,
			blockingTrap = nearestBlocking,
			insideTrap = insideObstacle,
		}
	end

	local function getDodgePositionForObstacles(fromPos, targetPos, obstacles, laneState, closeLateralFirst)
		local lane = findSafeLaneForObstacles(fromPos, targetPos, obstacles, laneState)
		if not lane then
			return targetPos, false, nil
		end

		local fromXZ = Vector2.new(fromPos.X, fromPos.Z)

		if lane.insideTrap then
			local t = lane.insideTrap
			local trapXZ = Vector2.new(t.position.X, t.position.Z)
			local away = fromXZ - trapXZ
			if away.Magnitude < 0.05 then
				away = lane.perp * (lane.laneOffset >= 0 and 1 or -1)
			else
				away = away.Unit
			end
			local laneBias = lane.perp * (lane.laneOffset >= 0 and 1 or -1)
			local exitDir = (away + laneBias * 0.35 + lane.dir * 0.25).Unit
			local exitXZ = trapXZ + exitDir * (t.radius + 3)
			return Vector3.new(exitXZ.X, targetPos.Y, exitXZ.Y), true, t.trap
		end

		local targetAlong
		if lane.minAlong > 12 then
			targetAlong = math.min(lane.dist, lane.minAlong)
		elseif closeLateralFirst and lane.nearestBlockingAlong and lane.nearestBlockingAlong < math.huge then
			targetAlong = math.min(lane.dist, math.max(2, lane.nearestBlockingAlong * 0.45))
		else
			targetAlong = math.min(lane.dist, math.max(12, lane.maxAlong + 6))
		end

		local destXZ = fromXZ + lane.dir * targetAlong + lane.perp * lane.laneOffset
		return Vector3.new(destXZ.X, targetPos.Y, destXZ.Y), true, lane.blockingTrap and lane.blockingTrap.trap or nil
	end

	function Helper.findSafeLane(fromPos, targetPos, walkSpeed)
		return findSafeLaneForObstacles(fromPos, targetPos, Helper.getPlayerTraps(), trapLaneState)
	end

	function Helper.getDodgePosition(fromPos, targetPos, walkSpeed)
		return getDodgePositionForObstacles(fromPos, targetPos, Helper.getPlayerTraps(), trapLaneState, false)
	end

	function Helper.dodgePlayerTraps(targetPos, walkSpeed)
		if not targetPos then
			return nil, false, nil
		end
		local character = Player and Player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root then
			return targetPos, false, nil
		end
		return Helper.getDodgePosition(root.Position, targetPos, walkSpeed or (humanoid and humanoid.WalkSpeed) or 32)
	end

	-- Treadmill Avoidance & Auto-Doff
	local function getTreadmills(excludeNearPos)
		local plots = workspace:FindFirstChild("Plots")
		if not plots then
			return {}
		end

		local list = {}
		for _, plotFolder in ipairs(plots:GetChildren()) do
			local tm = plotFolder:FindFirstChild("TreadmillBottom")
			if tm then
				local pos, size = nil, nil
				if tm:IsA("BasePart") then
					pos = tm.Position
					size = tm.Size
				elseif tm:IsA("Model") then
					local ok, cf, sz = pcall(tm.GetBoundingBox, tm)
					if ok and cf and sz then
						pos = cf.Position
						size = sz
					end
				end

				if pos and size then
					local radius = Vector2.new(size.X, size.Z).Magnitude * 0.5 + TREADMILL_PADDING
					local skip = false
					if excludeNearPos then
						local dx = excludeNearPos.X - pos.X
						local dz = excludeNearPos.Z - pos.Z
						if math.sqrt(dx * dx + dz * dz) < radius then
							skip = true
						end
					end
					if not skip then
						table.insert(list, {
							trap = tm,
							hitbox = tm,
							position = pos,
							radius = radius,
						})
					end
				end
			end
		end

		return list
	end

	local function tryAutoDoffTreadmill()
		if not services.State or services.State.onTreadmill ~= true then
			return false
		end
		local now = os.clock()
		if (now - lastDoffTime) < DOFF_COOLDOWN or doffingTreadmill then
			return true
		end
		lastDoffTime = now
		doffingTreadmill = true
		task.spawn(function()
			local exitRemote = services.Remotes and services.Remotes.exitTreadmill
			local ok, didExit = false, false
			if exitRemote then
				ok, didExit = pcall(function()
					return exitRemote:InvokeServer()
				end)
			end
			if ok and didExit then
				services.State.onTreadmill = false
			elseif services.State and services.State.onTreadmill == true then
				local character = Player and Player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.Jump = true
				end
			end
			doffingTreadmill = false
		end)
		return true
	end

	function Helper.isNot(fromPos, targetPos, walkSpeed, allowTreadmill)
		if typeof(fromPos) == "Vector3" and (targetPos == nil or type(targetPos) == "number") then
			allowTreadmill = walkSpeed
			walkSpeed = targetPos
			targetPos = fromPos
			local character = Player and Player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root then
				return targetPos, false, nil
			end
			fromPos = root.Position
		end

		if not fromPos or not targetPos or allowTreadmill == true then
			return targetPos, false, nil
		end

		local triggeredDoff = tryAutoDoffTreadmill()
		local treadmills = getTreadmills(targetPos)
		local dodgePos, dodged, hitObj = getDodgePositionForObstacles(fromPos, targetPos, treadmills, treadmillLaneState, true)
		return dodgePos, (dodged or triggeredDoff), hitObj
	end

	-- Real-Time Field Egg Tracking
	local function resolveGuardPosition(areaId)
		if type(areaId) ~= "string" then
			return nil
		end
		local world = workspace:FindFirstChild("World")
		local areas = world and world:FindFirstChild("Areas")
		local guardAreas = areas and areas:FindFirstChild("GuardAreas")
		local areaModel = guardAreas and guardAreas:FindFirstChild(areaId)
		local guard = areaModel and areaModel:FindFirstChild("Guard")
		if not guard then
			return nil
		end
		local root = guard:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			return root.Position
		end
		local ok, pivot = pcall(guard.GetPivot, guard)
		return ok and pivot.Position or nil
	end

	local function resolveRenderedEggPosition(eggId)
		if type(eggId) ~= "string" then
			return nil
		end
		local slots = workspace:FindFirstChild("AreaEggSlotsClient")
		local model = slots and slots:FindFirstChild(eggId)
		if not model then
			return nil
		end
		local ok, pivot = pcall(model.GetPivot, model)
		return ok and pivot.Position or nil
	end

	function Helper.getEggPosition(eggId)
		if type(eggId) ~= "string" or eggId == "" then
			return nil, nil, nil
		end

		local ok, rec = pcall(eggState.ReadFieldEgg, eggId)
		if not ok or type(rec) ~= "table" or rec.State == "Claimed" then
			return nil, nil, nil
		end

		local pos = nil
		if rec.State == "Carried" then
			if type(rec.CarrierUserId) == "number" then
				local carrier = Players:GetPlayerByUserId(rec.CarrierUserId)
				local char = carrier and carrier.Character
				local root = char and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart)
				if root and root:IsA("BasePart") then
					pos = root.Position
				end
			end
			if not pos then
				pos = resolveRenderedEggPosition(eggId)
					or (typeof(rec.BottomCFrame) == "CFrame" and rec.BottomCFrame.Position or nil)
			end
		elseif rec.State == "GuardCarried" then
			pos = resolveRenderedEggPosition(eggId)
				or resolveGuardPosition(rec.AreaId)
				or (typeof(rec.BottomCFrame) == "CFrame" and rec.BottomCFrame.Position or nil)
		else
			if typeof(rec.BottomCFrame) == "CFrame" then
				pos = rec.BottomCFrame.Position
			elseif typeof(rec.BoundsCFrame) == "CFrame" then
				pos = rec.BoundsCFrame.Position
			else
				pos = resolveRenderedEggPosition(eggId)
			end
		end

		return pos, rec.State, rec
	end

	function Helper.trackEgg(eggId)
		local pos, state, rec = Helper.getEggPosition(eggId)
		if not pos or not rec then
			return nil
		end

		local worldType, isEvent, worldName = Helper.currentWorlds(rec)
		local myUserId = Player and Player.UserId
		return {
			uid = eggId,
			state = state,
			stealable = (state == "Slot" or state == "Dropped"),
			carriedByMe = (state == "Carried" and rec.CarrierUserId == myUserId),
			carriedByOther = (state == "Carried" and rec.CarrierUserId ~= myUserId),
			guardCarried = (state == "GuardCarried"),
			carrierUserId = rec.CarrierUserId,
			area = rec.AreaId,
			position = pos,
			world = worldType,
			isEvent = isEvent,
			worldName = worldName,
			record = rec,
		}
	end

	function Helper.isEggTrackable(eggId)
		local info = Helper.trackEgg(eggId)
		return info ~= nil and not info.carriedByMe
	end

	-- Active Player Highlight
	local function applyPlayerHighlight(character)
		if not highlightActive then
			if playerHighlight then
				pcall(playerHighlight.Destroy, playerHighlight)
				playerHighlight = nil
			end
			if character then
				local existing = character:FindFirstChild(HIGHLIGHT_NAME)
				if existing then
					pcall(existing.Destroy, existing)
				end
			end
			return false
		end

		if not character then
			return false
		end

		local hl = character:FindFirstChild(HIGHLIGHT_NAME)
		if not hl or not hl:IsA("Highlight") then
			if playerHighlight then
				pcall(playerHighlight.Destroy, playerHighlight)
				playerHighlight = nil
			end
			hl = Instance.new("Highlight")
			hl.Name = HIGHLIGHT_NAME
		end

		hl.Adornee = character
		hl.OutlineColor = HIGHLIGHT_OUTLINE_COLOR
		hl.OutlineTransparency = HIGHLIGHT_OUTLINE_TRANSPARENCY
		hl.FillColor = HIGHLIGHT_FILL_COLOR
		hl.FillTransparency = HIGHLIGHT_FILL_TRANSPARENCY
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Enabled = true
		hl.Parent = character
		playerHighlight = hl
		return true
	end

	function Helper.setPlayerHighlight(active)
		highlightActive = (active == true)
		if highlightActive and not charAddedConn and Player and Player.CharacterAdded then
			charAddedConn = Player.CharacterAdded:Connect(function(char)
				if highlightActive then
					applyPlayerHighlight(char)
				end
			end)
		elseif not highlightActive and charAddedConn then
			charAddedConn:Disconnect()
			charAddedConn = nil
		end
		return applyPlayerHighlight(Player and Player.Character or nil)
	end

	-- Slow Run Animation (Visual only — WalkSpeed & SpeedPower unchanged)
	function Helper.stopSlowRunAnim()
		if slowAnimConn then
			slowAnimConn:Disconnect()
			slowAnimConn = nil
		end
		cachedAnimChar = nil
		cachedAnimator = nil
	end

	function Helper.startSlowRunAnim(maxSpeed)
		Helper.stopSlowRunAnim()
		if not RunService then
			return false
		end

		local cap = (type(maxSpeed) == "number" and maxSpeed > 0) and maxSpeed or SLOW_RUN_ANIM_SPEED
		slowAnimConn = RunService.RenderStepped:Connect(function()
			local char = Player and Player.Character
			if not char then
				cachedAnimChar = nil
				cachedAnimator = nil
				return
			end
			if char ~= cachedAnimChar or not cachedAnimator or not cachedAnimator.Parent then
				cachedAnimChar = char
				local hum = char:FindFirstChildOfClass("Humanoid")
				cachedAnimator = hum and hum:FindFirstChildOfClass("Animator") or nil
			end
			if not cachedAnimator then
				return
			end
			for _, track in ipairs(cachedAnimator:GetPlayingAnimationTracks()) do
				if track.Speed > cap + 0.01 then
					track:AdjustSpeed(cap)
				end
			end
		end)
		return true
	end

	--- Checks whether the player (or given Vector3) is inside ChristmasWorld and returns the zone key & display name.
	function Helper.getInZones(pos)
		local checkingLocal = (pos == nil)
		local checkPos = nil
		if typeof(pos) == "Vector3" then
			checkPos = pos
		elseif typeof(pos) == "CFrame" then
			checkPos = pos.Position
		else
			local char = Player and Player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				checkPos = root.Position
			end
		end

		if checkingLocal and Player then
			local biomeAttrName = (christmasConfig and christmasConfig.BiomeAttribute) or "ChristmasBiome"
			local biomeAttr = Player:GetAttribute(biomeAttrName)
			if type(biomeAttr) == "string" and biomeAttr ~= "" then
				return true, biomeAttr, CHRISTMAS_BIOME_DISPLAY[biomeAttr] or biomeAttr
			end
		end

		if checkPos then
			if ReplicatedStorage then
				for _, key in ipairs(CHRISTMAS_BIOME_KEYS) do
					local cf = ReplicatedStorage:GetAttribute("MiningBiome" .. key)
					local sz = ReplicatedStorage:GetAttribute("MiningBiome" .. key .. "Size")
					if typeof(cf) == "CFrame" and typeof(sz) == "Vector3" then
						local rel = cf:PointToObjectSpace(checkPos)
						if math.abs(rel.X) <= sz.X * 0.5 and math.abs(rel.Z) <= sz.Z * 0.5 then
							return true, key, CHRISTMAS_BIOME_DISPLAY[key] or key
						end
					end
				end
			end

			if winterBiome and type(winterBiome.InLane) == "function" then
				local okLane, inLane = pcall(winterBiome.InLane, checkPos)
				if okLane and inLane == true then
					return true, "ChristmasLane", "Christmas World"
				end
			end

			local xmasWorld = workspace:FindFirstChild("ChristmasWorld")
			if xmasWorld and xmasWorld:IsA("Model") then
				if xmasWorld ~= cachedXmasWorld or not cachedXmasCf or not cachedXmasSize then
					local okBox, cf, size = pcall(xmasWorld.GetBoundingBox, xmasWorld)
					if okBox and typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
						cachedXmasWorld = xmasWorld
						cachedXmasCf = cf
						cachedXmasSize = size
					end
				end
				if cachedXmasCf and cachedXmasSize then
					local rel = cachedXmasCf:PointToObjectSpace(checkPos)
					if math.abs(rel.X) <= (cachedXmasSize.X * 0.5 + 30)
						and math.abs(rel.Z) <= (cachedXmasSize.Z * 0.5 + 30)
						and math.abs(rel.Y) <= (cachedXmasSize.Y * 0.5 + 80) then
						return true, "StartingArea", CHRISTMAS_BIOME_DISPLAY.StartingArea
					end
				end
			end
		end

		if checkingLocal and Player then
			local insideAttrName = (winterBiome and winterBiome.PlayerAttributes and winterBiome.PlayerAttributes.Inside)
				or "InWinterBiome"
			if Player:GetAttribute(insideAttrName) == true then
				return true, "ChristmasWorld", "Christmas World"
			end
		end

		return false, nil, nil
	end

	--- Checks whether an egg, area ID, position, or local player is in the Normal world or an Event world.
	function Helper.currentWorlds(target)
		if target == nil then
			if Helper.getInZones() then
				return "Event", true, getEventWorldName()
			end
			return "Normal", false, "World"
		end

		local targetType = typeof(target)
		if targetType == "Vector3" or targetType == "CFrame" then
			if Helper.getInZones(target) then
				return "Event", true, getEventWorldName()
			end
			return "Normal", false, "World"
		end

		local areaId = nil
		local pos = nil

		if targetType == "string" then
			if target == "" then
				return nil, false, nil
			end
			if eggState and type(eggState.ReadFieldEgg) == "function" then
				local ok, rec = pcall(eggState.ReadFieldEgg, target)
				if ok and type(rec) == "table" then
					areaId = rec.AreaId
					pos = Helper.getEggPosition(target)
						or (typeof(rec.BottomCFrame) == "CFrame" and rec.BottomCFrame.Position)
						or (typeof(rec.BoundsCFrame) == "CFrame" and rec.BoundsCFrame.Position)
						or nil
				end
			end
			if not areaId and not pos then
				areaId = target
			end
		elseif targetType == "table" then
			areaId = target.area or target.AreaId
			local eggId = target.eggId or target.Uid or target.uid
			pos = target.position
				or (typeof(target.BottomCFrame) == "CFrame" and target.BottomCFrame.Position)
				or (typeof(target.BoundsCFrame) == "CFrame" and target.BoundsCFrame.Position)
				or nil
			if not areaId and type(eggId) == "string" and eggId ~= "" and eggState and type(eggState.ReadFieldEgg) == "function" then
				local ok, rec = pcall(eggState.ReadFieldEgg, eggId)
				if ok and type(rec) == "table" then
					areaId = rec.AreaId
					if not pos then
						pos = Helper.getEggPosition(eggId)
							or (typeof(rec.BottomCFrame) == "CFrame" and rec.BottomCFrame.Position)
							or (typeof(rec.BoundsCFrame) == "CFrame" and rec.BoundsCFrame.Position)
							or nil
					end
				end
			end
		else
			return nil, false, nil
		end

		if areaId then
			local isEvent, eventWorldName = isEventAreaId(areaId)
			if isEvent then
				return "Event", true, eventWorldName
			end
		end

		if pos then
			if Helper.getInZones(pos) then
				return "Event", true, getEventWorldName()
			end
		end

		if areaId and isKnownNormalAreaId(areaId) then
			return "Normal", false, "World"
		end

		if typeof(pos) == "Vector3" or typeof(pos) == "CFrame" then
			return "Normal", false, "World"
		end

		return nil, false, nil
	end

	return Helper
end
