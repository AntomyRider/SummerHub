return function(services)
	-- Constants.
	local GUI_NAME = "RobRush_TargetHUD"
	local HIDE_DELAY = 3.5
	local CARD_WIDTH = 300
	local CARD_HEIGHT = 78
	local ARMOR_GAP = 14
	local FALLBACK_LEFT_OFFSET = 24
	local FALLBACK_BOTTOM_OFFSET = 135

	-- State.
	local TargetHud = {}
	local enabled = false
	local screenGui = nil
	local card = nil
	local thumbnail = nil
	local nameLabel = nil
	local hpFill = nil
	local hpLabel = nil
	local armorAnchor = nil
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

	local function isGuiVisible(obj)
		local cur = obj
		while cur and cur:IsA("GuiBase2d") do
			if cur:IsA("ScreenGui") then
				return cur.Enabled
			end
			if cur:IsA("GuiObject") and not cur.Visible then
				return false
			end
			cur = cur.Parent
		end
		return true
	end

	local function pickTopmostMatch(roots, keywords, minY, preferWide)
		local best = nil
		local bestY = math.huge
		local bestWide = false

		for _, root in ipairs(roots) do
			for _, desc in ipairs(root:GetDescendants()) do
				if desc:IsA("GuiObject") and desc.AbsoluteSize.X > 0 and desc.AbsoluteSize.Y > 0 and isGuiVisible(desc) then
					local posY = desc.AbsolutePosition.Y
					if not minY or posY >= minY then
						local lowered = string.lower(desc.Name)
						local matched = false
						for _, kw in ipairs(keywords) do
							if string.find(lowered, kw, 1, true) then
								matched = true
								break
							end
						end

						if matched then
							local isWide = desc.AbsoluteSize.X >= 60
							if not preferWide or isWide or not bestWide then
								if (preferWide and isWide and not bestWide) or posY < bestY then
									best = desc
									bestY = posY
									bestWide = isWide
								end
							end
						end
					end
				end
			end
		end

		return best
	end

	local function resolveArmorAnchor()
		if armorAnchor and armorAnchor.Parent and isGuiVisible(armorAnchor) and armorAnchor.AbsoluteSize.Y > 0 then
			return armorAnchor
		end

		local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui") or nil
		if not playerGui then
			return nil
		end

		local rrHud = playerGui:FindFirstChild("RRHud")
		local roots = {}
		if rrHud then
			table.insert(roots, rrHud)
		end
		for _, child in ipairs(playerGui:GetChildren()) do
			if child:IsA("ScreenGui") and child ~= rrHud and child.Name ~= GUI_NAME then
				table.insert(roots, child)
			end
		end

		local armorKeywords = { "armor", "armour", "vest", "shield" }
		local match = pickTopmostMatch(roots, armorKeywords, nil, true)
		if match then
			armorAnchor = match
			return match
		end

		if rrHud then
			local camera = services.Workspace.CurrentCamera
			local viewportY = camera and camera.ViewportSize.Y or 1080
			local hpKeywords = { "hpbar", "health", "vitals", "hp" }
			local hpMatch = pickTopmostMatch({ rrHud }, hpKeywords, viewportY * 0.5, true)
			if hpMatch then
				armorAnchor = hpMatch
				return hpMatch
			end
		end

		return nil
	end

	-- Anchor the card directly above the player's armor bar when visible.
	local function updateCardPosition()
		if not card then
			return
		end

		local anchor = resolveArmorAnchor()
		if anchor and anchor.Visible and anchor.AbsoluteSize.Y > 0 then
			local camera = services.Workspace.CurrentCamera
			local viewport = camera and camera.ViewportSize or Vector2.new(1920, 1080)
			local topY = math.max(CARD_HEIGHT + 10, anchor.AbsolutePosition.Y - ARMOR_GAP)

			if anchor.AbsolutePosition.X < viewport.X * 0.35 then
				card.AnchorPoint = Vector2.new(0, 1)
				card.Position = UDim2.fromOffset(math.floor(anchor.AbsolutePosition.X + 0.5), math.floor(topY + 0.5))
			else
				card.AnchorPoint = Vector2.new(0.5, 1)
				local centerX = math.clamp(
					anchor.AbsolutePosition.X + anchor.AbsoluteSize.X * 0.5,
					CARD_WIDTH * 0.5 + 12,
					viewport.X - CARD_WIDTH * 0.5 - 12
				)
				card.Position = UDim2.fromOffset(math.floor(centerX + 0.5), math.floor(topY + 0.5))
			end
		else
			card.AnchorPoint = Vector2.new(0, 1)
			card.Position = UDim2.new(0, FALLBACK_LEFT_OFFSET, 1, -FALLBACK_BOTTOM_OFFSET)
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
		card.AnchorPoint = Vector2.new(0, 1)
		card.Position = UDim2.new(0, FALLBACK_LEFT_OFFSET, 1, -FALLBACK_BOTTOM_OFFSET)
		card.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
		card.BackgroundTransparency = 0.2
		card.BorderSizePixel = 0
		card.Visible = false
		card.Parent = screenGui

		local cardCorner = Instance.new("UICorner")
		cardCorner.CornerRadius = UDim.new(0, 12)
		cardCorner.Parent = card

		local cardStroke = Instance.new("UIStroke")
		cardStroke.Color = Color3.fromRGB(255, 255, 255)
		cardStroke.Transparency = 0.85
		cardStroke.Thickness = 1
		cardStroke.Parent = card

		thumbnail = Instance.new("ImageLabel")
		thumbnail.Name = "Thumbnail"
		thumbnail.Size = UDim2.fromOffset(62, 62)
		thumbnail.Position = UDim2.fromOffset(8, 8)
		thumbnail.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
		thumbnail.BackgroundTransparency = 0.25
		thumbnail.BorderSizePixel = 0
		thumbnail.ScaleType = Enum.ScaleType.Crop
		thumbnail.Image = ""
		thumbnail.Parent = card

		local thumbCorner = Instance.new("UICorner")
		thumbCorner.CornerRadius = UDim.new(0, 10)
		thumbCorner.Parent = thumbnail

		nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "NameLabel"
		nameLabel.Position = UDim2.fromOffset(80, 10)
		nameLabel.Size = UDim2.new(1, -92, 0, 24)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 17
		nameLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Text = ""
		nameLabel.Parent = card

		local hpTrack = Instance.new("Frame")
		hpTrack.Name = "HealthTrack"
		hpTrack.Position = UDim2.fromOffset(80, 46)
		hpTrack.Size = UDim2.fromOffset(146, 12)
		hpTrack.BackgroundColor3 = Color3.fromRGB(35, 35, 44)
		hpTrack.BorderSizePixel = 0
		hpTrack.Parent = card

		local trackCorner = Instance.new("UICorner")
		trackCorner.CornerRadius = UDim.new(0, 6)
		trackCorner.Parent = hpTrack

		hpFill = Instance.new("Frame")
		hpFill.Name = "HealthFill"
		hpFill.Size = UDim2.fromScale(1, 1)
		hpFill.BackgroundColor3 = Color3.fromRGB(75, 235, 75)
		hpFill.BorderSizePixel = 0
		hpFill.Parent = hpTrack

		local fillCorner = Instance.new("UICorner")
		fillCorner.CornerRadius = UDim.new(0, 6)
		fillCorner.Parent = hpFill

		hpLabel = Instance.new("TextLabel")
		hpLabel.Name = "HealthLabel"
		hpLabel.Position = UDim2.fromOffset(232, 41)
		hpLabel.Size = UDim2.fromOffset(58, 22)
		hpLabel.BackgroundTransparency = 1
		hpLabel.Font = Enum.Font.GothamBold
		hpLabel.TextSize = 14
		hpLabel.TextColor3 = Color3.fromRGB(235, 235, 240)
		hpLabel.TextXAlignment = Enum.TextXAlignment.Right
		hpLabel.Text = "100 HP"
		hpLabel.Parent = card
	end

	local function hideCard()
		currentTarget = nil
		clearHealthConnections()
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
		thumbnail = nil
		nameLabel = nil
		hpFill = nil
		hpLabel = nil
		armorAnchor = nil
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
