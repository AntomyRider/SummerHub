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
}

local gunFeelCache = nil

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
