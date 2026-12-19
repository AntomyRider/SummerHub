return function(services)
	-- Constants.
	local TUNE_KEYS = { "ACCEL_K", "DRIVE_MU", "REAR_GRIP", "BOOST_ACCEL", "BOOST_TOP" }

	-- State.
	local VehicleTune = {}
	local enabled = false
	local speedPercent = 120
	local accelPercent = 150
	local gripPercent = 150
	local carPhysicsCache = nil
	local origTune = nil
	local origDerive = nil

	local function getCarPhysics()
		if carPhysicsCache then
			return carPhysicsCache
		end

		local carsFolder = services.ReplicatedStorage:FindFirstChild("RobRushCars")
		local modScript = carsFolder and carsFolder:FindFirstChild("CarPhysics") or nil
		if not modScript or not modScript:IsA("ModuleScript") then
			return nil
		end

		local ok, mod = pcall(require, modScript)
		if ok and type(mod) == "table" then
			carPhysicsCache = mod
			return mod
		end
		return nil
	end

	local function ensureOriginals(carPhysics)
		if not origTune and type(carPhysics.TUNE) == "table" then
			origTune = {}
			for _, key in ipairs(TUNE_KEYS) do
				if type(carPhysics.TUNE[key]) == "number" then
					origTune[key] = carPhysics.TUNE[key]
				end
			end
		end
		if not origDerive and type(carPhysics.derive) == "function" then
			origDerive = carPhysics.derive
		end
	end

	local function applyTune()
		local carPhysics = getCarPhysics()
		if not carPhysics then
			return
		end

		ensureOriginals(carPhysics)

		local speedFactor = math.clamp(speedPercent, 100, 160) / 100
		local accelFactor = math.clamp(accelPercent, 100, 250) / 100
		local gripFactor = math.clamp(gripPercent, 100, 250) / 100

		if origTune and type(carPhysics.TUNE) == "table" then
			if origTune.ACCEL_K then
				carPhysics.TUNE.ACCEL_K = origTune.ACCEL_K * accelFactor
			end
			if origTune.BOOST_ACCEL then
				carPhysics.TUNE.BOOST_ACCEL = origTune.BOOST_ACCEL * accelFactor
			end
			if origTune.DRIVE_MU then
				carPhysics.TUNE.DRIVE_MU = origTune.DRIVE_MU * gripFactor
			end
			if origTune.REAR_GRIP then
				carPhysics.TUNE.REAR_GRIP = origTune.REAR_GRIP * gripFactor
			end
			if origTune.BOOST_TOP then
				carPhysics.TUNE.BOOST_TOP = origTune.BOOST_TOP + (speedFactor - 1)
			end
		end

		if origDerive then
			carPhysics.derive = function(...)
				local stats = origDerive(...)
				if enabled and type(stats) == "table" then
					local sFactor = math.clamp(speedPercent, 100, 160) / 100
					local aFactor = math.clamp(accelPercent, 100, 250) / 100
					local gFactor = math.clamp(gripPercent, 100, 250) / 100

					if type(stats.vTop) == "number" then
						stats.vTop = stats.vTop * sFactor
					end
					if type(stats.t100) == "number" and aFactor > 0 then
						stats.t100 = stats.t100 / aFactor
					end
					if type(stats.a0) == "number" then
						stats.a0 = stats.a0 * aFactor
					end
					if type(stats.grip) == "number" then
						stats.grip = stats.grip * gFactor
					end
					if type(stats.mu) == "number" then
						stats.mu = stats.mu * gFactor
					end
				end
				return stats
			end
		end
	end

	local function restoreTune()
		local carPhysics = carPhysicsCache
		if not carPhysics then
			return
		end

		if origTune and type(carPhysics.TUNE) == "table" then
			for key, val in pairs(origTune) do
				carPhysics.TUNE[key] = val
			end
		end
		if origDerive then
			carPhysics.derive = origDerive
		end
	end

	---Enable ground-based CarPhysics tuning (top speed, acceleration, and grip).
	function VehicleTune.enable()
		if enabled then
			return
		end
		enabled = true
		applyTune()
	end

	---Disable Vehicle Tune and restore original CarPhysics values.
	function VehicleTune.disable()
		enabled = false
		restoreTune()
	end

	---Toggle Vehicle Tune state.
	function VehicleTune.setEnabled(state)
		if state == true then
			VehicleTune.enable()
		else
			VehicleTune.disable()
		end
	end

	---Return whether Vehicle Tune is currently enabled.
	function VehicleTune.isEnabled()
		return enabled
	end

	---Set top speed percentage (100% to 160%).
	function VehicleTune.setSpeedPercent(value)
		local num = tonumber(value)
		if num then
			speedPercent = math.clamp(math.floor(num + 0.5), 100, 160)
			if enabled then
				applyTune()
			end
		end
	end

	---Set acceleration percentage (100% to 250%).
	function VehicleTune.setAccelPercent(value)
		local num = tonumber(value)
		if num then
			accelPercent = math.clamp(math.floor(num + 0.5), 100, 250)
			if enabled then
				applyTune()
			end
		end
	end

	---Set road grip percentage (100% to 250%).
	function VehicleTune.setGripPercent(value)
		local num = tonumber(value)
		if num then
			gripPercent = math.clamp(math.floor(num + 0.5), 100, 250)
			if enabled then
				applyTune()
			end
		end
	end

	---Restore original CarPhysics values on shutdown.
	function VehicleTune.destroy()
		VehicleTune.disable()
	end

	return VehicleTune
end
