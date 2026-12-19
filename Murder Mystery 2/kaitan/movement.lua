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
local holdVelocity = nil
local activeHumanoid = nil

---Resolve target into a Vector3 position.
---@param target CFrame | Vector3 | BasePart | Model
---@return Vector3 | nil
local function resolveTargetPosition(target)
	local targetType = typeof(target)
	if targetType == "Vector3" then
		return target
	elseif targetType == "CFrame" then
		return target.Position
	elseif targetType == "Instance" then
		if target:IsA("BasePart") then
			return target.Position
		elseif target:IsA("Model") then
			return target:GetPivot().Position
		end
	end
	return nil
end

---Stop active tween and clear stabilization state.
function Movement.stop()
	if stabilizeConn then
		stabilizeConn:Disconnect()
		stabilizeConn = nil
	end

	if activeTween then
		activeTween:Cancel()
		activeTween = nil
	end

	if holdVelocity then
		holdVelocity:Destroy()
		holdVelocity = nil
	end

	if activeHumanoid and activeHumanoid.Parent then
		activeHumanoid.PlatformStand = false
	end
	activeHumanoid = nil

	local character = localPlayer and localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if rootPart then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
end

---Tween the local player steadily to target position at the given speed.
---@param target CFrame | Vector3 | BasePart | Model
---@param speed number | nil
---@param shouldAbort function | nil
---@return boolean
function Movement.tweenTo(target, speed, shouldAbort)
	local targetPos = resolveTargetPosition(target)
	if not targetPos then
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
	local distance = (targetPos - rootPart.Position).Magnitude
	if distance <= 0.5 then
		return true
	end

	local duration = distance / moveSpeed
	local completed = false
	local aborted = false

	-- Lock physics and keep character upright so gravity or humanoid forces do not fight the tween.
	activeHumanoid = humanoid
	humanoid.PlatformStand = true

	holdVelocity = Instance.new("BodyVelocity")
	holdVelocity.Velocity = Vector3.zero
	holdVelocity.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
	holdVelocity.Parent = rootPart

	-- Keep character noclipped and velocity zeroed during each physics step.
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
		CFrame = CFrame.new(targetPos),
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
