return function(services)
	-- Constants.
	local TRACER_NAME = "RobRush_BulletTracer"
	local TRACER_WIDTH = 0.14
	local TRACER_DURATION = 0.5
	local RAINBOW_SPEED = 0.6

	-- State.
	local Tracers = {}
	local enabled = false
	local activeBeams = {}

	local function destroyEntry(entry)
		activeBeams[entry] = nil
		if entry.startAtt and entry.startAtt.Parent then
			entry.startAtt:Destroy()
		end
		if entry.endAtt and entry.endAtt.Parent then
			entry.endAtt:Destroy()
		end
	end

	-- Start visual tracer from the character's hand/front so it isn't edge-on to the camera.
	local function getVisualMuzzlePos(fallbackPos)
		local character = services.getCharacter()
		if not character then
			return fallbackPos
		end

		local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		if hand and hand:IsA("BasePart") then
			return hand.Position
		end

		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			return hrp.Position + hrp.CFrame.LookVector * 1.5 + Vector3.new(0, 1.2, 0)
		end

		return fallbackPos
	end

	local function buildRainbowSequence(baseHue)
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, Color3.fromHSV(baseHue % 1, 1, 1)),
			ColorSequenceKeypoint.new(0.25, Color3.fromHSV((baseHue + 0.2) % 1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.fromHSV((baseHue + 0.4) % 1, 1, 1)),
			ColorSequenceKeypoint.new(0.75, Color3.fromHSV((baseHue + 0.6) % 1, 1, 1)),
			ColorSequenceKeypoint.new(1.0, Color3.fromHSV((baseHue + 0.8) % 1, 1, 1)),
		})
	end

	local function spawnTracer(startPos, endPos)
		local terrain = services.Workspace.Terrain
		if not terrain or (endPos - startPos).Magnitude < 0.1 then
			return
		end

		local startAtt = Instance.new("Attachment")
		startAtt.Name = TRACER_NAME
		startAtt.WorldPosition = startPos
		startAtt.Parent = terrain

		local endAtt = Instance.new("Attachment")
		endAtt.Name = TRACER_NAME
		endAtt.WorldPosition = endPos
		endAtt.Parent = terrain

		local baseHue = (os.clock() * RAINBOW_SPEED) % 1

		local beam = Instance.new("Beam")
		beam.Name = TRACER_NAME
		beam.Attachment0 = startAtt
		beam.Attachment1 = endAtt
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = TRACER_WIDTH
		beam.Width1 = TRACER_WIDTH
		beam.Color = buildRainbowSequence(baseHue)
		beam.Transparency = NumberSequence.new(0)
		beam.Enabled = true
		beam.Parent = startAtt

		local entry = {
			startAtt = startAtt,
			endAtt = endAtt,
			beam = beam,
		}
		activeBeams[entry] = true

		task.spawn(function()
			local startedAt = os.clock()
			while activeBeams[entry] do
				local elapsed = os.clock() - startedAt
				local alpha = elapsed / TRACER_DURATION
				if alpha >= 1 then
					break
				end
				beam.Color = buildRainbowSequence((baseHue + elapsed * RAINBOW_SPEED) % 1)
				beam.Transparency = NumberSequence.new(alpha)
				task.wait()
			end
			destroyEntry(entry)
		end)
	end

	---Draw a single 3D bullet tracer from the character's visual muzzle to endPos.
	function Tracers.draw(endPos, fallbackOrigin)
		if typeof(endPos) ~= "Vector3" then
			return
		end
		local muzzlePos = getVisualMuzzlePos(fallbackOrigin or endPos)
		spawnTracer(muzzlePos, endPos)
	end

	---Enable 3D bullet tracers on every fired shot.
	function Tracers.enable()
		if enabled then
			return
		end
		enabled = true

		local gunFeel = services.getGunFeel()

		services.setComputeShotHook("tracers", {
			priority = 30,
			after = function(shot)
				if not enabled or type(shot) ~= "table" or not shot.origin or type(shot.pellets) ~= "table" then
					return
				end

				local range = shot.range or 300
				local startOffset = shot.start or 0

				for _, dir in ipairs(shot.pellets) do
					local rayStart = shot.origin + dir * startOffset
					local hit = gunFeel and gunFeel.cast and gunFeel.cast(rayStart, dir * range, shot.params) or nil
					local endPos = hit and hit.Position or (rayStart + dir * math.min(range, 300))
					local muzzlePos = getVisualMuzzlePos(rayStart)
					spawnTracer(muzzlePos, endPos)
				end
			end,
		})
	end

	---Disable bullet tracers and remove active beams.
	function Tracers.disable()
		enabled = false
		services.setComputeShotHook("tracers", nil)

		for entry in pairs(activeBeams) do
			destroyEntry(entry)
		end
	end

	---Toggle bullet tracers state.
	function Tracers.setEnabled(state)
		if state == true then
			Tracers.enable()
		else
			Tracers.disable()
		end
	end

	---Return whether bullet tracers are currently enabled.
	function Tracers.isEnabled()
		return enabled
	end

	---Clean up all hooks and beams.
	function Tracers.destroy()
		Tracers.disable()
	end

	return Tracers
end
