return function(window, esp, recoil, spread, tracers, noStun, noFallDamage, noKnockback, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local generalTab = window:addTab({
		title = "General",
		icon = "home",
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
		default = getCfg("espPlayers", false),
		callback = function(state)
			if config then
				config.save("espPlayers", state)
			end
			if esp and type(esp.setEnabled) == "function" then
				esp.setEnabled(state)
			end
		end,
	})

	local bulletTracers = espSection:addToggle("bulletTracers", {
		title = "Bullet Tracers",
		description = "Draw visible tracer lines along every fired bullet path.",
		default = getCfg("bulletTracers", false),
		callback = function(state)
			if config then
				config.save("bulletTracers", state)
			end
			if tracers and type(tracers.setEnabled) == "function" then
				tracers.setEnabled(state)
			end
		end,
	})

	local noRecoil = combatSection:addToggle("noRecoil", {
		title = "No Recoil",
		description = "Remove 100% of weapon recoil and camera kick.",
		default = getCfg("noRecoil", false),
		callback = function(state)
			if config then
				config.save("noRecoil", state)
			end
			if recoil and type(recoil.setEnabled) == "function" then
				recoil.setEnabled(state)
			end
		end,
	})

	local noSpread = combatSection:addToggle("noSpread", {
		title = "No Spread",
		description = "Remove weapon spread so bullets always fly straight.",
		default = getCfg("noSpread", false),
		callback = function(state)
			if config then
				config.save("noSpread", state)
			end
			if spread and type(spread.setEnabled) == "function" then
				spread.setEnabled(state)
			end
		end,
	})

	local noStunToggle = combatSection:addToggle("noStun", {
		title = "No Stun",
		description = "Prevent ragdoll, tase, freeze, slow, and flash/blur stun effects.",
		default = getCfg("noStun", false),
		callback = function(state)
			if config then
				config.save("noStun", state)
			end
			if noStun and type(noStun.setEnabled) == "function" then
				noStun.setEnabled(state)
			end
		end,
	})

	local noFallDamageToggle = combatSection:addToggle("noFallDamage", {
		title = "No Fall Damage",
		description = "Clamp terminal downward velocity before landing to prevent fall damage.",
		default = getCfg("noFallDamage", false),
		callback = function(state)
			if config then
				config.save("noFallDamage", state)
			end
			if noFallDamage and type(noFallDamage.setEnabled) == "function" then
				noFallDamage.setEnabled(state)
			end
		end,
	})

	local noKnockbackToggle = combatSection:addToggle("noKnockback", {
		title = "No Knockback",
		description = "Strip external impulse movers and clamp sudden horizontal knockback.",
		default = getCfg("noKnockback", false),
		callback = function(state)
			if config then
				config.save("noKnockback", state)
			end
			if noKnockback and type(noKnockback.setEnabled) == "function" then
				noKnockback.setEnabled(state)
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
			noStun = noStunToggle,
			noFallDamage = noFallDamageToggle,
			noKnockback = noKnockbackToggle,
		},
	}
end
