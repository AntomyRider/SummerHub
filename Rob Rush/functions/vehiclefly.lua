return function(services)
	-- Constants.
	local DEFAULT_SPEED = 100
	local MIN_SPEED = 30
	local MAX_SPEED = 300
	local FORCE_NAME = "RobRush_VehicleFly"

	-- State.
	local VehicleFly = {}
	local enabled = false
	local speed = DEFAULT_SPEED
	local activeCar = nil
	local activeChassis = nil
	local flyAttachment = nil
	local linearVelocity = nil
	local alignOrientation = nil
	local renderConn = nil

	local userInputService = services.UserInputService

	local function clearConstraints()
		if linearVelocity then
			linearVelocity:Destroy()
			linearVelocity = nil
		end
		if alignOrientation then
			alignOrientation:Destroy()
			alignOrientation = nil
		end
		if flyAttachment then
			flyAttachment:Destroy()
			flyAttachment = nil
		end
		activeCar = nil
		activeChassis = nil
	end

	local function getDrivenCar()
		local humanoid = services.getHumanoid()
		local seat = humanoid and humanoid.SeatPart or nil
		if not seat or seat.Name ~= "DriverSeat" then
			return nil, nil
		end

		local car = seat.Parent
		if not car or not car:IsA("Model") then
			return nil, nil
		end

		local chassis = car:FindFirstChild("Chassis") or car.PrimaryPart or seat
		if not chassis or not chassis:IsA("BasePart") then
			return nil, nil
		end

		return car, chassis
	end

	local function ensureConstraints(car, chassis)
		if activeCar == car and activeChassis == chassis and linearVelocity and alignOrientation and flyAttachment and flyAttachment.Parent == chassis then
			return
		end

		clearConstraints()

		local att = Instance.new("Attachment")
		att.Name = FORCE_NAME .. "_Att"
		att.Parent = chassis

		local lv = Instance.new("LinearVelocity")
		lv.Name = FORCE_NAME .. "_Vel"
		lv.Attachment0 = att
		lv.RelativeTo = Enum.ActuatorRelativeTo.World
		lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
		lv.MaxForce = math.huge
		lv.VectorVelocity = Vector3.zero
		lv.Parent = chassis

		local ao = Instance.new("AlignOrientation")
		ao.Name = FORCE_NAME .. "_Rot"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = att
		ao.MaxTorque = math.huge
		ao.Responsiveness = 25
		ao.CFrame = chassis.CFrame
		ao.Parent = chassis

		activeCar = car
		activeChassis = chassis
		flyAttachment = att
		linearVelocity = lv
		alignOrientation = ao
	end

	-- Steer purely with WASD relative to the camera look direction (no Space/Q needed).
	local function stepVehicleFly()
		if not enabled then
			return
		end

		local car, chassis = getDrivenCar()
		if not car or not chassis then
			if activeCar then
				clearConstraints()
			end
			return
		end

		local camera = services.Workspace and services.Workspace.CurrentCamera or nil
		if not camera then
			return
		end

		ensureConstraints(car, chassis)

		local camCF = camera.CFrame
		local moveDir = Vector3.zero

		if not userInputService:GetFocusedTextBox() then
			if userInputService:IsKeyDown(Enum.KeyCode.W) then
				moveDir += camCF.LookVector
			end
			if userInputService:IsKeyDown(Enum.KeyCode.S) then
				moveDir -= camCF.LookVector
			end
			if userInputService:IsKeyDown(Enum.KeyCode.D) then
				moveDir += camCF.RightVector
			end
			if userInputService:IsKeyDown(Enum.KeyCode.A) then
				moveDir -= camCF.RightVector
			end
		end

		if moveDir.Magnitude > 0.01 then
			linearVelocity.VectorVelocity = moveDir.Unit * speed
		else
			linearVelocity.VectorVelocity = Vector3.zero
		end

		-- Match car heading smoothly to the camera yaw while keeping it level.
		local flatLook = Vector3.new(camCF.LookVector.X, 0, camCF.LookVector.Z)
		if flatLook.Magnitude > 0.01 then
			local pos = chassis.Position
			alignOrientation.CFrame = CFrame.lookAt(pos, pos + flatLook.Unit)
		end

		chassis.AssemblyAngularVelocity = Vector3.zero
	end

	---Enable camera-steered Vehicle Fly (WASD only).
	function VehicleFly.enable()
		if enabled then
			return
		end
		enabled = true

		if services.RunService and not renderConn then
			renderConn = services.RunService.RenderStepped:Connect(stepVehicleFly)
		end
	end

	---Disable Vehicle Fly and restore normal car physics.
	function VehicleFly.disable()
		enabled = false
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		clearConstraints()
	end

	---Toggle Vehicle Fly state.
	function VehicleFly.setEnabled(state)
		if state == true then
			VehicleFly.enable()
		else
			VehicleFly.disable()
		end
	end

	---Return whether Vehicle Fly is currently enabled.
	function VehicleFly.isEnabled()
		return enabled
	end

	---Set Vehicle Fly speed (clamped between 30 and 300).
	function VehicleFly.setSpeed(value)
		local num = tonumber(value)
		if num then
			speed = math.clamp(num, MIN_SPEED, MAX_SPEED)
		end
	end

	---Clean up constraints and loops on shutdown.
	function VehicleFly.destroy()
		VehicleFly.disable()
	end

	return VehicleFly
end
