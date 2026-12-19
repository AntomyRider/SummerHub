return function(window, instantEquip, autoEquip, autoReload, fireCooldown, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local weaponTab = window:addTab({
		title = "Weapon",
		icon = "swords",
		category = "General",
	})

	local weaponSection = weaponTab:addSection({
		title = "Weapon",
	})

	local instantEquipToggle = weaponSection:addToggle("instantEquip", {
		title = "Instant Equip",
		description = "Remove weapon draw delay so you can shoot and aim immediately after equipping.",
		default = getCfg("instantEquip", false),
		callback = function(state)
			if config then
				config.save("instantEquip", state)
			end
			if instantEquip and type(instantEquip.setEnabled) == "function" then
				instantEquip.setEnabled(state)
			end
		end,
	})

	local autoEquipToggle = weaponSection:addToggle("autoEquip", {
		title = "Auto Equip Weapon",
		description = "Automatically equip your gun when shooting, spawning, exiting vehicles, or using Aura.",
		default = getCfg("autoEquip", false),
		callback = function(state)
			if config then
				config.save("autoEquip", state)
			end
			if autoEquip and type(autoEquip.setEnabled) == "function" then
				autoEquip.setEnabled(state)
			end
		end,
	})

	local autoReloadToggle = weaponSection:addToggle("autoReload", {
		title = "Auto Reload",
		description = "Automatically reload your gun when magazine ammo reaches 0.",
		default = getCfg("autoReload", false),
		callback = function(state)
			if config then
				config.save("autoReload", state)
			end
			if autoReload and type(autoReload.setEnabled) == "function" then
				autoReload.setEnabled(state)
			end
		end,
	})

	local fireCooldownSlider = weaponSection:addSlider("fireCooldown", {
		title = "Fire Cooldown",
		description = "Scale weapon fire cooldown (100% = normal, 80-90% recommended).",
		min = 10,
		max = 100,
		rounding = 0,
		suffix = "%",
		default = getCfg("fireCooldown", 100),
		callback = function(value)
			if config then
				config.save("fireCooldown", value)
			end
			if fireCooldown and type(fireCooldown.setPercent) == "function" then
				fireCooldown.setPercent(value)
			end
		end,
	})

	return {
		tab = weaponTab,
		sections = {
			weapon = weaponSection,
		},
		controls = {
			instantEquip = instantEquipToggle,
			autoEquip = autoEquipToggle,
			autoReload = autoReloadToggle,
			fireCooldown = fireCooldownSlider,
		},
	}
end
