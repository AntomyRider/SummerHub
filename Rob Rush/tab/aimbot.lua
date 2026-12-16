return function(window, aimbot)
	local aimbotTab = window:addTab({
		title = "Aimbot",
		icon = "crosshair",
		category = "General",
	})

	local aimbotSection = aimbotTab:addSection({
		title = "Aimbot",
	})

	local silentAim = aimbotSection:addToggle("silentAim", {
		title = "Silent Aim",
		description = "Lock bullets onto targets inside FOV without moving camera.",
		default = false,
		callback = function(state)
			if aimbot and type(aimbot.setEnabled) == "function" then
				aimbot.setEnabled(state)
			end
		end,
	})

	local aimLockMode = aimbotSection:addDropdown("aimLockMode", {
		title = "Lock Mode",
		values = { "On Shoot", "Right Click" },
		default = "On Shoot",
		callback = function(selected)
			if aimbot and type(aimbot.setLockMode) == "function" and selected ~= nil then
				aimbot.setLockMode(tostring(selected))
			end
		end,
	})

	local smartShooting = aimbotSection:addToggle("smartShooting", {
		title = "Smart Shooting",
		description = "Automatically target the highest-priority visible limb (Head -> Torso -> Limbs).",
		default = true,
		callback = function(state)
			if aimbot and type(aimbot.setSmartShooting) == "function" then
				aimbot.setSmartShooting(state)
			end
		end,
	})

	local showFov = aimbotSection:addToggle("showFov", {
		title = "Show FOV",
		description = "Display FOV circle at the center of the screen.",
		default = false,
		callback = function(state)
			if aimbot and type(aimbot.setShowFov) == "function" then
				aimbot.setShowFov(state)
			end
		end,
	})

	local fovRadius = aimbotSection:addSlider("fovRadius", {
		title = "FOV Radius",
		description = "Maximum pixel distance from screen center to lock targets.",
		min = 30,
		max = 400,
		rounding = 0,
		suffix = " px",
		default = 150,
		callback = function(value)
			if aimbot and type(aimbot.setFovRadius) == "function" then
				aimbot.setFovRadius(value)
			end
		end,
	})

	local aimWallCheck = aimbotSection:addToggle("aimWallCheck", {
		title = "Wall Check",
		description = "Only lock onto targets visible from the camera.",
		default = false,
		callback = function(state)
			if aimbot and type(aimbot.setWallCheck) == "function" then
				aimbot.setWallCheck(state)
			end
		end,
	})

	return {
		tab = aimbotTab,
		section = aimbotSection,
		controls = {
			silentAim = silentAim,
			aimLockMode = aimLockMode,
			smartShooting = smartShooting,
			showFov = showFov,
			fovRadius = fovRadius,
			aimWallCheck = aimWallCheck,
		},
	}
end
