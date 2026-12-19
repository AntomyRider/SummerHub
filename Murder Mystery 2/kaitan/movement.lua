-- Module table.
local Movement = {}

-- Constants.
local DEFAULT_SPEED = 60

-- Services.
local playersService = game:GetService("Players")
local tweenService = game:GetService("TweenService")
local runService = game:GetService("RunService")

-- State.
local localPlayer = playersService.LocalPlayer
local activeTween = nil
local stabilizeConn = nil

---Resolve target into a CFrame.
---@param target CFrame | Vector3 | BasePart | Model
---@return CFrame | nil
local function resolveTargetCFrame(target)
	local targetType = typeof(target)
	if targetType == "CFrame" then
		return target
	elseif targetType == "Vector3" then
		return CFrame.new(target)
	elseif targetType == "Instance" then
		if target:IsA("BasePart") then
			return target.CFrame
		elseif target:IsA("Model") then
			return target:GetPivot()
		end
	end
	return nil
end

---Stop active tween and clear stabilization connection.
function Movement.stop()
	if stabilizeConn then
		stabilizeConn:Disconnect()
		stabilizeConn = nil
	end

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	local character = localPlayer and localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

---Tween the local player steadily to target at the given speed.
---@param target CFrame | Vector3 | BasePart | Model
---@param speed number | nil
---@param shouldAbort function | nil
---@return boolean
function Movement.tweenTo(target, speed, shouldAbort)
	local targetCFrame = resolveTargetCFrame(target)
	if not targetCFrame then
		return false
	end

	local character = localPlayer and localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return false
	end

	Movement.stop()

	local moveSpeed = (type(speed) == "number" and speed > 0) and speed or DEFAULT_SPEED
	local distance = (targetCFrame.Position - rootPart.Position).Magnitude
	if distance <= 0.5 then
		return true
	end

	local duration = distance / moveSpeed
	local completed = false
	local aborted = false

	-- Keep character noclipped and velocity zeroed so physics does not jitter the tween.
	stabilizeConn = runService.Stepped:Connect(function()
		if not character.Parent or not rootPart.Parent or humanoid.Health <= 0 then
			aborted = true
			return
		end

		for _, part in ipairs(character:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
			end
		end

		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end)

	local tween = tweenService:Create(rootPart, TweenInfo.new(duration, Enum.EasingStyle.Linear), {
		CFrame = targetCFrame,
	})
	activeTween = tween

	local doneConn
	doneConn = tween.Completed:Connect(function(playbackState)
		if playbackState == Enum.PlaybackState.Completed then
			completed = true
		else
			aborted = true
		end
	end)

	tween:Play()

	while not completed and not aborted do
		if type(shouldAbort) == "function" and shouldAbort() then
			aborted = true
			break
		end
		task.wait()
	end

	if doneConn then
		doneConn:Disconnect()
	end

	Movement.stop()
	return completed
end

return Movement
