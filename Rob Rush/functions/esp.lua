return function(services)
	-- Constants.
	local ROLE_ATTRIBUTE = "RRRole"
	local CONTAINER_NAME = "RobRush_PlayerESP"
	local FILL_TRANSPARENCY = 0.55
	local OUTLINE_TRANSPARENCY = 0
	local TEAM_COLORS = {
		Police = {
			fill = Color3.fromRGB(40, 130, 255),
			outline = Color3.fromRGB(0, 110, 255),
		},
		Criminal = {
			fill = Color3.fromRGB(255, 50, 50),
			outline = Color3.fromRGB(255, 0, 0),
		},
	}

	-- State.
	local Esp = {}
	local enabled = false
	local container = nil
	local highlights = {}
	local connections = {}
	local playerConnections = {}

	local localPlayer = services.getPlayer()

	-- Normalize player role from RRRole attribute or Team fallback.
	local function resolvePlayerTeam(player)
		if not player then
			return nil
		end

		local rawRole = player:GetAttribute(ROLE_ATTRIBUTE)
		if rawRole == nil and player.Team then
			rawRole = player.Team.Name
		end
		if type(rawRole) ~= "string" then
			return nil
		end

		local lowered = string.lower(rawRole)
		if lowered == "police" then
			return "Police"
		elseif lowered == "criminal" then
			return "Criminal"
		end
		return nil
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

	local function removeHighlight(player)
		local hl = highlights[player]
		if hl then
			hl:Destroy()
			highlights[player] = nil
		end
	end

	local function ensureContainer()
		if container and container.Parent then
			return container
		end

		local parent = services.getGuiParent()
		local existing = parent:FindFirstChild(CONTAINER_NAME)
		if existing then
			existing:Destroy()
		end

		local folder = Instance.new("Folder")
		folder.Name = CONTAINER_NAME
		folder.Parent = parent
		container = folder
		return folder
	end

	local function applyHighlight(player)
		if not enabled or not player or player == localPlayer then
			return
		end

		local teamName = Esp.getTeamPlayers(player)
		local colors = teamName and TEAM_COLORS[teamName] or nil
		local character = services.getCharacter(player)
		if not colors or not character then
			removeHighlight(player)
			return
		end

		local hl = highlights[player]
		if not hl or not hl.Parent then
			hl = Instance.new("Highlight")
			hl.Name = player.Name .. "_ESP"
			hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
			hl.Parent = ensureContainer()
			highlights[player] = hl
		end

		hl.Adornee = character
		hl.FillColor = colors.fill
		hl.OutlineColor = colors.outline
		hl.FillTransparency = FILL_TRANSPARENCY
		hl.OutlineTransparency = OUTLINE_TRANSPARENCY
		hl.Enabled = true
	end

	local function bindPlayer(player)
		if not player or player == localPlayer then
			return
		end
		clearPlayerConnections(player)

		trackPlayerConnection(player, player.CharacterAdded:Connect(function()
			task.wait(0.05)
			applyHighlight(player)
		end))

		trackPlayerConnection(player, player.CharacterRemoving:Connect(function()
			removeHighlight(player)
		end))

		trackPlayerConnection(player, player:GetAttributeChangedSignal(ROLE_ATTRIBUTE):Connect(function()
			applyHighlight(player)
		end))

		trackPlayerConnection(player, player:GetPropertyChangedSignal("Team"):Connect(function()
			applyHighlight(player)
		end))

		applyHighlight(player)
	end

	---Return team name for a specific player, or grouped Police/Criminal tables when nil.
	function Esp.getTeamPlayers(targetPlayer)
		if targetPlayer ~= nil then
			return resolvePlayerTeam(targetPlayer)
		end

		local grouped = {
			Police = {},
			Criminal = {},
		}

		for _, player in ipairs(services.getPlayers()) do
			if player ~= localPlayer then
				local teamName = resolvePlayerTeam(player)
				if teamName and grouped[teamName] then
					table.insert(grouped[teamName], player)
				end
			end
		end

		return grouped
	end

	---Enable player ESP highlights.
	function Esp.enable()
		if enabled then
			return
		end
		enabled = true
		ensureContainer()

		trackConnection(services.Players.PlayerAdded:Connect(function(player)
			bindPlayer(player)
		end))

		trackConnection(services.Players.PlayerRemoving:Connect(function(player)
			clearPlayerConnections(player)
			removeHighlight(player)
		end))

		for _, player in ipairs(services.getPlayers()) do
			bindPlayer(player)
		end
	end

	---Disable player ESP highlights and clean up instances.
	function Esp.disable()
		enabled = false

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)

		for player in pairs(playerConnections) do
			clearPlayerConnections(player)
		end

		for player in pairs(highlights) do
			removeHighlight(player)
		end

		if container then
			container:Destroy()
			container = nil
		end
	end

	---Toggle player ESP state.
	function Esp.setEnabled(state)
		if state == true then
			Esp.enable()
		else
			Esp.disable()
		end
	end

	---Return whether player ESP is currently enabled.
	function Esp.isEnabled()
		return enabled
	end

	---Destroy all ESP resources.
	function Esp.destroy()
		Esp.disable()
	end

	return Esp
end
