return function(services)
	-- Constants.
	local GUI_NAME = "RobRush_TargetHUD"
	local HIDE_DELAY = 3.5
	local CARD_WIDTH = 284
	local CARD_HEIGHT = 74
	local BOTTOM_OFFSET = 108
	local ROLE_COLORS = {
		Police = Color3.fromRGB(80, 165, 255),
		Criminal = Color3.fromRGB(255, 85, 85),
	}
	local DEFAULT_ACCENT = Color3.fromRGB(180, 185, 200)

	-- State.
	local TargetHud = {}
	local enabled = false
	local screenGui = nil
	local card = nil
	local cardStroke = nil
	local thumbnail = nil
	local thumbStroke = nil
	local nameLabel = nil
	local metaLabel = nil
	local hpFill = nil
	local hpLabel = nil
	local hpTween = nil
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

	local function getRoleAccent(player)
		local role = services.getPlayerRole and services.getPlayerRole(player) or nil
		return role, (role and ROLE_COLORS[role]) or DEFAULT_ACCENT
	end

	local function formatMetaText(player, role)
		local localRoot = services.getRootPart and services.getRootPart(localPlayer) or nil
		local targetRoot = services.getRootPart and services.getRootPart(player) or nil
		local distText = nil
		if localRoot and targetRoot then
			local dist = math.floor((targetRoot.Position - localRoot.Position).Magnitude + 0.5)
			distText = tostring(dist) .. "m"
		end

		if role and distText then
			return role .. " • " .. distText
		elseif role then
			return role
		elseif distText then
			return distText
		end
		return ""
	end

	local function updateHealth(player, humanoid)
		if not hpFill or not hpLabel then
			return
		end

		if hpTween then
			pcall(hpTween.Cancel, hpTween)
			hpTween = nil
		end

		if not humanoid then
			hpFill.Size = UDim2.fromScale(0, 1)
			hpFill.BackgroundColor3 = getHealthColor(0)
			hpLabel.Text = "0 HP"
			hpLabel.TextColor3 = Color3.fromRGB(220, 220, 230)
			return
		end

		local maxHealth = math.max(humanoid.MaxHealth, 1)
		local health = math.clamp(humanoid.Health, 0, maxHealth)
		local ratio = math.clamp(health / maxHealth, 0, 1)
		local targetSize = UDim2.fromScale(ratio, 1)
		local targetColor = getHealthColor(ratio)

		if services.TweenService then
			hpTween = services.TweenService:Create(
				hpFill,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = targetSize }
			)
			hpTween:Play()
		else
			hpFill.Size = targetSize
		end
		hpFill.BackgroundColor3 = targetColor

		local isDowned = player and services.isPlayerDowned and services.isPlayerDowned(player) or false
		if isDowned then
			hpLabel.Text = "KNOCKED"
			hpLabel.TextColor3 = Color3.fromRGB(255, 195, 70)
		else
			hpLabel.Text = string.format("%d / %d HP", math.floor(health + 0.5), math.floor(maxHealth + 0.5))
			hpLabel.TextColor3 = Color3.fromRGB(225, 228, 238)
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
		card.Position = UDim2.new(0.5, 0, 1, -BOTTOM_OFFSET)
		card.BackgroundColor3 = Color3.fromRGB(14, 15, 22)
		card.BackgroundTransparency = 0.12
		card.BorderSizePixel = 0
		card.Visible = false
		card.Parent = screenGui

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 14)
		cardCorner.Parent = card

		local cardGradient = Instance.new("UIGradient")
		cardGradient.Rotation = 90
		cardGradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(24, 26, 36)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 13, 19)),
		})
		cardGradient.Parent = card

		cardStroke = Instance.new("UIStroke")
		cardStroke.Color = DEFAULT_ACCENT
		cardStroke.Transparency = 0.55
		cardStroke.Thickness = 1.2
		cardStroke.Parent = card

		thumbnail = Instance.new("ImageLabel")
		thumbnail.Name = "Thumbnail"
		thumbnail.Size = UDim2.fromOffset(54, 54)
		thumbnail.Position = UDim2.fromOffset(10, 10)
		thumbnail.BackgroundColor3 = Color3.fromRGB(26, 28, 38)
		thumbnail.BackgroundTransparency = 0.15
		thumbnail.BorderSizePixel = 0
		thumbnail.ScaleType = Enum.ScaleType.Crop
		thumbnail.Image = ""
		thumbnail.Parent = card

		local thumbCorner = Instance.new("UICorner")
		thumbCorner.CornerRadius = UDim.new(0, 12)
		thumbCorner.Parent = thumbnail

		thumbStroke = Instance.new("UIStroke")
		thumbStroke.Color = DEFAULT_ACCENT
		thumbStroke.Transparency = 0.35
		thumbStroke.Thickness = 1.5
		thumbStroke.Parent = thumbnail

		nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "NameLabel"
		nameLabel.Position = UDim2.fromOffset(74, 11)
		nameLabel.Size = UDim2.new(1, -172, 0, 20)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 16
		nameLabel.TextColor3 = Color3.fromRGB(248, 248, 252)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Text = ""
		nameLabel.Parent = card

		metaLabel = Instance.new("TextLabel")
		metaLabel.Name = "MetaLabel"
		metaLabel.Position = UDim2.new(1, -96, 0, 12)
		metaLabel.Size = UDim2.fromOffset(84, 18)
		metaLabel.BackgroundTransparency = 1
		metaLabel.Font = Enum.Font.GothamMedium
		metaLabel.TextSize = 12
		metaLabel.TextColor3 = DEFAULT_ACCENT
		metaLabel.TextXAlignment = Enum.TextXAlignment.Right
		metaLabel.TextTruncate = Enum.TextTruncate.AtEnd
		metaLabel.Text = ""
		metaLabel.Parent = card

		hpLabel = Instance.new("TextLabel")
		hpLabel.Name = "HealthLabel"
		hpLabel.Position = UDim2.fromOffset(74, 34)
		hpLabel.Size = UDim2.new(1, -86, 0, 16)
		hpLabel.BackgroundTransparency = 1
		hpLabel.Font = Enum.Font.GothamBold
		hpLabel.TextSize = 13
		hpLabel.TextColor3 = Color3.fromRGB(225, 228, 238)
		hpLabel.TextXAlignment = Enum.TextXAlignment.Left
		hpLabel.Text = "100 / 100 HP"
		hpLabel.Parent = card

		local hpTrack = Instance.new("Frame")
		hpTrack.Name = "HealthTrack"
		hpTrack.Position = UDim2.fromOffset(74, 53)
		hpTrack.Size = UDim2.new(1, -86, 0, 10)
		hpTrack.BackgroundColor3 = Color3.fromRGB(30, 32, 42)
		hpTrack.BorderSizePixel = 0
		hpTrack.Parent = card

		local trackCorner = Instance.new("UICorner")
		trackCorner.CornerRadius = UDim.new(0, 5)
		trackCorner.Parent = hpTrack

		hpFill = Instance.new("Frame")
		hpFill.Name = "HealthFill"
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.BackgroundColor3 = Color3.fromRGB(75, 235, 75)
		hpFill.BorderSizePixel = 0
		hpFill.Parent = hpTrack

		local fillCorner = Instance.new("UICorner")
		fillCorner.CornerRadius = UDim.new(0, 5)
		fillCorner.Parent = hpFill
	end

	local function hideCard()
		currentTarget = nil
		clearHealthConnections()
		if hpTween then
			pcall(hpTween.Cancel, hpTween)
			hpTween = nil
		end
		if services.Threads then
			services.Threads.stop("targethud_hide")
			services.Threads.stop("targethud_thumb")
		end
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
		local fetchFn = function()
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
		end

		if services.Threads then
			services.Threads.spawn("targethud_thumb", fetchFn)
		else
			task.spawn(fetchFn)
		end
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

		currentTarget = player
		local role, accent = getRoleAccent(player)
		if cardStroke then
			cardStroke.Color = accent
		end
		if thumbStroke then
			thumbStroke.Color = accent
		end

		nameLabel.Text = player.DisplayName
		metaLabel.Text = formatMetaText(player, role)
		metaLabel.TextColor3 = accent
		applyThumbnail(player)

		clearHealthConnections()
		local character = services.getCharacter(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
		updateHealth(player, humanoid)

		if humanoid then
			table.insert(healthConnections, humanoid.HealthChanged:Connect(function()
				if currentTarget == player then
					updateHealth(player, humanoid)
				end
			end))
			table.insert(healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
				if currentTarget == player then
					updateHealth(player, humanoid)
				end
			end))
		end

		card.Visible = true
		hideToken += 1
		local token = hideToken

		if services.Threads then
			services.Threads.delay("targethud_hide", HIDE_DELAY, function()
				if hideToken == token then
					hideCard()
				end
			end)
		else
			task.delay(HIDE_DELAY, function()
				if hideToken == token then
					hideCard()
				end
			end)
		end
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
		cardStroke = nil
		thumbnail = nil
		thumbStroke = nil
		nameLabel = nil
		metaLabel = nil
		hpFill = nil
		hpLabel = nil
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
