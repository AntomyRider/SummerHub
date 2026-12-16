return function(window, fpsBoost)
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
		default = false,
		callback = function(state)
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
