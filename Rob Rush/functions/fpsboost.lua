return function(services)
	-- Constants.
	local CHUNK_SIZE = 250

	-- State.
	local FpsBoost = {}
	local enabled = false
	local boostToken = 0
	local savedEnv = nil
	local lightingChildConn = nil
	local lightingShadowsConn = nil
	local workspaceDescConn = nil

	local surfaceStash = Instance.new("Folder")
	surfaceStash.Name = "RobRushSurfaceStash"

	local function makeWeakMap()
		return setmetatable({}, { __mode = "k" })
	end

	local savedParts = makeWeakMap()
	local savedMeshes = makeWeakMap()
	local savedDecals = makeWeakMap()
	local savedSurfaceAppearances = makeWeakMap()
	local savedVfx = makeWeakMap()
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

	local function applyToInstance(inst)
		if not inst then
			return
		end

		if inst:IsA("BasePart") and not inst:IsA("Terrain") then
			if savedParts[inst] == nil then
				local entry = {
					Material = inst.Material,
					Reflectance = inst.Reflectance,
					CastShadow = inst.CastShadow,
				}
				if inst:IsA("MeshPart") then
					local okTex, texId = pcall(function()
						return inst.TextureID
					end)
					if okTex then
						entry.TextureID = texId
					end
					local okFid, fidelity = pcall(function()
						return inst.RenderFidelity
					end)
					if okFid then
						entry.RenderFidelity = fidelity
					end
				end
				savedParts[inst] = entry
			end

			pcall(function()
				inst.Material = Enum.Material.SmoothPlastic
				inst.Reflectance = 0
				inst.CastShadow = false
			end)
			if inst:IsA("MeshPart") then
				pcall(function()
					inst.TextureID = ""
				end)
				pcall(function()
					inst.RenderFidelity = Enum.RenderFidelity.Performance
				end)
			end
		elseif inst:IsA("SpecialMesh") then
			if savedMeshes[inst] == nil then
				local okTex, texId = pcall(function()
					return inst.TextureId
				end)
				if okTex then
					savedMeshes[inst] = { TextureId = texId }
				end
			end
			pcall(function()
				inst.TextureId = ""
			end)
		elseif inst:IsA("Decal") or inst:IsA("Texture") then
			if savedDecals[inst] == nil then
				savedDecals[inst] = inst.Transparency
			end
			pcall(function()
				inst.Transparency = 1
			end)
		elseif inst:IsA("SurfaceAppearance") then
			local origParent = inst.Parent
			if origParent and origParent ~= surfaceStash then
				if savedSurfaceAppearances[inst] == nil then
					savedSurfaceAppearances[inst] = origParent
					pcall(function()
						origParent.Destroying:Once(function()
							if savedSurfaceAppearances[inst] == origParent then
								savedSurfaceAppearances[inst] = nil
								if inst.Parent == surfaceStash then
									inst:Destroy()
								end
							end
						end)
					end)
				end
				pcall(function()
					inst.Parent = surfaceStash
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
				savedAtmospheres[child] = {
					Density = child.Density,
					Glare = child.Glare,
					Haze = child.Haze,
				}
			end
			pcall(function()
				child.Density = 0
				child.Glare = 0
				child.Haze = 0
			end)
		end
	end

	local function applyLightingAndTerrainLow()
		local terrain = services.Workspace.Terrain

		if savedEnv == nil then
			local okQual, qualityLevel = pcall(function()
				return settings().Rendering.QualityLevel
			end)
			local okTech, technology = safeGetHidden(lighting, "Technology")
			local okMat, use2022Materials = safeGetHidden(materialService, "Use2022Materials")
			local okDeco, decoration = safeGetHidden(terrain, "Decoration")

			savedEnv = {
				QualityLevel = okQual and qualityLevel or nil,
				GlobalShadows = lighting.GlobalShadows,
				EnvironmentDiffuseScale = lighting.EnvironmentDiffuseScale,
				EnvironmentSpecularScale = lighting.EnvironmentSpecularScale,
				ShadowSoftness = lighting.ShadowSoftness,
				FogStart = lighting.FogStart,
				FogEnd = lighting.FogEnd,
				Technology = okTech and technology or nil,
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
			lighting.EnvironmentDiffuseScale = 0
			lighting.EnvironmentSpecularScale = 0
			lighting.ShadowSoftness = 0
			lighting.FogStart = 9e9
			lighting.FogEnd = 9e9
		end)
		safeSetHidden(lighting, "Technology", Enum.Technology.Compatibility)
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

		for inst, orig in pairs(savedAtmospheres) do
			pcall(function()
				inst.Density = orig.Density
				inst.Glare = orig.Glare
				inst.Haze = orig.Haze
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
				lighting.EnvironmentDiffuseScale = env.EnvironmentDiffuseScale
				lighting.EnvironmentSpecularScale = env.EnvironmentSpecularScale
				lighting.ShadowSoftness = env.ShadowSoftness
				lighting.FogStart = env.FogStart
				lighting.FogEnd = env.FogEnd
			end)
			if env.Technology ~= nil then
				safeSetHidden(lighting, "Technology", env.Technology)
			end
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

	local function restoreInstances(myToken)
		local count = 0

		for inst, entry in pairs(savedParts) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Material = entry.Material
				inst.Reflectance = entry.Reflectance
				inst.CastShadow = entry.CastShadow
			end)
			if inst:IsA("MeshPart") then
				if entry.TextureID ~= nil then
					pcall(function()
						inst.TextureID = entry.TextureID
					end)
				end
				if entry.RenderFidelity ~= nil then
					pcall(function()
						inst.RenderFidelity = entry.RenderFidelity
					end)
				end
			end
			savedParts[inst] = nil
			count += 1
			if count % CHUNK_SIZE == 0 then
				task.wait()
			end
		end

		for inst, entry in pairs(savedMeshes) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.TextureId = entry.TextureId
			end)
			savedMeshes[inst] = nil
			count += 1
			if count % CHUNK_SIZE == 0 then
				task.wait()
			end
		end

		for inst, origTransparency in pairs(savedDecals) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Transparency = origTransparency
			end)
			savedDecals[inst] = nil
			count += 1
			if count % CHUNK_SIZE == 0 then
				task.wait()
			end
		end

		for inst, origParent in pairs(savedSurfaceAppearances) do
			if myToken ~= boostToken then
				return
			end
			savedSurfaceAppearances[inst] = nil
			if origParent and origParent.Parent and origParent:IsDescendantOf(game) then
				pcall(function()
					inst.Parent = origParent
				end)
			else
				pcall(inst.Destroy, inst)
			end
			count += 1
			if count % CHUNK_SIZE == 0 then
				task.wait()
			end
		end

		for inst, origEnabled in pairs(savedVfx) do
			if myToken ~= boostToken then
				return
			end
			pcall(function()
				inst.Enabled = origEnabled
			end)
			savedVfx[inst] = nil
			count += 1
			if count % CHUNK_SIZE == 0 then
				task.wait()
			end
		end
	end

	---Enable FPS Boost (clay graphics, low lighting/terrain, disable VFX).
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
					applyToInstance(inst)
				end
			end)
		end

		task.spawn(function()
			local descendants = services.Workspace:GetDescendants()
			for i, inst in ipairs(descendants) do
				if not enabled or boostToken ~= myToken then
					return
				end
				applyToInstance(inst)
				if i % CHUNK_SIZE == 0 then
					task.wait()
				end
			end
		end)
	end

	---Disable FPS Boost and restore original graphics settings.
	function FpsBoost.disable()
		enabled = false
		boostToken += 1
		local myToken = boostToken

		if workspaceDescConn then
			workspaceDescConn:Disconnect()
			workspaceDescConn = nil
		end

		restoreLightingAndTerrain()

		task.spawn(function()
			restoreInstances(myToken)
		end)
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
