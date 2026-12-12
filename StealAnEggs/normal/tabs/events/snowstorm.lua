return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local movement = ctx.movement
	local helper = ctx.helper
	local home = ctx.home
	local Events = ctx.Events

	local player = services.Player
	local ReplicatedStorage = services.ReplicatedStorage
	local CollectionService = services.CollectionService

	local bountyHuntAct = services.Remotes.bountyHuntAct
	local bountyHuntAskState = services.Remotes.bountyHuntAskState
	local bountyBunkerAct = services.Remotes.bountyBunkerAct
	local bountyBunkerAskState = services.Remotes.bountyBunkerAskState

	local bountyStorm = services.Modules.bountyStorm
	local bountyContract = services.Modules.bountyContract
	local bountyHuntFlags = services.Modules.bountyHuntFlags
	local bountyBunkerFlags = services.Modules.bountyBunkerFlags
	local bountyHuntState = services.Modules.bountyHuntState
	local bountyBunkerDial = services.Modules.bountyBunkerDial
	local saveData = services.Modules.saveData

	local CODE_PERMUTATIONS = {
		{ 1, 2, 3 },
		{ 1, 3, 2 },
		{ 2, 1, 3 },
		{ 2, 3, 1 },
		{ 3, 1, 2 },
		{ 3, 2, 1 },
	}

	local snowRunId = 0

	local function syncActiveHighlight()
		if home and type(home.syncActiveHighlight) == "function" then
			home.syncActiveHighlight()
			return
		end
		if helper and type(helper.setPlayerHighlight) == "function" then
			local active = config.get("autoStealEgg", false)
				or config.get("autoTraining", false)
				or config.get("autoSnowStorm", false)
			helper.setPlayerHighlight(active)
		end
	end

	local function readFlag(flagsTbl, key, fallback)
		local entry = type(flagsTbl) == "table" and flagsTbl[key] or nil
		if type(entry) == "table" and type(entry.Get) == "function" then
			local ok, val = pcall(entry.Get, entry)
			if ok and val ~= nil then
				return val
			end
		elseif entry ~= nil then
			return entry
		end
		return fallback
	end

	local function getHumanoid()
		local char = player.Character
		return char and char:FindFirstChildOfClass("Humanoid") or nil
	end

	local function getRoot()
		local char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart") or nil
	end

	local function isAlive()
		local hum = getHumanoid()
		local root = getRoot()
		return hum ~= nil and root ~= nil and hum.Health > 0
	end

	local function findTool(predicate)
		local char = player.Character
		if char then
			for _, child in ipairs(char:GetChildren()) do
				if child:IsA("Tool") and predicate(child) then
					return child, true
				end
			end
		end
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack then
			for _, child in ipairs(backpack:GetChildren()) do
				if child:IsA("Tool") and predicate(child) then
					return child, false
				end
			end
		end
		return nil, false
	end

	local function equipTool(tool)
		if not tool then
			return false
		end
		local char = player.Character
		local hum = getHumanoid()
		if not char or not hum or hum.Health <= 0 then
			return false
		end
		if tool.Parent == char then
			return true
		end
		pcall(hum.EquipTool, hum, tool)
		return tool.Parent == char
	end

	--- Returns the best bat/sword weapon tool for bunker combat and smashables.
	function Events.findBestWeapon()
		local bestTool, bestScore = nil, -1
		local function scan(container)
			if not container then
				return
			end
			for _, child in ipairs(container:GetChildren()) do
				if child:IsA("Tool") then
					local itemId = tostring(child:GetAttribute("ItemId") or "")
					local itemType = tostring(child:GetAttribute("ItemType") or "")
					local isBat = child:GetAttribute("IsBat") == true
					local lowerName = string.lower(child.Name)
					local score = -1
					if itemId == "ClassifiedSword" or lowerName:find("classified sword", 1, true) then
						score = 400
					elseif isBat and itemType == "Weapon" then
						score = 300
					elseif isBat then
						score = 200
					elseif lowerName:find("sword", 1, true) or lowerName:find("bat", 1, true) then
						score = 100
					end
					if child.Parent == player.Character and score > 0 then
						score += 10
					end
					if score > bestScore then
						bestScore = score
						bestTool = child
					end
				end
			end
		end
		scan(player.Character)
		scan(player:FindFirstChildOfClass("Backpack"))
		return bestTool
	end

	--- Returns the Bounty Shovel tool used for digging bunker hatches.
	function Events.findShovel()
		local tool = findTool(function(t)
			local itemId = tostring(t:GetAttribute("ItemId") or "")
			local bountyItem = tostring(t:GetAttribute("BountyItem") or "")
			local lower = string.lower(t.Name)
			return bountyItem == "Shovel" or itemId == "BountyShovel" or lower:find("shovel", 1, true) ~= nil
		end)
		return tool
	end

	--- Returns the Admin Keycard tool used to unlock bunker vaults.
	function Events.findKeycard()
		local tool = findTool(function(t)
			local itemId = tostring(t:GetAttribute("ItemId") or "")
			local lower = string.lower(t.Name)
			return itemId == "AdminKeycard" or lower:find("admin keycard", 1, true) ~= nil
		end)
		return tool
	end

	local function equipWeapon()
		return equipTool(Events.findBestWeapon())
	end

	local function equipShovel()
		return equipTool(Events.findShovel())
	end

	local function equipKeycard()
		return equipTool(Events.findKeycard())
	end

	local function getGunnerPosition()
		local npc = workspace:FindFirstChild("BountyGunner")
		if npc then
			local pos = movement.resolvePath(npc)
			if pos then
				return pos
			end
		end
		if bountyStorm and bountyStorm.GunnerSpot ~= nil then
			local pos = movement.resolvePath(bountyStorm.GunnerSpot)
			if pos then
				return pos
			end
		end
		return Vector3.new(537.3, 67.6, -324)
	end

	local function walkTo(target, stopRadius, cancelled, timeout, indoors)
		if cancelled and cancelled() then
			return false
		end
		return movement.moveToAndWait(target, stopRadius or 6, false, cancelled, timeout or 25, {
			avoidTreadmills = not indoors,
			dodgeTraps = false,
			noSlide = true,
		})
	end

	local function waitCancellable(duration, cancelled, stepFn)
		local deadline = os.clock() + duration
		while os.clock() < deadline do
			if cancelled and cancelled() then
				return false
			end
			if stepFn and stepFn() == true then
				return true
			end
			task.wait(0.1)
		end
		return not (cancelled and cancelled())
	end

	local function setSnowActive(active)
		services.State.inSnowStorm = active == true
	end

	--- Returns the current SnowStorm, contract, and bunker status snapshot.
	function Events.getSnowEvents()
		local storm = nil
		if bountyStorm and type(bountyStorm.Read) == "function" then
			local ok, readRes = pcall(bountyStorm.Read, ReplicatedStorage)
			if ok and type(readRes) == "table" then
				storm = readRes
			end
		end

		local stormState = storm and storm.State or ReplicatedStorage:GetAttribute("BountyStormState") or "Idle"
		local discoveryOpen = (storm and storm.DiscoveryOpen)
			or (ReplicatedStorage:GetAttribute("BountyStormDiscoveryOpen") == true)
		local stormId = (storm and storm.Id) or ReplicatedStorage:GetAttribute("BountyStormId") or 0
		local endsAt = (storm and storm.EndsAt) or ReplicatedStorage:GetAttribute("BountyStormEndsAt") or 0
		local discoveryEndsAt = (storm and storm.DiscoveryEndsAt)
			or ReplicatedStorage:GetAttribute("BountyStormDiscoveryEndsAt")
			or 0
		local nextAt = (storm and storm.NextAt) or ReplicatedStorage:GetAttribute("BountyStormNextAt") or 0
		local outcome = (storm and storm.Outcome) or ReplicatedStorage:GetAttribute("BountyStormOutcome") or "Normal"

		local contract = nil
		if bountyHuntState and type(bountyHuntState.Get) == "function" then
			local ok, res = pcall(bountyHuntState.Get)
			if ok and type(res) == "table" then
				contract = res
			end
		end
		if contract == nil and saveData and type(saveData.Peek) == "function" then
			local ok, saved = pcall(saveData.Peek)
			if ok and type(saved) == "table" and type(saved.BountyContract) == "table" then
				contract = saved.BountyContract
			end
		end

		local insideBunker, room = false, nil
		if bountyHuntState and type(bountyHuntState.Inside) == "function" then
			local okIn, resIn = pcall(bountyHuntState.Inside)
			if okIn then
				insideBunker = resIn == true
			end
			if type(bountyHuntState.Room) == "function" then
				local okRoom, resRoom = pcall(bountyHuntState.Room)
				if okRoom then
					room = resRoom
				end
			end
		elseif bountyHuntAskState then
			local okAsk, resAsk = pcall(function()
				return bountyHuntAskState:InvokeServer()
			end)
			if okAsk and type(resAsk) == "table" then
				insideBunker = resAsk.Inside == true
				room = resAsk.Room
			end
		end

		local spotPos = nil
		if bountyHuntState and type(bountyHuntState.Spot) == "function" then
			local okSpot, s = pcall(bountyHuntState.Spot)
			if okSpot and typeof(s) == "Vector3" then
				spotPos = s
			end
		end
		if spotPos == nil and contract and bountyContract and type(bountyContract.SpotOf) == "function" then
			local okSpot, s = pcall(bountyContract.SpotOf, contract)
			if okSpot and typeof(s) == "Vector3" then
				spotPos = s
			end
		end

		local kitHeld = Events.findShovel() ~= nil
		if not kitHeld and contract and bountyContract and type(bountyContract.KitHeld) == "function" then
			local okKit, held = pcall(bountyContract.KitHeld, contract)
			if okKit and held == true then
				kitHeld = true
			end
		end

		local stage = contract and contract.Stage or "None"
		local turnInDue = stage == "Defeated"
		if bountyHuntState and type(bountyHuntState.TurnInDue) == "function" then
			local okTurn, due = pcall(bountyHuntState.TurnInDue)
			if okTurn and type(due) == "boolean" then
				turnInDue = due
			end
		elseif contract and bountyContract and type(bountyContract.TurnInDue) == "function" then
			local okTurn, due = pcall(bountyContract.TurnInDue, contract)
			if okTurn and type(due) == "boolean" then
				turnInDue = due
			end
		end

		return {
			stormState = stormState,
			stormId = stormId,
			discoveryOpen = discoveryOpen == true,
			isActive = stormState == "Active" or stormState == "Rolling" or stormState == "Charging" or discoveryOpen == true,
			endsAt = endsAt,
			discoveryEndsAt = discoveryEndsAt,
			nextAt = nextAt,
			outcome = outcome,
			contract = contract,
			stage = stage,
			targetId = contract and contract.TargetId or "",
			gunnerMet = contract and contract.GunnerMet == true or false,
			kitHeld = kitHeld,
			turnInDue = turnInDue,
			spotPos = spotPos,
			insideBunker = insideBunker,
			room = room,
		}
	end

	local function queryBunkerState()
		if not bountyBunkerAskState then
			return nil
		end
		local ok, res = pcall(function()
			return bountyBunkerAskState:InvokeServer()
		end)
		if ok and type(res) == "table" then
			return res
		end
		return nil
	end

	local function findNearestSmashable(contents, rootPos, skipUntil)
		local now = os.clock()
		local best = nil
		local bestDist = math.huge

		if CollectionService then
			for _, part in ipairs(CollectionService:GetTagged("BatAutoSwing")) do
				if part:IsA("BasePart") and part.Parent ~= nil and part.Name == "BountySmashSwing" then
					local health = part:GetAttribute("Health")
					if (health == nil or health > 0) and (not skipUntil[part] or now >= skipUntil[part]) then
						local dist = (part.Position - rootPos).Magnitude
						if dist <= 260 and dist < bestDist then
							bestDist = dist
							best = {
								key = part,
								part = part,
								pos = part.Position,
								kind = "Crate",
							}
						end
					end
				end
			end
		end

		if best ~= nil then
			return best
		end

		local items = type(contents) == "table" and contents.Items or nil
		if type(items) == "table" then
			for key, item in pairs(items) do
				if type(item) == "table" and typeof(item.Position) == "Vector3" and (item.Health == nil or item.Health > 0) then
					local skipKey = "item_" .. tostring(item.Id or key)
					if not skipUntil[skipKey] or now >= skipUntil[skipKey] then
						local dist = (item.Position - rootPos).Magnitude
						if dist <= 260 and dist < bestDist then
							bestDist = dist
							best = {
								key = skipKey,
								pos = item.Position,
								kind = item.Kind or "Crate",
							}
						end
					end
				end
			end
		end

		return best
	end

	local function findBossSwingTarget(rootPos)
		if not CollectionService then
			return nil
		end
		local bestPart = nil
		local bestDist = math.huge
		for _, part in ipairs(CollectionService:GetTagged("BatAutoSwing")) do
			if part:IsA("BasePart") and part.Parent ~= nil and part.Name ~= "BountySmashSwing" then
				local health = part:GetAttribute("Health")
				if health == nil or health > 0 then
					local dist = (part.Position - rootPos).Magnitude
					if dist <= 260 and dist < bestDist then
						bestDist = dist
						bestPart = part
					end
				end
			end
		end
		return bestPart
	end

	local function handleBatteryMystery(battery, spots, cancelled)
		if type(battery) ~= "table" or not bountyBunkerAct then
			return false
		end
		if not battery.Done then
			if not battery.Carrying and typeof(spots.Battery) == "Vector3" then
				services.setTask("SnowStorm: Battery", "Picking up battery")
				walkTo(spots.Battery, 7, cancelled, 15, true)
				if cancelled() then
					return true
				end
				bountyBunkerAct:FireServer("BatteryPick")
				task.wait(0.45)
				return true
			end
			if typeof(spots.Socket) == "Vector3" then
				services.setTask("SnowStorm: Battery", "Socketing battery")
				walkTo(spots.Socket, 7, cancelled, 15, true)
				if cancelled() then
					return true
				end
				bountyBunkerAct:FireServer("BatterySocket")
				task.wait(0.45)
				return true
			end
		elseif not battery.Looted and typeof(spots.BatteryLoot) == "Vector3" then
			services.setTask("SnowStorm: Battery", "Looting battery chest")
			walkTo(spots.BatteryLoot, 7, cancelled, 15, true)
			if cancelled() then
				return true
			end
			bountyBunkerAct:FireServer("BatteryLoot")
			task.wait(0.45)
			return true
		end
		return false
	end

	local function handleSafeMystery(safe, spots, cancelled)
		if type(safe) ~= "table" or safe.Done or typeof(spots.Safe) ~= "Vector3" or not bountyBunkerAct then
			return false
		end
		services.setTask("SnowStorm: Safe", "Cracking safe")
		walkTo(spots.Safe, 7, cancelled, 15, true)
		if cancelled() then
			return true
		end
		bountyBunkerAct:FireServer("SafeOpen")
		local waitSecs = math.max(0.75, readFlag(bountyBunkerFlags, "SafeMinSeconds", 0.6) + 0.15)
		waitCancellable(waitSecs, cancelled)
		if not cancelled() then
			bountyBunkerAct:FireServer("SafeDone")
		end
		if bountyBunkerDial and type(bountyBunkerDial.Cancel) == "function" then
			pcall(bountyBunkerDial.Cancel)
		end
		task.wait(0.35)
		return true
	end

	local function handleAlienMystery(alien, spots, cancelled, skipMysteryUntil)
		if type(alien) ~= "table" or not bountyBunkerAct then
			return false
		end
		local now = os.clock()
		if not alien.Open and typeof(spots.AlienEntry) == "Vector3" then
			if skipMysteryUntil and skipMysteryUntil.alienGate and now < skipMysteryUntil.alienGate then
				return false
			end
			services.setTask("SnowStorm: Code Gate", "Unlocking code gate")
			walkTo(spots.AlienEntry, 10, cancelled, 15, true)
			if cancelled() then
				return true
			end

			local candidates = {}
			local defaultCode = readFlag(bountyBunkerFlags, "OssuaryCode", nil)
			if type(defaultCode) == "table" and #defaultCode == 3 then
				table.insert(candidates, defaultCode)
			end
			for _, perm in ipairs(CODE_PERMUTATIONS) do
				table.insert(candidates, perm)
			end

			local opened = false
			for _, code in ipairs(candidates) do
				if cancelled() then
					break
				end
				bountyBunkerAct:FireServer("Code", code)
				task.wait(0.35)
				local ask = queryBunkerState()
				local mysteries = ask and ask.Run and ask.Run.Contents and ask.Run.Contents.Mysteries
				local updatedAlien = mysteries and mysteries.State and mysteries.State.Alien
				if updatedAlien and updatedAlien.Open then
					opened = true
					break
				end
			end
			if not opened and skipMysteryUntil then
				skipMysteryUntil.alienGate = os.clock() + 30
			end
			return true
		end
		if alien.Open and not alien.Looted and typeof(spots.Treasure) == "Vector3" then
			services.setTask("SnowStorm: Treasure", "Looting alien cache")
			walkTo(spots.Treasure, 7, cancelled, 15, true)
			if cancelled() then
				return true
			end
			bountyBunkerAct:FireServer("Treasure")
			task.wait(0.4)
			return true
		end
		return false
	end

	local function handleVaultMystery(vault, spots, cancelled)
		if type(vault) ~= "table" or not bountyBunkerAct then
			return false
		end
		if not vault.Open and typeof(spots.Vault) == "Vector3" and Events.findKeycard() ~= nil then
			services.setTask("SnowStorm: Vault", "Unlocking vault")
			equipKeycard()
			walkTo(spots.Vault, 7, cancelled, 15, true)
			if cancelled() then
				return true
			end
			equipKeycard()
			bountyBunkerAct:FireServer("Vault")
			task.wait(0.6)
			equipWeapon()
			return true
		end
		if vault.Open and not vault.Claimed and typeof(spots.VaultLoot) == "Vector3" then
			services.setTask("SnowStorm: Vault", "Claiming vault loot")
			walkTo(spots.VaultLoot, 7, cancelled, 15, true)
			if cancelled() then
				return true
			end
			bountyBunkerAct:FireServer("VaultGrab")
			task.wait(0.5)
			return true
		end
		return false
	end

	local function exitCurrentBunker(cancelled)
		if not bountyHuntAct then
			return
		end
		services.setTask("SnowStorm: Exiting Bunker", "Clearing complete")
		local info = Events.getSnowEvents()
		local exitNode = info.room and info.room:FindFirstChild("BountyExit", true)
		if exitNode then
			walkTo(exitNode, 8, cancelled, 12, true)
		end
		if not cancelled() then
			bountyHuntAct:FireServer("Exit")
			waitCancellable(4, cancelled, function()
				return not Events.getSnowEvents().insideBunker
			end)
		end
	end

	--- Completes mysteries, smashables, and boss encounters while inside a bunker.
	function Events.runBunkerLoop(runId, cancelled)
		local function isStopped()
			return (cancelled and cancelled()) or runId ~= snowRunId or not config.get("autoSnowStorm", false)
		end

		local skipUntil = {}
		local skipMysteryUntil = {}
		local emptyScans = 0

		while not isStopped() do
			local info = Events.getSnowEvents()
			if not info.insideBunker then
				break
			end

			if not isAlive() then
				task.wait(0.25)
				continue
			end

			equipWeapon()

			local bunkerState = queryBunkerState()
			local run = bunkerState and bunkerState.Run
			local contents = run and run.Contents
			local mysteries = contents and contents.Mysteries
			local spots = mysteries and mysteries.Spots or {}
			local mState = mysteries and mysteries.State or {}

			local didWork = handleBatteryMystery(mState.Battery, spots, isStopped)
			if not didWork then
				didWork = handleSafeMystery(mState.Safe, spots, isStopped)
			end
			if not didWork then
				didWork = handleAlienMystery(mState.Alien, spots, isStopped, skipMysteryUntil)
			end
			if not didWork then
				didWork = handleVaultMystery(mState.Vault, spots, isStopped)
			end

			if not didWork then
				local root = getRoot()
				if root then
					local smash = findNearestSmashable(contents, root.Position, skipUntil)
					if smash then
						didWork = true
						services.setTask("SnowStorm: Smashing", tostring(smash.kind))
						equipWeapon()
						walkTo(smash.pos, 4.5, isStopped, 8, true)
						local smashDeadline = os.clock() + 2.2
						while os.clock() < smashDeadline and not isStopped() and isAlive() do
							if smash.part and (not smash.part.Parent or (smash.part:GetAttribute("Health") or 0) <= 0) then
								break
							end
							equipWeapon()
							movement.facePosition(smash.pos)
							task.wait(0.1)
						end
						if smash.part and smash.part.Parent and (smash.part:GetAttribute("Health") or 0) > 0 then
							skipUntil[smash.key] = os.clock() + 12
						elseif not smash.part then
							skipUntil[smash.key] = os.clock() + 4
						end
					end
				end
			end

			if not didWork then
				local root = getRoot()
				local bossPart = root and findBossSwingTarget(root.Position) or nil
				if bossPart then
					didWork = true
					services.setTask("SnowStorm: Fighting Boss", tostring(info.targetId))
					equipWeapon()
					movement.moveToAndWait(function()
						return bossPart.Parent and bossPart.Position or nil
					end, 5.5, false, function()
						return isStopped()
							or not isAlive()
							or not bossPart.Parent
							or (bossPart:GetAttribute("Health") or 0) <= 0
					end, 4, {
						avoidTreadmills = false,
						dodgeTraps = false,
						noSlide = true,
					})
					if bossPart.Parent and (bossPart:GetAttribute("Health") or 0) > 0 and not isStopped() then
						equipWeapon()
						movement.facePosition(bossPart.Position)
						task.wait(0.15)
					end
				end
			end

			if didWork then
				emptyScans = 0
				task.wait(0.15)
			else
				emptyScans += 1
				if emptyScans >= 2 then
					exitCurrentBunker(isStopped)
					break
				end
				task.wait(0.35)
			end
		end
	end

	--- Executes one outer SnowStorm step (join event, gunner, find bunker, dig, unlock, enter, loot, turn-in).
	function Events.snowStormStep(runId)
		local function cancelled()
			return runId ~= snowRunId or not config.get("autoSnowStorm", false)
		end

		if cancelled() or not isAlive() then
			return false
		end

		local info = Events.getSnowEvents()
		local hasWork = info.insideBunker
			or info.turnInDue
			or (info.discoveryOpen and (not info.gunnerMet or (info.stage ~= "None" and info.spotPos ~= nil)))

		if not hasWork then
			setSnowActive(false)
			return false
		end

		if not info.insideBunker and movement.isCarryingEgg() then
			return false
		end

		setSnowActive(true)
		if home and type(home.exitTraining) == "function" then
			home.exitTraining()
		end
		if cancelled() then
			return false
		end

		if info.insideBunker then
			Events.runBunkerLoop(runId, cancelled)
			return true
		end

		if info.turnInDue then
			services.setTask("SnowStorm: Turn In", "Returning to Gunner")
			local atGunner = walkTo(getGunnerPosition(), 10, cancelled, 25, false)
			if atGunner and not cancelled() and bountyHuntAct then
				bountyHuntAct:FireServer("TurnIn")
				task.wait(0.6)
			end
			return true
		end

		if not info.gunnerMet or (not info.kitHeld and (info.stage == "Tracking" or info.stage == "Dug")) then
			services.setTask("SnowStorm: Gunner", (not info.gunnerMet) and "Meeting Gunner" or "Claiming Shovel Kit")
			local atGunner = walkTo(getGunnerPosition(), 10, cancelled, 25, false)
			if atGunner and not cancelled() and bountyHuntAct then
				if not info.gunnerMet then
					bountyHuntAct:FireServer("GunnerMet")
					task.wait(0.5)
				end
				if not info.kitHeld then
					bountyHuntAct:FireServer("ClaimKit")
					task.wait(0.5)
				end
			end
			return true
		end

		if not info.spotPos then
			return false
		end

		if info.stage == "Tracking" then
			services.setTask("SnowStorm: Digging Bunker", tostring(info.targetId))
			local arrived = walkTo(info.spotPos, 10, cancelled, 30, false)
			if not arrived or cancelled() then
				return false
			end
			local digInterval = math.max(0.6, readFlag(bountyHuntFlags, "DigMinIntervalSeconds", 0.55) + 0.08)
			local maxDigs = readFlag(bountyHuntFlags, "DigHits", 3) + 4
			for _ = 1, maxDigs do
				if cancelled() or Events.getSnowEvents().stage ~= "Tracking" then
					break
				end
				equipShovel()
				if bountyHuntAct then
					bountyHuntAct:FireServer("Dig")
				end
				waitCancellable(digInterval, cancelled, function()
					return Events.getSnowEvents().stage ~= "Tracking"
				end)
			end
			return true
		end

		if info.stage == "Dug" then
			services.setTask("SnowStorm: Unlocking Hatch", tostring(info.targetId))
			local arrived = walkTo(info.spotPos, 10, cancelled, 30, false)
			if not arrived or cancelled() then
				return false
			end
			local unlockInterval = math.max(0.42, readFlag(bountyHuntFlags, "UnlockMinHitSeconds", 0.35) + 0.08)
			local maxHits = readFlag(bountyHuntFlags, "UnlockHits", 3) + 4
			if bountyHuntAct then
				bountyHuntAct:FireServer("UnlockStart")
			end
			waitCancellable(unlockInterval, cancelled)
			for _ = 1, maxHits do
				if cancelled() or Events.getSnowEvents().stage ~= "Dug" then
					break
				end
				if bountyHuntAct then
					bountyHuntAct:FireServer("UnlockHit")
				end
				waitCancellable(unlockInterval, cancelled, function()
					return Events.getSnowEvents().stage ~= "Dug"
				end)
			end
			return true
		end

		if info.stage == "Unlocked" then
			services.setTask("SnowStorm: Entering Bunker", tostring(info.targetId))
			local arrived = walkTo(info.spotPos, 10, cancelled, 30, false)
			if not arrived or cancelled() then
				return false
			end
			if bountyHuntAct then
				bountyHuntAct:FireServer("Enter")
			end
			waitCancellable(5, cancelled, function()
				return Events.getSnowEvents().insideBunker
			end)
			return true
		end

		return false
	end

	--- Stops the Auto SnowStorm loop and releases movement ownership.
	function Events.stopSnowStormLoop()
		snowRunId += 1
		setSnowActive(false)
		movement.stopMove()
		services.setTask("Idle", "")
		syncActiveHighlight()
	end

	--- Starts the Auto SnowStorm background loop.
	function Events.startSnowStormLoop()
		snowRunId += 1
		syncActiveHighlight()
		local myRunId = snowRunId

		task.spawn(function()
			while snowRunId == myRunId and config.get("autoSnowStorm", false) do
				if not isAlive() then
					setSnowActive(false)
					task.wait(0.5)
				else
					local didStep = Events.snowStormStep(myRunId)
					if snowRunId ~= myRunId or not config.get("autoSnowStorm", false) then
						break
					end
					if didStep then
						task.wait(0.25)
					else
						task.wait(1.2)
					end
				end
			end
			if snowRunId == myRunId then
				setSnowActive(false)
			end
		end)
	end

	--- Enables or disables Auto SnowStorm and persists config.
	function Events.setAutoSnowStorm(state)
		config.save("autoSnowStorm", state)
		syncActiveHighlight()
		if state then
			Events.startSnowStormLoop()
		else
			Events.stopSnowStormLoop()
		end
	end
end
