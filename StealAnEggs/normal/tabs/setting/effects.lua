return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Setting = ctx.Setting
	local state = ctx.state
	local CHUNK_SIZE = ctx.CHUNK_SIZE

	local ReplicatedStorage = services.ReplicatedStorage

	local INVISIBLE_SEQ = NumberSequence.new(1)
	local EGG_ROOT_FOLDERS = {
		PlacedEggRenders = true,
		AreaEggSlotsClient = true,
		CrystalEggHolders = true,
		Eggs = true,
	}

	local eggFxToken = 0

	local function makeWeakMap()
		return setmetatable({}, { __mode = "k" })
	end

	local savedVfx = makeWeakMap()
	local savedExplosions = makeWeakMap()
	local savedOrbs = makeWeakMap()
	local savedTemplates = makeWeakMap()

	local function isVfxClass(inst)
		return inst:IsA("ParticleEmitter")
			or inst:IsA("Trail")
			or inst:IsA("Beam")
			or inst:IsA("Fire")
			or inst:IsA("Smoke")
			or inst:IsA("Sparkles")
			or inst:IsA("Light")
			or inst:IsA("Highlight")
	end

	local function isEggRelated(inst)
		if not inst then
			return false
		end
		local name = inst.Name
		if name == "EnergyOrb" or name == "ReadyEggPulseHighlight" then
			return true
		end

		local cur = inst
		while cur and cur ~= workspace do
			if cur.Parent == workspace and EGG_ROOT_FOLDERS[cur.Name] then
				return true
			end
			if cur.Name == "FX" and cur.Parent and cur.Parent.Name == "Hitbox" then
				return true
			end
			local lower = string.lower(cur.Name)
			if string.find(lower, "egg", 1, true) or string.find(lower, "mutationvfx", 1, true) then
				return true
			end
			cur = cur.Parent
		end

		return false
	end

	local function suppressVfx(inst, isEgg)
		if not inst then
			return
		end

		if inst:IsA("Explosion") then
			if savedExplosions[inst] == nil then
				savedExplosions[inst] = {
					visible = inst.Visible,
					isEgg = isEgg,
				}
			elseif isEgg then
				savedExplosions[inst].isEgg = true
			end
			pcall(function()
				inst.Visible = false
			end)
			return
		end

		if inst:IsA("BasePart") and inst.Name == "EnergyOrb" then
			local entry = savedOrbs[inst]
			if not entry then
				entry = {
					transparency = inst.Transparency,
					conn = nil,
				}
				savedOrbs[inst] = entry
			end
			pcall(function()
				inst.Transparency = 1
			end)
			if not entry.conn then
				entry.conn = inst:GetPropertyChangedSignal("Transparency"):Connect(function()
					if (state.boostActive or state.eggFxActive) and inst.Transparency ~= 1 then
						pcall(function()
							inst.Transparency = 1
						end)
					end
				end)
			end
			return
		end

		if not isVfxClass(inst) then
			return
		end

		local isParticle = inst:IsA("ParticleEmitter")
		local entry = savedVfx[inst]
		if not entry then
			entry = {
				enabled = inst.Enabled,
				rate = isParticle and inst.Rate or nil,
				transparency = isParticle and inst.Transparency or nil,
				isEgg = isEgg,
				conns = {},
			}
			savedVfx[inst] = entry
		elseif isEgg then
			entry.isEgg = true
		end

		pcall(function()
			inst.Enabled = false
			if isParticle then
				inst.Rate = 0
				inst.Transparency = INVISIBLE_SEQ
			end
		end)
		if isParticle or inst:IsA("Trail") then
			pcall(inst.Clear, inst)
		end

		if #entry.conns == 0 then
			table.insert(entry.conns, inst:GetPropertyChangedSignal("Enabled"):Connect(function()
				if (state.boostActive or (state.eggFxActive and entry.isEgg)) and inst.Enabled then
					pcall(function()
						inst.Enabled = false
					end)
					if isParticle or inst:IsA("Trail") then
						pcall(inst.Clear, inst)
					end
				end
			end))
			if isParticle then
				table.insert(entry.conns, inst:GetPropertyChangedSignal("Rate"):Connect(function()
					if (state.boostActive or (state.eggFxActive and entry.isEgg)) and inst.Rate ~= 0 then
						pcall(function()
							inst.Rate = 0
						end)
					end
				end))
				table.insert(entry.conns, inst:GetPropertyChangedSignal("Transparency"):Connect(function()
					if (state.boostActive or (state.eggFxActive and entry.isEgg)) and inst.Transparency ~= INVISIBLE_SEQ then
						pcall(function()
							inst.Transparency = INVISIBLE_SEQ
						end)
					end
				end))
			end
		end
	end

	local function saveAndDisableTemplate(inst)
		local isParticle = inst:IsA("ParticleEmitter")
		if savedTemplates[inst] == nil then
			savedTemplates[inst] = {
				enabled = inst.Enabled,
				rate = isParticle and inst.Rate or nil,
				transparency = isParticle and inst.Transparency or nil,
			}
		end
		pcall(function()
			inst.Enabled = false
			if isParticle then
				inst.Rate = 0
				inst.Transparency = INVISIBLE_SEQ
			end
		end)
	end

	local function applyEggTemplates(disable)
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local particles = assets and assets:FindFirstChild("Particles")
		if not particles then
			return
		end

		if disable then
			for _, child in ipairs(particles:GetChildren()) do
				local lower = string.lower(child.Name)
				if child.Name == "EggRarityVFX"
					or child.Name == "Egg Open"
					or child.Name == "Sparkles"
					or string.find(lower, "egg", 1, true)
					or string.find(lower, "mutationvfx", 1, true)
				then
					if isVfxClass(child) then
						saveAndDisableTemplate(child)
					end
					for _, desc in ipairs(child:GetDescendants()) do
						if isVfxClass(desc) then
							saveAndDisableTemplate(desc)
						end
					end
				end
			end
		elseif not state.boostActive and not state.eggFxActive then
			for inst, orig in pairs(savedTemplates) do
				pcall(function()
					inst.Enabled = orig.enabled
					if inst:IsA("ParticleEmitter") then
						if orig.rate ~= nil then
							inst.Rate = orig.rate
						end
						if orig.transparency ~= nil then
							inst.Transparency = orig.transparency
						end
					end
				end)
				savedTemplates[inst] = nil
			end
		end
	end

	local function restoreVfx(onlyNonEgg)
		for inst, entry in pairs(savedVfx) do
			if not (onlyNonEgg and entry.isEgg) then
				if entry.conns then
					for _, conn in ipairs(entry.conns) do
						conn:Disconnect()
					end
					table.clear(entry.conns)
				end
				pcall(function()
					inst.Enabled = entry.enabled
					if inst:IsA("ParticleEmitter") then
						if entry.rate ~= nil then
							inst.Rate = entry.rate
						end
						if entry.transparency ~= nil then
							inst.Transparency = entry.transparency
						end
					end
				end)
				savedVfx[inst] = nil
			end
		end

		for inst, entry in pairs(savedExplosions) do
			if not (onlyNonEgg and entry.isEgg) then
				pcall(function()
					inst.Visible = entry.visible
				end)
				savedExplosions[inst] = nil
			end
		end

		if not onlyNonEgg then
			for inst, entry in pairs(savedOrbs) do
				if entry.conn then
					entry.conn:Disconnect()
					entry.conn = nil
				end
				pcall(function()
					inst.Transparency = entry.transparency
				end)
				savedOrbs[inst] = nil
			end
		end
	end

	local function sweepEggFoldersNow()
		for folderName in pairs(EGG_ROOT_FOLDERS) do
			local folder = workspace:FindFirstChild(folderName)
			if folder then
				for _, d in ipairs(folder:GetDescendants()) do
					suppressVfx(d, true)
				end
			end
		end
	end

	local function processWorkspaceForEggFx(myToken)
		task.spawn(function()
			local descendants = workspace:GetDescendants()
			for i, inst in ipairs(descendants) do
				if not state.eggFxActive or eggFxToken ~= myToken then
					return
				end
				if isEggRelated(inst) then
					suppressVfx(inst, true)
				end
				if i % CHUNK_SIZE == 0 then
					task.wait()
				end
			end
		end)
	end

	-- Hide Egg Effects (Standalone)
	function Setting.startHideEggEffects()
		state.eggFxActive = true
		eggFxToken += 1
		local myToken = eggFxToken

		applyEggTemplates(true)
		sweepEggFoldersNow()
		ctx.ensureWorkspaceWatcher()
		processWorkspaceForEggFx(myToken)
	end

	function Setting.stopHideEggEffects()
		state.eggFxActive = false
		eggFxToken += 1

		ctx.ensureWorkspaceWatcher()
		if not state.boostActive then
			restoreVfx(false)
			applyEggTemplates(false)
		end
	end

	function Setting.setHideEggEffects(stateVal)
		local enabled = stateVal == true
		config.save("hideEggEffects", enabled)
		if enabled then
			Setting.startHideEggEffects()
		else
			Setting.stopHideEggEffects()
		end
	end

	return {
		isVfxClass = isVfxClass,
		isEggRelated = isEggRelated,
		suppressVfx = suppressVfx,
		restoreVfx = restoreVfx,
		applyEggTemplates = applyEggTemplates,
		sweepEggFoldersNow = sweepEggFoldersNow,
	}
end
