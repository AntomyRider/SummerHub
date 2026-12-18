return function(services)
	-- Constants.
	local ROLE_ATTRIBUTE = "RRRole"
	local WEAPON_ATTRIBUTE = "Weapon"
	local PRIMARY_WEAPON_ATTRIBUTE = "RREq_weapon_0"
	local SECONDARY_WEAPON_ATTRIBUTE = "RREq_weapon_1"
	local INV_ATTRIBUTE = "RRInv"
	local POCKETS_ATTRIBUTE = "RRPockets"
	local CONTAINER_NAME = "RobRush_PlayerESP"
	local FILL_TRANSPARENCY = 0.7
	local OUTLINE_TRANSPARENCY = 0
	local BILLBOARD_OFFSET = Vector3.new(0, 3.1, 0)
	local TEAM_COLORS = {
		Police = {
			fill = Color3.fromRGB(40, 130, 255),
			outline = Color3.fromRGB(0, 110, 255),
			text = Color3.fromRGB(90, 175, 255),
		},
		Criminal = {
			fill = Color3.fromRGB(255, 50, 50),
			outline = Color3.fromRGB(255, 0, 0),
			text = Color3.fromRGB(255, 90, 90),
		},
	}

	-- State.
	local Esp = {}
	local enabled = false
	local container = nil
	local highlights = {}
	local billboards = {}
	local connections = {}
	local playerConnections = {}
	local healthConnections = {}
	local weaponConnections = {}
	local valueConnections = {}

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

	local function clearHealthConnections(player)
		local list = healthConnections[player]
		if not list then
			return
		end
		for _, conn in ipairs(list) do
			conn:Disconnect()
		end
		healthConnections[player] = nil
	end

	local function clearWeaponConnections(player)
		local list = weaponConnections[player]
		if not list then
			return
		end
		for _, conn in ipairs(list) do
			conn:Disconnect()
		end
		weaponConnections[player] = nil
	end

	local function clearValueConnections(player)
		local list = valueConnections[player]
		if not list then
			return
		end
		for _, conn in ipairs(list) do
			conn:Disconnect()
		end
		valueConnections[player] = nil
	end

	local function removeHighlight(player)
		local hl = highlights[player]
		if hl then
			hl:Destroy()
			highlights[player] = nil
		end
	end

	local function removeBillboard(player)
		local entry = billboards[player]
		if entry then
			if entry.gui then
				entry.gui:Destroy()
			end
			billboards[player] = nil
		end
		clearHealthConnections(player)
		clearWeaponConnections(player)
		clearValueConnections(player)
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

	local function getHealthColor(ratio)
		if ratio > 0.5 then
			local alpha = (ratio - 0.5) * 2
			return Color3.fromRGB(math.floor(255 * (1 - alpha) + 75 * alpha), 235, 75)
		end
		local alpha = ratio * 2
		return Color3.fromRGB(255, math.floor(235 * alpha), 65)
	end

	local function updateHealthDisplay(player, humanoid)
		local entry = billboards[player]
		if not entry or not humanoid then
			return
		end

		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local health = math.clamp(humanoid.Health, 0, maxHealth)
		local ratio = math.clamp(health / maxHealth, 0, 1)

		entry.hpFill.Size = UDim2.fromScale(ratio, 1)
		entry.hpFill.BackgroundColor3 = getHealthColor(ratio)
		entry.hpLabel.Text = tostring(math.floor(health + 0.5))
	end

	local function bindHumanoidHealth(player, character)
		clearHealthConnections(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		if not humanoid then
			return
		end

		healthConnections[player] = {
			humanoid.HealthChanged:Connect(function()
				updateHealthDisplay(player, humanoid)
			end),
			humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				updateHealthDisplay(player, humanoid)
			end),
		}

		updateHealthDisplay(player, humanoid)
	end

	local function resolveWeaponSprite(weaponId)
		if type(weaponId) ~= "string" or weaponId == "" then
			return nil
		end

		local config = services.getWeaponConfig and services.getWeaponConfig() or nil
		local cfg = config and config[weaponId] or nil
		if type(cfg) ~= "table" or cfg.kind ~= "gun" then
			return nil
		end

		local loot = services.getLoot and services.getLoot() or nil
		local item = loot and loot.ITEMS and loot.ITEMS[weaponId] or nil
		if type(item) ~= "table" or type(item.rect) ~= "table" then
			return nil
		end

		local image = item.sheet or loot.ICONS
		if type(image) ~= "string" or image == "" then
			return nil
		end

		return {
			image = image,
			rectOffset = Vector2.new(item.rect[1], item.rect[2]),
			rectSize = Vector2.new(item.rect[3], item.rect[4]),
		}
	end

	local function resolvePlayerWeaponSprite(player, character)
		local candidates = {
			player and player:GetAttribute(PRIMARY_WEAPON_ATTRIBUTE) or nil,
			character and character:GetAttribute(WEAPON_ATTRIBUTE) or nil,
			player and player:GetAttribute(SECONDARY_WEAPON_ATTRIBUTE) or nil,
		}

		for _, weaponId in ipairs(candidates) do
			local sprite = resolveWeaponSprite(weaponId)
			if sprite then
				return sprite
			end
		end

		return nil
	end

	local function syncValuePosition(entry)
		if not entry or not entry.valueLabel or not entry.weaponIcon then
			return
		end
		entry.valueLabel.Position = entry.weaponIcon.Visible and UDim2.fromOffset(0, 54) or UDim2.fromOffset(0, 29)
	end

	local function updateWeaponDisplay(player, character)
		local entry = billboards[player]
		if not entry or not entry.weaponIcon then
			return
		end

		local sprite = resolvePlayerWeaponSprite(player, character)
		if sprite then
			entry.weaponIcon.Image = sprite.image
			entry.weaponIcon.ImageRectOffset = sprite.rectOffset
			entry.weaponIcon.ImageRectSize = sprite.rectSize
			entry.weaponIcon.Visible = true
		else
			entry.weaponIcon.Image = ""
			entry.weaponIcon.Visible = false
		end
		syncValuePosition(entry)
	end

	local function sumEncodedWorth(loot, rawStr)
		if type(rawStr) ~= "string" or rawStr == "" or type(loot.decode) ~= "function" then
			return 0
		end

		local cells, _, counts = loot.decode(rawStr)
		local total = 0

		for slot, itemId in pairs(cells) do
			if type(itemId) == "string" and itemId ~= "" then
				local cnt = counts and counts[slot] or 1
				if itemId == "cash_1" then
					total += tonumber(cnt) or 0
				elseif type(loot.worth) == "function" then
					total += loot.worth(itemId, cnt) or 0
				end
			end
		end

		return total
	end

	-- Sum only items carried on the player (bag, pockets, and equipped weapons), excluding car trunk.
	local function resolvePlayerCarriedValue(player)
		if not player then
			return 0
		end

		local loot = services.getLoot and services.getLoot() or nil
		if not loot then
			return 0
		end

		local total = 0
		total += sumEncodedWorth(loot, player:GetAttribute(INV_ATTRIBUTE))
		total += sumEncodedWorth(loot, player:GetAttribute(POCKETS_ATTRIBUTE))

		if type(loot.worth) == "function" then
			for _, attrName in ipairs({ PRIMARY_WEAPON_ATTRIBUTE, SECONDARY_WEAPON_ATTRIBUTE }) do
				local weaponId = player:GetAttribute(attrName)
				if type(weaponId) == "string" and weaponId ~= "" then
					total += loot.worth(weaponId, 1) or 0
				end
			end
		end

		return total
	end

	local function formatMoney(amount)
		if amount >= 1000000 then
			return string.format("$%.1fM", amount / 1000000)
		elseif amount >= 1000 then
			return string.format("$%.1fK", amount / 1000)
		end
		return "$" .. tostring(math.floor(amount + 0.5))
	end

	local function updateValueDisplay(player)
		local entry = billboards[player]
		if not entry or not entry.valueLabel then
			return
		end

		local total = resolvePlayerCarriedValue(player)
		entry.valueLabel.Text = formatMoney(total)
		entry.valueLabel.TextColor3 = (total > 0) and Color3.fromRGB(255, 220, 95) or Color3.fromRGB(165, 165, 175)
		syncValuePosition(entry)
	end

	local function bindPlayerValue(player)
		clearValueConnections(player)
		if not player then
			return
		end

		valueConnections[player] = {
			player:GetAttributeChangedSignal(INV_ATTRIBUTE):Connect(function()
				updateValueDisplay(player)
			end),
			player:GetAttributeChangedSignal(POCKETS_ATTRIBUTE):Connect(function()
				updateValueDisplay(player)
			end),
			player:GetAttributeChangedSignal(PRIMARY_WEAPON_ATTRIBUTE):Connect(function()
				updateValueDisplay(player)
			end),
			player:GetAttributeChangedSignal(SECONDARY_WEAPON_ATTRIBUTE):Connect(function()
				updateValueDisplay(player)
			end),
		}

		updateValueDisplay(player)
	end

	local function bindCharacterWeapon(player, character)
		clearWeaponConnections(player)
		if not player or not character then
			return
		end

		weaponConnections[player] = {
			player:GetAttributeChangedSignal(PRIMARY_WEAPON_ATTRIBUTE):Connect(function()
				updateWeaponDisplay(player, character)
			end),
			player:GetAttributeChangedSignal(SECONDARY_WEAPON_ATTRIBUTE):Connect(function()
				updateWeaponDisplay(player, character)
			end),
			character:GetAttributeChangedSignal(WEAPON_ATTRIBUTE):Connect(function()
				updateWeaponDisplay(player, character)
			end),
		}

		updateWeaponDisplay(player, character)
	end

	local function formatNameWithDistance(player, character)
		if not player then
			return ""
		end

		local localRoot = services.getRootPart and services.getRootPart(localPlayer) or nil
		local camera = services.Workspace and services.Workspace.CurrentCamera or nil
		local localPos = (localRoot and localRoot.Position) or (camera and camera.CFrame.Position) or nil
		local targetPart = character and (character:FindFirstChild("HumanoidRootPart") or character:FindFirstChild("Head")) or nil

		if localPos and targetPart and targetPart:IsA("BasePart") then
			local dist = math.floor((targetPart.Position - localPos).Magnitude + 0.5)
			return player.DisplayName .. " • " .. tostring(dist) .. "m"
		end

		return player.DisplayName
	end

	local function updateAllDistances()
		if not enabled then
			return
		end

		for player, entry in pairs(billboards) do
			if entry and entry.nameLabel and entry.nameLabel.Parent then
				entry.nameLabel.Text = formatNameWithDistance(player, services.getCharacter(player))
			end
		end
	end

	local function applyBillboard(player, character, colors)
		local adornee = character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
		if not adornee then
			removeBillboard(player)
			return
		end

		local entry = billboards[player]
		if not entry or not entry.gui or not entry.gui.Parent then
			local gui = Instance.new("BillboardGui")
			gui.Name = player.Name .. "_Tag"
			gui.Size = UDim2.fromOffset(160, 70)
			gui.StudsOffset = BILLBOARD_OFFSET
			gui.AlwaysOnTop = true
			gui.ResetOnSpawn = false
			gui.Active = false
			gui.LightInfluence = 0
			gui.Parent = ensureContainer()

			local nameLabel = Instance.new("TextLabel")
			nameLabel.Name = "NameLabel"
			nameLabel.Size = UDim2.new(1, 0, 0, 14)
			nameLabel.Position = UDim2.fromOffset(0, 0)
			nameLabel.BackgroundTransparency = 1
			nameLabel.Font = Enum.Font.GothamBold
			nameLabel.TextSize = 12
			nameLabel.TextStrokeTransparency = 0.3
			nameLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Parent = gui

			local hpRow = Instance.new("Frame")
			hpRow.Name = "HealthRow"
			hpRow.Size = UDim2.new(1, 0, 0, 12)
			hpRow.Position = UDim2.fromOffset(0, 15)
			hpRow.BackgroundTransparency = 1
			hpRow.Parent = gui

			local hpTrack = Instance.new("Frame")
			hpTrack.Name = "HealthTrack"
			hpTrack.Size = UDim2.fromOffset(68, 3)
			hpTrack.Position = UDim2.new(0.5, -48, 0.5, -1)
			hpTrack.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
			hpTrack.BackgroundTransparency = 0.45
			hpTrack.BorderSizePixel = 0
			hpTrack.Parent = hpRow

			local trackCorner = Instance.new("UICorner")
			trackCorner.CornerRadius = UDim.new(0, 2)
			trackCorner.Parent = hpTrack

			local hpFill = Instance.new("Frame")
			hpFill.Name = "HealthFill"
			hpFill.Size = UDim2.fromScale(1, 1)
			hpFill.BackgroundColor3 = Color3.fromRGB(75, 235, 75)
			hpFill.BorderSizePixel = 0
			hpFill.Parent = hpTrack

			local fillCorner = Instance.new("UICorner")
			fillCorner.CornerRadius = UDim.new(0, 2)
			fillCorner.Parent = hpFill

			local hpLabel = Instance.new("TextLabel")
			hpLabel.Name = "HealthLabel"
			hpLabel.Size = UDim2.fromOffset(26, 12)
			hpLabel.Position = UDim2.new(0.5, 24, 0, 0)
			hpLabel.BackgroundTransparency = 1
			hpLabel.Font = Enum.Font.GothamMedium
			hpLabel.TextSize = 10
			hpLabel.TextColor3 = Color3.fromRGB(235, 235, 240)
			hpLabel.TextStrokeTransparency = 0.35
			hpLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
			hpLabel.TextXAlignment = Enum.TextXAlignment.Left
			hpLabel.Text = "100"
			hpLabel.Parent = hpRow

			local weaponIcon = Instance.new("ImageLabel")
			weaponIcon.Name = "WeaponIcon"
			weaponIcon.AnchorPoint = Vector2.new(0.5, 0)
			weaponIcon.Position = UDim2.new(0.5, 0, 0, 29)
			weaponIcon.Size = UDim2.fromOffset(66, 24)
			weaponIcon.BackgroundTransparency = 1
			weaponIcon.ScaleType = Enum.ScaleType.Fit
			weaponIcon.Visible = false
			weaponIcon.Parent = gui

			local valueLabel = Instance.new("TextLabel")
			valueLabel.Name = "ValueLabel"
			valueLabel.Size = UDim2.new(1, 0, 0, 14)
			valueLabel.Position = UDim2.fromOffset(0, 54)
			valueLabel.BackgroundTransparency = 1
			valueLabel.Font = Enum.Font.GothamBold
			valueLabel.TextSize = 11
			valueLabel.TextColor3 = Color3.fromRGB(255, 220, 95)
			valueLabel.TextStrokeTransparency = 0.35
			valueLabel.TextStrokeColor3 = Color3.new(0, 0, 0)
			valueLabel.Text = "$0"
			valueLabel.Parent = gui

			entry = {
				gui = gui,
				nameLabel = nameLabel,
				hpFill = hpFill,
				hpLabel = hpLabel,
				weaponIcon = weaponIcon,
				valueLabel = valueLabel,
			}
			billboards[player] = entry
		end

		entry.gui.Adornee = adornee
		entry.gui.Enabled = true
		entry.nameLabel.Text = formatNameWithDistance(player, character)
		entry.nameLabel.TextColor3 = colors.text

		bindHumanoidHealth(player, character)
		bindCharacterWeapon(player, character)
		bindPlayerValue(player)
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
			removeBillboard(player)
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

		applyBillboard(player, character, colors)
	end

	local function bindPlayer(player)
		if not player or player == localPlayer then
			return
		end
		clearPlayerConnections(player)

		trackPlayerConnection(player, player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 3)
			character:WaitForChild("Head", 3)
			applyHighlight(player)
		end))

		trackPlayerConnection(player, player.CharacterRemoving:Connect(function()
			removeHighlight(player)
			removeBillboard(player)
		end))

		trackPlayerConnection(player, player:GetAttributeChangedSignal(ROLE_ATTRIBUTE):Connect(function()
			applyHighlight(player)
		end))

		trackPlayerConnection(player, player:GetPropertyChangedSignal("Team"):Connect(function()
			applyHighlight(player)
		end))

		trackPlayerConnection(player, player:GetAttributeChangedSignal("RRDataReady"):Connect(function()
			applyHighlight(player)
		end))

		applyHighlight(player)
	end

	-- Reconcile streamed-in characters and late-replicated weapon/inventory attributes.
	local function syncAllPlayers()
		if not enabled then
			return
		end

		for _, player in ipairs(services.getPlayers()) do
			if player ~= localPlayer then
				local teamName = Esp.getTeamPlayers(player)
				local colors = teamName and TEAM_COLORS[teamName] or nil
				local character = services.getCharacter(player)
				local adornee = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")) or nil

				if colors and character and adornee then
					local entry = billboards[player]
					local hl = highlights[player]
					if not entry or not entry.gui or not entry.gui.Parent or entry.gui.Adornee ~= adornee or not hl or not hl.Parent then
						applyHighlight(player)
					else
						if not healthConnections[player] then
							bindHumanoidHealth(player, character)
						end
						updateWeaponDisplay(player, character)
						updateValueDisplay(player)
					end
				elseif billboards[player] or highlights[player] then
					removeHighlight(player)
					removeBillboard(player)
				end
			end
		end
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
			removeBillboard(player)
		end))

		for _, player in ipairs(services.getPlayers()) do
			bindPlayer(player)
		end

		if services.Threads then
			services.Threads.delay("esp_init_sync", 0.5, syncAllPlayers)
			services.Threads.spawnLoop("esp_sync", 1.5, syncAllPlayers)
			services.Threads.spawnLoop("esp_distance", 0.15, updateAllDistances)
		else
			task.delay(0.5, syncAllPlayers)
			task.spawn(function()
				while enabled do
					task.wait(1.5)
					pcall(syncAllPlayers)
				end
			end)
			task.spawn(function()
				while enabled do
					task.wait(0.15)
					pcall(updateAllDistances)
				end
			end)
		end
	end

	---Disable player ESP highlights and clean up instances.
	function Esp.disable()
		enabled = false

		if services.Threads then
			services.Threads.stop("esp_init_sync")
			services.Threads.stop("esp_sync")
			services.Threads.stop("esp_distance")
		end

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)

		for player in pairs(playerConnections) do
			clearPlayerConnections(player)
		end

		for player in pairs(healthConnections) do
			clearHealthConnections(player)
		end

		for player in pairs(weaponConnections) do
			clearWeaponConnections(player)
		end

		for player in pairs(valueConnections) do
			clearValueConnections(player)
		end

		for player in pairs(highlights) do
			removeHighlight(player)
		end

		for player in pairs(billboards) do
			removeBillboard(player)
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
