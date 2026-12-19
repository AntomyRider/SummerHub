-- Module table.
local WorkspaceHelper = {}

-- Services.
local playersService = game:GetService("Players")
local workspaceService = game:GetService("Workspace")

-- State.
local localPlayer = playersService.LocalPlayer

---Locate CoinContainer under Workplace or any active map model.
---@return Instance | nil
local function findCoinContainer()
	local workplace = workspaceService:FindFirstChild("Workplace")
	local container = workplace and workplace:FindFirstChild("CoinContainer")
	if container then
		return container
	end

	-- Fallback for maps placed directly under Workspace.
	for _, child in ipairs(workspaceService:GetChildren()) do
		local found = child:FindFirstChild("CoinContainer")
		if found then
			return found
		end
	end

	return nil
end

---Find the nearest Coin_Server part in CoinContainer.
---@return BasePart | nil
function WorkspaceHelper.getCoin()
	local container = findCoinContainer()
	if not container then
		return nil
	end

	local character = localPlayer and localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local rootPos = rootPart and rootPart.Position

	local nearestCoin = nil
	local nearestDist = math.huge

	for _, child in ipairs(container:GetChildren()) do
		if child.Name == "Coin_Server" and child:IsA("BasePart") then
			if not rootPos then
				return child
			end

			local dist = (child.Position - rootPos).Magnitude
			if dist < nearestDist then
				nearestDist = dist
				nearestCoin = child
			end
		end
	end

	return nearestCoin
end

return WorkspaceHelper
