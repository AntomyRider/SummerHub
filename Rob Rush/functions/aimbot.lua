return function(services)
	-- State.
	local Aimbot = {}
	local enabled = false
	local lockMode = "On Shoot"
	local targetPart = "Head"
	local fovRadius = 150
	local showFov = false
	local wallCheck = true
	local fovCircle = nil
	local renderConn = nil

	local localPlayer = services.getPlayer()

	local HEAD_CANDIDATES = {
		"Head",
		"UpperTorso",
		"Torso",
		"LowerTorso",
		"RightUpperArm",
		"LeftUpperArm",
		"RightLowerArm",
		"LeftLowerArm",
		"RightUpperLeg",
		"LeftUpperLeg",
	}
	local BODY_CANDIDATES = {
		"UpperTorso",
		"Torso",
		"LowerTorso",
		"Head",
		"RightUpperArm",
		"LeftUpperArm",
		"RightUpperLeg",
		"LeftUpperLeg",
		"RightLowerArm",
		"LeftLowerArm",
	}
	local FX_FOLDERS = { "RRVfx", "RRInteractFx", "RRAmbient" }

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
	local function isVisible(origin, targetPos, character)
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
			return true
		end
		local unitDir = direction.Unit
		local carHit = services.getCarHit()

		for _ = 1, 16 do
			local result = services.Workspace:Raycast(origin, direction, params)
			if not result then
				return true
			end

			local hitInst = result.Instance
			if not hitInst then
				return true
			end
			if hitInst:IsDescendantOf(character) then
				return true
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
					if okCast then
						if hitType == "person" and personHit and personHit.Instance and personHit.Instance:IsDescendantOf(character) then
							return true
						elseif hitType == "body" then
							return false
						end
					end

					table.insert(filter, car)
					params.FilterDescendantsInstances = filter
					continue
				end
			end

			local accessory = hitInst:FindFirstAncestorOfClass("Accessory")
			if accessory then
				table.insert(filter, accessory)
				params.FilterDescendantsInstances = filter
				continue
			end

			if hitInst:IsA("BasePart") and (not hitInst.CanCollide or hitInst.Transparency >= 0.85 or not hitInst.CanQuery) then
				table.insert(filter, hitInst)
				params.FilterDescendantsInstances = filter
				continue
			end

			return false
		end

		return false
	end

	-- Prefer visible primary limb with head-top peek point; hard wall check blocks occluded targets.
	local function resolveBestPart(character, origin)
		if not character then
			return nil, nil
		end

		local candidates = (targetPart == "Head") and HEAD_CANDIDATES or BODY_CANDIDATES

		for _, name in ipairs(candidates) do
			local part = character:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				if isVisible(origin, part.Position, character) then
					return part, part.Position
				end
				if part.Name == "Head" then
					local topPos = part.Position + Vector3.new(0, part.Size.Y * 0.35, 0)
					if isVisible(origin, topPos, character) then
						return part, topPos
					end
				end
			end
		end

		return nil, nil
	end

	local function ensureFovCircle()
		if fovCircle then
			return fovCircle
		end
		if typeof(Drawing) ~= "table" or type(Drawing.new) ~= "function" then
			return nil
		end

		local ok, circle = pcall(Drawing.new, "Circle")
		if ok and circle then
			circle.Thickness = 1.5
			circle.NumSides = 64
			circle.Filled = false
			circle.Transparency = 0.85
			circle.Color = Color3.fromRGB(255, 255, 255)
			circle.Visible = false
			fovCircle = circle
		end
		return fovCircle
	end

	local function removeFovCircle()
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		if fovCircle then
			pcall(function()
				fovCircle:Remove()
			end)
			fovCircle = nil
		end
	end

	local function syncRenderLoop()
		if not enabled or not showFov then
			if fovCircle then
				fovCircle.Visible = false
			end
			if renderConn then
				renderConn:Disconnect()
				renderConn = nil
			end
			return
		end

		local circle = ensureFovCircle()
		if not circle or renderConn then
			return
		end

		renderConn = services.RunService.RenderStepped:Connect(function()
			local camera = services.Workspace.CurrentCamera
			if not camera or not fovCircle then
				return
			end
			local viewport = camera.ViewportSize
			fovCircle.Position = Vector2.new(viewport.X / 2, viewport.Y / 2)
			fovCircle.Radius = fovRadius
			fovCircle.Visible = enabled and showFov
		end)
	end

	local function isLockActive(args)
		if lockMode == "Right Click" then
			return services.UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
				or (args and args[5] == true)
		end
		return true
	end

	---Find the closest valid target inside the FOV circle, preferring standing targets (HP > 1).
	function Aimbot.getClosestTarget(originOverride)
		local camera = services.Workspace.CurrentCamera
		if not camera then
			return nil
		end

		local viewport = camera.ViewportSize
		local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
		local checkOrigin = originOverride or camera.CFrame.Position

		local localIsPolice = services.getPlayerRole(localPlayer) == "Police"
		local bestStanding = nil
		local bestStandingDist = fovRadius
		local bestDowned = nil
		local bestDownedDist = fovRadius

		for _, player in ipairs(services.getPlayers()) do
			if isValidTeamTarget(player) then
				local character = services.getCharacter(player)
				local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
				local health = humanoid and humanoid.Health or 0
				local isDowned = health > 0 and services.isPlayerDowned(player) or false
				if health > 0 and not (localIsPolice and isDowned) then
					local part, hitPos = resolveBestPart(character, checkOrigin)
					if part then
						local aimPos = hitPos or part.Position
						local screenPos, onScreen = camera:WorldToViewportPoint(aimPos)
						if onScreen and screenPos.Z > 0 then
							local dist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
							if dist <= fovRadius then
								if not isDowned then
									if dist <= bestStandingDist then
										bestStandingDist = dist
										bestStanding = {
											player = player,
											part = part,
											hitPos = aimPos,
											distance = dist,
										}
									end
								elseif dist <= bestDownedDist then
									bestDownedDist = dist
									bestDowned = {
										player = player,
										part = part,
										hitPos = aimPos,
										distance = dist,
									}
								end
							end
						end
					end
				end
			end
		end

		return bestStanding or bestDowned
	end

	---Enable Silent Aim bullet locking within FOV.
	function Aimbot.enable()
		if enabled then
			return
		end
		enabled = true

		services.setComputeShotHook("aimbot", {
			priority = 20,
			before = function(args)
				if not isLockActive(args) then
					args._aimbotTarget = nil
					return
				end

				local originOverride = typeof(args[4]) == "CFrame" and args[4].Position or nil
				local target = Aimbot.getClosestTarget(originOverride)
				args._aimbotTarget = target
				if target and typeof(args[4]) == "CFrame" then
					args[4] = CFrame.lookAt(args[4].Position, target.hitPos or target.part.Position)
				end
			end,
			after = function(shot, args)
				local target = args._aimbotTarget
				if not target or type(shot) ~= "table" or not shot.origin then
					return
				end

				if target.player and type(services.notifyShotTarget) == "function" then
					services.notifyShotTarget(target.player)
				end

				local aimPos = target.hitPos or target.part.Position
				local delta = aimPos - shot.origin
				if delta.Magnitude <= 0.001 then
					return
				end

				local dir = delta.Unit
				shot.start = math.min(shot.start or 0, math.max(0, delta.Magnitude - 0.5))
				shot.dir = dir
				shot.spreadX = 0
				shot.spreadY = 0
				if type(shot.pellets) == "table" then
					for i = 1, #shot.pellets do
						shot.pellets[i] = dir
					end
				end
			end,
		})

		syncRenderLoop()
	end

	---Disable Silent Aim and restore GunFeel.computeShot.
	function Aimbot.disable()
		enabled = false
		services.setComputeShotHook("aimbot", nil)
		syncRenderLoop()
	end

	---Toggle Silent Aim state.
	function Aimbot.setEnabled(state)
		if state == true then
			Aimbot.enable()
		else
			Aimbot.disable()
		end
	end

	---Return whether Silent Aim is currently enabled.
	function Aimbot.isEnabled()
		return enabled
	end

	---Set target lock mode ("On Shoot" or "Right Click").
	function Aimbot.setLockMode(mode)
		if mode == "Right Click" then
			lockMode = "Right Click"
		else
			lockMode = "On Shoot"
		end
	end

	---Set target body part ("Head" or "Body").
	function Aimbot.setTargetPart(partName)
		if partName == "Body" then
			targetPart = "Body"
		else
			targetPart = "Head"
		end
	end

	---Set FOV circle radius in pixels.
	function Aimbot.setFovRadius(radius)
		local num = tonumber(radius)
		if num then
			fovRadius = math.clamp(num, 10, 1000)
		end
	end

	---Toggle FOV circle visibility.
	function Aimbot.setShowFov(state)
		showFov = state == true
		syncRenderLoop()
	end

	---Wall check is enforced hard-on for reliable visibility checks.
	function Aimbot.setWallCheck(_)
		wallCheck = true
	end

	---Clean up all hooks and Drawing objects.
	function Aimbot.destroy()
		Aimbot.disable()
		removeFovCircle()
	end

	return Aimbot
end
