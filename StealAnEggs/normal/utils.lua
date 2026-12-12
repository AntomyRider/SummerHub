return function(services, config)
	local assets = services.Modules.assets
	local saveData = services.Modules.saveData
	local basesData = services.Modules.basesData
	local treadmillsData = services.Modules.treadmillsData
	local trailsData = services.Modules.trailsData
	local battlepassesData = services.Modules.battlepassesData
	local onboardingData = services.Modules.onboardingData

	local sellSelectionRemote = services.Remotes.sellSelection
	local upgradeHomeRemote = services.Remotes.upgradeHome
	local upgradeTreadmillRemote = services.Remotes.upgradeTreadmill
	local wearBestRemote = services.Remotes.wearBest
	local buyTrailRemote = services.Remotes.buyTrail
	local equipTrailRemote = services.Remotes.equipTrail
	local redeemCodexAllRemote = services.Remotes.redeemCodexAll
	local collectAwayEarningsRemote = services.Remotes.collectAwayEarnings
	local redeemGroupPerkRemote = services.Remotes.redeemGroupPerk
	local claimBattlepassRemote = services.Remotes.claimBattlepass
	local claimOnboardingQuestRemote = services.Remotes.claimOnboardingQuest

	local sellRunId = 0
	local upgradeHomeRunId = 0
	local upgradeTreadmillRunId = 0
	local bestPetsRunId = 0
	local buyTrailRunId = 0
	local claimRewardsRunId = 0

	local groupPerkAttempted = false
	local bpRejected = {}
	local questAttempted = {}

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

	local Utils = {}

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

	-- Upgrade Home
	function Utils.upgradeHome()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end

		local level = profile.BaseUpgradeLevel or 0
		local maxLevel = basesData.GetMaxBaseLevel()
		if level >= maxLevel then
			return false, "Max level"
		end

		local nextCfg = basesData.GetBaseConfigFor(level + 1)
		if not nextCfg or type(nextCfg.Cost) ~= "number" then
			return false, "No next tier"
		end

		if (profile.Money or 0) < nextCfg.Cost then
			return false, "Not enough money"
		end

		upgradeHomeRemote:FireServer()
		return true
	end

	function Utils.stopUpgradeHomeLoop()
		upgradeHomeRunId += 1
	end

	function Utils.startUpgradeHomeLoop()
		upgradeHomeRunId += 1
		local myRunId = upgradeHomeRunId
		task.spawn(function()
			while upgradeHomeRunId == myRunId and config.get("autoUpgradeHome", false) do
				Utils.upgradeHome()
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoUpgradeHome(state)
		config.save("autoUpgradeHome", state)
		if state then
			Utils.startUpgradeHomeLoop()
		else
			Utils.stopUpgradeHomeLoop()
		end
	end

	-- Upgrade Treadmill
	function Utils.upgradeTreadmill()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end

		local level = profile.TreadmillUpgradeLevel or 0
		local nextCfg = treadmillsData.GetByUpgradeLevel(level + 1)
		if not nextCfg or type(nextCfg._id) ~= "string" then
			return false, "Max level"
		end

		if (profile.Money or 0) < (nextCfg.Price or math.huge) then
			return false, "Not enough money"
		end

		local okCall, okUpgrade, err = pcall(function()
			return upgradeTreadmillRemote:InvokeServer(nextCfg._id)
		end)

		if okCall and okUpgrade == true then
			return true
		end
		return false, err or "Upgrade failed"
	end

	function Utils.stopUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
	end

	function Utils.startUpgradeTreadmillLoop()
		upgradeTreadmillRunId += 1
		local myRunId = upgradeTreadmillRunId
		task.spawn(function()
			while upgradeTreadmillRunId == myRunId and config.get("autoUpgradeTreadmill", false) do
				Utils.upgradeTreadmill()
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoUpgradeTreadmill(state)
		config.save("autoUpgradeTreadmill", state)
		if state then
			Utils.startUpgradeTreadmillLoop()
		else
			Utils.stopUpgradeTreadmillLoop()
		end
	end

	-- Auto Buy Trail
	function Utils.buyBestTrail()
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return false, "No profile"
		end
		if not trailsData or type(trailsData.Directory) ~= "table" then
			return false, "No trails data"
		end

		local owned = type(profile.TrailInventory) == "table" and profile.TrailInventory or {}
		local equipped = profile.EquippedTrail
		local money = tonumber(profile.Money) or 0

		local shopTrails = {}
		for _, cfg in pairs(trailsData.Directory) do
			if type(cfg) == "table" and cfg.DisplayInShop == true and type(cfg.Price) == "number" then
				table.insert(shopTrails, cfg)
			end
		end

		table.sort(shopTrails, function(a, b)
			local multA = a.SpeedMultiplier or 0
			local multB = b.SpeedMultiplier or 0
			if multA ~= multB then
				return multA > multB
			end
			return (a.Price or 0) > (b.Price or 0)
		end)

		local bestOwned = nil
		for _, cfg in ipairs(shopTrails) do
			if owned[cfg._id] == true or equipped == cfg._id then
				bestOwned = cfg
				break
			end
		end

		local bestBuyable = nil
		for _, cfg in ipairs(shopTrails) do
			if owned[cfg._id] ~= true and money >= cfg.Price then
				if not bestOwned or (cfg.SpeedMultiplier or 0) > (bestOwned.SpeedMultiplier or 0) then
					bestBuyable = cfg
				end
				break
			end
		end

		if bestBuyable then
			local okCall, okBuy, err = pcall(function()
				return buyTrailRemote:InvokeServer(bestBuyable._id)
			end)
			if okCall and okBuy == true then
				if equipTrailRemote then
					pcall(function()
						return equipTrailRemote:InvokeServer(bestBuyable._id)
					end)
				end
				return true, bestBuyable._id
			end
			return false, err or "Buy trail failed"
		elseif bestOwned and equipped ~= bestOwned._id and equipTrailRemote then
			local okCall, okEquip = pcall(function()
				return equipTrailRemote:InvokeServer(bestOwned._id)
			end)
			return okCall and okEquip == true, bestOwned._id
		end

		return false, "No better affordable trail"
	end

	function Utils.stopBuyTrailLoop()
		buyTrailRunId += 1
	end

	function Utils.startBuyTrailLoop()
		buyTrailRunId += 1
		local myRunId = buyTrailRunId
		task.spawn(function()
			while buyTrailRunId == myRunId and config.get("autoBuyTrail", false) do
				Utils.buyBestTrail()
				task.wait(3)
			end
		end)
	end

	function Utils.setAutoBuyTrail(state)
		local enabled = state == true
		config.save("autoBuyTrail", enabled)
		if enabled then
			Utils.startBuyTrailLoop()
		else
			Utils.stopBuyTrailLoop()
		end
	end

	-- Auto Claim All Rewards
	function Utils.claimAllRewards(runId)
		local profile = saveData.Peek()
		if type(profile) ~= "table" then
			return 0
		end

		local claimed = 0
		local function stopped()
			return runId ~= nil and (runId ~= claimRewardsRunId or not config.get("autoClaimRewards", false))
		end

		-- 1) Codex / Index
		if not stopped() and redeemCodexAllRemote and type(profile.Index) == "table" then
			local claimedCats = type(profile.IndexClaimedCategories) == "table" and profile.IndexClaimedCategories or {}
			local hasUnclaimed = false
			for cat, discovered in pairs(profile.Index) do
				if discovered == true and claimedCats[cat] ~= true then
					hasUnclaimed = true
					break
				end
			end
			if hasUnclaimed then
				local okCall, okRedeem = pcall(function()
					return redeemCodexAllRemote:InvokeServer()
				end)
				if okCall and okRedeem == true then
					claimed += 1
				end
			end
		end

		-- 2) Away Earnings
		if not stopped() and collectAwayEarningsRemote and (tonumber(profile.PendingOfflineMoney) or 0) > 0 then
			local okCall, okCollect = pcall(function()
				return collectAwayEarningsRemote:InvokeServer({ Kind = "Claim" })
			end)
			if okCall and okCollect == true then
				claimed += 1
			end
		end

		-- 3) Group Perk
		if not stopped() and redeemGroupPerkRemote and profile.ClaimedGroupReward ~= true and not groupPerkAttempted then
			groupPerkAttempted = true
			local okCall, okPerk = pcall(function()
				return redeemGroupPerkRemote:InvokeServer(true)
			end)
			if okCall and okPerk == true then
				claimed += 1
			end
		end

		-- 4) Battlepass
		if not stopped()
			and claimBattlepassRemote
			and battlepassesData
			and type(battlepassesData.Directory) == "table"
			and type(profile.Battlepasses) == "table"
		then
			for bpId, bpCfg in pairs(battlepassesData.Directory) do
				if stopped() then
					break
				end
				local bpState = profile.Battlepasses[bpId]
				local level = type(bpState) == "table" and tonumber(bpState.Level) or 0
				if level > 0 and type(bpCfg) == "table" and type(bpCfg.Tiers) == "table" then
					local hasPaid = bpState.HasPaid == true or bpState.Premium == true or bpState.UnlockedPaid == true
					for lvl = 1, math.min(math.floor(level), #bpCfg.Tiers) do
						if stopped() then
							break
						end
						local tier = bpCfg.Tiers[lvl]
						if type(tier) == "table" then
							local tracks = {}
							if tier.Free ~= nil then
								table.insert(tracks, "Free")
							end
							if hasPaid and tier.Paid ~= nil then
								table.insert(tracks, "Paid")
							end
							for _, track in ipairs(tracks) do
								if stopped() then
									break
								end
								local key = bpId .. ":" .. tostring(lvl) .. ":" .. track
								if not bpRejected[key] then
									local okCall, okClaim = pcall(function()
										return claimBattlepassRemote:InvokeServer(bpCfg.Id or bpId, lvl, track)
									end)
									if okCall and okClaim == true then
										claimed += 1
									else
										bpRejected[key] = true
									end
									task.wait(0.1)
								end
							end
						end
					end
				end
			end
		end

		-- 5) Onboarding Quests
		if not stopped()
			and claimOnboardingQuestRemote
			and onboardingData
			and type(onboardingData.BuildQuestRows) == "function"
		then
			local qState = profile[onboardingData.ProfileKey or "OnboardingQuestline"]
			if type(qState) == "table" then
				local okRows, rows = pcall(onboardingData.BuildQuestRows, qState)
				if okRows and type(rows) == "table" then
					for _, row in ipairs(rows) do
						if stopped() then
							break
						end
						if type(row) == "table" then
							local qId = row.Id or row.QuestId or row.Key
							local ready = row.State ~= "Claimed" and (
								row.State == "Claimable"
								or row.State == "Completed"
								or (type(row.Current) == "number" and type(row.Goal) == "number" and row.Goal > 0 and row.Current >= row.Goal)
							)
							if qId and ready and not questAttempted[qId] then
								questAttempted[qId] = true
								local okCall, okClaim = pcall(function()
									return claimOnboardingQuestRemote:InvokeServer(qId)
								end)
								if okCall and okClaim == true then
									claimed += 1
								end
								task.wait(0.1)
							end
						end
					end
				end
			end
		end

		return claimed
	end

	function Utils.stopClaimRewardsLoop()
		claimRewardsRunId += 1
	end

	function Utils.startClaimRewardsLoop()
		claimRewardsRunId += 1
		local myRunId = claimRewardsRunId
		task.spawn(function()
			while claimRewardsRunId == myRunId and config.get("autoClaimRewards", false) do
				Utils.claimAllRewards(myRunId)
				task.wait(5)
			end
		end)
	end

	function Utils.setAutoClaimRewards(state)
		local enabled = state == true
		config.save("autoClaimRewards", enabled)
		if enabled then
			Utils.startClaimRewardsLoop()
		else
			Utils.stopClaimRewardsLoop()
		end
	end

	return Utils
end
