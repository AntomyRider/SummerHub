return function(window, playerMod, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local defaultSpeed = (playerMod and type(playerMod.getDefaultSpeed) == "function")
		and playerMod.getDefaultSpeed()
		or 13
	local defaultJump = (playerMod and type(playerMod.getDefaultJumpHeight) == "function")
		and playerMod.getDefaultJumpHeight()
		or 6.9

	local playerTab = window:addTab({
		title = "Player",
		icon = "user",
		category = "General",
	})

	local movementSection = playerTab:addSection({
		title = "Movement",
	})

	local walkSpeedSlider = movementSection:addSlider("walkSpeed", {
		title = "Walk Speed",
		description = "Flat movement speed across all stances (21-24 recommended to avoid server rubberband).",
		min = 8,
		max = 100,
		rounding = 0,
		default = getCfg("walkSpeed", defaultSpeed),
		callback = function(value)
			if config then
				config.save("walkSpeed", value)
			end
			if playerMod and type(playerMod.setWalkSpeed) == "function" then
				playerMod.setWalkSpeed(value)
			end
		end,
	})

	local jumpHeightSlider = movementSection:addSlider("jumpHeight", {
		title = "Jump Height",
		description = "Custom JumpHeight in studs (default matches your game character).",
		min = 4,
		max = 100,
		rounding = 1,
		suffix = " studs",
		default = getCfg("jumpHeight", defaultJump),
		callback = function(value)
			if config then
				config.save("jumpHeight", value)
			end
			if playerMod and type(playerMod.setJumpHeight) == "function" then
				playerMod.setJumpHeight(value)
			end
		end,
	})

	return {
		tab = playerTab,
		sections = {
			movement = movementSection,
		},
		controls = {
			walkSpeed = walkSpeedSlider,
			jumpHeight = jumpHeightSlider,
		},
	}
end
