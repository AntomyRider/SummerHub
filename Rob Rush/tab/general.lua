return function(window, esp, recoil, spread, reload, tracers)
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

	local bulletTracers = espSection:addToggle("bulletTracers", {
		title = "Bullet Tracers",
		description = "Draw visible tracer lines along every fired bullet path.",
		default = false,
		callback = function(state)
			if tracers and type(tracers.setEnabled) == "function" then
				tracers.setEnabled(state)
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

	local autoReload = combatSection:addToggle("autoReload", {
		title = "Auto Reload",
		description = "Silently reload in the background when ammo drops without locking your gun.",
		default = false,
		callback = function(state)
			if reload and type(reload.setEnabled) == "function" then
				reload.setEnabled(state)
			end
		end,
	})

	return {
		tab = generalTab,
		sections = {
			esp = espSection,
			combat = combatSection,
		},
		controls = {
			espPlayers = espPlayers,
			bulletTracers = bulletTracers,
			noRecoil = noRecoil,
			noSpread = noSpread,
			autoReload = autoReload,
		},
	}
end
