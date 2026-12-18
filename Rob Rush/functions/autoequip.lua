return function(services)
	-- Constants.
	local EQUIP_COOLDOWN = 0.35

	-- State.
	local AutoEquip = {}
	local enabled = false
	local connections = {}
	local seatConn = nil
	local lastEquipAt = 0

	local localPlayer = services.getPlayer()

	local function getVirtualInputManager()
		local ok, vim = pcall(game.GetService, game, "VirtualInputManager")
		if ok and vim then
			return vim
		end
		return nil
	end

	local function isHoldingGun(character)
		if not character then
			return false
		end

		local weapon = character:GetAttribute("Weapon")
		local config = services.getWeaponConfig()
		local cfg = weapon and config and config[weapon] or nil
		return type(cfg) == "table" and cfg.kind == "gun"
	end

	local function isUsableGun(config, slotIndex)
		if not localPlayer or not config then
			return false, nil
		end

		local weaponId = localPlayer:GetAttribute("RREq_weapon_" .. slotIndex)
		local cfg = type(weaponId) == "string" and config[weaponId] or nil
		if type(cfg) ~= "table" or cfg.kind ~= "gun" then
			return false, nil
		end

		local mag = localPlayer:GetAttribute("RRMag_" .. slotIndex) or 0
		local wear = localPlayer:GetAttribute("RRWear_" .. slotIndex) or 0
		return (mag > 0 and wear < 3), weaponId
	end

	local function pickBestWeaponSlot()
		local config = services.getWeaponConfig()
		if not config or not localPlayer then
			return nil, nil, nil
		end

		local usable0, id0 = isUsableGun(config, 0)
		if usable0 then
			return 0, id0, Enum.KeyCode.One
		end

		local usable1, id1 = isUsableGun(config, 1)
		if usable1 then
			return 1, id1, Enum.KeyCode.Two
		end

		local fallback0 = localPlayer:GetAttribute("RREq_weapon_0")
		if type(fallback0) == "string" and type(config[fallback0]) == "table" and config[fallback0].kind == "gun" then
			return 0, fallback0, Enum.KeyCode.One
		end

		local fallback1 = localPlayer:GetAttribute("RREq_weapon_1")
		if type(fallback1) == "string" and type(config[fallback1]) == "table" and config[fallback1].kind == "gun" then
			return 1, fallback1, Enum.KeyCode.Two
		end

		return nil, nil, nil
	end

	local function equipWeaponSlot(_, weaponId, keyCode)
		local now = os.clock()
		if now - lastEquipAt < EQUIP_COOLDOWN then
			return false
		end
		lastEquipAt = now

		local vim = getVirtualInputManager()
		if vim and keyCode then
			local okPress = pcall(function()
				vim:SendKeyEvent(true, keyCode, false, game)
				vim:SendKeyEvent(false, keyCode, false, game)
			end)
			if okPress then
				return true
			end
		end

		local character = services.getCharacter()
		local combatRemote = services.getCombatRemote()
		if character and combatRemote and weaponId then
			character:SetAttribute("Weapon", weaponId)
			combatRemote:FireServer("equip", weaponId)
			return true
		end

		return false
	end

	local function bindCharacter(character)
		if seatConn then
			seatConn:Disconnect()
			seatConn = nil
		end
		if not enabled or not character then
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if not humanoid then
			return
		end

		seatConn = humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
			if enabled and humanoid.SeatPart == nil then
				task.delay(0.15, function()
					AutoEquip.equipBest()
				end)
			end
		end)

		task.delay(0.15, function()
			AutoEquip.equipBest()
		end)
	end

	---Equip the best available gun when holding Fists or unarmed.
	function AutoEquip.equipBest()
		if not enabled then
			return false
		end

		local character = services.getCharacter()
		local humanoid = services.getHumanoid()
		if not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart ~= nil then
			return false
		end

		if isHoldingGun(character) then
			return true
		end

		local slotIndex, weaponId, keyCode = pickBestWeaponSlot()
		if not weaponId then
			return false
		end

		return equipWeaponSlot(slotIndex, weaponId, keyCode)
	end

	---Enable automatic weapon equipping.
	function AutoEquip.enable()
		if enabled then
			return
		end
		enabled = true

		services.ensureWeaponEquipped = function()
			return AutoEquip.equipBest()
		end

		table.insert(connections, services.UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if not enabled or gameProcessed then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.MouseButton2 then
				AutoEquip.equipBest()
			end
		end))

		if localPlayer then
			table.insert(connections, localPlayer.CharacterAdded:Connect(function(character)
				bindCharacter(character)
			end))
			if localPlayer.Character then
				bindCharacter(localPlayer.Character)
			end
		end
	end

	---Disable automatic weapon equipping and clean up connections.
	function AutoEquip.disable()
		enabled = false
		services.ensureWeaponEquipped = nil

		if seatConn then
			seatConn:Disconnect()
			seatConn = nil
		end

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)
	end

	---Toggle Auto Equip state.
	function AutoEquip.setEnabled(state)
		if state == true then
			AutoEquip.enable()
		else
			AutoEquip.disable()
		end
	end

	---Return whether Auto Equip is currently enabled.
	function AutoEquip.isEnabled()
		return enabled
	end

	---Clean up all connections on shutdown.
	function AutoEquip.destroy()
		AutoEquip.disable()
	end

	return AutoEquip
end
