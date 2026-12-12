return function(ctx)
	local services = ctx.services
	local config = ctx.config
	local Setting = ctx.Setting
	local state = ctx.state
	local CHUNK_SIZE = ctx.CHUNK_SIZE

	local Lighting = services.Lighting
	local MaterialService = services.MaterialService
	local RunService = services.RunService
	local Player = services.Player

	local setFpsCapFn = (type(setfpscap) == "function" and setfpscap)
		or (type(set_fps_cap) == "function" and set_fps_cap)
		or nil

	local MIN_FPS = 5
	local MAX_FPS = 240
	local DEFAULT_FPS = 60

	local fpsSaveToken = 0
	local boostToken = 0

	local lightingChildConn = nil
	local lightingShadowsConn = nil
	local savedEnv = nil
	local blackScreenGui = nil
	local blackScreenActive = false

	local surfaceStash = Instance.new("Folder")
	surfaceStash.Name = "SummerHubSurfaceStash"

	local function makeWeakMap()
		return setmetatable({}, { __mode = "k" })
	end

	local savedParts = makeWeakMap()
	local savedMeshes = makeWeakMap()
	local savedDecals = makeWeakMap()
	local savedSurfaceAppearances = makeWeakMap()
	local savedPostEffects = makeWeakMap()
	local savedAtmospheres = makeWeakMap()
	local savedClouds = makeWeakMap()

	local function clampFps(value)
		local n = tonumber(value) or DEFAULT_FPS
		return math.clamp(math.floor(n + 0.5), MIN_FPS, MAX_FPS)
	end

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

	local function applyClayToInstance(inst)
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
		local terrain = workspace.Terrain

		if savedEnv == nil then
			local okQual, qualityLevel = pcall(function()
				return settings().Rendering.QualityLevel
			end)
			local okTech, technology = safeGetHidden(Lighting, "Technology")
			local okMat, use2022Materials = safeGetHidden(MaterialService, "Use2022Materials")
			local okDeco, decoration = safeGetHidden(terrain, "Decoration")

			savedEnv = {
				QualityLevel = okQual and qualityLevel or nil,
				GlobalShadows = Lighting.GlobalShadows,
				EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
				EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
				ShadowSoftness = Lighting.ShadowSoftness,
				FogStart = Lighting.FogStart,
				FogEnd = Lighting.FogEnd,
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
			Lighting.GlobalShadows = false
			Lighting.EnvironmentDiffuseScale = 0
			Lighting.EnvironmentSpecularScale = 0
			Lighting.ShadowSoftness = 0
			Lighting.FogStart = 9e9
			Lighting.FogEnd = 9e9
		end)
		safeSetHidden(Lighting, "Technology", Enum.Technology.Compatibility)
		safeSetHidden(MaterialService, "Use2022Materials", false)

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

		for _, child in ipairs(Lighting:GetChildren()) do
			suppressLightingChild(child)
		end

		if not lightingChildConn then
			lightingChildConn = Lighting.ChildAdded:Connect(function(child)
				if state.boostActive then
					suppressLightingChild(child)
				end
			end)
		end

		if not lightingShadowsConn then
			lightingShadowsConn = Lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
				if state.boostActive and Lighting.GlobalShadows then
					pcall(function()
						Lighting.GlobalShadows = false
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
				Lighting.GlobalShadows = env.GlobalShadows
				Lighting.EnvironmentDiffuseScale = env.EnvironmentDiffuseScale
				Lighting.EnvironmentSpecularScale = env.EnvironmentSpecularScale
				Lighting.ShadowSoftness = env.ShadowSoftness
				Lighting.FogStart = env.FogStart
				Lighting.FogEnd = env.FogEnd
			end)
			if env.Technology ~= nil then
				safeSetHidden(Lighting, "Technology", env.Technology)
			end
			if env.Use2022Materials ~= nil then
				safeSetHidden(MaterialService, "Use2022Materials", env.Use2022Materials)
			end

			local terrain = workspace.Terrain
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

	local function restoreClay(myToken)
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
	end

	local function processWorkspaceForBoost(myToken)
		task.spawn(function()
			local descendants = workspace:GetDescendants()
			for i, inst in ipairs(descendants) do
				if not state.boostActive or boostToken ~= myToken then
					return
				end
				applyClayToInstance(inst)
				ctx.effects.suppressVfx(inst, ctx.effects.isEggRelated(inst))
				if i % CHUNK_SIZE == 0 then
					task.wait()
				end
			end
		end)
	end

	-- FPS Cap
	function Setting.applyFpsCap()
		if not setFpsCapFn then
			return false
		end
		if config.get("fpsCapEnabled", false) == true then
			return pcall(setFpsCapFn, clampFps(config.get("fpsCap", DEFAULT_FPS)))
		end
		return pcall(setFpsCapFn, 0)
	end

	function Setting.setFpsCapEnabled(stateVal)
		config.save("fpsCapEnabled", stateVal == true)
		return Setting.applyFpsCap()
	end

	function Setting.setFpsCap(value)
		local clamped = clampFps(value)
		if setFpsCapFn and config.get("fpsCapEnabled", false) == true then
			pcall(setFpsCapFn, clamped)
		end
		fpsSaveToken += 1
		local myToken = fpsSaveToken
		task.delay(0.25, function()
			if fpsSaveToken == myToken then
				config.save("fpsCap", clamped)
			end
		end)
		return clamped
	end

	-- Performance Boost (Clay Graphics + Low Everything + All Effects)
	function Setting.startPerformanceBoost()
		state.boostActive = true
		boostToken += 1
		local myToken = boostToken

		applyLightingAndTerrainLow()
		ctx.effects.applyEggTemplates(true)
		ctx.effects.sweepEggFoldersNow()
		ctx.ensureWorkspaceWatcher()
		processWorkspaceForBoost(myToken)
	end

	function Setting.stopPerformanceBoost()
		state.boostActive = false
		boostToken += 1
		local myToken = boostToken

		ctx.ensureWorkspaceWatcher()
		restoreLightingAndTerrain()
		ctx.effects.restoreVfx(state.eggFxActive)
		if not state.eggFxActive then
			ctx.effects.applyEggTemplates(false)
		end

		task.spawn(function()
			restoreClay(myToken)
		end)
	end

	function Setting.setPerformanceBoost(stateVal)
		local enabled = stateVal == true
		config.save("performanceBoost", enabled)
		if enabled then
			Setting.startPerformanceBoost()
		else
			Setting.stopPerformanceBoost()
		end
	end

	-- Black Screen (3D Rendering Off + Black Overlay)
	local function getOverlayParent()
		if type(gethui) == "function" then
			local ok, hui = pcall(gethui)
			if ok and hui then
				return hui
			end
		end
		local okCore, coreGui = pcall(game.GetService, game, "CoreGui")
		if okCore and coreGui then
			return coreGui
		end
		return Player and Player:FindFirstChild("PlayerGui")
	end

	local function ensureBlackScreenGui()
		if blackScreenGui and blackScreenGui.Parent then
			return blackScreenGui
		end
		local parent = getOverlayParent()
		if not parent then
			return nil
		end

		local gui = Instance.new("ScreenGui")
		gui.Name = "SummerHub_BlackScreen"
		gui.IgnoreGuiInset = true
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 100
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

		local backdrop = Instance.new("Frame")
		backdrop.Name = "Backdrop"
		backdrop.Size = UDim2.fromScale(1, 1)
		backdrop.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		backdrop.BorderSizePixel = 0
		backdrop.Parent = gui

		gui.Parent = parent
		blackScreenGui = gui
		return gui
	end

	function Setting.startBlackScreen()
		blackScreenActive = true
		local gui = ensureBlackScreenGui()
		if gui then
			gui.Enabled = true
		end
		pcall(RunService.Set3dRenderingEnabled, RunService, false)
	end

	function Setting.stopBlackScreen()
		blackScreenActive = false
		pcall(RunService.Set3dRenderingEnabled, RunService, true)
		if blackScreenGui then
			pcall(blackScreenGui.Destroy, blackScreenGui)
			blackScreenGui = nil
		end
	end

	function Setting.setBlackScreen(stateVal)
		local enabled = stateVal == true
		config.save("blackScreen", enabled)
		if enabled then
			Setting.startBlackScreen()
		else
			Setting.stopBlackScreen()
		end
	end

	return {
		applyClayToInstance = applyClayToInstance,
	}
end
