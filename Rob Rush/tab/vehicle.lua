return function(window, vehicleFly, config)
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

	return {
		tab = vehicleTab,
		sections = {
			control = controlSection,
		},
		controls = {
			vehicleFly = vehicleFlyToggle,
			vehicleFlySpeed = vehicleFlySpeedSlider,
		},
	}
end
