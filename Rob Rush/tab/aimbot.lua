return function(window, aimbot, aura, targetHud, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local aimbotTab = window:addTab({
		title = "Aimbot",
		icon = "crosshair",
		category = "General",
	})

	local aimbotSection = aimbotTab:addSection({
		title = "Aimbot",
	})

	local auraSection = aimbotTab:addSection({
		title = "Aura Shooting",
	})

	local silentAim = aimbotSection:addToggle("silentAim", {
		title = "Silent Aim",
		description = "Lock bullets onto targets inside FOV without moving camera.",
		default = getCfg("silentAim", false),
		callback = function(state)
			if config then
				config.save("silentAim", state)
			end
			if aimbot and type(aimbot.setEnabled) == "function" then
				aimbot.setEnabled(state)
			end
		end,
	})

	local aimLockMode = aimbotSection:addDropdown("aimLockMode", {
		title = "Lock Mode",
		values = { "On Shoot", "Right Click" },
		default = getCfg("aimLockMode", "On Shoot"),
		callback = function(selected)
			if selected ~= nil then
				local mode = tostring(selected)
				if config then
					config.save("aimLockMode", mode)
				end
				if aimbot and type(aimbot.setLockMode) == "function" then
					aimbot.setLockMode(mode)
				end
			end
		end,
	})

	local aimTargetPart = aimbotSection:addDropdown("aimTargetPart", {
		title = "Target Part",
		values = { "Head", "Body" },
		default = getCfg("aimTargetPart", "Head"),
		callback = function(selected)
			if selected == nil then
				return
			end
			local partName = tostring(selected)
			if config then
				config.save("aimTargetPart", partName)
			end
			if aimbot and type(aimbot.setTargetPart) == "function" then
				aimbot.setTargetPart(partName)
			end
			if aura and type(aura.setTargetPart) == "function" then
				aura.setTargetPart(partName)
			end
		end,
	})

	local showFov = aimbotSection:addToggle("showFov", {
		title = "Show FOV",
		description = "Display FOV circle at the center of the screen.",
		default = getCfg("showFov", false),
		callback = function(state)
			if config then
				config.save("showFov", state)
			end
			if aimbot and type(aimbot.setShowFov) == "function" then
				aimbot.setShowFov(state)
			end
		end,
	})

	local showTarget = aimbotSection:addToggle("showTarget", {
		title = "Show Target",
		description = "Show shot target thumbnail, name, and health above hotbar slots.",
		default = getCfg("showTarget", false),
		callback = function(state)
			if config then
				config.save("showTarget", state)
			end
			if targetHud and type(targetHud.setEnabled) == "function" then
				targetHud.setEnabled(state)
			end
		end,
	})

	local showLaser = aimbotSection:addToggle("showLaser", {
		title = "Show Laser",
		description = "Draw a laser line from screen center pointing to the locked target.",
		default = getCfg("showLaser", false),
		callback = function(state)
			if config then
				config.save("showLaser", state)
			end
			if aimbot and type(aimbot.setShowLaser) == "function" then
				aimbot.setShowLaser(state)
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
		default = getCfg("fovRadius", 150),
		callback = function(value)
			if config then
				config.save("fovRadius", value)
			end
			if aimbot and type(aimbot.setFovRadius) == "function" then
				aimbot.setFovRadius(value)
			end
		end,
	})

	local auraShooting = auraSection:addToggle("auraShooting", {
		title = "Aura Shooting",
		description = "Automatically shoot enemies within range (360°, Wall Check on).",
		default = getCfg("auraShooting", false),
		callback = function(state)
			if config then
				config.save("auraShooting", state)
			end
			if aura and type(aura.setEnabled) == "function" then
				aura.setEnabled(state)
			end
		end,
	})

	local auraRange = auraSection:addSlider("auraRange", {
		title = "Aura Range",
		description = "Maximum distance in studs for Aura Shooting.",
		min = 20,
		max = 400,
		rounding = 0,
		suffix = " studs",
		default = getCfg("auraRange", 80),
		callback = function(value)
			if config then
				config.save("auraRange", value)
			end
			if aura and type(aura.setRange) == "function" then
				aura.setRange(value)
			end
		end,
	})

	local auraPriority = auraSection:addDropdown("auraPriority", {
		title = "Aura Priority",
		values = { "Lowest HP", "Closest" },
		default = getCfg("auraPriority", "Lowest HP"),
		callback = function(selected)
			if selected ~= nil then
				local mode = tostring(selected)
				if config then
					config.save("auraPriority", mode)
				end
				if aura and type(aura.setPriority) == "function" then
					aura.setPriority(mode)
				end
			end
		end,
	})

	return {
		tab = aimbotTab,
		sections = {
			aimbot = aimbotSection,
			aura = auraSection,
		},
		controls = {
			silentAim = silentAim,
			aimLockMode = aimLockMode,
			aimTargetPart = aimTargetPart,
			showFov = showFov,
			showTarget = showTarget,
			showLaser = showLaser,
			fovRadius = fovRadius,
			auraShooting = auraShooting,
			auraRange = auraRange,
			auraPriority = auraPriority,
		},
	}
end
