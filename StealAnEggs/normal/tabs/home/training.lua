return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local movement = ctx.movement
	local Home = ctx.Home
	local syncActiveHighlight = ctx.syncActiveHighlight

	local player = services.Player
	local exitTreadmillRemote = services.Remotes.exitTreadmill

	-- Training
	function Home.training()
		if services.State.inSnowStorm == true then
			return false
		end
		syncActiveHighlight()
		local myPlot = movement.getMyPlot()
		if myPlot then
			services.setTask("Training", "Running on treadmill")
			return movement.moveTo(myPlot:FindFirstChild("TreadmillBottom") or myPlot, nil, nil, nil, { avoidTreadmills = false })
		end
		return false
	end

	function Home.exitTraining()
		if not services.State.onTreadmill and not movement.isNearTreadmill() then
			return false
		end

		movement.stopMove()
		local ok, didExit = pcall(function()
			return exitTreadmillRemote:InvokeServer()
		end)

		if ok and didExit then
			services.State.onTreadmill = false
			task.wait(0.2)
			return true
		end

		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if services.State.onTreadmill and humanoid then
			humanoid.Jump = true
			task.wait(0.2)
		end
		return false
	end

	function Home.setAutoTraining(state)
		config.save("autoTraining", state)
		syncActiveHighlight()
		if state then
			if not config.get("autoStealEgg", false) then
				Home.training()
			end
		elseif not config.get("autoStealEgg", false) then
			movement.stopMove()
			services.setTask("Idle", "")
		end
	end
end
