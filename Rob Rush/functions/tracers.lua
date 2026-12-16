return function(services)
	-- Constants.
	local TRACER_COLOR = Color3.fromRGB(80, 200, 255)
	local TRACER_WIDTH = 0.08
	local TRACER_DURATION = 0.4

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

	local function spawnTracer(startPos, endPos)
		local terrain = services.Workspace.Terrain
		if not terrain or (endPos - startPos).Magnitude < 0.1 then
			return
		end

		local startAtt = Instance.new("Attachment")
		startAtt.WorldPosition = startPos
		startAtt.Parent = terrain

		local endAtt = Instance.new("Attachment")
		endAtt.WorldPosition = endPos
		endAtt.Parent = terrain

		local beam = Instance.new("Beam")
		beam.Attachment0 = startAtt
		beam.Attachment1 = endAtt
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Width0 = TRACER_WIDTH
		beam.Width1 = TRACER_WIDTH
		beam.Color = ColorSequence.new(TRACER_COLOR)
		beam.Transparency = NumberSequence.new(0.1)
		beam.Parent = startAtt

		local entry = {
			startAtt = startAtt,
			endAtt = endAtt,
			beam = beam,
		}
		activeBeams[entry] = true

		task.spawn(function()
			local startedAt = os.clock()
			while enabled and activeBeams[entry] do
				local alpha = (os.clock() - startedAt) / TRACER_DURATION
				if alpha >= 1 then
					break
				end
				beam.Transparency = NumberSequence.new(0.1 + 0.9 * alpha)
				task.wait()
			end
			destroyEntry(entry)
		end)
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
					local startPos = shot.origin + dir * startOffset
					local hit = gunFeel and gunFeel.cast and gunFeel.cast(startPos, dir * range, shot.params) or nil
					local endPos = hit and hit.Position or (startPos + dir * math.min(range, 300))
					spawnTracer(startPos, endPos)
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
