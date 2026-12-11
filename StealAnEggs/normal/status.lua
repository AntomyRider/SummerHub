return function(services, movement)
	local player = services.Player
	local saveData = services.Modules.saveData
	local eggState = services.Modules.eggState
	local gameplayBalance = services.Modules.gameplayBalance
	local basesData = services.Modules.basesData

	local startTime = os.clock()

	local function formatTime(sec)
		local total = math.max(math.floor(sec), 0)
		local h = math.floor(total / 3600)
		local m = math.floor((total % 3600) / 60)
		local s = total % 60
		return string.format("%02d:%02d:%02d", h, m, s)
	end

	local function getLeaderstatsSpeed()
		local ls = player:FindFirstChild("leaderstats")
		if not ls then
			return "0"
		end

		local stat = ls:FindFirstChild("Speed")
		if not stat then
			for _, child in ipairs(ls:GetChildren()) do
				if child:IsA("ValueBase") and string.find(string.lower(child.Name), "speed", 1, true) then
					stat = child
					break
				end
			end
		end

		if not stat or not stat:IsA("ValueBase") then
			return "0"
		end

		local val = stat.Value
		if type(val) == "number" then
			return services.formatNumber(val)
		elseif type(val) == "string" and val ~= "" then
			return val
		end
		return "0"
	end

	local function getHatchingEggsCount()
		local maxPlaced = (gameplayBalance.EggInventory and gameplayBalance.EggInventory.MAX_PLACED_EGGS) or 30
		local ok, myEggs = pcall(eggState.ReadOwnerEggs, player.UserId)
		if not ok or type(myEggs) ~= "table" then
			return 0, maxPlaced
		end

		local placedCount = 0
		for _, rec in pairs(myEggs) do
			if type(rec) == "table" and rec.Placement ~= nil then
				placedCount += 1
			end
		end
		return placedCount, maxPlaced
	end

	local function getPlotPetsCount(profile)
		if type(profile) == "table" and type(profile.EquippedAssets) == "table" then
			return #profile.EquippedAssets
		end

		if movement and movement.getMyPlot then
			local myPlot = movement.getMyPlot()
			if myPlot then
				local petsFolder = myPlot:FindFirstChild("Pets") or myPlot:FindFirstChild("PlacedPets")
				if petsFolder then
					return #petsFolder:GetChildren()
				end
			end
		end

		return 0
	end

	local function getLevels(profile)
		local treadmillLv = type(profile) == "table" and (profile.TreadmillUpgradeLevel or 0) or 0
		local plotLv = type(profile) == "table" and (profile.BaseUpgradeLevel or 0) or 0
		local okMax, maxPlotLv = pcall(basesData.GetMaxBaseLevel)
		if not okMax or type(maxPlotLv) ~= "number" then
			maxPlotLv = nil
		end
		return treadmillLv, plotLv, maxPlotLv
	end

	local Status = {}

	function Status.mount(statusTab, window)
		local statusGrid = statusTab:addGrid({
			columns = 6,
			gap = 10,
			cardHeight = 68,
		})

		-- Row 1: TIME | MONEY | SPEED (3 equal cards: 2 + 2 + 2)
		local timeCard = statusGrid:addCard("time", {
			label = "TIME",
			value = "00:00:00",
			mono = true,
			span = 2,
		})

		local moneyCard = statusGrid:addCard("money", {
			label = "MONEY",
			value = "$0",
			mono = true,
			span = 2,
		})

		local speedCard = statusGrid:addCard("speed", {
			label = "SPEED",
			value = "0",
			mono = true,
			span = 2,
		})

		-- Row 2: TASK (full width: 6)
		local taskCard = statusGrid:addCard("task", {
			label = "TASK",
			value = "Idle",
			span = 6,
			wrap = true,
		})

		-- Row 3: TREADMILL LV | PLOT LV (2 equal cards: 3 + 3)
		local treadmillLvCard = statusGrid:addCard("treadmillLv", {
			label = "TREADMILL LV",
			value = "Lv. 0",
			mono = true,
			span = 3,
		})

		local plotLvCard = statusGrid:addCard("plotLv", {
			label = "PLOT LV",
			value = "Lv. 0",
			mono = true,
			span = 3,
		})

		-- Row 4: HATCHING EGGS | PETS IN PLOT (2 equal cards: 3 + 3)
		local hatchingEggsCard = statusGrid:addCard("hatchingEggs", {
			label = "HATCHING EGGS",
			value = "0 / 30",
			mono = true,
			span = 3,
		})

		local plotPetsCard = statusGrid:addCard("plotPets", {
			label = "PETS IN PLOT",
			value = "0",
			mono = true,
			span = 3,
		})

		task.spawn(function()
			while window.screenGui and window.screenGui.Parent do
				timeCard:setValue(formatTime(os.clock() - startTime))

				local profile = saveData.Peek()
				local money = type(profile) == "table" and tonumber(profile.Money) or 0
				moneyCard:setValue("$" .. services.formatNumber(money))

				speedCard:setValue(getLeaderstatsSpeed())
				taskCard:setValue(services.State.currentTask or "Idle")

				local treadmillLv, plotLv, maxPlotLv = getLevels(profile)
				treadmillLvCard:setValue("Lv. " .. tostring(treadmillLv))
				plotLvCard:setValue(maxPlotLv and string.format("Lv. %d / %d", plotLv, maxPlotLv) or ("Lv. " .. tostring(plotLv)))

				local placedCount, maxPlaced = getHatchingEggsCount()
				hatchingEggsCard:setValue(string.format("%d / %d", placedCount, maxPlaced))

				plotPetsCard:setValue(tostring(getPlotPetsCount(profile)))

				task.wait(0.5)
			end
		end)

		return {
			grid = statusGrid,
			cards = {
				time = timeCard,
				money = moneyCard,
				speed = speedCard,
				task = taskCard,
				treadmillLv = treadmillLvCard,
				plotLv = plotLvCard,
				hatchingEggs = hatchingEggsCard,
				plotPets = plotPetsCard,
			},
		}
	end

	return Status
end
