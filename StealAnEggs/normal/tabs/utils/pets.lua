return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Utils = ctx.Utils

	local assets = services.Modules.assets
	local saveData = services.Modules.saveData

	local sellSelectionRemote = services.Remotes.sellSelection
	local wearBestRemote = services.Remotes.wearBest

	local sellRunId = 0
	local bestPetsRunId = 0

	local VALUE_KEYS = {
		"Value",
		"Cost",
		"Price",
		"SellValue",
		"SellPrice",
		"MoneyPerSecond",
		"Income",
		"CashPerSecond",
		"Earnings",
		"BaseValue",
		"BaseCost",
		"BasePrice",
		"BaseIncome",
		"Power",
		"Multiplier",
	}

	local function readFirstValue(tbl)
		if type(tbl) ~= "table" then
			return nil
		end
		for _, key in ipairs(VALUE_KEYS) do
			local val = tbl[key]
			if type(val) == "number" then
				return val
			elseif type(val) == "string" then
				local parsed = services.parseNumber(val)
				if parsed > 0 then
					return parsed
				end
			end
		end
		return nil
	end

	local function resolvePetValue(item, meta)
		return readFirstValue(item)
			or readFirstValue(meta)
			or readFirstValue(meta and meta.Pet)
			or readFirstValue(meta and meta.Asset)
			or 0
	end

	local function isPetBetter(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		if a.rank ~= b.rank then
			return a.rank > b.rank
		end
		return a.scale > b.scale
	end

	-- Pets & Wear Best
	function Utils.getPets()
		local profile = saveData.Peek()
		if type(profile) ~= "table" or type(profile.Inventory) ~= "table" then
			return {}
		end

		local equippedSet = {}
		if type(profile.EquippedAssets) == "table" then
			for _, uid in ipairs(profile.EquippedAssets) do
				equippedSet[uid] = true
			end
		end

		local pets = {}
		for uid, item in pairs(profile.Inventory) do
			if type(item) == "table" then
				local meta = item.Category and assets.Directory[item.Category]
				local rarity = meta and meta.Rarity and meta.Rarity.DisplayName or "Unknown"
				local rank = meta and meta.Rarity and meta.Rarity.Rank or 0
				table.insert(pets, {
					uid = uid,
					category = item.Category,
					rarity = rarity,
					rank = rank,
					value = resolvePetValue(item, meta),
					scale = item.AssetScale or item.Scale or 1,
					equipped = equippedSet[uid] == true,
					isFavorite = item.IsFavorite == true,
					inFuse = item.InFuse == true,
					raw = item,
					meta = meta,
				})
			end
		end

		table.sort(pets, isPetBetter)
		return pets
	end

	function Utils.hasBetterPet()
		local pets = Utils.getPets()
		local minEquipped = nil
		local bestUnequipped = nil

		for _, pet in ipairs(pets) do
			if pet.equipped then
				if not minEquipped or isPetBetter(minEquipped, pet) then
					minEquipped = pet
				end
			elseif not pet.inFuse and not bestUnequipped then
				bestUnequipped = pet
			end
		end

		if not bestUnequipped then
			return false
		end
		if not minEquipped then
			return true
		end
		return isPetBetter(bestUnequipped, minEquipped)
	end

	function Utils.getBestPets(force)
		if not force and not Utils.hasBetterPet() then
			return false, "Already wearing best"
		end

		local okCall, res = pcall(function()
			return wearBestRemote:InvokeServer()
		end)
		return okCall and res ~= false, res
	end

	function Utils.stopBestPetsLoop()
		bestPetsRunId += 1
	end

	function Utils.startBestPetsLoop()
		bestPetsRunId += 1
		local myRunId = bestPetsRunId

		task.spawn(function()
			Utils.getBestPets(true)
			while bestPetsRunId == myRunId and config.get("autoBestPets", false) do
				task.wait(3)
				if bestPetsRunId ~= myRunId or not config.get("autoBestPets", false) then
					break
				end
				Utils.getBestPets(false)
			end
		end)
	end

	function Utils.setAutoBestPets(state)
		config.save("autoBestPets", state)
		if state then
			Utils.startBestPetsLoop()
		else
			Utils.stopBestPetsLoop()
		end
	end

	-- Selling
	function Utils.sellPets(runId)
		local selectedRanks = config.get("sellRank", {})
		if #selectedRanks == 0 then
			return 0
		end

		if config.get("autoBestPets", false) and Utils.hasBetterPet() then
			Utils.getBestPets(true)
			task.wait(0.2)
			if runId and (runId ~= sellRunId or not config.get("autoSell", false)) then
				return 0
			end
		end

		local profile = saveData.Peek()
		if type(profile) ~= "table" or type(profile.Inventory) ~= "table" then
			return 0
		end

		local rankLookup = {}
		for _, r in ipairs(selectedRanks) do
			rankLookup[r] = true
		end

		local equippedSet = {}
		if type(profile.EquippedAssets) == "table" then
			for _, uid in ipairs(profile.EquippedAssets) do
				equippedSet[uid] = true
			end
		end

		local toSell = {}
		for uid, item in pairs(profile.Inventory) do
			if type(item) == "table"
				and not equippedSet[uid]
				and item.IsFavorite ~= true
				and item.InFuse ~= true
			then
				local meta = item.Category and assets.Directory[item.Category]
				local rarity = meta and meta.Rarity and meta.Rarity.DisplayName
				if rarity and rankLookup[rarity] then
					table.insert(toSell, uid)
				end
			end
		end

		if #toSell == 0 then
			return 0
		end

		for i = 1, #toSell, 512 do
			if runId and (runId ~= sellRunId or not config.get("autoSell", false)) then
				break
			end
			local batch = {}
			table.move(toSell, i, math.min(i + 511, #toSell), 1, batch)
			sellSelectionRemote:FireServer({
				Assets = batch,
				Eggs = {},
			})
			task.wait(0.25)
		end

		return #toSell
	end

	function Utils.stopSellLoop()
		sellRunId += 1
	end

	function Utils.startSellLoop()
		sellRunId += 1
		local myRunId = sellRunId

		task.spawn(function()
			while sellRunId == myRunId and config.get("autoSell", false) do
				Utils.sellPets(myRunId)
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoSell(state)
		config.save("autoSell", state)
		if state then
			Utils.startSellLoop()
		else
			Utils.stopSellLoop()
		end
	end
end
