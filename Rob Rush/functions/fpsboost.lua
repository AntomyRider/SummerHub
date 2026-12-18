return function(services)
	-- Constants.
	local CHUNK_SIZE = 80
	local FRAME_BUDGET = 0.0025

	-- State.
	local FpsBoost = {}
	local enabled = false
	local boostToken = 0
	local savedEnv = nil
	local lightingChildConn = nil
	local lightingShadowsConn = nil
	local workspaceDescConn = nil
	local pendingQueue = {}

	local function makeWeakMap()
		return setmetatable({}, { __mode = "k" })
	end

	local savedParts = makeWeakMap()
	local savedVfx = makeWeakMap()
	local savedTextures = makeWeakMap()
	local savedSurfaceAppearances = {}
	local savedPostEffects = makeWeakMap()
	local savedAtmospheres = makeWeakMap()
	local savedClouds = makeWeakMap()

	local lighting = services.Lighting
	local materialService = services.MaterialService

	local function safeGetHidden(inst, prop)
		if not inst then
			return false, nil
		end
		if type(gethiddenproperty) == "function" then
			local ok, val = pcall(gethiddenproperty, inst, prop)
			if ok then
				return true, val
			end
		end
		return pcall(function()
			return inst[prop]
		end)
	end

	local function safeSetHidden(inst, prop, val)
		if not inst then
			return false
		end
		if type(sethiddenproperty) == "function" then
			local ok = pcall(sethiddenproperty, inst, prop, val)
			if ok then
				return true
			end
		end
		return pcall(function()
			inst[prop] = val
		end)
	end

	local function isVfxInstance(inst)
		return inst:IsA("ParticleEmitter")
			or inst:IsA("Trail")
			or inst:IsA("Beam")
			or inst:IsA("Fire")
			or inst:IsA("Smoke")
			or inst:IsA("Sparkles")
			or inst:IsA("Light")
	end

	local function isPlayerCharacterDescendant(inst)
		for _, player in ipairs(services.getPlayers()) do
			local char = services.getCharacter(player)
			if char and inst:IsDescendantOf(char) then
				return true
			end
		end
		return false
	end

	local function applyToInstance(inst)
		if not inst or not inst.Parent or inst.Name == "RobRush_BulletTracer" then
			return
		end

		if inst:IsA("BasePart") and not inst:IsA("Terrain") then
			if savedParts[inst] == nil then
				local entry = {
					Material = inst.Material,
					MaterialVariant = inst.MaterialVariant,
					Reflectance = inst.Reflectance,
					CastShadow = inst.CastShadow,
				}
				if inst:IsA("MeshPart") then
					local okFid, fidelity = pcall(function()
						return inst.RenderFidelity
					end)
					if okFid then
						entry.RenderFidelity = fidelity
					end
					local okTex, textureId = pcall(function()
						return inst.TextureID
					end)
					if okTex then
						entry.TextureID = textureId
					end
				end
				savedParts[inst] = entry
			end

			pcall(function()
				inst.Material = Enum.Material.SmoothPlastic
				inst.MaterialVariant = ""
				inst.Reflectance = 0
				inst.CastShadow = false
			end)
			if inst:IsA("MeshPart") then
				pcall(function()
					inst.RenderFidelity = Enum.RenderFidelity.Performance
					if not isPlayerCharacterDescendant(inst) then
						inst.TextureID = ""
					end
				end)
			end
		elseif inst:IsA("SurfaceAppearance") then
			if not isPlayerCharacterDescendant(inst) then
				if savedSurfaceAppearances[inst] == nil then
					savedSurfaceAppearances[inst] = inst.Parent
				end
				pcall(function()
					inst.Parent = nil
				end)
			end
		elseif inst:IsA("Decal") or inst:IsA("Texture") then
			if not isPlayerCharacterDescendant(inst) then
				if savedTextures[inst] == nil then
					savedTextures[inst] = inst.Transparency
				end
				pcall(function()
					inst.Transparency = 1
				end)
			end
		elseif isVfxInstance(inst) then
			if savedVfx[inst] == nil then
				savedVfx[inst] = inst.Enabled
			end
			pcall(function()
				inst.Enabled = false
			end)
		end
	end

	local function suppressLightingChild(child)
		if child:IsA("PostEffect") then
			if savedPostEffects[child] == nil then
				savedPostEffects[child] = child.Enabled
			end
			pcall(function()
				child.Enabled = false
			end)
		elseif child:IsA("Atmosphere") then
			if savedAtmospheres[child] == nil then
				savedAtmospheres[child] = child.Density
			end
			pcall(function()
				child.Density = 0
			end)
		end
	end

	local function applyLightingAndTerrainLow()
		local terrain = services.Workspace.Terrain

		if savedEnv == nil then
			local okQual, qualityLevel = pcall(function()
				return settings().Rendering.QualityLevel
			end)
			local okMat, use2022Materials = safeGetHidden(materialService, "Use2022Materials")
			local okDeco, decoration = safeGetHidden(terrain, "Decoration")

			savedEnv = {
				QualityLevel = okQual and qualityLevel or nil,
				GlobalShadows = lighting.GlobalShadows,
				ShadowSoftness = lighting.ShadowSoftness,
				EnvironmentDiffuseScale = lighting.EnvironmentDiffuseScale,
				EnvironmentSpecularScale = lighting.EnvironmentSpecularScale,
				Use2022Materials = okMat and use2022Materials or nil,
				Decoration = okDeco and decoration or nil,
				WaterWaveSize = terrain and terrain.WaterWaveSize or nil,
				WaterWaveSpeed = terrain and terrain.WaterWaveSpeed or nil,
				WaterReflectance = terrain and terrain.WaterReflectance or nil,
				WaterTransparency = terrain and terrain.WaterTransparency or nil,
			}
		end

		pcall(function()
			settings().Rendering.QualityLevel = Enum.QualityLevel.Level01
		end)

		pcall(function()
			lighting.GlobalShadows = false
			lighting.ShadowSoftness = 0
			lighting.EnvironmentDiffuseScale = 0
			lighting.EnvironmentSpecularScale = 0
		end)
		safeSetHidden(materialService, "Use2022Materials", false)

		if terrain then
			safeSetHidden(terrain, "Decoration", false)
			pcall(function()
				terrain.WaterWaveSize = 0
				terrain.WaterWaveSpeed = 0
				terrain.WaterReflectance = 0
				terrain.WaterTransparency = 0
			end)
			for _, child in ipairs(terrain:GetChildren()) do
				if child:IsA("Clouds") then
					if savedClouds[child] == nil then
						savedClouds[child] = child.Enabled
					end
					pcall(function()
						child.Enabled = false
					end)
				end
			end
		end

		for _, child in ipairs(lighting:GetChildren()) do
			suppressLightingChild(child)
		end

		if not lightingChildConn then
			lightingChildConn = lighting.ChildAdded:Connect(function(child)
				if enabled then
					suppressLightingChild(child)
				end
			end)
		end

		if not lightingShadowsConn then
			lightingShadowsConn = lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
				if enabled and lighting.GlobalShadows then
					pcall(function()
						lighting.GlobalShadows = false
					end)
				end
			end)
		end
	end

	local function restoreLightingAndTerrain()
		if lightingChildConn then
			lightingChildConn:Disconnect()
			lightingChildConn = nil
		end
		if lightingShadowsConn then
			lightingShadowsConn:Disconnect()
			lightingShadowsConn = nil
		end

		for inst, origEnabled in pairs(savedPostEffects) do
			pcall(function()
				inst.Enabled = origEnabled
			end)
			savedPostEffects[inst] = nil
		end

		for inst, origDensity in pairs(savedAtmospheres) do
			pcall(function()
				inst.Density = origDensity
			end)
			savedAtmospheres[inst] = nil
		end

		for inst, origEnabled in pairs(savedClouds) do
			pcall(function()
				inst.Enabled = origEnabled
			end)
			savedClouds[inst] = nil
		end

		if savedEnv then
			local env = savedEnv
			savedEnv = nil

			if env.QualityLevel ~= nil then
				pcall(function()
					settings().Rendering.QualityLevel = env.QualityLevel
				end)
			end
			pcall(function()
				lighting.GlobalShadows = env.GlobalShadows
				lighting.ShadowSoftness = env.ShadowSoftness
				if env.EnvironmentDiffuseScale ~= nil then
					lighting.EnvironmentDiffuseScale = env.EnvironmentDiffuseScale
				end
				if env.EnvironmentSpecularScale ~= nil then
					lighting.EnvironmentSpecularScale = env.EnvironmentSpecularScale
				end
			end)
			if env.Use2022Materials ~= nil then
				safeSetHidden(materialService, "Use2022Materials", env.Use2022Materials)
			end

			local terrain = services.Workspace.Terrain
			if terrain then
				if env.Decoration ~= nil then
					safeSetHidden(terrain, "Decoration", env.Decoration)
				end
				pcall(function()
					if env.WaterWaveSize ~= nil then
						terrain.WaterWaveSize = env.WaterWaveSize
					end
					if env.WaterWaveSpeed ~= nil then
						terrain.WaterWaveSpeed = env.WaterWaveSpeed
					end
					if env.WaterReflectance ~= nil then
						terrain.WaterReflectance = env.WaterReflectance
					end
					if env.WaterTransparency ~= nil then
						terrain.WaterTransparency = env.WaterTransparency
					end
				end)
			end
		end
	end

	local function drainPendingQueue()
		if not enabled or #pendingQueue == 0 then
			return
		end

		local frameStart = os.clock()
		local processed = 0
		while enabled and #pendingQueue > 0 do
			local inst = table.remove(pendingQueue)
			applyToInstance(inst)
			processed += 1
			if processed >= CHUNK_SIZE or (os.clock() - frameStart) >= FRAME_BUDGET then
				break
			end
		end
	end

	local function applyWorkspaceGradually(myToken)
		local frameStart = os.clock()
		local processed = 0

		local function stepYield()
			processed += 1
			if processed >= CHUNK_SIZE or (os.clock() - frameStart) >= FRAME_BUDGET then
				task.wait()
				frameStart = os.clock()
				processed = 0
			end
		end

		for _, topChild in ipairs(services.Workspace:GetChildren()) do
			if not enabled or boostToken ~= myToken then
				return
			end

			applyToInstance(topChild)
			stepYield()

			local descendants = topChild:GetDescendants()
			for _, desc in ipairs(descendants) do
				if not enabled or boostToken ~= myToken then
					return
				end
				applyToInstance(desc)
				stepYield()
			end
		end
	end

	local function restoreInstances(myToken)
		local frameStart = os.clock()
		local processed = 0

		local function stepYield()
			processed += 1
			if processed >= CHUNK_SIZE or (os.clock() - frameStart) >= FRAME_BUDGET then
				task.wait()
				frameStart = os.clock()
				processed = 0
			end
		end

		for inst, origParent in pairs(savedSurfaceAppearances) do
			if myToken ~= boostToken then
				return
			end
			if origParent and origParent.Parent then
				pcall(function()
					inst.Parent = origParent
				end)
			end
			savedSurfaceAppearances[inst] = nil
			stepYield()
		end

		for inst, origTransparency in pairs(savedTextures) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Transparency = origTransparency
			end)
			savedTextures[inst] = nil
			stepYield()
		end

		for inst, entry in pairs(savedParts) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Material = entry.Material
				inst.MaterialVariant = entry.MaterialVariant
				inst.Reflectance = entry.Reflectance
				inst.CastShadow = entry.CastShadow
			end)
			if inst:IsA("MeshPart") then
				pcall(function()
					if entry.RenderFidelity ~= nil then
						inst.RenderFidelity = entry.RenderFidelity
					end
					if entry.TextureID ~= nil then
						inst.TextureID = entry.TextureID
					end
				end)
			end
			savedParts[inst] = nil
			stepYield()
		end

		for inst, origEnabled in pairs(savedVfx) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Enabled = origEnabled
			end)
			savedVfx[inst] = nil
			stepYield()
		end
	end

	---Enable FPS Boost (gradual ultra-clay graphics, low lighting/terrain, disable VFX).
	function FpsBoost.enable()
		if enabled then
			return
		end
		enabled = true
		boostToken += 1
		local myToken = boostToken

		applyLightingAndTerrainLow()

		if not workspaceDescConn then
			workspaceDescConn = services.Workspace.DescendantAdded:Connect(function(inst)
				if enabled then
					table.insert(pendingQueue, inst)
				end
			end)
		end

		if services.Threads then
			services.Threads.stop("fpsboost_restore")
			services.Threads.spawn("fpsboost_apply", function()
				applyWorkspaceGradually(myToken)
			end)
			services.Threads.spawnLoop("fpsboost_queue", 0.05, drainPendingQueue)
		else
			task.spawn(function()
				applyWorkspaceGradually(myToken)
			end)
			task.spawn(function()
				while enabled and boostToken == myToken do
					drainPendingQueue()
					task.wait(0.05)
				end
			end)
		end
	end

	---Disable FPS Boost and gradually restore original graphics settings.
	function FpsBoost.disable()
		enabled = false
		boostToken += 1
		local myToken = boostToken
		table.clear(pendingQueue)

		if services.Threads then
			services.Threads.stop("fpsboost_apply")
			services.Threads.stop("fpsboost_queue")
		end

		if workspaceDescConn then
			workspaceDescConn:Disconnect()
			workspaceDescConn = nil
		end

		restoreLightingAndTerrain()

		if services.Threads then
			services.Threads.spawn("fpsboost_restore", function()
				restoreInstances(myToken)
			end)
		else
			task.spawn(function()
				restoreInstances(myToken)
			end)
		end
	end

	---Toggle FPS Boost state.
	function FpsBoost.setEnabled(state)
		if state == true then
			FpsBoost.enable()
		else
			FpsBoost.disable()
		end
	end

	---Return whether FPS Boost is currently enabled.
	function FpsBoost.isEnabled()
		return enabled
	end

	---Restore graphics settings on cleanup.
	function FpsBoost.destroy()
		FpsBoost.disable()
	end

	return FpsBoost
end
