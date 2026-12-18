return function(window, fpsBoost, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local settingTab = window:addTab({
		title = "Setting",
		icon = "settings",
		category = "General",
	})

	local performanceSection = settingTab:addSection({
		title = "Performance",
	})

	local fpsBoostToggle = performanceSection:addToggle("fpsBoost", {
		title = "FPS Boost",
		description = "Clay graphics, lowest lighting/terrain quality, and disable visual effects.",
		default = getCfg("fpsBoost", false),
		callback = function(state)
			if config then
				config.save("fpsBoost", state)
			end
			if fpsBoost and type(fpsBoost.setEnabled) == "function" then
				fpsBoost.setEnabled(state)
			end
		end,
	})

	return {
		tab = settingTab,
		section = performanceSection,
		controls = {
			fpsBoost = fpsBoostToggle,
		},
	}
end
