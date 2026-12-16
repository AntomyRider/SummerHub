return function(services)
	-- State.
	local Hitbox = {}
	local enabled = false
	local targetPart = "Head"
	local size = 5
	local transparency = 0.75
	local savedParts = setmetatable({}, { __mode = "k" })
	local activeParts = {}
	local connections = {}
	local playerConnections = {}

	local localPlayer = services.getPlayer()

	-- Resolve limb to expand; GunFeel.cast skips HumanoidRootPart so Body uses torso.
	local function resolveHitboxPart(character)
		if not character then
			return nil
		end
		if targetPart == "Head" then
			return character:FindFirstChild("Head")
		end
		return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	end

	-- Police skips Police; Criminal has no team exclusions.
	local function isValidTeamTarget(player)
		if not player or player == localPlayer then
			return false
		end

		local localRole = services.getPlayerRole(localPlayer)
		local targetRole = services.getPlayerRole(player)
		if localRole == "Police" and targetRole == "Police" then
			return false
		end

		return true
	end

	local function trackConnection(conn)
		table.insert(connections, conn)
		return conn
	end

	local function trackPlayerConnection(player, conn)
		if not playerConnections[player] then
			playerConnections[player] = {}
		end
		table.insert(playerConnections[player], conn)
		return conn
	end

	local function clearPlayerConnections(player)
		local list = playerConnections[player]
		if not list then
			return
		end
		for _, conn in ipairs(list) do
			conn:Disconnect()
		end
		playerConnections[player] = nil
	end

	local function restorePart(part)
		if not part then
			return
		end
		local saved = savedParts[part]
		if saved then
			pcall(function()
				part.Size = saved.Size
				part.Transparency = saved.Transparency
				part.CanCollide = saved.CanCollide
				part.Massless = saved.Massless
			end)
			savedParts[part] = nil
		end
	end

	local function restorePlayer(player)
		local part = activeParts[player]
		if part then
			restorePart(part)
			activeParts[player] = nil
		end
	end

	local function applyToPlayer(player)
		if not enabled or not isValidTeamTarget(player) then
			restorePlayer(player)
			return
		end

		local character = services.getCharacter(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		local part = (humanoid and humanoid.Health > 0) and resolveHitboxPart(character) or nil
		if not part then
			restorePlayer(player)
			return
		end

		if activeParts[player] and activeParts[player] ~= part then
			restorePlayer(player)
		end

		if savedParts[part] == nil then
			savedParts[part] = {
				Size = part.Size,
				Transparency = part.Transparency,
				CanCollide = part.CanCollide,
				Massless = part.Massless,
			}
		end

		pcall(function()
			part.Size = Vector3.new(size, size, size)
			part.Transparency = transparency
			part.CanCollide = false
			part.Massless = true
		end)

		activeParts[player] = part
	end

	local function refreshAllPlayers()
		for _, player in ipairs(services.getPlayers()) do
			applyToPlayer(player)
		end
	end

	local function bindCharacter(player, character)
		if not character then
			restorePlayer(player)
			return
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 3)
		if humanoid then
			trackPlayerConnection(player, humanoid.Died:Connect(function()
				restorePlayer(player)
			end))
		end

		applyToPlayer(player)
	end

	local function bindPlayer(player)
		if not player or player == localPlayer then
			return
		end
		clearPlayerConnections(player)

		trackPlayerConnection(player, player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 3)
			bindCharacter(player, character)
		end))

		trackPlayerConnection(player, player.CharacterRemoving:Connect(function()
			restorePlayer(player)
		end))

		trackPlayerConnection(player, player:GetAttributeChangedSignal("RRRole"):Connect(function()
			applyToPlayer(player)
		end))

		trackPlayerConnection(player, player:GetPropertyChangedSignal("Team"):Connect(function()
			applyToPlayer(player)
		end))

		bindCharacter(player, services.getCharacter(player))
	end

	---Enable Hitbox Expander.
	function Hitbox.enable()
		if enabled then
			return
		end
		enabled = true

		trackConnection(services.Players.PlayerAdded:Connect(function(player)
			bindPlayer(player)
		end))

		trackConnection(services.Players.PlayerRemoving:Connect(function(player)
			clearPlayerConnections(player)
			restorePlayer(player)
		end))

		trackConnection(localPlayer:GetAttributeChangedSignal("RRRole"):Connect(function()
			refreshAllPlayers()
		end))

		for _, player in ipairs(services.getPlayers()) do
			bindPlayer(player)
		end
	end

	---Disable Hitbox Expander and restore original limb properties.
	function Hitbox.disable()
		enabled = false

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)

		for player in pairs(playerConnections) do
			clearPlayerConnections(player)
		end

		for player in pairs(activeParts) do
			restorePlayer(player)
		end
	end

	---Toggle Hitbox Expander state.
	function Hitbox.setEnabled(state)
		if state == true then
			Hitbox.enable()
		else
			Hitbox.disable()
		end
	end

	---Return whether Hitbox Expander is currently enabled.
	function Hitbox.isEnabled()
		return enabled
	end

	---Sync hitbox target limb ("Head" or "Body").
	function Hitbox.setTargetPart(partName)
		local nextPart = (partName == "Body") and "Body" or "Head"
		if targetPart == nextPart then
			return
		end
		targetPart = nextPart
		if enabled then
			refreshAllPlayers()
		end
	end

	---Set expanded hitbox size in studs.
	function Hitbox.setSize(value)
		local num = tonumber(value)
		if num then
			size = math.clamp(num, 2, 15)
			if enabled then
				refreshAllPlayers()
			end
		end
	end

	---Set expanded hitbox transparency.
	function Hitbox.setTransparency(value)
		local num = tonumber(value)
		if num then
			transparency = math.clamp(num, 0, 1)
			if enabled then
				refreshAllPlayers()
			end
		end
	end

	---Restore all hitboxes on cleanup.
	function Hitbox.destroy()
		Hitbox.disable()
	end

	return Hitbox
end
