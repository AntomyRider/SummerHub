return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Home = ctx.Home

	local player = services.Player
	local eggState = services.Modules.eggState
	local placedEggRenderer = services.Modules.placedEggRenderer

	local hatchRunId = 0

	-- Hatch
	function Home.hatchEggs(runId)
		local myEggs = eggState.ReadOwnerEggs(player.UserId)
		if type(myEggs) ~= "table" then
			return 0
		end

		local hatched = 0
		for uid, rec in pairs(myEggs) do
			if runId and (runId ~= hatchRunId or not config.get("autoHatch", false)) then
				break
			end

			if type(rec) == "table" and rec.Placement ~= nil then
				local okReady, isReady = pcall(eggState.IsReadyToHatch, uid)
				if okReady and isReady then
					services.setTask("Hatching Eggs", "Hatching ready eggs")
					local okBegin, began = pcall(eggState.BeginHatch, uid)
					if okBegin and began then
						pcall(eggState.FinishHatch, uid)
						hatched += 1
						task.wait(0.2)
					end
				end
			end
		end

		if hatched > 0 then
			pcall(placedEggRenderer.Refresh)
		end

		return hatched
	end

	function Home.stopHatchLoop()
		hatchRunId += 1
	end

	function Home.startHatchLoop()
		hatchRunId += 1
		local myRunId = hatchRunId

		task.spawn(function()
			while hatchRunId == myRunId and config.get("autoHatch", false) do
				Home.hatchEggs(myRunId)
				task.wait(1.5)
			end
		end)
	end

	function Home.setAutoHatch(state)
		config.save("autoHatch", state)
		if state then
			Home.startHatchLoop()
		else
			Home.stopHatchLoop()
		end
	end
end
