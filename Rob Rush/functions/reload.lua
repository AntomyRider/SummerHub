return function(services)
	-- State.
	local Reload = {}
	local enabled = false
	local connections = {}
	local charConn = nil
	local lastReloadAt = 0
	local lastSlot = nil
	local lastWeapon = nil
	local lastMag = {}

	local localPlayer = services.getPlayer()

	local function trackConnection(conn)
		table.insert(connections, conn)
		return conn
	end

	local function clearWeaponConn()
		if charConn then
			charConn:Disconnect()
			charConn = nil
		end
	end

	local function trySilentReload()
		if not enabled then
			return
		end

		local config = services.getWeaponConfig()
		local combatRemote = services.getCombatRemote()
		local character = services.getCharacter()
		if not config or not combatRemote or not character then
			return
		end

		local weapon = character:GetAttribute("Weapon")
		local cfg = weapon and config[weapon] or nil
		if type(cfg) ~= "table" or cfg.kind ~= "gun" or cfg.shells then
			return
		end

		local slot = (localPlayer:GetAttribute("RREq_weapon_1") == weapon) and 1 or 0
		local mag = localPlayer:GetAttribute("RRMag_" .. slot) or 0
		local wear = localPlayer:GetAttribute("RRWear_" .. slot) or 0
		if wear >= 3 or mag >= (cfg.mag or 0) then
			return
		end

		if weapon ~= lastWeapon or slot ~= lastSlot then
			lastReloadAt = 0
		end

		local cooldown = cfg.reloadTime or 2.4
		local now = os.clock()
		if now - lastReloadAt < cooldown then
			return
		end

		lastReloadAt = now
		lastSlot = slot
		lastWeapon = weapon
		combatRemote:FireServer("reload")
	end

	local function bindCharacter(character)
		clearWeaponConn()
		if not character then
			return
		end

		charConn = character:GetAttributeChangedSignal("Weapon"):Connect(function()
			trySilentReload()
		end)
		trySilentReload()
	end

	---Enable silent background auto-reload when ammo drops.
	function Reload.enable()
		if enabled then
			return
		end
		enabled = true
		lastReloadAt = 0
		lastMag[0] = localPlayer:GetAttribute("RRMag_0") or 0
		lastMag[1] = localPlayer:GetAttribute("RRMag_1") or 0

		for slot = 0, 1 do
			local attr = "RRMag_" .. slot
			trackConnection(localPlayer:GetAttributeChangedSignal(attr):Connect(function()
				local newMag = localPlayer:GetAttribute(attr) or 0
				if newMag > (lastMag[slot] or 0) then
					lastReloadAt = 0
				end
				lastMag[slot] = newMag
				trySilentReload()
			end))
		end

		trackConnection(localPlayer.CharacterAdded:Connect(function(character)
			task.wait(0.1)
			bindCharacter(character)
		end))

		bindCharacter(services.getCharacter())
	end

	---Disable silent background auto-reload.
	function Reload.disable()
		enabled = false
		clearWeaponConn()

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)
	end

	---Toggle auto-reload state.
	function Reload.setEnabled(state)
		if state == true then
			Reload.enable()
		else
			Reload.disable()
		end
	end

	---Return whether auto-reload is currently enabled.
	function Reload.isEnabled()
		return enabled
	end

	---Clean up all connections.
	function Reload.destroy()
		Reload.disable()
	end

	return Reload
end
