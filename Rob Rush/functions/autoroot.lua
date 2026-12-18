return function(services)
	-- Constants.
	local SCAN_INTERVAL = 0.15
	local PROMPT_COOLDOWN = 0.6
	local DROP_SWAP_DELAY = 0.14
	local HOLD_TIMEOUT_PADDING = 1.2
	local ALLOWED_ACTIONS = {
		Take = true,
		Steal = true,
		["Take Cash"] = true,
		Break = true,
		Open = true,
		Search = true,
	}
	local VALUABLE_KINDS = {
		badge = true,
		carkey = true,
		helikey = true,
		carpart = true,
		key = true,
		fill = true,
	}
	local GUN_AMMO_KINDS = {
		weapon = true,
		ammo = true,
		grenade = true,
	}
	local MED_ARMOR_KINDS = {
		medicine = true,
		vest = true,
		plate = true,
		backpack = true,
		belt = true,
	}

	-- State.
	local AutoRoot = {}
	local enabled = false
	local range = 8
	local filterMode = "All"
	local minValue = 0
	local autoReplace = true
	local autoHold = false
	local inventoryConn = nil
	local promptShownConn = nil
	local promptHiddenConn = nil
	local promptTriggeredConn = nil
	local descAddedConn = nil
	local descRemovingConn = nil
	local promptCooldowns = {}
	local trackedPrompts = {}
	local shownPrompts = {}
	local activeHoldPrompt = nil
	local activeHoldStartedAt = 0
	local containerBusy = false
	local inventoryGuiCache = nil
	local suppressedConnections = {}

	local localPlayer = services.getPlayer()

	local function isPlayerFiring()
		local uis = services.UserInputService
		if not uis then
			return false
		end
		local ok, pressed = pcall(uis.IsMouseButtonPressed, uis, Enum.UserInputType.MouseButton1)
		return ok and pressed == true
	end

	local function isLootPrompt(inst)
		return inst
			and inst:IsA("ProximityPrompt")
			and (inst.Name == "RRLootPrompt" or inst.Name == "RRAccessTake")
	end

	local function getItemWorth(loot, itemId, count)
		if itemId == "cash_1" then
			return tonumber(count) or (loot and loot.worth and loot.worth(itemId, count)) or 0
		end
		if not loot or type(loot.worth) ~= "function" then
			return 0
		end
		return loot.worth(itemId, count) or 0
	end

	local function matchesFilter(loot, itemId)
		if filterMode == "All" then
			return true
		end
		if itemId == "cash_1" then
			return filterMode == "Valuables"
		end

		local item = loot and loot.ITEMS and loot.ITEMS[itemId] or nil
		local kind = item and item.kind or nil
		if filterMode == "Valuables" then
			return kind == nil or VALUABLE_KINDS[kind] == true
		elseif filterMode == "Guns & Ammo" then
			return kind ~= nil and GUN_AMMO_KINDS[kind] == true
		elseif filterMode == "Meds & Armor" then
			return kind ~= nil and MED_ARMOR_KINDS[kind] == true
		end

		return true
	end

	-- Decode the local player's RRInv to find empty slots and the cheapest droppable item.
	local function inspectBag(loot)
		local totalSlots = (localPlayer and localPlayer:GetAttribute("RRSlots")) or (loot and loot.SLOTS) or 30
		local rawInv = localPlayer and localPlayer:GetAttribute("RRInv") or ""
		local cells, _, counts = {}, 0, {}
		if loot and type(loot.decode) == "function" and type(rawInv) == "string" and rawInv ~= "" then
			cells, _, counts = loot.decode(rawInv)
		end

		local emptyCount = 0
		local lowestSlot = nil
		local lowestWorth = math.huge

		for slot = 1, totalSlots do
			local itemId = cells and cells[slot] or nil
			if not itemId then
				emptyCount += 1
			elseif itemId ~= "cash_1" then
				local cnt = counts and counts[slot] or 1
				local worth = getItemWorth(loot, itemId, cnt)
				if worth < lowestWorth then
					lowestWorth = worth
					lowestSlot = slot
				end
			end
		end

		return emptyCount, lowestSlot, lowestWorth, cells, counts, totalSlots
	end

	local function canStackIntoBag(loot, itemId, _, cells, counts, totalSlots)
		local item = loot and loot.ITEMS and loot.ITEMS[itemId] or nil
		local maxStack = item and item.stack or nil
		if type(maxStack) ~= "number" or maxStack <= 1 then
			return false
		end

		for slot = 1, totalSlots do
			if cells and cells[slot] == itemId then
				local existingCount = counts and counts[slot] or 1
				if existingCount < maxStack then
					return true
				end
			end
		end

		return false
	end

	-- Ensure bag space exists; if full and autoReplace is on, drop the cheapest item when worth is strictly higher.
	local function prepareSpaceForItem(loot, inventoryRemote, itemId, count)
		if not matchesFilter(loot, itemId) then
			return false
		end

		local worth = getItemWorth(loot, itemId, count)
		if worth < minValue then
			return false
		end

		local emptyCount, lowestSlot, lowestWorth, cells, counts, totalSlots = inspectBag(loot)
		if emptyCount > 0 or itemId == "cash_1" or canStackIntoBag(loot, itemId, count, cells, counts, totalSlots) then
			return true
		end

		if autoReplace and lowestSlot and worth > lowestWorth and inventoryRemote then
			inventoryRemote:FireServer("drop", lowestSlot)
			task.wait(DROP_SWAP_DELAY)
			return true
		end

		return false
	end

	local function resolvePromptPosition(prompt)
		local parent = prompt.Parent
		if not parent then
			return nil
		end
		if parent:IsA("Attachment") then
			return parent.WorldPosition
		elseif parent:IsA("BasePart") then
			return parent.Position
		elseif parent:IsA("Model") then
			return parent:GetPivot().Position
		end
		local part = prompt:FindFirstAncestorWhichIsA("BasePart")
		return part and part.Position or nil
	end

	local function resolvePromptItemAttrs(prompt)
		local cur = prompt.Parent
		for _ = 1, 3 do
			if not cur or cur == services.Workspace then
				break
			end
			local itemId = cur:GetAttribute("Item")
			if type(itemId) == "string" and itemId ~= "" then
				local count = tonumber(cur:GetAttribute("Count")) or 1
				return itemId, count
			end
			cur = cur.Parent
		end
		return nil, nil
	end

	-- Do not auto-loot the local player's own car trunk or home storage.
	local function isProtectedContainer(node, info)
		if not localPlayer then
			return false
		end

		local userIdStr = tostring(localPlayer.UserId)
		local playerName = localPlayer.Name

		if type(info) == "table" then
			if info.state == "storage_box" then
				return true
			end
			if info.owner ~= nil then
				local ownerStr = tostring(info.owner)
				if ownerStr == playerName or ownerStr == userIdStr then
					return true
				end
			end
		end

		local cur = node
		while cur and cur ~= services.Workspace do
			local ownerId = cur:GetAttribute("RROwnerId")
			local owner = cur:GetAttribute("RROwner")
			if (ownerId ~= nil and (tostring(ownerId) == userIdStr or tostring(ownerId) == playerName))
				or (owner ~= nil and (tostring(owner) == userIdStr or tostring(owner) == playerName)) then
				return true
			end
			if cur.Name == "LS_Homes" then
				return true
			end
			cur = cur.Parent
		end

		return false
	end

	local function stopActiveHold(completed)
		local prompt = activeHoldPrompt
		activeHoldPrompt = nil
		activeHoldStartedAt = 0

		if not prompt then
			return
		end

		pcall(function()
			prompt:InputHoldEnd()
		end)

		promptCooldowns[prompt] = os.clock() + (completed and PROMPT_COOLDOWN or 0.4)
	end

	local function startHoldPrompt(prompt)
		activeHoldPrompt = prompt
		activeHoldStartedAt = os.clock()

		pcall(function()
			prompt:InputHoldBegin()
		end)
	end

	local function getEffectiveRange(prompt)
		local maxDist = prompt and prompt.MaxActivationDistance or 0
		if maxDist > 0 then
			return math.min(range, maxDist)
		end
		return range
	end

	local function seedLootPrompts()
		local roots = {}
		local lootyMap = services.Workspace:FindFirstChild("LootyMap")
		if lootyMap then
			local interact = lootyMap:FindFirstChild("RRInteract")
			if interact then
				table.insert(roots, interact)
			end
			local markers = lootyMap:FindFirstChild("RRMarkers")
			if markers then
				table.insert(roots, markers)
			end
		end

		local deathBags = services.Workspace:FindFirstChild("RRDeathBags")
		if deathBags then
			table.insert(roots, deathBags)
		end

		for _, child in ipairs(services.Workspace:GetChildren()) do
			if child.Name == "RRPlacedItem" or child.Name == "RRDroppedItem" then
				table.insert(roots, child)
			end
		end

		for _, root in ipairs(roots) do
			if not enabled then
				return
			end
			for _, desc in ipairs(root:GetDescendants()) do
				if isLootPrompt(desc) then
					trackedPrompts[desc] = true
				end
			end
		end
	end

	local function findInventoryGui()
		if inventoryGuiCache and inventoryGuiCache.Parent then
			return inventoryGuiCache
		end

		local playerGui = localPlayer and localPlayer:FindFirstChild("PlayerGui") or nil
		if not playerGui then
			return nil
		end

		for _, child in ipairs(playerGui:GetChildren()) do
			if child:IsA("ScreenGui") and (child:FindFirstChild("InventoryItems", true) or child:FindFirstChild("InventoryCellsBg", true)) then
				inventoryGuiCache = child
				return child
			end
		end

		return nil
	end

	-- Close InventoryClient's container window cleanly without blocking shooting or bag opening.
	local function closeContainerUi(inventoryRemote, node)
		if not inventoryRemote then
			return
		end

		if type(firesignal) == "function" then
			pcall(firesignal, inventoryRemote.OnClientEvent, "container", node, nil, nil)
			return
		end

		if type(getconnections) == "function" then
			local ok, conns = pcall(getconnections, inventoryRemote.OnClientEvent)
			if ok and type(conns) == "table" then
				for _, conn in ipairs(conns) do
					local fn = conn.Function
					if type(fn) == "function" then
						pcall(fn, "container", node, nil, nil)
					end
				end
			end
		end
	end

	local function handleContainerEvent(action, node, info, encodedCells)
		if not enabled or action ~= "container" or typeof(node) ~= "Instance" or type(encodedCells) ~= "string" then
			return
		end
		if containerBusy or isProtectedContainer(node, info) then
			return
		end

		local loot = services.getLoot()
		local inventoryRemote = services.getInventoryRemote()
		if not loot or not inventoryRemote or type(loot.decode) ~= "function" then
			return
		end

		local usingSuppress = #suppressedConnections > 0
		local invGui = not usingSuppress and findInventoryGui() or nil
		if invGui then
			invGui.Enabled = false
		end

		local cells, _, counts = loot.decode(encodedCells)
		local candidates = {}

		for slot, itemId in pairs(cells) do
			if type(itemId) == "string" and itemId ~= "" and matchesFilter(loot, itemId) then
				local cnt = counts and counts[slot] or 1
				local worth = getItemWorth(loot, itemId, cnt)
				if worth >= minValue then
					table.insert(candidates, {
						slot = slot,
						id = itemId,
						count = cnt,
						worth = worth,
					})
				end
			end
		end

		if #candidates == 0 then
			if not usingSuppress then
				task.defer(function()
					closeContainerUi(inventoryRemote, node)
					if invGui and invGui.Parent then
						invGui.Enabled = true
					end
				end)
			end
			return
		end

		table.sort(candidates, function(a, b)
			return a.worth > b.worth
		end)

		containerBusy = true
		local runFn = function()
			local ok, err = pcall(function()
				for _, entry in ipairs(candidates) do
					if not enabled then
						break
					end
					while enabled and isPlayerFiring() do
						task.wait(0.05)
					end
					if not enabled then
						break
					end
					if prepareSpaceForItem(loot, inventoryRemote, entry.id, entry.count) then
						inventoryRemote:FireServer("take", node, entry.slot)
						task.wait(0.12)
					else
						break
					end
				end
			end)

			if not usingSuppress then
				closeContainerUi(inventoryRemote, node)
				task.wait(0.05)
				if invGui and invGui.Parent then
					invGui.Enabled = true
				end
			end

			containerBusy = false
			if not ok then
				warn("[AutoRoot] Container loot error:", err)
			end
		end
		if services.Threads then
			services.Threads.spawn("autoroot_container", runFn)
		else
			task.spawn(runFn)
		end
	end

	local function restoreInventoryConnections()
		for _, entry in ipairs(suppressedConnections) do
			if entry.conn and type(entry.conn.Enable) == "function" then
				pcall(entry.conn.Enable, entry.conn)
			end
		end
		table.clear(suppressedConnections)
	end

	-- Intercept InventoryClient's OnClientEvent so non-protected containers never open their UI.
	local function suppressInventoryConnections(inventoryRemote)
		restoreInventoryConnections()
		if not inventoryRemote or type(getconnections) ~= "function" then
			return false
		end

		local ok, conns = pcall(getconnections, inventoryRemote.OnClientEvent)
		if not ok or type(conns) ~= "table" then
			return false
		end

		for _, conn in ipairs(conns) do
			local fn = conn.Function
			if conn.Enabled and type(fn) == "function" and type(conn.Disable) == "function" then
				local src = debug.info(fn, "s")
				if type(src) == "string" and string.find(src, "InventoryClient", 1, true) then
					local okDisable = pcall(conn.Disable, conn)
					if okDisable then
						table.insert(suppressedConnections, {
							conn = conn,
							fn = fn,
						})
					end
				end
			end
		end

		return #suppressedConnections > 0
	end

	local function forwardToSuppressed(...)
		for _, entry in ipairs(suppressedConnections) do
			if type(entry.fn) == "function" then
				pcall(entry.fn, ...)
			end
		end
	end

	local function onInventoryClientEvent(...)
		local action, node, info, encodedCells = ...
		if enabled and action == "container" and typeof(node) == "Instance" and type(encodedCells) == "string" then
			if not isProtectedContainer(node, info) then
				handleContainerEvent(action, node, info, encodedCells)
				return
			end
		end

		forwardToSuppressed(...)
	end

	local function stepAutoRoot()
		if not enabled then
			return
		end

		if isPlayerFiring() then
			if activeHoldPrompt then
				stopActiveHold(false)
			end
			return
		end

		local now = os.clock()
		local localHum = services.getHumanoid()
		local hrp = services.getRootPart()
		if not localHum or localHum.Health <= 0 or not hrp then
			if activeHoldPrompt then
				stopActiveHold(false)
			end
			return
		end

		local origin = hrp.Position

		-- Keep holding the active HoldDuration > 0 prompt until it triggers, goes out of range, or times out.
		if activeHoldPrompt then
			local holdPos = activeHoldPrompt.Parent and resolvePromptPosition(activeHoldPrompt) or nil
			local maxHold = (activeHoldPrompt.HoldDuration or 0) + HOLD_TIMEOUT_PADDING
			local holdRange = getEffectiveRange(activeHoldPrompt)
			if not activeHoldPrompt.Parent
				or not activeHoldPrompt.Enabled
				or not holdPos
				or (holdPos - origin).Magnitude > (holdRange + 0.5)
				or (now - activeHoldStartedAt) > maxHold then
				stopActiveHold(false)
			end
			return
		end

		local loot = services.getLoot()
		local inventoryRemote = services.getInventoryRemote()
		if not loot then
			return
		end

		local emptyCount = inspectBag(loot)
		local candidates = {}

		for prompt in pairs(trackedPrompts) do
			if not prompt.Parent then
				trackedPrompts[prompt] = nil
				shownPrompts[prompt] = nil
				promptCooldowns[prompt] = nil
			elseif prompt.Enabled and ALLOWED_ACTIONS[prompt.ActionText] and (autoHold or (prompt.HoldDuration or 0) <= 0) then
				local untilTime = promptCooldowns[prompt]
				if not untilTime or now >= untilTime then
					local pos = resolvePromptPosition(prompt)
					if pos then
						local dist = (pos - origin).Magnitude
						if dist <= getEffectiveRange(prompt) then
							local itemId, count = resolvePromptItemAttrs(prompt)
							local worth = itemId and getItemWorth(loot, itemId, count) or 0
							local actionText = prompt.ActionText
							local priority = (itemId and (1000000 + worth))
								or (actionText == "Take Cash" and 900000)
								or (actionText == "Steal" and 500000)
								or (actionText == "Open" and 400000)
								or (actionText == "Break" and 300000)
								or 100000

							table.insert(candidates, {
								prompt = prompt,
								action = actionText,
								itemId = itemId,
								count = count,
								dist = dist,
								priority = priority,
							})
						end
					end
				end
			end
		end

		if #candidates == 0 then
			return
		end

		table.sort(candidates, function(a, b)
			if a.priority ~= b.priority then
				return a.priority > b.priority
			end
			return a.dist < b.dist
		end)

		for _, entry in ipairs(candidates) do
			local canFire = false
			if entry.action == "Take Cash" then
				canFire = true
			elseif entry.itemId then
				canFire = prepareSpaceForItem(loot, inventoryRemote, entry.itemId, entry.count)
			elseif entry.action == "Open" or entry.action == "Search" then
				canFire = emptyCount > 0 or autoReplace
			else
				canFire = emptyCount > 0
			end

			if canFire then
				local prompt = entry.prompt
				if (prompt.HoldDuration or 0) > 0 then
					startHoldPrompt(prompt)
				else
					promptCooldowns[prompt] = now + PROMPT_COOLDOWN
					if type(fireproximityprompt) == "function" then
						pcall(fireproximityprompt, prompt)
					else
						pcall(function()
							prompt:InputHoldBegin()
							prompt:InputHoldEnd()
						end)
					end
				end
				return
			end
		end
	end

	---Enable nearby Auto Root looting and container auto-take.
	function AutoRoot.enable()
		if enabled then
			return
		end
		enabled = true

		local inventoryRemote = services.getInventoryRemote()
		if inventoryRemote and not inventoryConn then
			suppressInventoryConnections(inventoryRemote)
			inventoryConn = inventoryRemote.OnClientEvent:Connect(onInventoryClientEvent)
		end

		local pps = services.ProximityPromptService
		if pps then
			promptShownConn = pps.PromptShown:Connect(function(prompt)
				shownPrompts[prompt] = true
				if isLootPrompt(prompt) then
					trackedPrompts[prompt] = true
				end
			end)

			promptHiddenConn = pps.PromptHidden:Connect(function(prompt)
				shownPrompts[prompt] = nil
			end)

			promptTriggeredConn = pps.PromptTriggered:Connect(function(prompt, player)
				if player == localPlayer and prompt == activeHoldPrompt then
					stopActiveHold(true)
				end
			end)
		end

		descAddedConn = services.Workspace.DescendantAdded:Connect(function(desc)
			if isLootPrompt(desc) then
				trackedPrompts[desc] = true
			end
		end)

		descRemovingConn = services.Workspace.DescendantRemoving:Connect(function(desc)
			if trackedPrompts[desc] then
				trackedPrompts[desc] = nil
				shownPrompts[desc] = nil
				promptCooldowns[desc] = nil
			end
		end)

		if services.Threads then
			services.Threads.spawn("autoroot_seed", seedLootPrompts)
			services.Threads.spawnLoop("autoroot_scan", SCAN_INTERVAL, stepAutoRoot)
		else
			task.spawn(seedLootPrompts)
			task.spawn(function()
				while enabled do
					pcall(stepAutoRoot)
					task.wait(SCAN_INTERVAL)
				end
			end)
		end
	end

	---Disable Auto Root and clean up connections.
	function AutoRoot.disable()
		enabled = false
		containerBusy = false
		stopActiveHold(false)

		if services.Threads then
			services.Threads.stop("autoroot_seed")
			services.Threads.stop("autoroot_scan")
			services.Threads.stop("autoroot_container")
		end

		table.clear(promptCooldowns)
		table.clear(trackedPrompts)
		table.clear(shownPrompts)

		if inventoryConn then
			inventoryConn:Disconnect()
			inventoryConn = nil
		end
		restoreInventoryConnections()

		if promptShownConn then
			promptShownConn:Disconnect()
			promptShownConn = nil
		end

		if promptHiddenConn then
			promptHiddenConn:Disconnect()
			promptHiddenConn = nil
		end

		if promptTriggeredConn then
			promptTriggeredConn:Disconnect()
			promptTriggeredConn = nil
		end

		if descAddedConn then
			descAddedConn:Disconnect()
			descAddedConn = nil
		end

		if descRemovingConn then
			descRemovingConn:Disconnect()
			descRemovingConn = nil
		end
	end

	---Toggle Auto Root state.
	function AutoRoot.setEnabled(state)
		if state == true then
			AutoRoot.enable()
		else
			AutoRoot.disable()
		end
	end

	---Return whether Auto Root is currently enabled.
	function AutoRoot.isEnabled()
		return enabled
	end

	---Set maximum nearby loot scan range in studs.
	function AutoRoot.setRange(value)
		local num = tonumber(value)
		if num then
			range = math.clamp(num, 4, 12)
		end
	end

	---Set category filter ("All", "Valuables", "Guns & Ammo", or "Meds & Armor").
	function AutoRoot.setFilter(mode)
		if mode == "Valuables" or mode == "Guns & Ammo" or mode == "Meds & Armor" then
			filterMode = mode
		else
			filterMode = "All"
		end
	end

	---Set minimum item worth in dollars required to loot.
	function AutoRoot.setMinValue(value)
		local num = tonumber(value)
		if num then
			minValue = math.max(0, math.floor(num + 0.5))
		end
	end

	---Toggle dropping the lowest-value item in bag when full.
	function AutoRoot.setAutoReplace(state)
		autoReplace = state == true
	end

	---Toggle automatically holding HoldDuration > 0 prompts.
	function AutoRoot.setAutoHold(state)
		autoHold = state == true
		if not autoHold and activeHoldPrompt then
			stopActiveHold(false)
		end
	end

	---Clean up all Auto Root resources.
	function AutoRoot.destroy()
		AutoRoot.disable()
	end

	return AutoRoot
end
