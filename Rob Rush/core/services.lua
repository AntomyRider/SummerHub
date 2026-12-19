-- Services.
local playersService = game:GetService("Players")
local runService = game:GetService("RunService")
local workspaceService = game:GetService("Workspace")
local replicatedStorage = game:GetService("ReplicatedStorage")
local httpService = game:GetService("HttpService")
local userInputService = game:GetService("UserInputService")
local tweenService = game:GetService("TweenService")
local coreGui = game:GetService("CoreGui")
local teamsService = game:GetService("Teams")
local lightingService = game:GetService("Lighting")
local materialService = game:GetService("MaterialService")
local proximityPromptService = game:GetService("ProximityPromptService")

local localPlayer = playersService.LocalPlayer

local Services = {
	Players = playersService,
	Player = localPlayer,
	LocalPlayer = localPlayer,
	RunService = runService,
	Workspace = workspaceService,
	ReplicatedStorage = replicatedStorage,
	HttpService = httpService,
	UserInputService = userInputService,
	TweenService = tweenService,
	CoreGui = coreGui,
	Teams = teamsService,
	Lighting = lightingService,
	MaterialService = materialService,
	ProximityPromptService = proximityPromptService,
}

local gunFeelCache = nil
local weaponConfigCache = nil
local lootCache = nil
local inventoryRemoteCache = nil
local combatRemoteCache = nil
local characterFolderCache = nil
local characterEventCache = nil
local carHitCache = nil
local computeShotHooks = {}
local origComputeShot = nil
local shotTargetListener = nil
local characterEventFilters = {}
local suppressedCharacterConns = {}
local characterEventProxyConn = nil
local characterEventRespawnConn = nil

---Return the RobRushCharacter.CarHit module table if available.
function Services.getCarHit()
	if carHitCache then
		return carHitCache
	end

	local charFolder = replicatedStorage:WaitForChild("RobRushCharacter", 10)
	local carHitModule = charFolder and charFolder:WaitForChild("CarHit", 10) or nil
	if not carHitModule or not carHitModule:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, carHitModule)
	if ok and type(mod) == "table" then
		carHitCache = mod
		return mod
	end

	return nil
end

---Return the RobRushWeapons.Config module table if available.
function Services.getWeaponConfig()
	if weaponConfigCache then
		return weaponConfigCache
	end

	local weaponsFolder = replicatedStorage:WaitForChild("RobRushWeapons", 10)
	local configModule = weaponsFolder and weaponsFolder:WaitForChild("Config", 10) or nil
	if not configModule or not configModule:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, configModule)
	if ok and type(mod) == "table" then
		weaponConfigCache = mod
		return mod
	end

	return nil
end

---Return the RobRushCharacter.Loot module table if available.
function Services.getLoot()
	if lootCache then
		return lootCache
	end

	local charFolder = replicatedStorage:WaitForChild("RobRushCharacter", 10)
	local lootModule = charFolder and charFolder:WaitForChild("Loot", 10) or nil
	if not lootModule or not lootModule:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, lootModule)
	if ok and type(mod) == "table" then
		lootCache = mod
		return mod
	end

	return nil
end

---Return the RobRushCharacter.Inventory RemoteEvent if available.
function Services.getInventoryRemote()
	if inventoryRemoteCache and inventoryRemoteCache.Parent then
		return inventoryRemoteCache
	end

	local charFolder = replicatedStorage:WaitForChild("RobRushCharacter", 10)
	local remote = charFolder and charFolder:WaitForChild("Inventory", 10) or nil
	if remote and remote:IsA("RemoteEvent") then
		inventoryRemoteCache = remote
		return remote
	end

	return nil
end

---Return the RobRushWeapons.Combat RemoteEvent if available.
function Services.getCombatRemote()
	if combatRemoteCache and combatRemoteCache.Parent then
		return combatRemoteCache
	end

	local weaponsFolder = replicatedStorage:WaitForChild("RobRushWeapons", 10)
	local remote = weaponsFolder and weaponsFolder:WaitForChild("Combat", 10) or nil
	if remote and remote:IsA("RemoteEvent") then
		combatRemoteCache = remote
		return remote
	end

	return nil
end

---Return the ReplicatedStorage.RobRushCharacter folder if available.
function Services.getCharacterFolder()
	if characterFolderCache and characterFolderCache.Parent then
		return characterFolderCache
	end

	local charFolder = replicatedStorage:WaitForChild("RobRushCharacter", 10)
	if charFolder then
		characterFolderCache = charFolder
		return charFolder
	end

	return nil
end

---Return the RobRushCharacter.CharacterEvent RemoteEvent if available.
function Services.getCharacterEvent()
	if characterEventCache and characterEventCache.Parent then
		return characterEventCache
	end

	local charFolder = Services.getCharacterFolder()
	local remote = charFolder and charFolder:WaitForChild("CharacterEvent", 10) or nil
	if remote and remote:IsA("RemoteEvent") then
		characterEventCache = remote
		return remote
	end

	return nil
end

local function restoreSuppressedCharacterConns()
	for _, entry in ipairs(suppressedCharacterConns) do
		if entry.conn and type(entry.conn.Enable) == "function" then
			pcall(entry.conn.Enable, entry.conn)
		end
	end
	table.clear(suppressedCharacterConns)
end

local function suppressAnimateCharacterConns(remote)
	if not remote or type(getconnections) ~= "function" then
		return
	end

	local ok, conns = pcall(getconnections, remote.OnClientEvent)
	if not ok or type(conns) ~= "table" then
		return
	end

	for _, conn in ipairs(conns) do
		local fn = conn.Function
		if conn.Enabled and type(fn) == "function" and type(conn.Disable) == "function" then
			local src = debug.info(fn, "s")
			if type(src) == "string" and string.find(src, "Animate", 1, true) then
				if pcall(conn.Disable, conn) then
					table.insert(suppressedCharacterConns, {
						conn = conn,
						fn = fn,
					})
				end
			end
		end
	end
end

local function onCharacterEventProxy(...)
	for _, filterFn in pairs(characterEventFilters) do
		if type(filterFn) == "function" then
			local ok, shouldBlock = pcall(filterFn, ...)
			if ok and shouldBlock == true then
				return
			end
		end
	end

	for _, entry in ipairs(suppressedCharacterConns) do
		if type(entry.fn) == "function" then
			pcall(entry.fn, ...)
		end
	end
end

---Register or unregister a CharacterEvent.OnClientEvent filter for Animate.
function Services.setCharacterEventFilter(id, filterFn)
	characterEventFilters[id] = (type(filterFn) == "function") and filterFn or nil

	local hasFilters = next(characterEventFilters) ~= nil
	local remote = Services.getCharacterEvent()

	if not hasFilters then
		if characterEventProxyConn then
			characterEventProxyConn:Disconnect()
			characterEventProxyConn = nil
		end
		if characterEventRespawnConn then
			characterEventRespawnConn:Disconnect()
			characterEventRespawnConn = nil
		end
		restoreSuppressedCharacterConns()
		return
	end

	if not remote then
		return
	end

	suppressAnimateCharacterConns(remote)

	if not characterEventProxyConn then
		characterEventProxyConn = remote.OnClientEvent:Connect(onCharacterEventProxy)
	end

	if not characterEventRespawnConn and localPlayer then
		characterEventRespawnConn = localPlayer.CharacterAdded:Connect(function()
			task.delay(0.6, function()
				if next(characterEventFilters) ~= nil then
					suppressAnimateCharacterConns(Services.getCharacterEvent())
				end
			end)
			task.delay(2, function()
				if next(characterEventFilters) ~= nil then
					suppressAnimateCharacterConns(Services.getCharacterEvent())
				end
			end)
		end)
	end
end

---Register or clear a callback invoked when a shot targets a player.
function Services.setShotTargetListener(fn)
	shotTargetListener = (type(fn) == "function") and fn or nil
end

---Notify the registered target listener about a shot target player.
function Services.notifyShotTarget(player)
	if shotTargetListener and player then
		pcall(shotTargetListener, player)
	end
end

---Return normalized player role ("Police", "Criminal", "Civilian") or nil.
function Services.getPlayerRole(player)
	local target = player or localPlayer
	if not target then
		return nil
	end

	local rawRole = target:GetAttribute("RRRole")
	if rawRole == nil and target.Team then
		rawRole = target.Team.Name
	end
	if type(rawRole) ~= "string" then
		return nil
	end

	local lowered = string.lower(rawRole)
	if lowered == "police" then
		return "Police"
	elseif lowered == "criminal" then
		return "Criminal"
	elseif lowered == "civilian" then
		return "Civilian"
	end
	return rawRole
end

---Return true when the player is alive but knocked down.
function Services.isPlayerDowned(player)
	local character = Services.getCharacter(player)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid") or nil
	if not humanoid or humanoid.Health <= 0 then
		return false
	end

	return humanoid.Health <= 1 or character:GetAttribute("KnockedBy") ~= nil
end

---Register or unregister a GunFeel.computeShot hook so modules compose cleanly.
function Services.setComputeShotHook(id, hookTable)
	local gunFeel = Services.getGunFeel()
	if not gunFeel then
		return
	end

	computeShotHooks[id] = hookTable

	local ordered = {}
	for _, entry in pairs(computeShotHooks) do
		if type(entry) == "table" then
			table.insert(ordered, entry)
		end
	end

	if #ordered == 0 then
		if origComputeShot then
			gunFeel.computeShot = origComputeShot
			origComputeShot = nil
		end
		return
	end

	table.sort(ordered, function(a, b)
		return (a.priority or 0) < (b.priority or 0)
	end)

	if not origComputeShot then
		origComputeShot = gunFeel.computeShot
	end

	gunFeel.computeShot = function(...)
		local args = { ... }
		for _, entry in ipairs(ordered) do
			if type(entry.before) == "function" then
				entry.before(args)
			end
		end

		local shot = origComputeShot(table.unpack(args, 1, 6))

		for _, entry in ipairs(ordered) do
			if type(entry.after) == "function" then
				entry.after(shot, args)
			end
		end

		return shot
	end
end

---Return the RobRushWeapons.GunFeel module table if available.
function Services.getGunFeel()
	if gunFeelCache then
		return gunFeelCache
	end

	local weaponsFolder = replicatedStorage:WaitForChild("RobRushWeapons", 10)
	local gunFeelModule = weaponsFolder and weaponsFolder:WaitForChild("GunFeel", 10) or nil
	if not gunFeelModule or not gunFeelModule:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, gunFeelModule)
	if ok and type(mod) == "table" then
		gunFeelCache = mod
		return mod
	end

	return nil
end

---Return the local player instance.
function Services.getPlayer()
	return localPlayer
end

---Return the character model for the given or local player.
function Services.getCharacter(player)
	local target = player or localPlayer
	return target and target.Character or nil
end

---Return the Humanoid for the given or local player.
function Services.getHumanoid(player)
	local character = Services.getCharacter(player)
	return character and character:FindFirstChildOfClass("Humanoid") or nil
end

---Return the HumanoidRootPart for the given or local player.
function Services.getRootPart(player)
	local character = Services.getCharacter(player)
	return character and character:FindFirstChild("HumanoidRootPart") or nil
end

---Return all current players in the server.
function Services.getPlayers()
	return playersService:GetPlayers()
end

---Resolve a safe GUI container parent for executor environments.
function Services.getGuiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end

	local okCore = pcall(function()
		return coreGui.Name
	end)
	if okCore then
		return coreGui
	end

	return localPlayer:WaitForChild("PlayerGui")
end

---Fetch URL contents using the executor request function when available.
function Services.httpGet(url)
	local requestFn = request or http_request or (syn and syn.request)
	if type(requestFn) == "function" then
		local ok, response = pcall(requestFn, {
			Url = url,
			Method = "GET",
		})
		if ok and type(response) == "table" and type(response.Body) == "string" and response.Body ~= "" then
			return response.Body
		end
	end

	return game:HttpGet(url, true)
end

return Services
