return function(services, config, import)
	local Setting = {}
	local state = {
		boostActive = false,
		eggFxActive = false,
	}

	local workspaceDescConn = nil

	local ctx = {
		services = services,
		config = config,
		Setting = Setting,
		state = state,
		CHUNK_SIZE = 1500,
	}

	function ctx.ensureWorkspaceWatcher()
		if state.boostActive or state.eggFxActive then
			if not workspaceDescConn then
				workspaceDescConn = workspace.DescendantAdded:Connect(function(inst)
					local isEgg = ctx.effects.isEggRelated(inst)
					if state.boostActive then
						ctx.performance.applyClayToInstance(inst)
						ctx.effects.suppressVfx(inst, isEgg)
					elseif state.eggFxActive and isEgg then
						ctx.effects.suppressVfx(inst, true)
					end

					if isEgg and (inst:IsA("Model") or inst:IsA("Attachment") or inst:IsA("Folder")) then
						for _, d in ipairs(inst:GetDescendants()) do
							if state.boostActive then
								ctx.performance.applyClayToInstance(d)
							end
							ctx.effects.suppressVfx(d, true)
						end
					end
				end)
			end
		elseif workspaceDescConn then
			workspaceDescConn:Disconnect()
			workspaceDescConn = nil
		end
	end

	ctx.effects = import("tabs/setting/effects.lua")(ctx)
	ctx.performance = import("tabs/setting/performance.lua")(ctx)

	return Setting
end
