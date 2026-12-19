return function(services)
	-- Constants.
	local SCAN_INTERVAL = 0.35
	local SELL_COOLDOWN = 1.5
	local DEFAULT_VAN_RATE = 0.4
	local KEEP_KINDS = {
		gun = true,
		weapon = true,
		key = true,
		carkey = true,
		grenade = true,
		backpack = true,
		belt = true,
		tool = true,
	}

	-- State.
	local AutoSell = {}
	local enabled = false
	local filterMode = "Valuables"
	local keepLimits = {
		smg = 120,
		ar = 120,
		pistol = 60,
		sg = 32,
		meds = 3,
		armor = 3,
	}
	local lastSellAt = 0
	local inventoryConn = nil
	local descAddedConn = nil
	local descRemovingConn = nil
	local trackedPrompts = {}

	local localPlayer = services.getPlayer()

	local function isSellPrompt(inst)
		if not inst or not inst:IsA("ProximityPrompt") then
			return false
		end
		local text = string.lower((inst.ActionText or "") .. " " .. (inst.ObjectText or ""))
		return string.find(text, "sell", 1, true) ~= nil
			or string.find(text, "fence", 1, true) ~= nil
			or string.find(text, "exchang", 1, true) ~= nil
	end

	local function resolvePromptPos(prompt)
		local parent = prompt.Parent
		if parent and parent:IsA("Attachment") then
			return parent.WorldPosition
		end
		if parent and parent:IsA("BasePart") then
			return parent.Position
		end
		local part = prompt:FindFirstAncestorWhichIsA("BasePart")
		return part and part.Position or nil
	end

	local function resolveItemUnitPrice(loot, itemId, item)
		if type(loot.sellPrice) == "function" then
			return loot.sellPrice(itemId) or 0
		elseif type(loot.worth) == "function" then
			return loot.worth(itemId, 1) or 0
		elseif type(item) == "table" and type(item.value) == "number" then
			return item.value
		end
		return 0
	end

	local function resolveKeepCategory(itemId, item)
		local kind = item and item.kind or nil
		local lowered = string.lower(itemId)

		if kind == "ammo" or string.find(lowered, "ammo", 1, true) then
			if string.find(lowered, "mp", 1, true) or string.find(lowered, "smg", 1, true) then
				return "smg"
			elseif string.find(lowered, "rifle", 1, true) or string.find(lowered, "_ar", 1, true) then
				return "ar"
			elseif string.find(lowered, "pistol", 1, true) then
				return "pistol"
			elseif string.find(lowered, "shotgun", 1, true) or string.find(lowered, "_sg", 1, true) then
				return "sg"
			end
		end

		if kind == "medicine" or kind == "med" or kind == "heal" then
			return "meds"
		end

		if kind == "plate" or kind == "vest" or kind == "armor" then
			return "armor"
		end

		return nil
	end

	local function collectSellableSlots(loot)
		local slots = {}
		local baseTotal = 0
		if not localPlayer or not loot or type(loot.decode) ~= "function" then
			return slots, baseTotal, ""
		end

		local rawInv = localPlayer:GetAttribute("RRInv") or ""
		local totalSlots = localPlayer:GetAttribute("RRSlots") or loot.SLOTS or 30
		if type(rawInv) ~= "string" or rawInv == "" then
			return slots, baseTotal, ""
		end

		local cells, _, counts = loot.decode(rawInv)
		local categoryBuckets = {}

		for slot = 1, totalSlots do
			local itemId = cells and cells[slot] or nil
			if type(itemId) == "string" and itemId ~= "" and itemId ~= "cash_1" then
				local item = loot.ITEMS and loot.ITEMS[itemId] or nil
				local unitPrice = resolveItemUnitPrice(loot, itemId, item)
				if unitPrice > 0 then
					local cnt = (counts and counts[slot]) or 1
					local cat = resolveKeepCategory(itemId, item)
					if cat then
						if not categoryBuckets[cat] then
							categoryBuckets[cat] = {}
						end
						table.insert(categoryBuckets[cat], {
							slot = slot,
							count = cnt,
							unitPrice = unitPrice,
							total = unitPrice * cnt,
						})
					else
						local kind = item and item.kind or nil
						if filterMode == "All" or not (kind and KEEP_KINDS[kind]) then
							table.insert(slots, slot)
							baseTotal += unitPrice * cnt
						end
					end
				end
			end
		end

		for cat, bucket in pairs(categoryBuckets) do
			table.sort(bucket, function(a, b)
				if a.unitPrice ~= b.unitPrice then
					return a.unitPrice > b.unitPrice
				end
				return a.count > b.count
			end)

			local limit = keepLimits[cat] or 0
			local kept = 0
			for _, entry in ipairs(bucket) do
				if limit <= 0 or kept >= limit then
					table.insert(slots, entry.slot)
					baseTotal += entry.total
				else
					kept += entry.count
				end
			end
		end

		table.sort(slots)
		return slots, baseTotal, rawInv
	end

	local function sellAtNode(node, extraInfo)
		if not enabled or typeof(node) ~= "Instance" then
			return
		end

		local now = os.clock()
		if now - lastSellAt < SELL_COOLDOWN then
			return
		end

		local loot = services.getLoot and services.getLoot() or nil
		local inventoryRemote = services.getInventoryRemote and services.getInventoryRemote() or nil
		if not loot or not inventoryRemote then
			return
		end

		local slots, baseTotal, rawInv = collectSellableSlots(loot)
		if #slots == 0 then
			return
		end

		lastSellAt = now

		if type(extraInfo) == "table" and extraInfo.session ~= nil then
			local rate = (type(extraInfo.rate) == "number" and extraInfo.rate > 0)
				and extraInfo.rate
				or DEFAULT_VAN_RATE
			local expected = math.floor(baseTotal * rate + 0.5)
			pcall(inventoryRemote.FireServer, inventoryRemote, "vanSell", node, {
				slots = slots,
				session = extraInfo.session,
				expected = expected,
				inventory = rawInv,
			})
		else
			pcall(inventoryRemote.FireServer, inventoryRemote, "sell", node, slots)
		end
	end

	local function triggerPrompt(prompt)
		if type(fireproximityprompt) == "function" then
			local ok = pcall(fireproximityprompt, prompt)
			if ok then
				return
			end
		end
		pcall(function()
			prompt:InputHoldBegin()
			task.wait(math.max(prompt.HoldDuration or 0, 0.05))
			prompt:InputHoldEnd()
		end)
	end

	local function seedSellPrompts()
		if not enabled then
			return
		end
		for _, desc in ipairs(services.Workspace:GetDescendants()) do
			if isSellPrompt(desc) then
				trackedPrompts[desc] = true
			end
		end
	end

	local function stepAutoSell()
		if not enabled then
			return
		end

		local now = os.clock()
		if now - lastSellAt < SELL_COOLDOWN then
			return
		end

		local root = services.getRootPart()
		local humanoid = services.getHumanoid()
		if not root or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart ~= nil then
			return
		end

		local loot = services.getLoot and services.getLoot() or nil
		local slots = collectSellableSlots(loot)
		if #slots == 0 then
			return
		end

		local bestPrompt = nil
		local bestDist = math.huge

		for prompt in pairs(trackedPrompts) do
			if not prompt.Parent then
				trackedPrompts[prompt] = nil
			elseif prompt.Enabled then
				local pos = resolvePromptPos(prompt)
				if pos then
					local maxDist = (prompt.MaxActivationDistance > 0) and prompt.MaxActivationDistance or 8
					local dist = (pos - root.Position).Magnitude
					if dist <= maxDist and dist < bestDist then
						bestDist = dist
						bestPrompt = prompt
					end
				end
			end
		end

		if bestPrompt then
			triggerPrompt(bestPrompt)
		end
	end

	---Enable Auto Sell when interacting with or approaching a Fence / Looty Sands Van.
	function AutoSell.enable()
		if enabled then
			return
		end
		enabled = true

		local inventoryRemote = services.getInventoryRemote and services.getInventoryRemote() or nil
		if inventoryRemote and not inventoryConn then
			inventoryConn = inventoryRemote.OnClientEvent:Connect(function(action, node, info)
				if enabled and action == "fence" and typeof(node) == "Instance" then
					task.defer(sellAtNode, node, info)
				end
			end)
		end

		descAddedConn = services.Workspace.DescendantAdded:Connect(function(desc)
			if isSellPrompt(desc) then
				trackedPrompts[desc] = true
			end
		end)

		descRemovingConn = services.Workspace.DescendantRemoving:Connect(function(desc)
			trackedPrompts[desc] = nil
		end)

		if services.Threads then
			services.Threads.spawn("autosell_seed", seedSellPrompts)
			services.Threads.spawnLoop("autosell_scan", SCAN_INTERVAL, stepAutoSell)
		else
			task.spawn(seedSellPrompts)
		end
	end

	---Disable Auto Sell and clean up connections.
	function AutoSell.disable()
		enabled = false
		lastSellAt = 0

		if services.Threads then
			services.Threads.stop("autosell_seed")
			services.Threads.stop("autosell_scan")
		end

		if inventoryConn then
			inventoryConn:Disconnect()
			inventoryConn = nil
		end
		if descAddedConn then
			descAddedConn:Disconnect()
			descAddedConn = nil
		end
		if descRemovingConn then
			descRemovingConn:Disconnect()
			descRemovingConn = nil
		end
		table.clear(trackedPrompts)
	end

	---Toggle Auto Sell state.
	function AutoSell.setEnabled(state)
		if state == true then
			AutoSell.enable()
		else
			AutoSell.disable()
		end
	end

	---Return whether Auto Sell is currently enabled.
	function AutoSell.isEnabled()
		return enabled
	end

	---Set sell filter mode ("Valuables" or "All").
	function AutoSell.setFilter(mode)
		if mode == "All" then
			filterMode = "All"
		else
			filterMode = "Valuables"
		end
	end

	---Set maximum keep amount for a category ("smg", "ar", "pistol", "sg", "meds", "armor").
	function AutoSell.setKeepLimit(category, value)
		if keepLimits[category] == nil then
			return
		end
		local num = tonumber(value)
		if not num then
			return
		end
		local maxVal = (category == "meds" or category == "armor") and 20 or 480
		keepLimits[category] = math.clamp(math.floor(num + 0.5), 0, maxVal)
	end

	---Clean up all connections on shutdown.
	function AutoSell.destroy()
		AutoSell.disable()
	end

	return AutoSell
end
