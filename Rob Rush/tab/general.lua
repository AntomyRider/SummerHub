return function(window, esp, recoil, spread, aimbot)
	local generalTab = window:addTab({
		title = "General",
		icon = "eye",
		category = "General",
	})

	local espSection = generalTab:addSection({
		title = "ESP",
	})

	local combatSection = generalTab:addSection({
		title = "Combat",
	})

	local aimbotSection = generalTab:addSection({
		title = "Aimbot",
	})

	local espPlayers = espSection:addToggle("espPlayers", {
		title = "ESP Players",
		description = "Highlight Police (Blue) and Criminal (Red) players.",
		default = false,
		callback = function(state)
			if esp and type(esp.setEnabled) == "function" then
				esp.setEnabled(state)
			end
		end,
	})

	local noRecoil = combatSection:addToggle("noRecoil", {
		title = "No Recoil",
		description = "Remove 100% of weapon recoil and camera kick.",
		default = false,
		callback = function(state)
			if recoil and type(recoil.setEnabled) == "function" then
				recoil.setEnabled(state)
			end
		end,
	})

	local noSpread = combatSection:addToggle("noSpread", {
		title = "No Spread",
		description = "Remove weapon spread so bullets always fly straight.",
		default = false,
		callback = function(state)
			if spread and type(spread.setEnabled) == "function" then
				spread.setEnabled(state)
			end
		end,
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

	local aimTargetPart = aimbotSection:addDropdown("aimTargetPart", {
		title = "Target Part",
		values = { "Head", "Body" },
		default = "Head",
		callback = function(selected)
			if aimbot and type(aimbot.setTargetPart) == "function" and selected ~= nil then
				aimbot.setTargetPart(tostring(selected))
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
		tab = generalTab,
		sections = {
			esp = espSection,
			combat = combatSection,
			aimbot = aimbotSection,
		},
		controls = {
			espPlayers = espPlayers,
			noRecoil = noRecoil,
			noSpread = noSpread,
			silentAim = silentAim,
			aimTargetPart = aimTargetPart,
			showFov = showFov,
			fovRadius = fovRadius,
			aimWallCheck = aimWallCheck,
		},
	}
end
