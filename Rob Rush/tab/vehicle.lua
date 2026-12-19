return function(window, vehicleFly, vehicleTune, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local vehicleTab = window:addTab({
		title = "Vehicle",
		icon = "rocket",
		category = "General",
	})

	local controlSection = vehicleTab:addSection({
		title = "Control",
	})

	local tuningSection = vehicleTab:addSection({
		title = "Tuning",
	})

	local vehicleFlyToggle = controlSection:addToggle("vehicleFly", {
		title = "Vehicle Fly",
		description = "Fly your car using only WASD — aim the camera where you want to go.",
		default = getCfg("vehicleFly", false),
		callback = function(state)
			if config then
				config.save("vehicleFly", state)
			end
			if vehicleFly and type(vehicleFly.setEnabled) == "function" then
				vehicleFly.setEnabled(state)
			end
		end,
	})

	local vehicleFlySpeedSlider = controlSection:addSlider("vehicleFlySpeed", {
		title = "Fly Speed",
		description = "Flight speed while driving with Vehicle Fly enabled.",
		min = 30,
		max = 300,
		rounding = 0,
		default = getCfg("vehicleFlySpeed", 100),
		callback = function(value)
			if config then
				config.save("vehicleFlySpeed", value)
			end
			if vehicleFly and type(vehicleFly.setSpeed) == "function" then
				vehicleFly.setSpeed(value)
			end
		end,
	})

	local vehicleTuneToggle = tuningSection:addToggle("vehicleTune", {
		title = "Vehicle Tune",
		description = "Safely boost car acceleration, top speed, and grip while keeping wheels on the ground.",
		default = getCfg("vehicleTune", false),
		callback = function(state)
			if config then
				config.save("vehicleTune", state)
			end
			if vehicleTune and type(vehicleTune.setEnabled) == "function" then
				vehicleTune.setEnabled(state)
			end
		end,
	})

	local vehicleSpeedBoostSlider = tuningSection:addSlider("vehicleSpeedBoost", {
		title = "Top Speed",
		description = "Scale car top speed (100% = normal).",
		min = 100,
		max = 160,
		rounding = 0,
		suffix = "%",
		default = getCfg("vehicleSpeedBoost", 120),
		callback = function(value)
			if config then
				config.save("vehicleSpeedBoost", value)
			end
			if vehicleTune and type(vehicleTune.setSpeedPercent) == "function" then
				vehicleTune.setSpeedPercent(value)
			end
		end,
	})

	local vehicleAccelSlider = tuningSection:addSlider("vehicleAccel", {
		title = "Acceleration",
		description = "Scale car acceleration power (100% = normal).",
		min = 100,
		max = 250,
		rounding = 0,
		suffix = "%",
		default = getCfg("vehicleAccel", 150),
		callback = function(value)
			if config then
				config.save("vehicleAccel", value)
			end
			if vehicleTune and type(vehicleTune.setAccelPercent) == "function" then
				vehicleTune.setAccelPercent(value)
			end
		end,
	})

	local vehicleGripSlider = tuningSection:addSlider("vehicleGrip", {
		title = "Road Grip",
		description = "Scale tire traction and cornering grip (100% = normal).",
		min = 100,
		max = 250,
		rounding = 0,
		suffix = "%",
		default = getCfg("vehicleGrip", 150),
		callback = function(value)
			if config then
				config.save("vehicleGrip", value)
			end
			if vehicleTune and type(vehicleTune.setGripPercent) == "function" then
				vehicleTune.setGripPercent(value)
			end
		end,
	})

	return {
		tab = vehicleTab,
		sections = {
			control = controlSection,
			tuning = tuningSection,
		},
		controls = {
			vehicleFly = vehicleFlyToggle,
			vehicleFlySpeed = vehicleFlySpeedSlider,
			vehicleTune = vehicleTuneToggle,
			vehicleSpeedBoost = vehicleSpeedBoostSlider,
			vehicleAccel = vehicleAccelSlider,
			vehicleGrip = vehicleGripSlider,
		},
	}
end
