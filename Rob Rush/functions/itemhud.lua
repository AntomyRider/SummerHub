return function(services)
	-- Constants.
	local GUI_NAME = "RobRush_ItemHUD"
	local DISPLAY_DURATION = 3.5
	local FADE_DURATION = 0.25
	local PANEL_WIDTH = 112
	local ROW_HEIGHT = 34
	local ROW_PADDING = 4
	local CONTAINER_PAD = 6
	local MAX_PANEL_HEIGHT = 320

	-- State.
	local ItemHud = {}
	local enabled = false
	local screenGui = nil
	local panel = nil
	local listFrame = nil
	local connections = {}
	local previousCounts = {}
	local activeEntries = {}
	local entryOrder = 0

	local localPlayer = services.getPlayer()

	local function ensureGui()
		if screenGui and screenGui.Parent and panel and panel.Parent and listFrame and listFrame.Parent then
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

		panel = Instance.new("Frame")
		panel.Name = "ItemsPanel"
		panel.AnchorPoint = Vector2.new(1, 0.5)
		panel.Position = UDim2.new(1, -14, 0.5, 0)
		panel.Size = UDim2.fromOffset(PANEL_WIDTH, 46)
		panel.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
		panel.BackgroundTransparency = 0.2
		panel.BorderSizePixel = 0
		panel.Visible = false
		panel.Parent = screenGui

		local panelCorner = Instance.new("UICorner")
		panelCorner.CornerRadius = UDim.new(0, 10)
		panelCorner.Parent = panel

		local panelStroke = Instance.new("UIStroke")
		panelStroke.Color = Color3.fromRGB(255, 255, 255)
		panelStroke.Transparency = 0.85
		panelStroke.Thickness = 1
		panelStroke.Parent = panel

		listFrame = Instance.new("ScrollingFrame")
		listFrame.Name = "ItemsList"
		listFrame.Size = UDim2.fromScale(1, 1)
		listFrame.BackgroundTransparency = 1
		listFrame.BorderSizePixel = 0
		listFrame.ScrollBarThickness = 2
		listFrame.ScrollingDirection = Enum.ScrollingDirection.Y
		listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
		listFrame.CanvasSize = UDim2.new()
		listFrame.Parent = panel

		local padding = Instance.new("UIPadding")
		padding.PaddingTop = UDim.new(0, CONTAINER_PAD)
		padding.PaddingBottom = UDim.new(0, CONTAINER_PAD)
		padding.PaddingLeft = UDim.new(0, CONTAINER_PAD)
		padding.PaddingRight = UDim.new(0, CONTAINER_PAD)
		padding.Parent = listFrame

		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, ROW_PADDING)
		layout.Parent = listFrame
	end

	local function updatePanelSize()
		if not panel then
			return
		end

		local count = 0
		for _ in pairs(activeEntries) do
			count += 1
		end

		if count == 0 then
			panel.Visible = false
			return
		end

		local contentHeight = count * ROW_HEIGHT + math.max(0, count - 1) * ROW_PADDING + CONTAINER_PAD * 2
		panel.Size = UDim2.fromOffset(PANEL_WIDTH, math.min(MAX_PANEL_HEIGHT, contentHeight))
		panel.Visible = true
	end

	local function readBagCounts(loot, rawOverride, slotsOverride)
		local countsMap = {}
		if not loot or type(loot.decode) ~= "function" then
			return countsMap
		end

		local rawInv = rawOverride or (localPlayer and localPlayer:GetAttribute("RRInv")) or ""
		local totalSlots = slotsOverride or (localPlayer and localPlayer:GetAttribute("RRSlots")) or loot.SLOTS or 30
		if type(rawInv) ~= "string" or rawInv == "" then
			return countsMap
		end

		local cells, _, counts = loot.decode(rawInv)
		for slot = 1, totalSlots do
			local itemId = cells and cells[slot] or nil
			if type(itemId) == "string" and itemId ~= "" then
				local cnt = (counts and counts[slot]) or 1
				countsMap[itemId] = (countsMap[itemId] or 0) + cnt
			end
		end

		return countsMap
	end

	local function createEntryRow(loot, itemId, initialCount)
		local item = loot and loot.ITEMS and loot.ITEMS[itemId] or nil
		entryOrder += 1

		local row = Instance.new("Frame")
		row.Name = itemId
		row.LayoutOrder = entryOrder
		row.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		row.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
		row.BackgroundTransparency = 0.35
		row.BorderSizePixel = 0
		row.Parent = listFrame

		local rowCorner = Instance.new("UICorner")
		rowCorner.CornerRadius = UDim.new(0, 6)
		rowCorner.Parent = row

		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.Position = UDim2.fromOffset(6, 2)
		icon.Size = UDim2.fromOffset(44, 30)
		icon.BackgroundTransparency = 1
		icon.ScaleType = Enum.ScaleType.Fit
		icon.Image = ""
		icon.Parent = row

		local fallback = nil
		local sheet = item and (item.sheet or (loot and loot.ICONS)) or nil
		if item and type(item.rect) == "table" and type(sheet) == "string" and sheet ~= "" then
			icon.Image = sheet
			icon.ImageRectOffset = Vector2.new(item.rect[1], item.rect[2])
			icon.ImageRectSize = Vector2.new(item.rect[3], item.rect[4])
		else
			fallback = Instance.new("TextLabel")
			fallback.Name = "FallbackName"
			fallback.Size = UDim2.fromScale(1, 1)
			fallback.BackgroundTransparency = 1
			fallback.Font = Enum.Font.GothamMedium
			fallback.TextSize = 9
			fallback.TextColor3 = Color3.fromRGB(220, 220, 230)
			fallback.TextWrapped = true
			fallback.TextTruncate = Enum.TextTruncate.AtEnd
			fallback.Text = (item and item.name) or itemId
			fallback.Parent = icon
		end

		local countLabel = Instance.new("TextLabel")
		countLabel.Name = "CountLabel"
		countLabel.Position = UDim2.fromOffset(54, 0)
		countLabel.Size = UDim2.new(1, -60, 1, 0)
		countLabel.BackgroundTransparency = 1
		countLabel.Font = Enum.Font.GothamBold
		countLabel.TextSize = 13
		countLabel.TextColor3 = Color3.fromRGB(245, 245, 250)
		countLabel.TextXAlignment = Enum.TextXAlignment.Right
		countLabel.Text = "x" .. tostring(initialCount)
		countLabel.Parent = row

		return {
			row = row,
			icon = icon,
			fallback = fallback,
			countLabel = countLabel,
			count = initialCount,
			token = 0,
		}
	end

	local function scheduleEntryFade(itemId, entry, token)
		local fadeName = "itemhud_fade_" .. itemId
		local removeName = "itemhud_remove_" .. itemId

		local function onRemove()
			if activeEntries[itemId] ~= entry or entry.token ~= token then
				return
			end
			activeEntries[itemId] = nil
			if entry.row and entry.row.Parent then
				entry.row:Destroy()
			end
			updatePanelSize()
		end

		local function onFade()
			if not enabled or activeEntries[itemId] ~= entry or entry.token ~= token then
				return
			end

			local tweenService = services.TweenService
			if tweenService and entry.row and entry.row.Parent then
				local tweenInfo = TweenInfo.new(FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				tweenService:Create(entry.row, tweenInfo, { BackgroundTransparency = 1 }):Play()
				tweenService:Create(entry.icon, tweenInfo, { ImageTransparency = 1 }):Play()
				tweenService:Create(entry.countLabel, tweenInfo, { TextTransparency = 1 }):Play()
				if entry.fallback then
					tweenService:Create(entry.fallback, tweenInfo, { TextTransparency = 1 }):Play()
				end
			end

			if services.Threads then
				services.Threads.delay(removeName, FADE_DURATION, onRemove)
			else
				task.delay(FADE_DURATION, onRemove)
			end
		end

		if services.Threads then
			services.Threads.stop(removeName)
			services.Threads.delay(fadeName, DISPLAY_DURATION, onFade)
		else
			task.delay(DISPLAY_DURATION, onFade)
		end
	end

	---Show a newly looted item in the middle-right feed and auto-hide after DISPLAY_DURATION.
	function ItemHud.pushItem(itemId, delta)
		if not enabled or type(itemId) ~= "string" or itemId == "" then
			return
		end

		local amount = tonumber(delta) or 1
		if amount <= 0 then
			return
		end

		ensureGui()
		local loot = services.getLoot()

		local entry = activeEntries[itemId]
		if entry and entry.row and entry.row.Parent then
			entry.count += amount
			entry.countLabel.Text = "x" .. tostring(entry.count)
			entry.row.BackgroundTransparency = 0.35
			entry.icon.ImageTransparency = 0
			entry.countLabel.TextTransparency = 0
			if entry.fallback then
				entry.fallback.TextTransparency = 0
			end
		else
			entry = createEntryRow(loot, itemId, amount)
			activeEntries[itemId] = entry
		end

		entry.token += 1
		updatePanelSize()
		scheduleEntryFade(itemId, entry, entry.token)
	end

	local function onInventoryChanged()
		if not enabled then
			return
		end

		local loot = services.getLoot()
		local currentCounts = readBagCounts(loot)
		for itemId, newCount in pairs(currentCounts) do
			local delta = newCount - (previousCounts[itemId] or 0)
			if delta > 0 then
				ItemHud.pushItem(itemId, delta)
			end
		end
		previousCounts = currentCounts
	end

	---Enable the middle-right Items HUD feed and listen for newly looted items.
	function ItemHud.enable()
		if enabled then
			return
		end
		enabled = true
		ensureGui()

		local loot = services.getLoot()
		previousCounts = readBagCounts(loot)

		if localPlayer then
			table.insert(connections, localPlayer:GetAttributeChangedSignal("RRInv"):Connect(onInventoryChanged))
		end

		local inventoryRemote = services.getInventoryRemote and services.getInventoryRemote() or nil
		if inventoryRemote then
			table.insert(connections, inventoryRemote.OnClientEvent:Connect(function(action, _, cash)
				if enabled and action == "loot" and type(cash) == "number" and cash > 0 then
					ItemHud.pushItem("cash_1", cash)
				end
			end))
		end
	end

	---Disable the Items HUD and clean up UI and connections.
	function ItemHud.disable()
		enabled = false

		if services.Threads then
			for itemId in pairs(activeEntries) do
				services.Threads.stop("itemhud_fade_" .. itemId)
				services.Threads.stop("itemhud_remove_" .. itemId)
			end
		end

		for _, conn in ipairs(connections) do
			conn:Disconnect()
		end
		table.clear(connections)
		table.clear(activeEntries)
		table.clear(previousCounts)

		if screenGui then
			screenGui:Destroy()
			screenGui = nil
		end
		panel = nil
		listFrame = nil
	end

	---Toggle Items HUD state.
	function ItemHud.setEnabled(state)
		if state == true then
			ItemHud.enable()
		else
			ItemHud.disable()
		end
	end

	---Return whether Items HUD is currently enabled.
	function ItemHud.isEnabled()
		return enabled
	end

	---Destroy all Items HUD resources.
	function ItemHud.destroy()
		ItemHud.disable()
	end

	return ItemHud
end
