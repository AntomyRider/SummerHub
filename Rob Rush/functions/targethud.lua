return function(services)
	-- Constants.
	local GUI_NAME = "RobRush_TargetHUD"
	local HIDE_DELAY = 3.5
	local CARD_WIDTH = 220
	local CARD_HEIGHT = 56
	local SLOT_GAP = 12
	local FALLBACK_BOTTOM_OFFSET = 110

	-- State.
	local TargetHud = {}
	local enabled = false
	local screenGui = nil
	local card = nil
	local thumbnail = nil
	local nameLabel = nil
	local hpFill = nil
	local hpLabel = nil
	local quickSlotsPanel = nil
	local currentTarget = nil
	local healthConnections = {}
	local playerRemovingConn = nil
	local hideToken = 0
	local thumbnailCache = {}

	local localPlayer = services.getPlayer()

	local function clearHealthConnections()
		for _, conn in ipairs(healthConnections) do
			conn:Disconnect()
		end
		table.clear(healthConnections)
	end

	local function getHealthColor(ratio)
		if ratio > 0.5 then
			local alpha = (ratio - 0.5) * 2
			return Color3.fromRGB(math.floor(255 * (1 - alpha) + 75 * alpha), 235, 75)
		end
		local alpha = ratio * 2
		return Color3.fromRGB(255, math.floor(235 * alpha), 65)
	end

	local function updateHealth(humanoid)
		if not hpFill or not hpLabel then
			return
		end

		if not humanoid then
			hpFill.Size = UDim2.fromScale(0, 1)
			hpFill.BackgroundColor3 = getHealthColor(0)
			hpLabel.Text = "0 HP"
			return
		end

		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local health = math.clamp(humanoid.Health, 0, maxHealth)
		local ratio = math.clamp(health / maxHealth, 0, 1)

		hpFill.Size = UDim2.fromScale(ratio, 1)
		hpFill.BackgroundColor3 = getHealthColor(ratio)
		hpLabel.Text = tostring(math.floor(health + 0.5)) .. " HP"
	end

	local function resolveQuickSlotsPanel()
		if quickSlotsPanel and quickSlotsPanel.Parent then
			return quickSlotsPanel
		end

		local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui") or nil
		local rrHud = playerGui and playerGui:FindFirstChild("RRHud") or nil
		local panel = rrHud and rrHud:FindFirstChild("QuickSlotsPanel", true) or nil
		if panel and panel:IsA("GuiObject") then
			quickSlotsPanel = panel
			return panel
		end

		return nil
	end

	-- Anchor the card directly above the player's QuickSlotsPanel when visible.
	local function updateCardPosition()
		if not card then
			return
		end

		local panel = resolveQuickSlotsPanel()
		if panel and panel.Visible and panel.AbsoluteSize.Y > 0 then
			local centerX = panel.AbsolutePosition.X + panel.AbsoluteSize.X * 0.5
			local topY = panel.AbsolutePosition.Y - SLOT_GAP
			card.Position = UDim2.fromOffset(math.floor(centerX + 0.5), math.floor(topY + 0.5))
		else
			card.Position = UDim2.new(0.5, 0, 1, -FALLBACK_BOTTOM_OFFSET)
		end
	end

	local function ensureGui()
		if screenGui and screenGui.Parent and card and card.Parent then
			return
		end

		local parent = services.getGuiParent()
		local existing = parent:FindFirstChild(GUI_NAME)
		if existing then
			existing:Destroy()
		end

		screenGui = Instance.new("ScreenGui")
		screenGui.Name = GUI_NAME
		screenGui.ResetOnSpawn = false
		screenGui.IgnoreGuiInset = true
		screenGui.DisplayOrder = 10
		screenGui.Parent = parent

		card = Instance.new("Frame")
		card.Name = "TargetCard"
		card.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
		card.AnchorPoint = Vector2.new(0.5, 1)
		card.Position = UDim2.new(0.5, 0, 1, -FALLBACK_BOTTOM_OFFSET)
		card.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
		card.BackgroundTransparency = 0.2
		card.BorderSizePixel = 0
		card.Visible = false
		card.Parent = screenGui

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 10)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = Color3.fromRGB(255, 255, 255)
		cardStroke.Transparency = 0.85
		cardStroke.Thickness = 1
		cardStroke.Parent = card

		thumbnail = Instance.new("ImageLabel")
		thumbnail.Name = "Thumbnail"
		thumbnail.Size = UDim2.fromOffset(44, 44)
		thumbnail.Position = UDim2.fromOffset(6, 6)
		thumbnail.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
		thumbnail.BackgroundTransparency = 0.25
		thumbnail.BorderSizePixel = 0
		thumbnail.ScaleType = Enum.ScaleType.Crop
		thumbnail.Image = ""
		thumbnail.Parent = card

		local thumbCorner = Instance.new("UICorner")
		thumbCorner.CornerRadius = UDim.new(0, 8)
		thumbCorner.Parent = thumbnail

		nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "NameLabel"
		nameLabel.Position = UDim2.fromOffset(58, 7)
		nameLabel.Size = UDim2.new(1, -66, 0, 18)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 13
		nameLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Text = ""
		nameLabel.Parent = card

		local hpTrack = Instance.new("Frame")
		hpTrack.Name = "HealthTrack"
		hpTrack.Position = UDim2.fromOffset(58, 34)
		hpTrack.Size = UDim2.fromOffset(108, 8)
		hpTrack.BackgroundColor3 = Color3.fromRGB(35, 35, 44)
		hpTrack.BorderSizePixel = 0
		hpTrack.Parent = card

		local trackCorner = Instance.new("UICorner")
		trackCorner.CornerRadius = UDim.new(0, 4)
		trackCorner.Parent = hpTrack

		hpFill = Instance.new("Frame")
		hpFill.Name = "HealthFill"
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.BackgroundColor3 = Color3.fromRGB(75, 235, 75)
		hpFill.BorderSizePixel = 0
		hpFill.Parent = hpTrack

		local fillCorner = Instance.new("UICorner")
		fillCorner.CornerRadius = UDim.new(0, 4)
		fillCorner.Parent = hpFill

		hpLabel = Instance.new("TextLabel")
		hpLabel.Name = "HealthLabel"
		hpLabel.Position = UDim2.fromOffset(170, 30)
		hpLabel.Size = UDim2.fromOffset(44, 16)
		hpLabel.BackgroundTransparency = 1
		hpLabel.Font = Enum.Font.GothamMedium
		hpLabel.TextSize = 11
		hpLabel.TextColor3 = Color3.fromRGB(235, 235, 240)
		hpLabel.TextXAlignment = Enum.TextXAlignment.Right
		hpLabel.Text = "100 HP"
		hpLabel.Parent = card
	end

	local function hideCard()
		currentTarget = nil
		clearHealthConnections()
		if card then
			card.Visible = false
		end
	end

	local function applyThumbnail(player)
		if not thumbnail then
			return
		end

		local userId = player.UserId
		local cached = thumbnailCache[userId]
		if cached then
			thumbnail.Image = cached
			return
		end

		thumbnail.Image = ""
		task.spawn(function()
			local ok, content, isReady = pcall(
				services.Players.GetUserThumbnailAsync,
				services.Players,
				userId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
			if ok and isReady and type(content) == "string" and content ~= "" then
				thumbnailCache[userId] = content
				if currentTarget == player and thumbnail and thumbnail.Parent then
					thumbnail.Image = content
				end
			end
		end)
	end

	local function resolveHitPlayer(shot)
		if type(shot) ~= "table" or not shot.origin or type(shot.pellets) ~= "table" then
			return nil
		end

		local gunFeel = services.getGunFeel()
		if not gunFeel or type(gunFeel.cast) ~= "function" then
			return nil
		end

		local range = shot.range or 300
		local startOffset = shot.start or 0

		for _, dir in ipairs(shot.pellets) do
			local rayStart = shot.origin + dir * startOffset
			local hit = gunFeel.cast(rayStart, dir * range, shot.params)
			if hit and hit.Instance then
				for _, player in ipairs(services.getPlayers()) do
					if player ~= localPlayer then
						local character = services.getCharacter(player)
						if character and hit.Instance:IsDescendantOf(character) then
							return player
						end
					end
				end
			end
		end

		return nil
	end

	---Display the Target HUD card for the given player and auto-hide after HIDE_DELAY.
	function TargetHud.showTarget(player)
		if not enabled or not player or player == localPlayer or not player.Parent then
			return
		end

		ensureGui()
		updateCardPosition()

		currentTarget = player
		nameLabel.Text = player.DisplayName
		applyThumbnail(player)

		clearHealthConnections()
		local character = services.getCharacter(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		updateHealth(humanoid)

		if humanoid then
			table.insert(healthConnections, humanoid.HealthChanged:Connect(function()
				if currentTarget == player then
					updateHealth(humanoid)
				end
			end))
			table.insert(healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				if currentTarget == player then
					updateHealth(humanoid)
				end
			end))
		end

		card.Visible = true
		hideToken += 1
		local token = hideToken

		task.delay(HIDE_DELAY, function()
			if hideToken == token then
				hideCard()
			end
		end)
	end

	---Enable Target HUD and listen for shot targets.
	function TargetHud.enable()
		if enabled then
			return
		end
		enabled = true
		ensureGui()

		if type(services.setShotTargetListener) == "function" then
			services.setShotTargetListener(TargetHud.showTarget)
		end

		services.setComputeShotHook("targethud", {
			priority = 25,
			after = function(shot, args)
				if not enabled then
					return
				end

				local target = args and args._aimbotTarget
				if target and target.player then
					TargetHud.showTarget(target.player)
					return
				end

				local hitPlayer = resolveHitPlayer(shot)
				if hitPlayer then
					TargetHud.showTarget(hitPlayer)
				end
			end,
		})

		if not playerRemovingConn then
			playerRemovingConn = services.Players.PlayerRemoving:Connect(function(player)
				if currentTarget == player then
					hideToken += 1
					hideCard()
				end
			end)
		end
	end

	---Disable Target HUD and clean up listeners and UI.
	function TargetHud.disable()
		enabled = false
		hideToken += 1
		hideCard()

		if type(services.setShotTargetListener) == "function" then
			services.setShotTargetListener(nil)
		end
		services.setComputeShotHook("targethud", nil)

		if playerRemovingConn then
			playerRemovingConn:Disconnect()
			playerRemovingConn = nil
		end

		if screenGui then
			screenGui:Destroy()
			screenGui = nil
		end
		card = nil
		thumbnail = nil
		nameLabel = nil
		hpFill = nil
		hpLabel = nil
		quickSlotsPanel = nil
	end

	---Toggle Target HUD state.
	function TargetHud.setEnabled(state)
		if state == true then
			TargetHud.enable()
		else
			TargetHud.disable()
		end
	end

	---Return whether Target HUD is currently enabled.
	function TargetHud.isEnabled()
		return enabled
	end

	---Destroy all Target HUD resources.
	function TargetHud.destroy()
		TargetHud.disable()
	end

	return TargetHud
end
