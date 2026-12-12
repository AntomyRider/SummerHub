return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Utils = ctx.Utils

	local saveData = services.Modules.saveData
	local battlepassesData = services.Modules.battlepassesData
	local onboardingData = services.Modules.onboardingData

	local redeemCodexAllRemote = services.Remotes.redeemCodexAll
	local collectAwayEarningsRemote = services.Remotes.collectAwayEarnings
	local redeemGroupPerkRemote = services.Remotes.redeemGroupPerk
	local claimBattlepassRemote = services.Remotes.claimBattlepass
	local claimOnboardingQuestRemote = services.Remotes.claimOnboardingQuest

	local claimRewardsRunId = 0
	local groupPerkAttempted = false
	local bpRejected = {}
	local questAttempted = {}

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
end
