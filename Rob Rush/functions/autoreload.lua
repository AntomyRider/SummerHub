return function(services)
	-- Constants.
	local CHECK_INTERVAL = 0.25
	local RELOAD_COOLDOWN = 1.2

	-- State.
	local AutoReload = {}
	local enabled = false
	local connections = {}
	local lastReloadAt = 0

	local localPlayer = services.getPlayer()

	local function getVirtualInputManager()
		local ok, vim = pcall(game.GetService, game, "VirtualInputManager")
		if ok and vim then
			return vim
		end
		return nil
	end

	local function triggerReload()
		if services.UserInputService and services.UserInputService:GetFocusedTextBox() then
			return
		end

		local vim = getVirtualInputManager()
		if vim then
			local okPress = pcall(function()
				vim:SendKeyEvent(true, Enum.KeyCode.R, false, game)
				vim:SendKeyEvent(false, Enum.KeyCode.R, false, game)
			end)
			if okPress then
				return
			end
		end

		local combatRemote = services.getCombatRemote and services.getCombatRemote() or nil
		if combatRemote then
			pcall(combatRemote.FireServer, combatRemote, "reload")
		end
	end

	local function checkAndReload()
		if not enabled or not localPlayer then
			return
		end

		local character = services.getCharacter()
		local humanoid = services.getHumanoid()
		if not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart ~= nil then
			return
		end

		local config = services.getWeaponConfig and services.getWeaponConfig() or nil
		local weapon = character:GetAttribute("Weapon")
		local cfg = weapon and config and config[weapon] or nil
		if type(cfg) ~= "table" or cfg.kind ~= "gun" then
			return
		end

		local slot = (localPlayer:GetAttribute("RREq_weapon_1") == weapon) and 1 or 0
		local mag = localPlayer:GetAttribute("RRMag_" .. slot) or 0
		local wear = localPlayer:GetAttribute("RRWear_" .. slot) or 0

		if mag > 0 then
			lastReloadAt = 0
			return
		end

		if wear >= 3 then
			return
		end

		local now = os.clock()
		if now - lastReloadAt < RELOAD_COOLDOWN then
			return
		end
		lastReloadAt = now

		triggerReload()
	end

	---Enable automatic weapon reloading when magazine ammo reaches 0.
	function AutoReload.enable()
		if enabled then
			return
		end
		enabled = true

		if localPlayer then
			table.insert(connections, localPlayer:GetAttributeChangedSignal("RRMag_0"):Connect(checkAndReload))
			table.insert(connections, localPlayer:GetAttributeChangedSignal("RRMag_1"):Connect(checkAndReload))
		end

		if services.Threads then
			services.Threads.spawnLoop("auto_reload", CHECK_INTERVAL, checkAndReload)
		end

		checkAndReload()
	end

	---Disable automatic weapon reloading and clean up connections.
	function AutoReload.disable()
		enabled = false
		lastReloadAt = 0

		if services.Threads then
			services.Threads.stop("auto_reload")
		end

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)
	end

	---Toggle Auto Reload state.
	function AutoReload.setEnabled(state)
		if state == true then
			AutoReload.enable()
		else
			AutoReload.disable()
		end
	end

	---Return whether Auto Reload is currently enabled.
	function AutoReload.isEnabled()
		return enabled
	end

	---Clean up all connections on shutdown.
	function AutoReload.destroy()
		AutoReload.disable()
	end

	return AutoReload
end
