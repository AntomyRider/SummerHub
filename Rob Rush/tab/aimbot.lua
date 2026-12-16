return function(window, aimbot, hitbox)
	local aimbotTab = window:addTab({
		title = "Aimbot",
		icon = "crosshair",
		category = "General",
	})

	local aimbotSection = aimbotTab:addSection({
		title = "Aimbot",
	})

	local hitboxSection = aimbotTab:addSection({
		title = "Hitbox",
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

	local aimTargetPart = aimbotSection:addDropdown("aimTargetPart", {
		title = "Target Part",
		values = { "Head", "Body" },
		default = "Head",
		callback = function(selected)
			if selected == nil then
				return
			end
			local partName = tostring(selected)
			if aimbot and type(aimbot.setTargetPart) == "function" then
				aimbot.setTargetPart(partName)
			end
			if hitbox and type(hitbox.setTargetPart) == "function" then
				hitbox.setTargetPart(partName)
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

	local hitboxExpander = hitboxSection:addToggle("hitboxExpander", {
		title = "Hitbox Expander",
		description = "Expand the selected Target Part (Head / Body) for enemy players.",
		default = false,
		callback = function(state)
			if hitbox and type(hitbox.setEnabled) == "function" then
				hitbox.setEnabled(state)
			end
		end,
	})

	local hitboxSize = hitboxSection:addSlider("hitboxSize", {
		title = "Hitbox Size",
		description = "Expanded hitbox size in studs.",
		min = 2,
		max = 15,
		rounding = 1,
		suffix = " studs",
		default = 5,
		callback = function(value)
			if hitbox and type(hitbox.setSize) == "function" then
				hitbox.setSize(value)
			end
		end,
	})

	local hitboxTransparency = hitboxSection:addSlider("hitboxTransparency", {
		title = "Hitbox Transparency",
		description = "Transparency of the expanded hitbox.",
		min = 0,
		max = 1,
		rounding = 2,
		default = 0.75,
		callback = function(value)
			if hitbox and type(hitbox.setTransparency) == "function" then
				hitbox.setTransparency(value)
			end
		end,
	})

	return {
		tab = aimbotTab,
		sections = {
			aimbot = aimbotSection,
			hitbox = hitboxSection,
		},
		controls = {
			silentAim = silentAim,
			aimLockMode = aimLockMode,
			aimTargetPart = aimTargetPart,
			showFov = showFov,
			fovRadius = fovRadius,
			aimWallCheck = aimWallCheck,
			hitboxExpander = hitboxExpander,
			hitboxSize = hitboxSize,
			hitboxTransparency = hitboxTransparency,
		},
	}
end
