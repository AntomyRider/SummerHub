return function(services)
	local Players = services.Players
	local Player = services.Player
	local eggState = services.Modules.eggState

	local TRAP_PADDING = 3.2
	local OUTER_LANE_EXTRA = 1.5
	local LANE_LOCK_DURATION = 0.65
	local BAND_DEPTH = 28

	local lastLaneSign = nil
	local lastLaneTime = 0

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

	function Helper.findSafeLane(fromPos, targetPos, walkSpeed)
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
		local traps = Helper.getPlayerTraps()
		if #traps == 0 then
			if lastLaneSign ~= nil and (os.clock() - lastLaneTime) > LANE_LOCK_DURATION then
				lastLaneSign = nil
			end
			return nil
		end

		local aheadTraps = {}
		local nearestBlocking = nil
		local nearestBlockingAlong = math.huge
		local insideTrap = nil

		for _, t in ipairs(traps) do
			local rel = Vector2.new(t.position.X - fromPos.X, t.position.Z - fromPos.Z)
			local along = rel:Dot(D)
			local lateral = rel:Dot(P)

			if rel.Magnitude < t.radius then
				insideTrap = t
			end

			if along > -t.radius and along < (dist + t.radius * 0.5) then
				table.insert(aheadTraps, {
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

		if not nearestBlocking and not insideTrap then
			if lastLaneSign ~= nil and (os.clock() - lastLaneTime) > LANE_LOCK_DURATION then
				lastLaneSign = nil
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
			local lockValid = lastLaneSign ~= nil and (now - lastLaneTime) <= LANE_LOCK_DURATION
			local bestCandidate = candidates[1]
			local bestScore = math.huge

			for _, c in ipairs(candidates) do
				local score = math.abs(c.u)
				if c.isGap then
					score -= 1.0
				end
				if lockValid then
					local sign = c.u >= 0 and 1 or -1
					if sign == lastLaneSign then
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

		local bestU, minAlong, maxAlong = pickBestLane(aheadTraps)
		if math.abs(bestU) > 35 and nearestBlocking then
			local bandSubset = {}
			for _, item in ipairs(aheadTraps) do
				if item.along <= nearestBlockingAlong + BAND_DEPTH then
					table.insert(bandSubset, item)
				end
			end
			if #bandSubset > 0 then
				bestU, minAlong, maxAlong = pickBestLane(bandSubset)
			end
		end

		lastLaneSign = bestU >= 0 and 1 or -1
		lastLaneTime = os.clock()

		return {
			laneOffset = bestU,
			dir = D,
			perp = P,
			dist = dist,
			minAlong = minAlong,
			maxAlong = maxAlong,
			blockingTrap = nearestBlocking,
			insideTrap = insideTrap,
		}
	end

	function Helper.getDodgePosition(fromPos, targetPos, walkSpeed)
		local lane = Helper.findSafeLane(fromPos, targetPos, walkSpeed)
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
		else
			targetAlong = math.min(lane.dist, math.max(12, lane.maxAlong + 6))
		end

		local destXZ = fromXZ + lane.dir * targetAlong + lane.perp * lane.laneOffset
		return Vector3.new(destXZ.X, targetPos.Y, destXZ.Y), true, lane.blockingTrap and lane.blockingTrap.trap or nil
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
			record = rec,
		}
	end

	function Helper.isEggTrackable(eggId)
		local info = Helper.trackEgg(eggId)
		return info ~= nil and not info.carriedByMe
	end

	return Helper
end
