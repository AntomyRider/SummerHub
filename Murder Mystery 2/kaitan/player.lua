-- Module table.
local Player = {}

-- Constants.
local SCAN_COOLDOWN = 1

-- Services.
local playersService = game:GetService("Players")

-- State.
local localPlayer = playersService.LocalPlayer
local cachedWaitingLabel = nil
local lastScanTime = 0

---Check whether a GUI object and all its ancestor containers are visible.
---@param obj Instance
---@return boolean
local function isGuiVisible(obj)
	local current = obj
	while current do
		if current:IsA("GuiObject") then
			if not current.Visible then
				return false
			end
		elseif current:IsA("LayerCollector") then
			return current.Enabled
		end
		current = current.Parent
	end
	return false
end

---Check whether a GUI label displays the waiting turn message.
---@param obj Instance
---@return boolean
local function isWaitingText(obj)
	if not (obj:IsA("TextLabel") or obj:IsA("TextButton")) then
		return false
	end
	return string.find(string.lower(obj.Text), "wait for your turn", 1, true) ~= nil
end

---Locate and cache the waiting turn label under MainGUI.
---@param mainGui Instance
---@return Instance | nil
local function findWaitingLabel(mainGui)
	if cachedWaitingLabel and cachedWaitingLabel:IsDescendantOf(mainGui) then
		return cachedWaitingLabel
	end

	local now = os.clock()
	if now - lastScanTime < SCAN_COOLDOWN then
		return nil
	end
	lastScanTime = now

	for _, desc in ipairs(mainGui:GetDescendants()) do
		if isWaitingText(desc) then
			cachedWaitingLabel = desc
			return desc
		end
	end

	return nil
end

---Check whether the local player is currently in an active round.
---@return boolean
function Player.inGame()
	local character = localPlayer and localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return false
	end

	local playerGui = localPlayer:FindFirstChild("PlayerGui")
	local mainGui = playerGui and playerGui:FindFirstChild("MainGUI")
	if mainGui then
		local waitingLabel = findWaitingLabel(mainGui)
		if waitingLabel and isWaitingText(waitingLabel) and isGuiVisible(waitingLabel) then
			return false
		end

		local gameFrame = mainGui:FindFirstChild("Game")
		if gameFrame then
			local waiting = gameFrame:FindFirstChild("Waiting")
			if waiting and waiting:IsA("GuiObject") and isGuiVisible(waiting) then
				return false
			end

			local coinBags = gameFrame:FindFirstChild("CoinBags")
			if coinBags and coinBags:IsA("GuiObject") then
				return isGuiVisible(coinBags)
			end
		end
	end

	-- Fallback check for round weapons when MainGUI structure is unavailable.
	local backpack = localPlayer:FindFirstChild("Backpack")
	if character:FindFirstChild("Knife") or character:FindFirstChild("Gun") then
		return true
	end
	if backpack and (backpack:FindFirstChild("Knife") or backpack:FindFirstChild("Gun")) then
		return true
	end

	return false
end

return Player
