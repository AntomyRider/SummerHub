return function(services, config)
	local Lighting = services.Lighting
	local MaterialService = services.MaterialService
	local ReplicatedStorage = services.ReplicatedStorage
	local RunService = services.RunService
	local Player = services.Player

	local setFpsCapFn = (type(setfpscap) == "function" and setfpscap)
		or (type(set_fps_cap) == "function" and set_fps_cap)
		or nil

	local MIN_FPS = 5
	local MAX_FPS = 240
	local DEFAULT_FPS = 60
	local CHUNK_SIZE = 1500
	local INVISIBLE_SEQ = NumberSequence.new(1)

	local EGG_ROOT_FOLDERS = {
		PlacedEggRenders = true,
		AreaEggSlotsClient = true,
		CrystalEggHolders = true,
		Eggs = true,
	}

	local fpsSaveToken = 0
	local boostActive = false
	local eggFxActive = false
	local boostToken = 0
	local eggFxToken = 0

	local workspaceDescConn = nil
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
	local savedVfx = makeWeakMap()
	local savedExplosions = makeWeakMap()
	local savedOrbs = makeWeakMap()
	local savedTemplates = makeWeakMap()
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
					if (boostActive or eggFxActive) and inst.Transparency ~= 1 then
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
				if (boostActive or (eggFxActive and entry.isEgg)) and inst.Enabled then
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
					if (boostActive or (eggFxActive and entry.isEgg)) and inst.Rate ~= 0 then
						pcall(function()
							inst.Rate = 0
						end)
					end
				end))
				table.insert(entry.conns, inst:GetPropertyChangedSignal("Transparency"):Connect(function()
					if (boostActive or (eggFxActive and entry.isEgg)) and inst.Transparency ~= INVISIBLE_SEQ then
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
		elseif not boostActive and not eggFxActive then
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
				if boostActive then
					suppressLightingChild(child)
				end
			end)
		end

		if not lightingShadowsConn then
			lightingShadowsConn = Lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function()
				if boostActive and Lighting.GlobalShadows then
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

	local function ensureWorkspaceWatcher()
		if boostActive or eggFxActive then
			if not workspaceDescConn then
				workspaceDescConn = workspace.DescendantAdded:Connect(function(inst)
					local isEgg = isEggRelated(inst)
					if boostActive then
						applyClayToInstance(inst)
						suppressVfx(inst, isEgg)
					elseif eggFxActive and isEgg then
						suppressVfx(inst, true)
					end

					if isEgg and (inst:IsA("Model") or inst:IsA("Attachment") or inst:IsA("Folder")) then
						for _, d in ipairs(inst:GetDescendants()) do
							if boostActive then
								applyClayToInstance(d)
							end
							suppressVfx(d, true)
						end
					end
				end)
			end
		elseif workspaceDescConn then
			workspaceDescConn:Disconnect()
			workspaceDescConn = nil
		end
	end

	local function processWorkspaceForBoost(myToken)
		task.spawn(function()
			local descendants = workspace:GetDescendants()
			for i, inst in ipairs(descendants) do
				if not boostActive or boostToken ~= myToken then
					return
				end
				applyClayToInstance(inst)
				suppressVfx(inst, isEggRelated(inst))
				if i % CHUNK_SIZE == 0 then
					task.wait()
				end
			end
		end)
	end

	local function processWorkspaceForEggFx(myToken)
		task.spawn(function()
			local descendants = workspace:GetDescendants()
			for i, inst in ipairs(descendants) do
				if not eggFxActive or eggFxToken ~= myToken then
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

	local Setting = {}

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

	function Setting.setFpsCapEnabled(state)
		config.save("fpsCapEnabled", state == true)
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
		boostActive = true
		boostToken += 1
		local myToken = boostToken

		applyLightingAndTerrainLow()
		applyEggTemplates(true)
		sweepEggFoldersNow()
		ensureWorkspaceWatcher()
		processWorkspaceForBoost(myToken)
	end

	function Setting.stopPerformanceBoost()
		boostActive = false
		boostToken += 1
		local myToken = boostToken

		ensureWorkspaceWatcher()
		restoreLightingAndTerrain()
		restoreVfx(eggFxActive)
		if not eggFxActive then
			applyEggTemplates(false)
		end

		task.spawn(function()
			restoreClay(myToken)
		end)
	end

	function Setting.setPerformanceBoost(state)
		local enabled = state == true
		config.save("performanceBoost", enabled)
		if enabled then
			Setting.startPerformanceBoost()
		else
			Setting.stopPerformanceBoost()
		end
	end

	-- Hide Egg Effects (Standalone)
	function Setting.startHideEggEffects()
		eggFxActive = true
		eggFxToken += 1
		local myToken = eggFxToken

		applyEggTemplates(true)
		sweepEggFoldersNow()
		ensureWorkspaceWatcher()
		processWorkspaceForEggFx(myToken)
	end

	function Setting.stopHideEggEffects()
		eggFxActive = false
		eggFxToken += 1

		ensureWorkspaceWatcher()
		if not boostActive then
			restoreVfx(false)
			applyEggTemplates(false)
		end
	end

	function Setting.setHideEggEffects(state)
		local enabled = state == true
		config.save("hideEggEffects", enabled)
		if enabled then
			Setting.startHideEggEffects()
		else
			Setting.stopHideEggEffects()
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

	function Setting.setBlackScreen(state)
		local enabled = state == true
		config.save("blackScreen", enabled)
		if enabled then
			Setting.startBlackScreen()
		else
			Setting.stopBlackScreen()
		end
	end

	return Setting
end
