local players = game:GetService("Players")
local tweenService = game:GetService("TweenService")
local userInputService = game:GetService("UserInputService")
local httpService = game:GetService("HttpService")
local runService = game:GetService("RunService")
local coreGui = game:GetService("CoreGui")

local localPlayer = players.LocalPlayer

local manualUI = {
	version = "1.0.0",
}

-- ================= EXECUTOR CAPABILITY HELPERS =================
local function safeGetEnv()
	if typeof(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" then
			return env
		end
	end
	return nil
end

local function safeGetHui()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end
	return nil
end

local function getGuiParent()
	local hui = safeGetHui()
	if hui then
		return hui
	end
	local okCore = pcall(function()
		return coreGui.Name
	end)
	if okCore then
		return coreGui
	end
	return localPlayer:WaitForChild("PlayerGui")
end

local function safeCall(fn, ...)
	if type(fn) ~= "function" then
		return
	end
	local ok, err = pcall(fn, ...)
	if not ok then
		warn("[ManualUI] Callback error:", err)
	end
end

local function normalizeProps(raw)
	if type(raw) ~= "table" then
		return {}
	end
	local out = {}
	for k, v in pairs(raw) do
		if type(k) == "string" then
			local norm = string.lower(k):gsub("_", "")
			if out[norm] == nil or k == norm then
				out[norm] = v
			end
		else
			out[k] = v
		end
	end
	return out
end

-- ================= FONT SYSTEM (Geist + Geist Mono) =================
local function ensureFontFamily(jsonName, familyName, entries)
	if typeof(writefile) ~= "function" or typeof(isfile) ~= "function" or typeof(getcustomasset) ~= "function" then
		return nil
	end

	local faces = {}
	for _, f in ipairs(entries) do
		local okHas, exists = pcall(isfile, f.file)
		if not okHas or not exists then
			local okGet, data = pcall(game.HttpGet, game, f.url)
			if not okGet or type(data) ~= "string" or #data == 0 then
				return nil
			end
			local okWrite = pcall(writefile, f.file, data)
			if not okWrite then
				return nil
			end
		end

		local okAsset, assetId = pcall(getcustomasset, f.file)
		if not okAsset or type(assetId) ~= "string" or assetId == "" then
			return nil
		end

		table.insert(faces, {
			name = f.name,
			weight = f.weight,
			style = "normal",
			assetId = assetId,
		})
	end

	local okJson = pcall(function()
		writefile(jsonName, httpService:JSONEncode({
			name = familyName,
			faces = faces,
		}))
	end)
	if not okJson then
		return nil
	end

	local okFamily, family = pcall(getcustomasset, jsonName)
	if okFamily and type(family) == "string" and family ~= "" then
		return family
	end
	return nil
end

local function loadFonts()
	local fallbackSans = "rbxasset://fonts/families/GothamSSm.json"
	local fallbackMono = "rbxasset://fonts/families/RobotoMono.json"
	local fallbackSignature = "rbxasset://fonts/families/Pacifico.json"

	local geistFamily = ensureFontFamily("ManualUI_Geist.json", "Geist", {
		{
			name = "Regular",
			weight = 400,
			file = "Geist-Regular.ttf",
			url = "https://raw.githubusercontent.com/vercel/geist-font/main/packages/next/dist/fonts/geist-sans/Geist-Regular.ttf",
		},
		{
			name = "Medium",
			weight = 500,
			file = "Geist-Medium.ttf",
			url = "https://raw.githubusercontent.com/vercel/geist-font/main/packages/next/dist/fonts/geist-sans/Geist-Medium.ttf",
		},
		{
			name = "SemiBold",
			weight = 600,
			file = "Geist-SemiBold.ttf",
			url = "https://raw.githubusercontent.com/vercel/geist-font/main/packages/next/dist/fonts/geist-sans/Geist-SemiBold.ttf",
		},
	})

	local geistMonoFamily = ensureFontFamily("ManualUI_GeistMono.json", "GeistMono", {
		{
			name = "Medium",
			weight = 500,
			file = "GeistMono-Medium.ttf",
			url = "https://raw.githubusercontent.com/vercel/geist-font/main/packages/next/dist/fonts/geist-mono/GeistMono-Medium.ttf",
		},
	})

	local noricanFamily = ensureFontFamily("ManualUI_Norican.json", "Norican", {
		{
			name = "Regular",
			weight = 400,
			file = "Norican-Regular.ttf",
			url = "https://raw.githubusercontent.com/google/fonts/main/ofl/norican/Norican-Regular.ttf",
		},
	})

	local sansId = geistFamily or fallbackSans
	local monoId = geistMonoFamily or fallbackMono
	local signatureId = noricanFamily or fallbackSignature

	return {
		regular = Font.new(sansId, Enum.FontWeight.Regular, Enum.FontStyle.Normal),
		medium = Font.new(sansId, Enum.FontWeight.Medium, Enum.FontStyle.Normal),
		semiBold = Font.new(sansId, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal),
		mono = Font.new(monoId, Enum.FontWeight.Medium, Enum.FontStyle.Normal),
		signature = Font.new(signatureId, Enum.FontWeight.Regular, Enum.FontStyle.Normal),
	}
end

local fonts = loadFonts()

-- ================= THEMES =================
local baseDark = {
	mainBg = Color3.fromRGB(11, 11, 14),
	topbarBg = Color3.fromRGB(16, 16, 20),
	sidebarBg = Color3.fromRGB(11, 11, 14),
	cardBg = Color3.fromRGB(20, 20, 25),
	cardHeaderBg = Color3.fromRGB(26, 26, 33),
	elementBg = Color3.fromRGB(29, 29, 36),
	elementHover = Color3.fromRGB(38, 38, 48),
	inputBg = Color3.fromRGB(14, 14, 18),
	windowBorder = Color3.fromRGB(68, 68, 82),
	border = Color3.fromRGB(58, 58, 70),
	softBorder = Color3.fromRGB(30, 30, 38),
	elementBorder = Color3.fromRGB(50, 50, 62),
	accent = Color3.fromRGB(59, 130, 246),
	accentSoft = Color3.fromRGB(20, 36, 66),
	text = Color3.fromRGB(232, 232, 238),
	subText = Color3.fromRGB(150, 152, 164),
	danger = Color3.fromRGB(239, 68, 68),
	warn = Color3.fromRGB(245, 158, 11),
}

local themePresets = {
	dark = baseDark,
	blue = baseDark,
	green = {
		accent = Color3.fromRGB(74, 222, 128),
		accentSoft = Color3.fromRGB(22, 48, 33),
	},
	violet = {
		accent = Color3.fromRGB(168, 85, 247),
		accentSoft = Color3.fromRGB(42, 24, 62),
	},
}

local themePresetsLower = {}
for k, v in pairs(themePresets) do
	themePresetsLower[string.lower(k)] = v
end

local baseDarkKeyMap = {}
for k in pairs(baseDark) do
	baseDarkKeyMap[string.lower(k)] = k
end

local function resolveTheme(themeProp)
	local resolved = {}
	for k, v in pairs(baseDark) do
		resolved[k] = v
	end

	if type(themeProp) == "string" then
		local preset = themePresetsLower[string.lower(themeProp)]
		if preset then
			for k, v in pairs(preset) do
				resolved[k] = v
			end
		end
	elseif type(themeProp) == "table" then
		for k, v in pairs(themeProp) do
			if type(k) == "string" then
				local canonical = baseDarkKeyMap[string.lower(k):gsub("_", "")]
				if canonical then
					resolved[canonical] = v
				end
			end
		end
	end

	return resolved
end

-- ================= LUCIDE ICON PACK & iOS COLORS =================
local lucideAssets = {
	["activity"] = "rbxassetid://10709752035",
	["bell"] = "rbxassetid://10709775704",
	["bot"] = "rbxassetid://10709782230",
	["box"] = "rbxassetid://10709782497",
	["check"] = "rbxassetid://10709790644",
	["chevron-down"] = "rbxassetid://10709790948",
	["chevron-right"] = "rbxassetid://10709791437",
	["clock"] = "rbxassetid://10709805144",
	["code"] = "rbxassetid://10709810463",
	["compass"] = "rbxassetid://10709811445",
	["cpu"] = "rbxassetid://10709813383",
	["crown"] = "rbxassetid://10709818626",
	["eye"] = "rbxassetid://10723346959",
	["eye-off"] = "rbxassetid://10723346871",
	["flame"] = "rbxassetid://10723376114",
	["folder"] = "rbxassetid://10723387563",
	["gamepad"] = "rbxassetid://10723395457",
	["gamepad-2"] = "rbxassetid://10723395215",
	["globe"] = "rbxassetid://10723404337",
	["heart"] = "rbxassetid://10723406885",
	["home"] = "rbxassetid://10723407389",
	["info"] = "rbxassetid://10723415903",
	["key"] = "rbxassetid://10723416652",
	["layers"] = "rbxassetid://10723424505",
	["layout-grid"] = "rbxassetid://10723424838",
	["lock"] = "rbxassetid://10723434711",
	["map-pin"] = "rbxassetid://10734886004",
	["menu"] = "rbxassetid://10734887784",
	["minus"] = "rbxassetid://10734896206",
	["package"] = "rbxassetid://10734909540",
	["play"] = "rbxassetid://10734923549",
	["refresh-cw"] = "rbxassetid://10734933222",
	["rocket"] = "rbxassetid://10734934585",
	["search"] = "rbxassetid://10734943674",
	["settings"] = "rbxassetid://10734950309",
	["settings-2"] = "rbxassetid://10734950020",
	["shield"] = "rbxassetid://10734951847",
	["shield-check"] = "rbxassetid://10734951367",
	["skull"] = "rbxassetid://10734962068",
	["sliders"] = "rbxassetid://10734963400",
	["sliders-horizontal"] = "rbxassetid://10734963191",
	["star"] = "rbxassetid://10734966248",
	["sword"] = "rbxassetid://10734975486",
	["swords"] = "rbxassetid://10734975692",
	["target"] = "rbxassetid://10734977012",
	["terminal"] = "rbxassetid://10734982144",
	["trophy"] = "rbxassetid://10747363809",
	["user"] = "rbxassetid://10747373176",
	["wrench"] = "rbxassetid://10747383470",
	["x"] = "rbxassetid://10747384394",
}

local iconAliases = {
	main = "home",
	automation = "bot",
	auto = "bot",
	farm = "flame",
	combat = "swords",
	visual = "eye",
	player = "user",
	teleport = "compass",
	misc = "layers",
	config = "sliders",
	status = "activity",
}

local iconColorMap = {
	main = Color3.fromRGB(10, 132, 255),
	home = Color3.fromRGB(10, 132, 255),
	["layout-grid"] = Color3.fromRGB(10, 132, 255),
	automation = Color3.fromRGB(255, 159, 10),
	auto = Color3.fromRGB(255, 159, 10),
	bot = Color3.fromRGB(255, 159, 10),
	cpu = Color3.fromRGB(255, 159, 10),
	farm = Color3.fromRGB(48, 209, 88),
	flame = Color3.fromRGB(48, 209, 88),
	combat = Color3.fromRGB(255, 69, 58),
	swords = Color3.fromRGB(255, 69, 58),
	sword = Color3.fromRGB(255, 69, 58),
	shield = Color3.fromRGB(48, 209, 88),
	visual = Color3.fromRGB(191, 90, 242),
	eye = Color3.fromRGB(191, 90, 242),
	player = Color3.fromRGB(48, 209, 88),
	user = Color3.fromRGB(48, 209, 88),
	teleport = Color3.fromRGB(50, 173, 230),
	compass = Color3.fromRGB(50, 173, 230),
	misc = Color3.fromRGB(255, 55, 95),
	layers = Color3.fromRGB(255, 55, 95),
	settings = Color3.fromRGB(118, 118, 128),
	config = Color3.fromRGB(118, 118, 128),
	sliders = Color3.fromRGB(118, 118, 128),
	wrench = Color3.fromRGB(118, 118, 128),
	star = Color3.fromRGB(255, 214, 10),
	trophy = Color3.fromRGB(255, 214, 10),
	rocket = Color3.fromRGB(255, 69, 58),
	terminal = Color3.fromRGB(48, 209, 88),
	info = Color3.fromRGB(94, 92, 230),
	status = Color3.fromRGB(94, 92, 230),
	activity = Color3.fromRGB(94, 92, 230),
	play = Color3.fromRGB(10, 132, 255),
	["sliders-horizontal"] = Color3.fromRGB(48, 209, 88),
	code = Color3.fromRGB(50, 173, 230),
	key = Color3.fromRGB(191, 90, 242),
	folder = Color3.fromRGB(94, 92, 230),
	globe = Color3.fromRGB(88, 101, 242),
	clock = Color3.fromRGB(255, 159, 10),
	["eye-off"] = Color3.fromRGB(191, 90, 242),
	["shield-check"] = Color3.fromRGB(48, 209, 88),
	gamepad = Color3.fromRGB(94, 92, 230),
	["gamepad-2"] = Color3.fromRGB(94, 92, 230),
	crown = Color3.fromRGB(255, 214, 10),
	heart = Color3.fromRGB(255, 55, 95),
	box = Color3.fromRGB(255, 159, 10),
	package = Color3.fromRGB(255, 159, 10),
	["refresh-cw"] = Color3.fromRGB(50, 173, 230),
	bell = Color3.fromRGB(255, 69, 58),
	target = Color3.fromRGB(255, 69, 58),
	store = Color3.fromRGB(48, 209, 88),
	shop = Color3.fromRGB(48, 209, 88),
}

local lucidePackLoaded = false
local lucideDirectLoaded = false
local lucideDirectLib = nil

local function normalizeIconName(icon)
	if type(icon) ~= "string" then
		return ""
	end
	local s = icon:gsub("^%s+", ""):gsub("%s+$", "")
	local lowerHead = string.lower(s)
	if lowerHead:sub(1, 7) == "lucide:" or lowerHead:sub(1, 7) == "lucide-" or lowerHead:sub(1, 7) == "lucide/" then
		s = s:sub(8)
	end
	s = s:gsub("(%u)(%u%l)", "%1-%2")
	s = s:gsub("(%l)(%u)", "%1-%2")
	s = s:gsub("(%a)(%d)", "%1-%2")
	s = string.lower(s)
	s = s:gsub("[_%s]+", "-")
	s = s:gsub("%-+", "-")
	s = s:gsub("^%-+", ""):gsub("%-+$", "")
	return s
end

local function normalizeIconData(raw)
	if type(raw) == "string" and raw ~= "" then
		return { image = raw }
	elseif type(raw) == "table" then
		local p = normalizeProps(raw)
		local img = p.image or p.url or p.asset
		if type(img) == "string" and img ~= "" then
			return {
				image = img,
				imageRectOffset = p.imagerectoffset,
				imageRectSize = p.imagerectsize,
			}
		end
	end
	return nil
end

local function readOrFetchText(cacheFile, url)
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local okHas, exists = pcall(isfile, cacheFile)
		if okHas and exists then
			local okRead, content = pcall(readfile, cacheFile)
			if okRead and type(content) == "string" and #content > 0 then
				return content
			end
		end
	end

	local okGet, data = pcall(game.HttpGet, game, url)
	if okGet and type(data) == "string" and #data > 0 then
		if typeof(writefile) == "function" then
			pcall(writefile, cacheFile, data)
		end
		return data
	end

	return nil
end

local function populateLucideTable(tbl)
	if type(tbl) ~= "table" then
		return 0
	end
	local mapTbl = type(tbl.assets) == "table" and tbl.assets or tbl
	local count = 0
	for k, v in pairs(mapTbl) do
		if type(k) == "string" and (type(v) == "string" or type(v) == "table") then
			local clean = normalizeIconName(k)
			if clean ~= "" and lucideAssets[clean] == nil then
				lucideAssets[clean] = v
				count += 1
			end
		end
	end
	return count
end

local function loadFullLucidePack()
	if lucidePackLoaded then
		return
	end

	local sources = {
		{
			cache = "ManualUI_LucideIcons_v2.lua",
			url = "https://raw.githubusercontent.com/Footagesus/Icons/main/lucide/dist/Icons.lua",
		},
		{
			cache = "ManualUI_LucideIcons.lua",
			url = "https://raw.githubusercontent.com/dawid-scripts/Fluent/master/src/Icons.lua",
		},
	}

	local loadedCount = 0
	if typeof(loadstring) == "function" then
		for _, srcInfo in ipairs(sources) do
			local source = readOrFetchText(srcInfo.cache, srcInfo.url)
			if source then
				local okLoad, fn = pcall(loadstring, source)
				if okLoad and type(fn) == "function" then
					local okRun, tbl = pcall(fn)
					if okRun and type(tbl) == "table" then
						local added = populateLucideTable(tbl)
						loadedCount += added
						if added > 0 then
							break
						end
					end
				end
			end
		end
	end

	if loadedCount > 0 or lucideDirectLib ~= nil then
		lucidePackLoaded = true
	end
end

local function loadDirectSpritesheetFallback()
	if lucideDirectLoaded then
		return lucideDirectLib
	end
	lucideDirectLoaded = true

	if typeof(loadstring) ~= "function" then
		return nil
	end

	local source = readOrFetchText(
		"ManualUI_LucideDirect.lua",
		"https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/main/source.lua"
	)
	if not source then
		return nil
	end

	local okLoad, fn = pcall(loadstring, source)
	if okLoad and type(fn) == "function" then
		local okRun, lib = pcall(fn)
		if okRun and type(lib) == "table" and type(lib.GetAsset) == "function" then
			lucideDirectLib = lib
			lucidePackLoaded = true
			return lib
		end
	end

	return nil
end

local function lookupKey(k)
	if k == "" then
		return nil
	end
	local hit = lucideAssets[k]
	if hit ~= nil then
		return hit
	end
	local splitDigits = k:gsub("(%d)(%d)", "%1-%2")
	if splitDigits ~= k then
		return lucideAssets[splitDigits]
	end
	return nil
end

local function resolveIconData(icon)
	local t = type(icon)
	if t == "number" then
		return { image = "rbxassetid://" .. tostring(math.floor(icon)) }
	elseif t == "table" then
		return normalizeIconData(icon)
	elseif t ~= "string" or icon == "" then
		return nil
	end

	local trimmed = icon:gsub("^%s+", ""):gsub("%s+$", "")
	if trimmed == "" then
		return nil
	end

	local lowerTrim = string.lower(trimmed)
	if lowerTrim:sub(1, 13) == "rbxassetid://"
		or lowerTrim:sub(1, 11) == "rbxasset://"
		or lowerTrim:sub(1, 11) == "rbxthumb://"
		or lowerTrim:sub(1, 7) == "http://"
		or lowerTrim:sub(1, 8) == "https://" then
		return { image = trimmed }
	end

	if trimmed:match("^%d+$") then
		return { image = "rbxassetid://" .. trimmed }
	end

	local key = normalizeIconName(trimmed)
	key = iconAliases[key] or key

	local found = lookupKey(key)
	if found == nil then
		loadFullLucidePack()
		found = lookupKey(key)
	end

	if found == nil then
		local lib = loadDirectSpritesheetFallback()
		if lib then
			local variants = { key }
			local splitDigits = key:gsub("(%d)(%d)", "%1-%2")
			if splitDigits ~= key then
				table.insert(variants, splitDigits)
			end
			for _, vKey in ipairs(variants) do
				local ok, assetData = pcall(lib.GetAsset, vKey, 48)
				if ok and type(assetData) == "table" and type(assetData.Url) == "string" and assetData.Url ~= "" then
					found = {
						image = assetData.Url,
						imageRectOffset = assetData.ImageRectOffset,
						imageRectSize = assetData.ImageRectSize,
					}
					lucideAssets[key] = found
					break
				end
			end
		end
	end

	return normalizeIconData(found)
end

local function resolveIconAsset(icon)
	local data = resolveIconData(icon)
	return data and data.image or nil, data
end

local function applyIconToImage(imgLabel, icon)
	local data = resolveIconData(icon)
	if data then
		imgLabel.Image = data.image
		imgLabel.ImageRectOffset = data.imageRectOffset or Vector2.zero
		imgLabel.ImageRectSize = data.imageRectSize or Vector2.zero
		return true
	end
	imgLabel.Image = ""
	imgLabel.ImageRectOffset = Vector2.zero
	imgLabel.ImageRectSize = Vector2.zero
	return false
end

manualUI.getIcon = resolveIconAsset
manualUI.getIconData = resolveIconData

function manualUI.preloadLucideIcons()
	loadFullLucidePack()
	return lucidePackLoaded
end

function manualUI.registerIcon(name, asset)
	local key = normalizeIconName(name)
	if key == "" then
		return false
	end
	if type(asset) == "number" then
		lucideAssets[key] = "rbxassetid://" .. tostring(math.floor(asset))
		return true
	elseif type(asset) == "string" and asset ~= "" then
		lucideAssets[key] = asset
		return true
	elseif type(asset) == "table" then
		local normalized = normalizeIconData(asset)
		if normalized then
			lucideAssets[key] = normalized
			return true
		end
	end
	return false
end

function manualUI.listIcons()
	loadFullLucidePack()
	local names = {}
	for k in pairs(lucideAssets) do
		table.insert(names, k)
	end
	table.sort(names)
	return names
end

local function resolveIconColor(icon, customColor, fallback)
	if typeof(customColor) == "Color3" then
		return customColor
	end
	if type(icon) == "string" and icon ~= "" then
		local raw = normalizeIconName(icon)
		local mapped = iconColorMap[raw] or iconColorMap[iconAliases[raw] or raw]
		if mapped then
			return mapped
		end
	end
	return fallback
end

-- ================= UI PRIMITIVE HELPERS =================
local function createCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 6)
	c.Parent = parent
	return c
end

local function createStroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function createIosIconBadge(parent, iconProp, customColor, fallbackColor, sizePx, posUDim, cornerPx, iconPx)
	local bg = Instance.new("Frame")
	bg.Name = "IconBg"
	bg.Size = UDim2.fromOffset(sizePx, sizePx)
	bg.Position = posUDim
	bg.BackgroundColor3 = resolveIconColor(iconProp, customColor, fallbackColor)
	bg.BackgroundTransparency = 0
	bg.BorderSizePixel = 0
	bg.Parent = parent
	createCorner(bg, cornerPx or 6)

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(212, 212, 220)),
	})
	grad.Parent = bg

	local iconData = resolveIconData(iconProp)
	local visual
	if iconData then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.Size = UDim2.fromOffset(iconPx, iconPx)
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.5)
		img.BackgroundTransparency = 1
		img.Image = iconData.image
		img.ImageRectOffset = iconData.imageRectOffset or Vector2.zero
		img.ImageRectSize = iconData.imageRectSize or Vector2.zero
		img.ImageColor3 = Color3.fromRGB(255, 255, 255)
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = bg
		visual = img
	else
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Icon"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Text = (type(iconProp) == "string" and iconProp ~= "") and iconProp or "•"
		lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
		lbl.TextSize = math.max(iconPx - 2, 10)
		lbl.FontFace = fonts.semiBold
		lbl.Parent = bg
		visual = lbl
	end

	return bg, visual
end

local function tweenObj(obj, duration, props)
	local info = TweenInfo.new(duration or 0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tw = tweenService:Create(obj, info, props)
	tw:Play()
	return tw
end

local function makeDivider(parent, color, layoutOrder, insetPx, transparency)
	if insetPx and insetPx > 0 then
		local wrap = Instance.new("Frame")
		wrap.Name = "Divider"
		wrap.Size = UDim2.new(1, 0, 0, 1)
		wrap.BackgroundTransparency = 1
		wrap.BorderSizePixel = 0
		if layoutOrder then
			wrap.LayoutOrder = layoutOrder
		end
		wrap.Parent = parent

		local line = Instance.new("Frame")
		line.Name = "Line"
		line.Position = UDim2.fromOffset(insetPx, 0)
		line.Size = UDim2.new(1, -(insetPx * 2), 0, 1)
		line.BackgroundColor3 = color
		line.BackgroundTransparency = if transparency ~= nil then transparency else 0.93
		line.BorderSizePixel = 0
		line.Parent = wrap
		return wrap
	end

	local line = Instance.new("Frame")
	line.Name = "Divider"
	line.Size = UDim2.new(1, 0, 0, 1)
	line.BackgroundColor3 = color
	line.BackgroundTransparency = if transparency ~= nil then transparency else 0
	line.BorderSizePixel = 0
	if layoutOrder then
		line.LayoutOrder = layoutOrder
	end
	line.Parent = parent
	return line
end

local function keyCodeName(kc)
	if typeof(kc) ~= "EnumItem" then
		return "None"
	end
	local map = {
		RightControl = "RCtrl",
		LeftControl = "LCtrl",
		RightShift = "RShift",
		LeftShift = "LShift",
		RightAlt = "RAlt",
		LeftAlt = "LAlt",
	}
	return map[kc.Name] or kc.Name
end

local function serializeValue(val)
	local t = typeof(val)
	if t == "boolean" or t == "number" or t == "string" then
		return val
	elseif t == "EnumItem" then
		return { __enum = tostring(val.EnumType), name = val.Name }
	elseif t == "table" then
		local out = {}
		for k, v in pairs(val) do
			out[tostring(k)] = v
		end
		return out
	end
	return nil
end

local function deserializeValue(raw)
	if type(raw) == "table" and raw.__enum == "KeyCode" and type(raw.name) == "string" then
		local ok, kc = pcall(function()
			return (Enum.KeyCode :: any)[raw.name]
		end)
		if ok and typeof(kc) == "EnumItem" then
			return kc
		end
		return nil
	end
	return raw
end

-- ================= CREATE WINDOW =================
local function resolveWindowSize(raw)
	if typeof(raw) == "UDim2" then
		return raw
	elseif typeof(raw) == "Vector2" then
		return UDim2.fromOffset(raw.X, raw.Y)
	elseif type(raw) == "table" then
		local p = normalizeProps(raw)
		local w = tonumber(raw[1] or p.x or p.width or p.w) or 760
		local h = tonumber(raw[2] or p.y or p.height or p.h) or 540
		return UDim2.fromOffset(w, h)
	end
	return UDim2.fromOffset(760, 540)
end

local keyCodeAliases = {
	rctrl = Enum.KeyCode.RightControl,
	rightctrl = Enum.KeyCode.RightControl,
	lctrl = Enum.KeyCode.LeftControl,
	leftctrl = Enum.KeyCode.LeftControl,
	rshift = Enum.KeyCode.RightShift,
	lshift = Enum.KeyCode.LeftShift,
	ralt = Enum.KeyCode.RightAlt,
	lalt = Enum.KeyCode.LeftAlt,
	esc = Enum.KeyCode.Escape,
	del = Enum.KeyCode.Delete,
	ins = Enum.KeyCode.Insert,
}

local function resolveKeyCode(raw, fallback)
	if raw == false then
		return false
	elseif raw == nil then
		return fallback
	elseif typeof(raw) == "EnumItem" and raw.EnumType == Enum.KeyCode then
		return raw
	elseif type(raw) == "string" then
		local direct = Enum.KeyCode[raw]
		if direct then
			return direct
		end
		local cleaned = string.lower(raw):gsub("[%s_%-]+", "")
		if keyCodeAliases[cleaned] then
			return keyCodeAliases[cleaned]
		end
		for _, item in ipairs(Enum.KeyCode:GetEnumItems()) do
			if string.lower(item.Name) == cleaned then
				return item
			end
		end
	end
	return fallback
end

function manualUI:createWindow(props)
	local p = normalizeProps(props)
	local guiName = tostring(p.guiname or "ManualUI_Root")
	local theme = resolveTheme(p.theme)
	local sidebarWidth = tonumber(p.sidebarwidth) or 215
	local windowSize = resolveWindowSize(p.size)
	local minimizeKey = resolveKeyCode(p.minimizekey, Enum.KeyCode.RightControl)
	local configFolder = tostring(p.configfolder or "ManualUI_Configs")
	local windowTitle = tostring(p.title or "ManualUI")

	-- Cleanup any previous instance (for reload / re-execution)
	local env = safeGetEnv()
	if env and type(env.__manualUICleanup) == "function" then
		pcall(env.__manualUICleanup)
		env.__manualUICleanup = nil
	end

	for _, container in ipairs({ safeGetHui(), coreGui, localPlayer:FindFirstChild("PlayerGui") }) do
		if container then
			local old = container:FindFirstChild(guiName)
			if old then
				pcall(function()
					old:Destroy()
				end)
			end
		end
	end

	local connections = {}
	local function track(conn)
		table.insert(connections, conn)
		return conn
	end

	local destroyed = false
	local visible = true
	local enableIntro = (p.intro ~= false)
	local introText = tostring(p.introtext or windowTitle)
	local introDuration = math.clamp(tonumber(p.introduration) or 1.35, 0.4, 5)
	local introActive = false
	local cancelIntro = nil

	-- ScreenGui
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = guiName
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.AutoLocalize = false
	screenGui.DisplayOrder = tonumber(p.displayorder) or 999990
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = getGuiParent()

	-- Main Frame
	local main = Instance.new("Frame")
	main.Name = "Window"
	main.Size = windowSize
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.Position = UDim2.fromScale(0.5, 0.5)
	main.BackgroundColor3 = theme.mainBg
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Visible = not enableIntro
	main.Parent = screenGui
	createCorner(main, 14)
	createStroke(main, theme.windowBorder, 1)

	local mainScale = Instance.new("UIScale")
	mainScale.Scale = 1
	mainScale.Parent = main

	-- Restore Pill (shown when minimized)
	local restorePill = Instance.new("TextButton")
	restorePill.Name = "RestorePill"
	restorePill.AutomaticSize = Enum.AutomaticSize.X
	restorePill.Size = UDim2.new(0, 0, 0, 36)
	restorePill.AnchorPoint = Vector2.new(0.5, 0.5)
	restorePill.Position = UDim2.new(0.5, 0, 0, 36)
	restorePill.BackgroundColor3 = Color3.fromRGB(36, 38, 48)
	restorePill.BackgroundTransparency = 0.18
	restorePill.BorderSizePixel = 0
	restorePill.AutoButtonColor = false
	restorePill.ClipsDescendants = false
	restorePill.Visible = false
	restorePill.Text = ""
	restorePill.Parent = screenGui
	createCorner(restorePill, 18)
	local restoreStroke = createStroke(restorePill, Color3.fromRGB(148, 156, 182), 1)
	restoreStroke.Transparency = 0.62

	local pillPad = Instance.new("UIPadding")
	pillPad.PaddingLeft = UDim.new(0, 12)
	pillPad.PaddingRight = UDim.new(0, 14)
	pillPad.Parent = restorePill

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Padding = UDim.new(0, 8)
	pillLayout.Parent = restorePill

	local pillDotWrap = Instance.new("Frame")
	pillDotWrap.Name = "PingWrap"
	pillDotWrap.Size = UDim2.fromOffset(14, 14)
	pillDotWrap.BackgroundTransparency = 1
	pillDotWrap.ClipsDescendants = false
	pillDotWrap.LayoutOrder = 1
	pillDotWrap.Parent = restorePill

	local pillPingRing = Instance.new("Frame")
	pillPingRing.Name = "PingRing"
	pillPingRing.AnchorPoint = Vector2.new(0.5, 0.5)
	pillPingRing.Position = UDim2.fromScale(0.5, 0.5)
	pillPingRing.Size = UDim2.fromOffset(8, 8)
	pillPingRing.BackgroundColor3 = Color3.fromRGB(48, 209, 88)
	pillPingRing.BackgroundTransparency = 0.25
	pillPingRing.BorderSizePixel = 0
	pillPingRing.ZIndex = 1
	pillPingRing.Parent = pillDotWrap
	createCorner(pillPingRing, 999)

	local pillDot = Instance.new("Frame")
	pillDot.Name = "Dot"
	pillDot.AnchorPoint = Vector2.new(0.5, 0.5)
	pillDot.Position = UDim2.fromScale(0.5, 0.5)
	pillDot.Size = UDim2.fromOffset(8, 8)
	pillDot.BackgroundColor3 = Color3.fromRGB(48, 209, 88)
	pillDot.BorderSizePixel = 0
	pillDot.ZIndex = 2
	pillDot.Parent = pillDotWrap
	createCorner(pillDot, 999)

	local pillPingTween = nil
	local function stopPillPing()
		if pillPingTween then
			pcall(function()
				pillPingTween:Cancel()
			end)
			pillPingTween = nil
		end
		pillPingRing.Size = UDim2.fromOffset(8, 8)
		pillPingRing.BackgroundTransparency = 0.25
	end

	local function startPillPing()
		stopPillPing()
		if destroyed or not restorePill.Visible then
			return
		end
		pillPingTween = tweenService:Create(
			pillPingRing,
			TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1, false, 0.25),
			{
				Size = UDim2.fromOffset(18, 18),
				BackgroundTransparency = 1,
			}
		)
		pillPingTween:Play()
	end

	local pillIconWrap = Instance.new("Frame")
	pillIconWrap.Name = "IconWrap"
	pillIconWrap.Size = UDim2.fromOffset(20, 20)
	pillIconWrap.BackgroundTransparency = 1
	pillIconWrap.BorderSizePixel = 0
	pillIconWrap.ClipsDescendants = true
	pillIconWrap.LayoutOrder = 2
	pillIconWrap.Parent = restorePill
	createCorner(pillIconWrap, 6)

	local pillIconImg = Instance.new("ImageLabel")
	pillIconImg.Name = "Icon"
	pillIconImg.Size = UDim2.fromScale(1, 1)
	pillIconImg.AnchorPoint = Vector2.new(0.5, 0.5)
	pillIconImg.Position = UDim2.fromScale(0.5, 0.5)
	pillIconImg.BackgroundTransparency = 1
	pillIconImg.BorderSizePixel = 0
	pillIconImg.ScaleType = Enum.ScaleType.Fit
	pillIconImg.Visible = false
	pillIconImg.Parent = pillIconWrap

	local pillIconTxt = Instance.new("TextLabel")
	pillIconTxt.Name = "IconText"
	pillIconTxt.Size = UDim2.fromScale(1, 1)
	pillIconTxt.BackgroundTransparency = 1
	pillIconTxt.Text = ""
	pillIconTxt.TextColor3 = theme.accent
	pillIconTxt.TextSize = 12
	pillIconTxt.FontFace = fonts.semiBold
	pillIconTxt.Visible = false
	pillIconTxt.Parent = pillIconWrap

	local pillLbl = Instance.new("TextLabel")
	pillLbl.Name = "Title"
	pillLbl.AutomaticSize = Enum.AutomaticSize.X
	pillLbl.Size = UDim2.new(0, 0, 1, 0)
	pillLbl.BackgroundTransparency = 1
	pillLbl.Text = windowTitle
	pillLbl.TextColor3 = theme.text
	pillLbl.TextSize = 13
	pillLbl.FontFace = fonts.semiBold
	pillLbl.TextXAlignment = Enum.TextXAlignment.Left
	pillLbl.LayoutOrder = 3
	pillLbl.Parent = restorePill

	track(restorePill.MouseEnter:Connect(function()
		tweenObj(restorePill, 0.14, { BackgroundTransparency = 0.08 })
		tweenObj(restoreStroke, 0.14, { Transparency = 0.35 })
	end))
	track(restorePill.MouseLeave:Connect(function()
		tweenObj(restorePill, 0.14, { BackgroundTransparency = 0.18 })
		tweenObj(restoreStroke, 0.14, { Transparency = 0.62 })
	end))

	-- Floating Popover Overlay Layer (keeps dropdowns from stretching rows/cards)
	local overlayLayer = Instance.new("Frame")
	overlayLayer.Name = "Overlays"
	overlayLayer.Size = UDim2.fromScale(1, 1)
	overlayLayer.BackgroundTransparency = 1
	overlayLayer.ZIndex = 20
	overlayLayer.Parent = screenGui

	local overlayBackdrop = Instance.new("TextButton")
	overlayBackdrop.Name = "OverlayBackdrop"
	overlayBackdrop.Size = UDim2.fromScale(1, 1)
	overlayBackdrop.BackgroundTransparency = 1
	overlayBackdrop.AutoButtonColor = false
	overlayBackdrop.Text = ""
	overlayBackdrop.Visible = false
	overlayBackdrop.ZIndex = 1
	overlayBackdrop.Parent = overlayLayer

	local activeDropdownClose = nil
	local function closeActiveDropdown()
		if type(activeDropdownClose) == "function" then
			local fn = activeDropdownClose
			activeDropdownClose = nil
			fn()
		end
		overlayBackdrop.Visible = false
	end

	track(overlayBackdrop.MouseButton1Click:Connect(function()
		closeActiveDropdown()
	end))

	-- Notification Stack
	local notifyHolder = Instance.new("Frame")
	notifyHolder.Name = "Notifications"
	notifyHolder.Size = UDim2.fromOffset(320, 420)
	notifyHolder.AnchorPoint = Vector2.new(1, 1)
	notifyHolder.Position = UDim2.new(1, -18, 1, -28)
	notifyHolder.BackgroundTransparency = 1
	notifyHolder.Parent = screenGui

	local notifyLayout = Instance.new("UIListLayout")
	notifyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	notifyLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	notifyLayout.Padding = UDim.new(0, 10)
	notifyLayout.Parent = notifyHolder

	-- Draggable Window Helper
	local function attachDrag(handle, target)
		local dragging = false
		local dragStart
		local startPos

		track(handle.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = target.Position
			end
		end))

		track(userInputService.InputChanged:Connect(function(input)
			if not dragging then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				local delta = input.Position - dragStart
				target.Position = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				)
			end
		end))

		track(userInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end))
	end

	-- ================= BODY: 2 PARTS (SIDEBAR + 1-COLUMN CONTENT) =================
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 0)
	body.Size = UDim2.fromScale(1, 1)
	body.BackgroundTransparency = 1
	body.Parent = main

	-- PART 1: SIDEBAR (Brand Header + Tabs + Footer)
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.Size = UDim2.new(0, sidebarWidth, 1, 0)
	sidebar.BackgroundTransparency = 1
	sidebar.BorderSizePixel = 0
	sidebar.Parent = body

	local sidebarRightBorder = Instance.new("Frame")
	sidebarRightBorder.Size = UDim2.new(0, 1, 1, 0)
	sidebarRightBorder.Position = UDim2.new(1, -1, 0, 0)
	sidebarRightBorder.BackgroundColor3 = theme.softBorder
	sidebarRightBorder.BorderSizePixel = 0
	sidebarRightBorder.Parent = sidebar

	-- Sidebar Brand Header (Icon | Title / SubTitle)
	local brandIconId = "135864740534728"
	local brandDiscord = "discord.gg/rS4Sj9btBY"

	local brandHeight = 60
	local brandHeader = Instance.new("Frame")
	brandHeader.Name = "BrandHeader"
	brandHeader.Size = UDim2.new(1, -1, 0, brandHeight)
	brandHeader.BackgroundTransparency = 1
	brandHeader.Parent = sidebar

	local brandBottomBorder = Instance.new("Frame")
	brandBottomBorder.Size = UDim2.new(1, 0, 0, 1)
	brandBottomBorder.Position = UDim2.new(0, 0, 1, -1)
	brandBottomBorder.BackgroundColor3 = theme.softBorder
	brandBottomBorder.BorderSizePixel = 0
	brandBottomBorder.Parent = brandHeader

	local brandLogoSize = math.clamp(tonumber(p.iconsize) or 48, 24, 56)

	local brandLogoFrame = Instance.new("Frame")
	brandLogoFrame.Name = "BrandLogo"
	brandLogoFrame.Size = UDim2.fromOffset(brandLogoSize, brandLogoSize)
	brandLogoFrame.Position = UDim2.new(0, 10, 0.5, -math.floor(brandLogoSize / 2))
	brandLogoFrame.BackgroundTransparency = 1
	brandLogoFrame.BorderSizePixel = 0
	brandLogoFrame.ClipsDescendants = false
	brandLogoFrame.Parent = brandHeader

	local brandIconImg = Instance.new("ImageLabel")
	brandIconImg.Name = "BrandIcon"
	brandIconImg.Size = UDim2.fromScale(1, 1)
	brandIconImg.BackgroundTransparency = 1
	brandIconImg.BorderSizePixel = 0
	brandIconImg.ScaleType = Enum.ScaleType.Fit
	brandIconImg.Parent = brandLogoFrame

	local brandIconTxt = Instance.new("TextLabel")
	brandIconTxt.Name = "BrandIconText"
	brandIconTxt.Size = UDim2.fromScale(1, 1)
	brandIconTxt.BackgroundTransparency = 1
	brandIconTxt.Text = ""
	brandIconTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
	brandIconTxt.TextSize = 22
	brandIconTxt.FontFace = fonts.semiBold
	brandIconTxt.Visible = false
	brandIconTxt.Parent = brandLogoFrame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Size = UDim2.new(1, -(10 + brandLogoSize + 18), 0, 18)
	titleLabel.Position = UDim2.fromOffset(10 + brandLogoSize + 8, 13)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = windowTitle
	titleLabel.TextColor3 = theme.text
	titleLabel.TextSize = 14
	titleLabel.FontFace = fonts.semiBold
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Parent = brandHeader

	local rawSub = if p.subtitle ~= nil then p.subtitle elseif p.sub ~= nil then p.sub elseif p.discord ~= nil then p.discord else brandDiscord
	local initSubText = (rawSub == false) and "" or tostring(rawSub)

	local subLabel = Instance.new("TextButton")
	subLabel.Name = "SubLabel"
	subLabel.Size = UDim2.new(1, -(10 + brandLogoSize + 18), 0, 14)
	subLabel.Position = UDim2.fromOffset(10 + brandLogoSize + 8, 33)
	subLabel.BackgroundTransparency = 1
	subLabel.AutoButtonColor = false
	subLabel.Text = initSubText
	subLabel.TextColor3 = theme.subText
	subLabel.TextSize = 10
	subLabel.FontFace = fonts.mono
	subLabel.TextXAlignment = Enum.TextXAlignment.Left
	subLabel.TextTruncate = Enum.TextTruncate.AtEnd
	subLabel.Parent = brandHeader

	local function updateBrandLayout()
		local hasIcon = brandLogoFrame.Visible
		local hasSub = subLabel.Text ~= ""
		local textX = hasIcon and (10 + brandLogoSize + 8) or 14
		local widthOff = hasIcon and -(10 + brandLogoSize + 18) or -24
		titleLabel.Size = UDim2.new(1, widthOff, 0, 18)
		titleLabel.Position = UDim2.fromOffset(textX, hasSub and 13 or 21)
		subLabel.Size = UDim2.new(1, widthOff, 0, 14)
		subLabel.Position = UDim2.fromOffset(textX, 33)
		subLabel.Visible = hasSub
	end

	local function applyPillIcon(iconProp, iconColorProp)
		if iconProp == false or iconProp == "" then
			pillIconWrap.Visible = false
			return
		end

		pillIconWrap.Visible = true
		local customTint = typeof(iconColorProp) == "Color3" and iconColorProp or nil

		local function setFullBleedPillImage(imgStr)
			pillIconTxt.Visible = false
			pillIconImg.Visible = true
			pillIconImg.AnchorPoint = Vector2.new(0, 0)
			pillIconImg.Position = UDim2.fromScale(0, 0)
			pillIconImg.Size = UDim2.fromScale(1, 1)
			pillIconImg.Image = imgStr
			pillIconImg.ImageRectOffset = Vector2.zero
			pillIconImg.ImageRectSize = Vector2.zero
			pillIconImg.ImageColor3 = Color3.fromRGB(255, 255, 255)
		end

		if iconProp == nil then
			setFullBleedPillImage("rbxthumb://type=Asset&id=" .. brandIconId .. "&w=150&h=150")
			return
		end

		if type(iconProp) == "number" then
			setFullBleedPillImage("rbxthumb://type=Asset&id=" .. tostring(math.floor(iconProp)) .. "&w=150&h=150")
			return
		end

		if type(iconProp) == "string" then
			local trimmed = iconProp:gsub("^%s+", ""):gsub("%s+$", "")
			local lowerTrim = string.lower(trimmed)
			if trimmed:match("^%d+$") then
				setFullBleedPillImage("rbxthumb://type=Asset&id=" .. trimmed .. "&w=150&h=150")
				return
			elseif lowerTrim:sub(1, 13) == "rbxassetid://"
				or lowerTrim:sub(1, 11) == "rbxthumb://"
				or lowerTrim:sub(1, 11) == "rbxasset://"
				or lowerTrim:sub(1, 7) == "http://"
				or lowerTrim:sub(1, 8) == "https://" then
				setFullBleedPillImage(trimmed)
				return
			end
		end

		local iconData = resolveIconData(iconProp)
		if iconData then
			pillIconTxt.Visible = false
			pillIconImg.Visible = true
			pillIconImg.AnchorPoint = Vector2.new(0.5, 0.5)
			pillIconImg.Position = UDim2.fromScale(0.5, 0.5)
			pillIconImg.Size = UDim2.fromOffset(16, 16)
			pillIconImg.Image = iconData.image
			pillIconImg.ImageRectOffset = iconData.imageRectOffset or Vector2.zero
			pillIconImg.ImageRectSize = iconData.imageRectSize or Vector2.zero
			pillIconImg.ImageColor3 = resolveIconColor(iconProp, customTint, theme.accent)
		else
			pillIconImg.Visible = false
			pillIconTxt.Visible = true
			pillIconTxt.Text = tostring(iconProp)
			pillIconTxt.TextColor3 = customTint or theme.accent
		end
	end

	local function applyBrandIcon(iconProp, iconColorProp)
		applyPillIcon(iconProp, iconColorProp)
		if iconProp == false or iconProp == "" then
			brandLogoFrame.Visible = false
			updateBrandLayout()
			return
		end

		brandLogoFrame.Visible = true
		brandLogoFrame.BackgroundTransparency = 1
		local customTint = typeof(iconColorProp) == "Color3" and iconColorProp or nil

		local function setFullBleedImage(imgStr, rectOffset, rectSize)
			brandIconTxt.Visible = false
			brandIconImg.Visible = true
			brandIconImg.AnchorPoint = Vector2.new(0, 0)
			brandIconImg.Position = UDim2.fromScale(0, 0)
			brandIconImg.Size = UDim2.fromScale(1, 1)
			brandIconImg.Image = imgStr
			brandIconImg.ImageRectOffset = rectOffset or Vector2.zero
			brandIconImg.ImageRectSize = rectSize or Vector2.zero
			brandIconImg.ImageColor3 = Color3.fromRGB(255, 255, 255)
		end

		if iconProp == nil then
			setFullBleedImage("rbxthumb://type=Asset&id=" .. brandIconId .. "&w=150&h=150")
			updateBrandLayout()
			return
		end

		if type(iconProp) == "number" then
			setFullBleedImage("rbxthumb://type=Asset&id=" .. tostring(math.floor(iconProp)) .. "&w=150&h=150")
			updateBrandLayout()
			return
		end

		if type(iconProp) == "string" then
			local trimmed = iconProp:gsub("^%s+", ""):gsub("%s+$", "")
			local lowerTrim = string.lower(trimmed)
			if trimmed:match("^%d+$") then
				setFullBleedImage("rbxthumb://type=Asset&id=" .. trimmed .. "&w=150&h=150")
				updateBrandLayout()
				return
			elseif lowerTrim:sub(1, 13) == "rbxassetid://"
				or lowerTrim:sub(1, 11) == "rbxthumb://"
				or lowerTrim:sub(1, 11) == "rbxasset://"
				or lowerTrim:sub(1, 7) == "http://"
				or lowerTrim:sub(1, 8) == "https://" then
				setFullBleedImage(trimmed)
				updateBrandLayout()
				return
			end
		end

		local iconData = resolveIconData(iconProp)
		if iconData then
			local lucidePx = math.floor(brandLogoSize * 0.65)
			brandIconTxt.Visible = false
			brandIconImg.Visible = true
			brandIconImg.AnchorPoint = Vector2.new(0.5, 0.5)
			brandIconImg.Position = UDim2.fromScale(0.5, 0.5)
			brandIconImg.Size = UDim2.fromOffset(lucidePx, lucidePx)
			brandIconImg.Image = iconData.image
			brandIconImg.ImageRectOffset = iconData.imageRectOffset or Vector2.zero
			brandIconImg.ImageRectSize = iconData.imageRectSize or Vector2.zero
			brandIconImg.ImageColor3 = resolveIconColor(iconProp, customTint, theme.accent)
		else
			brandIconImg.Visible = false
			brandIconTxt.Visible = true
			brandIconTxt.Text = tostring(iconProp)
			brandIconTxt.TextColor3 = customTint or theme.accent
		end
		updateBrandLayout()
	end

	applyBrandIcon(p.icon, p.iconcolor)

	local footerHeight = 54
	local tabScroll = Instance.new("ScrollingFrame")
	tabScroll.Name = "TabList"
	tabScroll.Position = UDim2.fromOffset(0, brandHeight)
	tabScroll.Size = UDim2.new(1, -1, 1, -(brandHeight + footerHeight))
	tabScroll.BackgroundTransparency = 1
	tabScroll.BorderSizePixel = 0
	tabScroll.CanvasSize = UDim2.fromOffset(0, 0)
	tabScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	tabScroll.ScrollBarThickness = 2
	tabScroll.ScrollBarImageColor3 = theme.border
	tabScroll.Parent = sidebar

	local tabPad = Instance.new("UIPadding")
	tabPad.PaddingTop = UDim.new(0, 8)
	tabPad.PaddingBottom = UDim.new(0, 10)
	tabPad.PaddingLeft = UDim.new(0, 10)
	tabPad.PaddingRight = UDim.new(0, 10)
	tabPad.Parent = tabScroll

	local tabListLayout = Instance.new("UIListLayout")
	tabListLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabListLayout.Padding = UDim.new(0, 4)
	tabListLayout.Parent = tabScroll

	-- Sidebar Footer
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, -1, 0, footerHeight)
	footer.Position = UDim2.new(0, 0, 1, -footerHeight)
	footer.BackgroundTransparency = 1
	footer.Parent = sidebar

	local footerTopBorder = Instance.new("Frame")
	footerTopBorder.Size = UDim2.new(1, 0, 0, 1)
	footerTopBorder.BackgroundColor3 = theme.softBorder
	footerTopBorder.BorderSizePixel = 0
	footerTopBorder.Parent = footer

	local footerUserId = tonumber(p.footeruserid) or (localPlayer and localPlayer.UserId) or 0

	local avatarFrame = Instance.new("Frame")
	avatarFrame.Name = "AvatarFrame"
	avatarFrame.Size = UDim2.fromOffset(32, 32)
	avatarFrame.Position = UDim2.new(0, 10, 0.5, -16)
	avatarFrame.BackgroundColor3 = theme.elementBg
	avatarFrame.BorderSizePixel = 0
	avatarFrame.Parent = footer
	createCorner(avatarFrame, 16)
	createStroke(avatarFrame, theme.border, 1)

	local avatarImg = Instance.new("ImageLabel")
	avatarImg.Name = "Avatar"
	avatarImg.Size = UDim2.fromScale(1, 1)
	avatarImg.BackgroundTransparency = 1
	avatarImg.ScaleType = Enum.ScaleType.Crop
	avatarImg.Parent = avatarFrame
	createCorner(avatarImg, 16)

	local function setFooterAvatar(uid)
		local idNum = tonumber(uid) or 0
		if idNum <= 0 then
			avatarImg.Image = ""
			return
		end
		avatarImg.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(idNum) .. "&w=100&h=100"
		task.spawn(function()
			local ok, thumb, isReady = pcall(function()
				return players:GetUserThumbnailAsync(idNum, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
			end)
			if ok and isReady and type(thumb) == "string" and thumb ~= "" and avatarImg.Parent then
				avatarImg.Image = thumb
			end
		end)
	end

	setFooterAvatar(footerUserId)

	local footerTitle = Instance.new("TextLabel")
	footerTitle.Size = UDim2.new(1, -58, 0, 17)
	footerTitle.Position = UDim2.fromOffset(50, 10)
	footerTitle.BackgroundTransparency = 1
	footerTitle.Text = tostring(p.footertitle or (localPlayer and localPlayer.Name) or "Client")
	footerTitle.TextColor3 = theme.text
	footerTitle.TextSize = 12
	footerTitle.FontFace = fonts.medium
	footerTitle.TextXAlignment = Enum.TextXAlignment.Left
	footerTitle.TextTruncate = Enum.TextTruncate.AtEnd
	footerTitle.Parent = footer

	local footerSub = Instance.new("TextLabel")
	footerSub.Size = UDim2.new(1, -58, 0, 14)
	footerSub.Position = UDim2.fromOffset(50, 29)
	footerSub.BackgroundTransparency = 1
	footerSub.Text = tostring(p.footersub or (footerUserId > 0 and tostring(footerUserId) or "-"))
	footerSub.TextColor3 = theme.subText
	footerSub.TextSize = 11
	footerSub.FontFace = fonts.mono
	footerSub.TextXAlignment = Enum.TextXAlignment.Left
	footerSub.TextTruncate = Enum.TextTruncate.AtEnd
	footerSub.Parent = footer

	-- PART 2: CONTENT PANEL (Top Controls + 1-Column Pages)
	local contentPanel = Instance.new("Frame")
	contentPanel.Name = "ContentPanel"
	contentPanel.Position = UDim2.fromOffset(sidebarWidth, 0)
	contentPanel.Size = UDim2.new(1, -sidebarWidth, 1, 0)
	contentPanel.BackgroundTransparency = 1
	contentPanel.Parent = body

	local contentTopHeight = 60
	local contentTopbar = Instance.new("Frame")
	contentTopbar.Name = "ContentTopbar"
	contentTopbar.Size = UDim2.new(1, 0, 0, contentTopHeight)
	contentTopbar.BackgroundTransparency = 1
	contentTopbar.Parent = contentPanel

	local contentTopBorder = Instance.new("Frame")
	contentTopBorder.Size = UDim2.new(1, 0, 0, 1)
	contentTopBorder.Position = UDim2.new(0, 0, 1, -1)
	contentTopBorder.BackgroundColor3 = theme.softBorder
	contentTopBorder.BorderSizePixel = 0
	contentTopBorder.Parent = contentTopbar

	-- Left: Search Bar (Compact Capsule)
	local searchWrap = Instance.new("Frame")
	searchWrap.Name = "SearchWrap"
	searchWrap.Size = UDim2.fromOffset(220, 32)
	searchWrap.Position = UDim2.new(0, 18, 0.5, -16)
	searchWrap.BackgroundColor3 = Color3.fromRGB(24, 25, 32)
	searchWrap.BackgroundTransparency = 0.12
	searchWrap.BorderSizePixel = 0
	searchWrap.Parent = contentTopbar
	createCorner(searchWrap, 16)
	local searchStroke = createStroke(searchWrap, Color3.fromRGB(62, 65, 80), 1)
	searchStroke.Transparency = 0.35

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.Name = "SearchIcon"
	searchIcon.Size = UDim2.fromOffset(14, 14)
	searchIcon.Position = UDim2.new(0, 12, 0.5, -7)
	searchIcon.BackgroundTransparency = 1
	applyIconToImage(searchIcon, "search")
	searchIcon.ImageColor3 = theme.subText
	searchIcon.ScaleType = Enum.ScaleType.Fit
	searchIcon.Parent = searchWrap

	local searchBox = Instance.new("TextBox")
	searchBox.Name = "SearchBox"
	searchBox.Size = UDim2.new(1, -40, 1, 0)
	searchBox.Position = UDim2.fromOffset(32, 0)
	searchBox.BackgroundTransparency = 1
	searchBox.ClearTextOnFocus = false
	searchBox.Text = ""
	searchBox.PlaceholderText = "Search..."
	searchBox.PlaceholderColor3 = theme.subText
	searchBox.TextColor3 = theme.text
	searchBox.TextSize = 13
	searchBox.FontFace = fonts.regular
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.Parent = searchWrap

	track(searchBox.Focused:Connect(function()
		tweenObj(searchStroke, 0.14, { Color = theme.accent, Transparency = 0 })
	end))
	track(searchBox.FocusLost:Connect(function()
		tweenObj(searchStroke, 0.14, { Color = Color3.fromRGB(62, 65, 80), Transparency = 0.35 })
	end))

	-- Right: iOS 26 Liquid Glass Action Pill
	local actionPill = Instance.new("Frame")
	actionPill.Name = "ActionPill"
	actionPill.AutomaticSize = Enum.AutomaticSize.X
	actionPill.Size = UDim2.new(0, 0, 0, 32)
	actionPill.AnchorPoint = Vector2.new(1, 0.5)
	actionPill.Position = UDim2.new(1, -18, 0.5, 0)
	actionPill.BackgroundColor3 = Color3.fromRGB(36, 38, 48)
	actionPill.BackgroundTransparency = 0.22
	actionPill.BorderSizePixel = 0
	actionPill.Parent = contentTopbar
	createCorner(actionPill, 16)

	local actionGlassGrad = Instance.new("UIGradient")
	actionGlassGrad.Rotation = 90
	actionGlassGrad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(185, 192, 212))
	actionGlassGrad.Parent = actionPill

	local actionStroke = createStroke(actionPill, Color3.fromRGB(148, 156, 182), 1)
	actionStroke.Transparency = 0.62

	local actionStrokeGrad = Instance.new("UIGradient")
	actionStrokeGrad.Rotation = 90
	actionStrokeGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.5, 0.65),
		NumberSequenceKeypoint.new(1, 0.85),
	})
	actionStrokeGrad.Parent = actionStroke

	local actionPad = Instance.new("UIPadding")
	actionPad.PaddingLeft = UDim.new(0, 3)
	actionPad.PaddingRight = UDim.new(0, 3)
	actionPad.PaddingTop = UDim.new(0, 3)
	actionPad.PaddingBottom = UDim.new(0, 3)
	actionPad.Parent = actionPill

	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Padding = UDim.new(0, 2)
	actionLayout.Parent = actionPill

	local function makeIosActionBtn(name, iconName, order, isDanger)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.fromOffset(28, 26)
		btn.BackgroundColor3 = isDanger and Color3.fromRGB(255, 69, 58) or Color3.fromRGB(255, 255, 255)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.LayoutOrder = order
		btn.Parent = actionPill
		createCorner(btn, 13)

		local ico = Instance.new("ImageLabel")
		ico.Size = UDim2.fromOffset(14, 14)
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.Position = UDim2.fromScale(0.5, 0.5)
		ico.BackgroundTransparency = 1
		applyIconToImage(ico, iconName)
		ico.ImageColor3 = Color3.fromRGB(220, 224, 236)
		ico.ScaleType = Enum.ScaleType.Fit
		ico.Parent = btn

		local hoverAlpha = isDanger and 0.76 or 0.86
		local hoverColor = isDanger and Color3.fromRGB(255, 105, 97) or Color3.fromRGB(255, 255, 255)
		local pressAlpha = isDanger and 0.62 or 0.76
		local hovering = false

		track(btn.MouseEnter:Connect(function()
			hovering = true
			tweenObj(btn, 0.14, { BackgroundTransparency = hoverAlpha })
			tweenObj(ico, 0.14, { ImageColor3 = hoverColor })
		end))
		track(btn.MouseLeave:Connect(function()
			hovering = false
			tweenObj(btn, 0.14, { BackgroundTransparency = 1 })
			tweenObj(ico, 0.14, { ImageColor3 = Color3.fromRGB(220, 224, 236) })
		end))
		track(btn.MouseButton1Down:Connect(function()
			tweenObj(btn, 0.08, { BackgroundTransparency = pressAlpha })
		end))
		track(btn.MouseButton1Up:Connect(function()
			tweenObj(btn, 0.1, { BackgroundTransparency = hovering and hoverAlpha or 1 })
		end))
		return btn
	end

	local minBtn = makeIosActionBtn("MinBtn", "minus", 1, false)

	local actionDivider = Instance.new("Frame")
	actionDivider.Name = "ActionDivider"
	actionDivider.Size = UDim2.fromOffset(1, 14)
	actionDivider.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	actionDivider.BackgroundTransparency = 0.86
	actionDivider.BorderSizePixel = 0
	actionDivider.LayoutOrder = 2
	actionDivider.Parent = actionPill

	local closeBtn = makeIosActionBtn("CloseBtn", "x", 3, true)

	attachDrag(brandHeader, main)
	attachDrag(contentTopbar, main)

	local pageContainer = Instance.new("Frame")
	pageContainer.Name = "Pages"
	pageContainer.Position = UDim2.fromOffset(0, contentTopHeight)
	pageContainer.Size = UDim2.new(1, 0, 1, -contentTopHeight)
	pageContainer.BackgroundTransparency = 1
	pageContainer.ClipsDescendants = true
	pageContainer.Parent = contentPanel

	-- ================= WINDOW OBJECT & PUBLIC API =================
	local window = {
		options = {},
		tabs = {},
		activeTab = nil,
		theme = theme,
		screenGui = screenGui,
		main = main,
		isReady = not enableIntro,
	}

	local function playWindowPopIn()
		if destroyed then
			return
		end
		main.Visible = true
		restorePill.Visible = false
		stopPillPing()
		window.isReady = true
		mainScale.Scale = 0.93
		main.Position = UDim2.new(0.5, 0, 0.5, 14)
		local popInfo = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		tweenService:Create(mainScale, popInfo, { Scale = 1 }):Play()
		tweenService:Create(main, popInfo, { Position = UDim2.fromScale(0.5, 0.5) }):Play()
	end

	local function playSignatureIntro()
		if destroyed or not enableIntro then
			return
		end
		introActive = true
		main.Visible = false
		restorePill.Visible = false
		stopPillPing()

		local introCard = Instance.new("Frame")
		introCard.Name = "SignatureIntro"
		introCard.AutomaticSize = Enum.AutomaticSize.X
		introCard.Size = UDim2.fromOffset(0, 148)
		introCard.AnchorPoint = Vector2.new(0.5, 0.5)
		introCard.Position = UDim2.fromScale(0.5, 0.5)
		introCard.BackgroundColor3 = theme.mainBg
		introCard.BackgroundTransparency = 1
		introCard.BorderSizePixel = 0
		introCard.ZIndex = 50
		introCard.Parent = screenGui
		createCorner(introCard, 18)

		local introConstraint = Instance.new("UISizeConstraint")
		introConstraint.MinSize = Vector2.new(360, 148)
		introConstraint.Parent = introCard

		local introStroke = createStroke(introCard, theme.windowBorder, 1)
		introStroke.Transparency = 1

		local introScale = Instance.new("UIScale")
		introScale.Scale = 0.94
		introScale.Parent = introCard

		local introPad = Instance.new("UIPadding")
		introPad.PaddingLeft = UDim.new(0, 42)
		introPad.PaddingRight = UDim.new(0, 42)
		introPad.Parent = introCard

		local sigWrap = Instance.new("Frame")
		sigWrap.Name = "SigWrap"
		sigWrap.AutomaticSize = Enum.AutomaticSize.X
		sigWrap.Size = UDim2.fromOffset(0, 80)
		sigWrap.AnchorPoint = Vector2.new(0.5, 0.5)
		sigWrap.Position = UDim2.new(0.5, 0, 0.5, -6)
		sigWrap.BackgroundTransparency = 1
		sigWrap.ZIndex = 51
		sigWrap.Parent = introCard

		local sigWrapPad = Instance.new("UIPadding")
		sigWrapPad.PaddingLeft = UDim.new(0, 12)
		sigWrapPad.PaddingRight = UDim.new(0, 12)
		sigWrapPad.Parent = sigWrap

		local revealSeq = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.44, 0),
			NumberSequenceKeypoint.new(0.56, 1),
			NumberSequenceKeypoint.new(1, 1),
		})

		local sigLbl = Instance.new("TextLabel")
		sigLbl.Name = "Signature"
		sigLbl.AutomaticSize = Enum.AutomaticSize.X
		sigLbl.Size = UDim2.fromOffset(0, 80)
		sigLbl.BackgroundTransparency = 1
		sigLbl.Text = introText
		sigLbl.FontFace = fonts.signature
		sigLbl.TextSize = 54
		sigLbl.TextColor3 = Color3.fromRGB(246, 248, 255)
		sigLbl.TextXAlignment = Enum.TextXAlignment.Center
		sigLbl.TextYAlignment = Enum.TextYAlignment.Center
		sigLbl.ZIndex = 53
		sigLbl.Parent = sigWrap

		local inkGrad = Instance.new("UIGradient")
		inkGrad.Transparency = revealSeq
		inkGrad.Offset = Vector2.new(-0.58, 0)
		inkGrad.Parent = sigLbl

		local glowLbl = Instance.new("TextLabel")
		glowLbl.Name = "SignatureGlow"
		glowLbl.Size = UDim2.fromScale(1, 1)
		glowLbl.Position = UDim2.fromOffset(0, 2)
		glowLbl.BackgroundTransparency = 1
		glowLbl.Text = introText
		glowLbl.FontFace = fonts.signature
		glowLbl.TextSize = 54
		glowLbl.TextColor3 = theme.accent
		glowLbl.TextTransparency = 0.65
		glowLbl.TextXAlignment = Enum.TextXAlignment.Center
		glowLbl.TextYAlignment = Enum.TextYAlignment.Center
		glowLbl.ZIndex = 52
		glowLbl.Parent = sigLbl

		local glowGrad = Instance.new("UIGradient")
		glowGrad.Transparency = revealSeq
		glowGrad.Offset = Vector2.new(-0.58, 0)
		glowGrad.Parent = glowLbl

		local penNib = Instance.new("Frame")
		penNib.Name = "PenNib"
		penNib.Size = UDim2.fromOffset(6, 6)
		penNib.AnchorPoint = Vector2.new(0.5, 0.5)
		penNib.Position = UDim2.new(0, 0, 0.56, 0)
		penNib.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		penNib.BackgroundTransparency = 0
		penNib.BorderSizePixel = 0
		penNib.Visible = false
		penNib.ZIndex = 55
		penNib.Parent = sigLbl
		createCorner(penNib, 999)
		local nibStroke = createStroke(penNib, theme.accent, 2)
		nibStroke.Transparency = 0.35

		local underline = Instance.new("Frame")
		underline.Name = "Underline"
		underline.Size = UDim2.new(0, 0, 0, 2)
		underline.AnchorPoint = Vector2.new(0.5, 0.5)
		underline.Position = UDim2.new(0.5, 0, 0.5, 40)
		underline.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		underline.BackgroundTransparency = 0
		underline.BorderSizePixel = 0
		underline.ZIndex = 52
		underline.Parent = introCard
		createCorner(underline, 999)

		local lineGrad = Instance.new("UIGradient")
		lineGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, theme.accent),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 248, 255)),
			ColorSequenceKeypoint.new(1, theme.accent),
		})
		lineGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.85),
			NumberSequenceKeypoint.new(0.2, 0),
			NumberSequenceKeypoint.new(0.8, 0),
			NumberSequenceKeypoint.new(1, 0.85),
		})
		lineGrad.Parent = underline

		local introCancelled = false
		local hbConn = nil

		cancelIntro = function()
			if introCancelled then
				return
			end
			introCancelled = true
			introActive = false
			window.isReady = true
			if hbConn then
				hbConn:Disconnect()
				hbConn = nil
			end
			if introCard and introCard.Parent then
				introCard:Destroy()
			end
		end

		task.spawn(function()
			local inInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			tweenService:Create(introScale, inInfo, { Scale = 1 }):Play()
			tweenService:Create(introCard, inInfo, { BackgroundTransparency = 0.04 }):Play()
			tweenService:Create(introStroke, inInfo, { Transparency = 0.25 }):Play()
			task.wait(0.16)
			if introCancelled or destroyed then
				return
			end

			penNib.Visible = true
			local startClock = os.clock()
			local doneDraw = false

			hbConn = runService.Heartbeat:Connect(function()
				if introCancelled or destroyed then
					if hbConn then
						hbConn:Disconnect()
						hbConn = nil
					end
					return
				end

				local alpha = math.clamp((os.clock() - startClock) / introDuration, 0, 1)
				local eased = -(math.cos(math.pi * alpha) - 1) / 2
				local offsetX = -0.58 + (1.16 * eased)

				inkGrad.Offset = Vector2.new(offsetX, 0)
				glowGrad.Offset = Vector2.new(offsetX, 0)

				local nibX = math.clamp(offsetX + 0.5, 0, 1)
				local nibWave = math.sin(eased * math.pi * 6) * 4
				penNib.Position = UDim2.new(nibX, 0, 0.56, nibWave)
				if alpha > 0.85 then
					local fade = math.clamp((alpha - 0.85) / 0.15, 0, 1)
					penNib.BackgroundTransparency = fade
					nibStroke.Transparency = 0.35 + (0.65 * fade)
				end

				if alpha >= 1 then
					doneDraw = true
					if hbConn then
						hbConn:Disconnect()
						hbConn = nil
					end
				end
			end)

			while not doneDraw and not introCancelled and not destroyed do
				task.wait(0.03)
			end
			if introCancelled or destroyed then
				return
			end

			penNib.Visible = false
			tweenService:Create(
				underline,
				TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
				{ Size = UDim2.new(0.78, 0, 0, 2) }
			):Play()
			task.wait(0.25)
			if introCancelled or destroyed then
				return
			end

			local outInfo = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
			tweenService:Create(introScale, outInfo, { Scale = 1.04 }):Play()
			tweenService:Create(introCard, outInfo, { BackgroundTransparency = 1 }):Play()
			tweenService:Create(introStroke, outInfo, { Transparency = 1 }):Play()
			tweenService:Create(sigLbl, outInfo, { TextTransparency = 1 }):Play()
			tweenService:Create(glowLbl, outInfo, { TextTransparency = 1 }):Play()
			tweenService:Create(underline, outInfo, { BackgroundTransparency = 1 }):Play()
			task.wait(0.28)
			if introCancelled or destroyed then
				return
			end

			if introCard and introCard.Parent then
				introCard:Destroy()
			end
			introActive = false
			if visible and not destroyed then
				playWindowPopIn()
			end
		end)
	end

	local function updateVisible(state)
		visible = state == true
		if introActive and type(cancelIntro) == "function" then
			cancelIntro()
		end
		window.isReady = true
		if visible then
			main.Visible = true
			restorePill.Visible = false
			stopPillPing()
			mainScale.Scale = 0.95
			tweenObj(mainScale, 0.18, { Scale = 1 })
		else
			main.Visible = false
			restorePill.Visible = true
			startPillPing()
		end
	end

	function window:setVisible(state)
		if destroyed then
			return
		end
		if not state then
			closeActiveDropdown()
		end
		updateVisible(state)
	end

	function window:toggle()
		self:setVisible(not visible)
	end

	function window:waitUntilReady(timeout)
		local deadline = os.clock() + (tonumber(timeout) or 10)
		while not destroyed and not self.isReady and os.clock() < deadline do
			task.wait(0.05)
		end
		return self.isReady == true and not destroyed
	end

	function window:setTitle(title)
		local txt = tostring(title or "ManualUI")
		titleLabel.Text = txt
		pillLbl.Text = txt
	end

	function window:setIcon(icon, iconColor)
		applyBrandIcon(icon, iconColor)
	end

	function window:setSubTitle(sub)
		subLabel.Text = (sub == false or sub == nil) and "" or tostring(sub)
		updateBrandLayout()
	end

	function window:setFooter(title, sub, userId)
		if title ~= nil then
			footerTitle.Text = tostring(title)
		end
		if sub ~= nil then
			footerSub.Text = tostring(sub)
		end
		if userId ~= nil then
			setFooterAvatar(userId)
		end
	end

	local notifyOrder = 0
	function window:notify(nProps)
		if destroyed then
			return
		end
		local np = normalizeProps(nProps)
		notifyOrder += 1
		local duration = tonumber(np.duration) or 3.5
		local nType = string.lower(tostring(np.type or "info"))

		local statusColor = theme.accent
		local defaultIcon = "bell"
		if nType == "success" then
			statusColor = Color3.fromRGB(48, 209, 88)
			defaultIcon = "check"
		elseif nType == "error" or nType == "danger" then
			statusColor = theme.danger
			defaultIcon = "x"
		elseif nType == "warn" or nType == "warning" then
			statusColor = theme.warn
			defaultIcon = "info"
		end

		local iconName = np.icon or defaultIcon
		local badgeColor = np.color or statusColor
		local contentText = tostring(np.content or "")

		local card = Instance.new("Frame")
		card.Name = "Toast"
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Color3.fromRGB(22, 23, 29)
		card.BackgroundTransparency = 1
		card.BorderSizePixel = 0
		card.ClipsDescendants = true
		card.LayoutOrder = notifyOrder
		card.Parent = notifyHolder
		createCorner(card, 16)

		local cardScale = Instance.new("UIScale")
		cardScale.Scale = 0.94
		cardScale.Parent = card

		local cardGrad = Instance.new("UIGradient")
		cardGrad.Rotation = 90
		cardGrad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(236, 238, 246))
		cardGrad.Parent = card

		local toastStroke = createStroke(card, Color3.fromRGB(116, 122, 148), 1)
		toastStroke.Transparency = 1

		local strokeGrad = Instance.new("UIGradient")
		strokeGrad.Rotation = 90
		strokeGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.55, 0.65),
			NumberSequenceKeypoint.new(1, 0.85),
		})
		strokeGrad.Parent = toastStroke

		local bodyWrap = Instance.new("Frame")
		bodyWrap.Size = UDim2.new(1, 0, 0, 0)
		bodyWrap.AutomaticSize = Enum.AutomaticSize.Y
		bodyWrap.BackgroundTransparency = 1
		bodyWrap.Parent = card

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 12)
		pad.PaddingBottom = UDim.new(0, 13)
		pad.PaddingLeft = UDim.new(0, 12)
		pad.PaddingRight = UDim.new(0, 12)
		pad.Parent = bodyWrap

		local iconBg, iconVisual = createIosIconBadge(
			bodyWrap,
			iconName,
			badgeColor,
			statusColor,
			32,
			UDim2.new(0, 0, 0, 0),
			10,
			16
		)
		iconBg.BackgroundTransparency = 1
		if iconVisual:IsA("ImageLabel") then
			iconVisual.ImageTransparency = 1
		else
			iconVisual.TextTransparency = 1
		end

		local textCol = Instance.new("Frame")
		textCol.Size = UDim2.new(1, -66, 0, 0)
		textCol.Position = UDim2.fromOffset(42, 0)
		textCol.AutomaticSize = Enum.AutomaticSize.Y
		textCol.BackgroundTransparency = 1
		textCol.Parent = bodyWrap

		local textLayout = Instance.new("UIListLayout")
		textLayout.SortOrder = Enum.SortOrder.LayoutOrder
		textLayout.Padding = UDim.new(0, 2)
		textLayout.Parent = textCol

		local nTitle = Instance.new("TextLabel")
		nTitle.Size = UDim2.new(1, 0, 0, 18)
		nTitle.BackgroundTransparency = 1
		nTitle.Text = tostring(np.title or "Notification")
		nTitle.TextColor3 = Color3.fromRGB(240, 242, 248)
		nTitle.TextTransparency = 1
		nTitle.TextSize = 14
		nTitle.FontFace = fonts.semiBold
		nTitle.TextXAlignment = Enum.TextXAlignment.Left
		nTitle.TextTruncate = Enum.TextTruncate.AtEnd
		nTitle.LayoutOrder = 1
		nTitle.Parent = textCol

		local nBody
		if contentText ~= "" then
			nBody = Instance.new("TextLabel")
			nBody.Size = UDim2.new(1, 0, 0, 0)
			nBody.AutomaticSize = Enum.AutomaticSize.Y
			nBody.BackgroundTransparency = 1
			nBody.Text = contentText
			nBody.TextColor3 = theme.subText
			nBody.TextTransparency = 1
			nBody.TextSize = 12
			nBody.FontFace = fonts.regular
			nBody.TextWrapped = true
			nBody.TextXAlignment = Enum.TextXAlignment.Left
			nBody.LayoutOrder = 2
			nBody.Parent = textCol
		end

		local closeBtn = Instance.new("TextButton")
		closeBtn.Name = "Dismiss"
		closeBtn.Size = UDim2.fromOffset(20, 20)
		closeBtn.AnchorPoint = Vector2.new(1, 0)
		closeBtn.Position = UDim2.new(1, 0, 0, -1)
		closeBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		closeBtn.BackgroundTransparency = 1
		closeBtn.BorderSizePixel = 0
		closeBtn.AutoButtonColor = false
		closeBtn.Text = ""
		closeBtn.Parent = bodyWrap
		createCorner(closeBtn, 10)

		local closeIco = Instance.new("ImageLabel")
		closeIco.Size = UDim2.fromOffset(11, 11)
		closeIco.AnchorPoint = Vector2.new(0.5, 0.5)
		closeIco.Position = UDim2.fromScale(0.5, 0.5)
		closeIco.BackgroundTransparency = 1
		applyIconToImage(closeIco, "x")
		closeIco.ImageColor3 = theme.subText
		closeIco.ImageTransparency = 1
		closeIco.ScaleType = Enum.ScaleType.Fit
		closeIco.Parent = closeBtn

		local progTrack = Instance.new("Frame")
		progTrack.Size = UDim2.new(1, -28, 0, 2)
		progTrack.AnchorPoint = Vector2.new(0, 1)
		progTrack.Position = UDim2.new(0, 14, 1, -4)
		progTrack.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		progTrack.BackgroundTransparency = 0.94
		progTrack.BorderSizePixel = 0
		progTrack.Parent = card
		createCorner(progTrack, 1)

		local progFill = Instance.new("Frame")
		progFill.Size = UDim2.fromScale(1, 1)
		progFill.BackgroundColor3 = badgeColor
		progFill.BackgroundTransparency = 0.25
		progFill.BorderSizePixel = 0
		progFill.Parent = progTrack
		createCorner(progFill, 1)

		-- Animate In
		tweenObj(cardScale, 0.2, { Scale = 1 })
		tweenObj(card, 0.2, { BackgroundTransparency = 0.04 })
		tweenObj(toastStroke, 0.2, { Transparency = 0.45 })
		tweenObj(iconBg, 0.2, { BackgroundTransparency = 0.08 })
		if iconVisual:IsA("ImageLabel") then
			tweenObj(iconVisual, 0.2, { ImageTransparency = 0 })
		else
			tweenObj(iconVisual, 0.2, { TextTransparency = 0 })
		end
		tweenObj(nTitle, 0.2, { TextTransparency = 0 })
		if nBody then
			tweenObj(nBody, 0.2, { TextTransparency = 0 })
		end
		tweenObj(closeIco, 0.2, { ImageTransparency = 0.2 })

		if duration > 0 then
			local info = TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)
			tweenService:Create(progFill, info, { Size = UDim2.fromScale(0, 1) }):Play()
		end

		local dismissed = false
		local function dismiss()
			if dismissed then
				return
			end
			dismissed = true
			if not card or not card.Parent then
				return
			end
			tweenObj(cardScale, 0.16, { Scale = 0.94 })
			tweenObj(card, 0.16, { BackgroundTransparency = 1 })
			tweenObj(toastStroke, 0.16, { Transparency = 1 })
			tweenObj(iconBg, 0.16, { BackgroundTransparency = 1 })
			if iconVisual:IsA("ImageLabel") then
				tweenObj(iconVisual, 0.16, { ImageTransparency = 1 })
			else
				tweenObj(iconVisual, 0.16, { TextTransparency = 1 })
			end
			tweenObj(nTitle, 0.16, { TextTransparency = 1 })
			if nBody then
				tweenObj(nBody, 0.16, { TextTransparency = 1 })
			end
			tweenObj(closeIco, 0.16, { ImageTransparency = 1 })
			tweenObj(progTrack, 0.16, { BackgroundTransparency = 1 })
			tweenObj(progFill, 0.16, { BackgroundTransparency = 1 })
			task.delay(0.18, function()
				if card and card.Parent then
					card:Destroy()
				end
			end)
		end

		closeBtn.MouseEnter:Connect(function()
			if not dismissed then
				tweenObj(closeBtn, 0.12, { BackgroundTransparency = 0.88 })
				tweenObj(closeIco, 0.12, { ImageColor3 = theme.text, ImageTransparency = 0 })
			end
		end)
		closeBtn.MouseLeave:Connect(function()
			if not dismissed then
				tweenObj(closeBtn, 0.12, { BackgroundTransparency = 1 })
				tweenObj(closeIco, 0.12, { ImageColor3 = theme.subText, ImageTransparency = 0.2 })
			end
		end)
		closeBtn.MouseButton1Click:Connect(dismiss)

		if duration > 0 then
			task.delay(duration, dismiss)
		end
		return { dismiss = dismiss }
	end

	local function ensureFolderPath(folderPath)
		if typeof(isfolder) ~= "function" or typeof(makefolder) ~= "function" then
			return
		end
		local acc = ""
		for segment in string.gmatch(tostring(folderPath), "[^/\\]+") do
			acc = if acc == "" then segment else (acc .. "/" .. segment)
			local okF, exists = pcall(isfolder, acc)
			if okF and not exists then
				pcall(makefolder, acc)
			end
		end
	end

	function window:saveConfig(configName)
		if typeof(writefile) ~= "function" then
			return false, "writefile unavailable"
		end
		local name = tostring(configName or "default")
		ensureFolderPath(configFolder)

		local payload = {}
		for id, opt in pairs(self.options) do
			if opt and opt.getValue then
				local sv = serializeValue(opt:getValue())
				if sv ~= nil then
					payload[id] = sv
				end
			elseif opt and opt.value ~= nil then
				local sv = serializeValue(opt.value)
				if sv ~= nil then
					payload[id] = sv
				end
			end
		end

		local path = configFolder .. "/" .. name .. ".json"
		local ok, err = pcall(function()
			writefile(path, httpService:JSONEncode(payload))
		end)
		return ok, err
	end

	function window:loadConfig(configName)
		if typeof(readfile) ~= "function" or typeof(isfile) ~= "function" then
			return false, "readfile unavailable"
		end
		local name = tostring(configName or "default")
		local path = configFolder .. "/" .. name .. ".json"
		local okExists, exists = pcall(isfile, path)
		if not okExists or not exists then
			return false, "config not found"
		end

		local okRead, raw = pcall(readfile, path)
		if not okRead then
			return false, raw
		end

		local okDec, decoded = pcall(function()
			return httpService:JSONDecode(raw)
		end)
		if not okDec or type(decoded) ~= "table" then
			return false, "invalid json"
		end

		for id, val in pairs(decoded) do
			local opt = self.options[id]
			if opt and opt.setValue then
				opt:setValue(deserializeValue(val))
			end
		end
		return true
	end

	function window:destroy()
		if destroyed then
			return
		end
		destroyed = true
		stopPillPing()
		if type(cancelIntro) == "function" then
			cancelIntro()
		end
		for _, conn in ipairs(connections) do
			pcall(function()
				conn:Disconnect()
			end)
		end
		table.clear(connections)
		if screenGui and screenGui.Parent then
			screenGui:Destroy()
		end
	end

	-- Wire buttons & hotkeys
	track(minBtn.MouseButton1Click:Connect(function()
		window:setVisible(false)
	end))
	track(closeBtn.MouseButton1Click:Connect(function()
		window:destroy()
	end))
	track(restorePill.MouseButton1Click:Connect(function()
		window:setVisible(true)
	end))
	track(subLabel.MouseButton1Click:Connect(function()
		if typeof(setclipboard) == "function" then
			pcall(setclipboard, subLabel.Text)
		end
		window:notify({
			title = "Copied",
			content = subLabel.Text,
			duration = 2.5,
			type = "info",
		})
	end))

	if minimizeKey then
		track(userInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then
				return
			end
			if input.KeyCode == minimizeKey then
				window:toggle()
			end
		end))
	end

	track(screenGui.Destroying:Connect(function()
		if not destroyed then
			destroyed = true
			stopPillPing()
			for _, conn in ipairs(connections) do
				pcall(function()
					conn:Disconnect()
				end)
			end
			table.clear(connections)
		end
	end))

	if env then
		env.__manualUICleanup = function()
			window:destroy()
		end
	end

	local fenv = (getfenv() :: any)
	if type(fenv.STATE) == "table" and type(fenv.STATE.onCleanup) == "function" then
		pcall(fenv.STATE.onCleanup, function()
			window:destroy()
		end)
	end

	track(main:GetPropertyChangedSignal("Position"):Connect(function()
		closeActiveDropdown()
	end))

	-- ================= TAB & 1-COLUMN SECTION BUILDER =================
	local function applySearchFilter(query)
		closeActiveDropdown()
		local q = string.lower((tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")))
		local tab = window.activeTab
		if not tab or not tab.sections then
			return
		end
		for _, sec in ipairs(tab.sections) do
			local visibleCount = 0
			for _, entry in ipairs(sec.rows) do
				local match = (q == "") or (string.find(entry.searchText, q, 1, true) ~= nil)
				entry.frame.Visible = match
				if entry.divider then
					entry.divider.Visible = match and (visibleCount > 0)
				end
				if match then
					visibleCount += 1
				end
			end
			sec.group.Visible = (visibleCount > 0) or (q == "")
		end
	end

	track(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		applySearchFilter(searchBox.Text)
	end))

	function window:selectTab(tabOrTitle)
		local target = tabOrTitle
		if type(tabOrTitle) == "string" then
			for _, t in ipairs(self.tabs) do
				if t.title == tabOrTitle then
					target = t
					break
				end
			end
		end
		if type(target) ~= "table" or not target.page then
			return
		end

		closeActiveDropdown()
		self.activeTab = target

		for _, t in ipairs(self.tabs) do
			local active = (t == target)
			t.page.Visible = active
			tweenObj(t.button, 0.14, {
				BackgroundColor3 = active and theme.elementBg or theme.sidebarBg,
				BackgroundTransparency = active and 0 or 1,
			})
			tweenObj(t.buttonStroke, 0.14, {
				Transparency = active and 0 or 1,
			})
			tweenObj(t.titleLabel, 0.14, {
				TextColor3 = active and theme.text or theme.subText,
			})
			tweenObj(t.iconBg, 0.14, {
				BackgroundTransparency = active and 0 or 0.2,
			})
			if t.iconVisual:IsA("ImageLabel") then
				tweenObj(t.iconVisual, 0.14, {
					ImageTransparency = active and 0 or 0.12,
				})
			else
				tweenObj(t.iconVisual, 0.14, {
					TextTransparency = active and 0 or 0.12,
				})
			end
		end

		applySearchFilter(searchBox.Text)
	end

	local tabOrder = 0
	local currentCategory = nil
	function window:addCategory(cProps)
		if type(cProps) == "string" then
			cProps = { title = cProps }
		end
		local cp = normalizeProps(cProps)
		local catTitle = tostring(cp.title or "Category")
		currentCategory = catTitle

		local isFirst = (tabOrder == 0)
		tabOrder += 1

		local catFrame = Instance.new("Frame")
		catFrame.Name = "Category_" .. catTitle
		catFrame.Size = UDim2.new(1, 0, 0, isFirst and 20 or 28)
		catFrame.BackgroundTransparency = 1
		catFrame.LayoutOrder = tabOrder
		catFrame.Parent = tabScroll

		local catLbl = Instance.new("TextLabel")
		catLbl.Size = UDim2.new(1, -14, 0, 14)
		catLbl.Position = UDim2.fromOffset(8, isFirst and 2 or 10)
		catLbl.BackgroundTransparency = 1
		catLbl.Text = string.upper(catTitle)
		catLbl.TextColor3 = Color3.fromRGB(116, 118, 134)
		catLbl.TextSize = 11
		catLbl.FontFace = fonts.semiBold
		catLbl.TextXAlignment = Enum.TextXAlignment.Left
		catLbl.TextTruncate = Enum.TextTruncate.AtEnd
		catLbl.Parent = catFrame

		return catFrame
	end

	function window:addTab(tProps)
		local tp = normalizeProps(tProps)
		if type(tp.category) == "string" and tp.category ~= "" and tp.category ~= currentCategory then
			self:addCategory(tp.category)
		end
		tabOrder += 1
		local title = tostring(tp.title or ("Tab " .. tabOrder))
		local desc = tostring(tp.description or "")

		-- Sidebar Tab Button
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. title
		btn.Size = UDim2.new(1, 0, 0, 40)
		btn.BackgroundColor3 = theme.sidebarBg
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Text = ""
		btn.LayoutOrder = tabOrder
		btn.Parent = tabScroll
		createCorner(btn, 8)
		local btnStroke = createStroke(btn, theme.elementBorder, 1)
		btnStroke.Transparency = 1

		local iconBg, iconVisual = createIosIconBadge(
			btn,
			tp.icon,
			tp.iconcolor,
			theme.accent,
			28,
			UDim2.new(0, 8, 0.5, -14),
			7,
			17
		)
		iconBg.BackgroundTransparency = 0.2
		if iconVisual:IsA("ImageLabel") then
			iconVisual.ImageTransparency = 0.12
		else
			iconVisual.TextTransparency = 0.12
		end

		local textLbl = Instance.new("TextLabel")
		textLbl.Size = UDim2.new(1, -50, 1, 0)
		textLbl.Position = UDim2.fromOffset(44, 0)
		textLbl.BackgroundTransparency = 1
		textLbl.Text = title
		textLbl.TextColor3 = theme.subText
		textLbl.TextSize = 14
		textLbl.FontFace = fonts.medium
		textLbl.TextXAlignment = Enum.TextXAlignment.Left
		textLbl.TextTruncate = Enum.TextTruncate.AtEnd
		textLbl.Parent = btn

		-- Tab Page with Single Content Column
		local page = Instance.new("Frame")
		page.Name = "Page_" .. title
		page.Size = UDim2.fromScale(1, 1)
		page.BackgroundTransparency = 1
		page.Visible = false
		page.Parent = pageContainer

		local contentCol = Instance.new("ScrollingFrame")
		contentCol.Name = "ContentCol"
		contentCol.Position = UDim2.fromOffset(0, 0)
		contentCol.Size = UDim2.fromScale(1, 1)
		contentCol.BackgroundTransparency = 1
		contentCol.BorderSizePixel = 0
		contentCol.CanvasSize = UDim2.fromOffset(0, 0)
		contentCol.AutomaticCanvasSize = Enum.AutomaticSize.Y
		contentCol.ScrollBarThickness = 2
		contentCol.ScrollBarImageColor3 = Color3.fromRGB(90, 94, 112)
		contentCol.ScrollBarImageTransparency = 0.4
		contentCol.ClipsDescendants = true
		contentCol.Parent = page

		track(contentCol:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
			closeActiveDropdown()
		end))

		local colPad = Instance.new("UIPadding")
		colPad.PaddingTop = UDim.new(0, 16)
		colPad.PaddingBottom = UDim.new(0, 16)
		colPad.PaddingLeft = UDim.new(0, 16)
		colPad.PaddingRight = UDim.new(0, 16)
		colPad.Parent = contentCol

		local colList = Instance.new("UIListLayout")
		colList.SortOrder = Enum.SortOrder.LayoutOrder
		colList.Padding = UDim.new(0, 18)
		colList.Parent = contentCol

		local tab = {
			title = title,
			description = desc,
			icon = tp.icon,
			button = btn,
			buttonStroke = btnStroke,
			iconBg = iconBg,
			iconVisual = iconVisual,
			titleLabel = textLbl,
			page = page,
			contentCol = contentCol,
			sectionCount = 0,
			sections = {},
			defaultSection = nil,
		}

		track(btn.MouseEnter:Connect(function()
			if window.activeTab ~= tab then
				tweenObj(btn, 0.12, { BackgroundColor3 = theme.elementBg, BackgroundTransparency = 0.45 })
			end
		end))
		track(btn.MouseLeave:Connect(function()
			if window.activeTab ~= tab then
				tweenObj(btn, 0.12, { BackgroundTransparency = 1 })
			end
		end))
		track(btn.MouseButton1Click:Connect(function()
			window:selectTab(tab)
		end))

		-- ================= SECTION BUILDER =================
		function tab:addSection(sProps)
			if type(sProps) == "string" then
				sProps = { title = sProps }
			end
			local sp = normalizeProps(sProps)
			local secTitle = tostring(sp.title or "Section")
			local secDesc = type(sp.description) == "string" and sp.description or ""

			self.sectionCount += 1
			local order = self.sectionCount

			local sectionGroup = Instance.new("Frame")
			sectionGroup.Name = "SectionGroup_" .. secTitle
			sectionGroup.Size = UDim2.new(1, 0, 0, 0)
			sectionGroup.AutomaticSize = Enum.AutomaticSize.Y
			sectionGroup.BackgroundTransparency = 1
			sectionGroup.LayoutOrder = order
			sectionGroup.Parent = self.contentCol

			local groupLayout = Instance.new("UIListLayout")
			groupLayout.SortOrder = Enum.SortOrder.LayoutOrder
			groupLayout.Padding = UDim.new(0, 7)
			groupLayout.Parent = sectionGroup

			local header = Instance.new("Frame")
			header.Name = "Header"
			header.Size = UDim2.new(1, 0, 0, 22)
			header.BackgroundTransparency = 1
			header.LayoutOrder = 1
			header.Parent = sectionGroup

			local headerLbl = Instance.new("TextLabel")
			headerLbl.Size = (secDesc ~= "") and UDim2.new(0.6, -8, 1, 0) or UDim2.new(1, -8, 1, 0)
			headerLbl.Position = UDim2.fromOffset(4, 0)
			headerLbl.BackgroundTransparency = 1
			headerLbl.Text = secTitle
			headerLbl.TextColor3 = Color3.fromRGB(240, 242, 248)
			headerLbl.TextSize = 14
			headerLbl.FontFace = fonts.semiBold
			headerLbl.TextXAlignment = Enum.TextXAlignment.Left
			headerLbl.TextTruncate = Enum.TextTruncate.AtEnd
			headerLbl.Parent = header

			if secDesc ~= "" then
				local headerDesc = Instance.new("TextLabel")
				headerDesc.Size = UDim2.new(0.4, -8, 1, 0)
				headerDesc.AnchorPoint = Vector2.new(1, 0)
				headerDesc.Position = UDim2.new(1, -2, 0, 0)
				headerDesc.BackgroundTransparency = 1
				headerDesc.Text = secDesc
				headerDesc.TextColor3 = theme.subText
				headerDesc.TextSize = 12
				headerDesc.FontFace = fonts.regular
				headerDesc.TextXAlignment = Enum.TextXAlignment.Right
				headerDesc.TextTruncate = Enum.TextTruncate.AtEnd
				headerDesc.Parent = header
			end

			local card = Instance.new("Frame")
			card.Name = "ControlsBox"
			card.Size = UDim2.new(1, 0, 0, 0)
			card.AutomaticSize = Enum.AutomaticSize.Y
			card.BackgroundColor3 = Color3.fromRGB(22, 23, 29)
			card.BorderSizePixel = 0
			card.ClipsDescendants = true
			card.LayoutOrder = 2
			card.Parent = sectionGroup
			createCorner(card, 14)
			local cardStroke = createStroke(card, Color3.fromRGB(48, 50, 62), 1)
			cardStroke.Transparency = 0.5

			local container = Instance.new("Frame")
			container.Name = "Items"
			container.Size = UDim2.new(1, 0, 0, 0)
			container.AutomaticSize = Enum.AutomaticSize.Y
			container.BackgroundTransparency = 1
			container.Parent = card

			local pad = Instance.new("UIPadding")
			pad.PaddingTop = UDim.new(0, 0)
			pad.PaddingBottom = UDim.new(0, 0)
			pad.PaddingLeft = UDim.new(0, 0)
			pad.PaddingRight = UDim.new(0, 0)
			pad.Parent = container

			local list = Instance.new("UIListLayout")
			list.SortOrder = Enum.SortOrder.LayoutOrder
			list.Padding = UDim.new(0, 0)
			list.Parent = container

			local section = {
				group = sectionGroup,
				card = card,
				container = container,
				itemOrder = 0,
				rowCount = 0,
				rows = {},
			}
			table.insert(self.sections, section)

			local function nextOrder()
				section.itemOrder += 1
				return section.itemOrder
			end

			local function addRowSeparator()
				local sep = nil
				if section.rowCount > 0 then
					sep = makeDivider(container, Color3.fromRGB(255, 255, 255), nextOrder(), 0, 0.93)
				end
				section.rowCount += 1
				return sep
			end

			local function registerSearchRow(frame, divider, titleText, descText)
				local combined = string.lower(tostring(titleText or "") .. " " .. tostring(descText or ""))
				table.insert(section.rows, {
					frame = frame,
					divider = divider,
					searchText = combined,
				})
			end

			local function makeRowFrame(name, hasDesc, fixedHeight, searchTitle, searchDesc)
				local sep = addRowSeparator()
				local box = Instance.new("Frame")
				box.Name = name
				if fixedHeight then
					box.Size = UDim2.new(1, 0, 0, fixedHeight)
				else
					box.Size = UDim2.new(1, 0, 0, 0)
					box.AutomaticSize = Enum.AutomaticSize.Y
				end
				box.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				box.BackgroundTransparency = 1
				box.BorderSizePixel = 0
				box.LayoutOrder = nextOrder()
				box.Parent = container

				if hasDesc then
					local pad = Instance.new("UIPadding")
					pad.PaddingTop = UDim.new(0, 12)
					pad.PaddingBottom = UDim.new(0, 12)
					pad.PaddingLeft = UDim.new(0, 16)
					pad.PaddingRight = UDim.new(0, 16)
					pad.Parent = box
				end
				if searchTitle ~= nil then
					registerSearchRow(box, sep, searchTitle, searchDesc)
				end
				return box
			end

			local function makeRowContent(parent, minHeight)
				local wrap = Instance.new("Frame")
				wrap.Size = UDim2.new(1, 0, 0, 0)
				wrap.AutomaticSize = Enum.AutomaticSize.Y
				wrap.BackgroundTransparency = 1
				wrap.Parent = parent

				local constraint = Instance.new("UISizeConstraint")
				constraint.MinSize = Vector2.new(0, minHeight or 34)
				constraint.Parent = wrap
				return wrap
			end

			local function makeTitleDesc(parent, titleText, descText, rightReserve, leftOffset)
				local left = leftOffset or 0
				local hasDesc = type(descText) == "string" and descText ~= ""
				local holder = Instance.new("Frame")
				holder.Position = UDim2.fromOffset(left, hasDesc and 0 or 8)
				holder.Size = UDim2.new(1, -(left + (rightReserve or 0)), 0, 0)
				holder.AutomaticSize = Enum.AutomaticSize.Y
				holder.BackgroundTransparency = 1
				holder.Parent = parent

				local hl = Instance.new("UIListLayout")
				hl.SortOrder = Enum.SortOrder.LayoutOrder
				hl.Padding = UDim.new(0, 2)
				hl.Parent = holder

				local tLbl = Instance.new("TextLabel")
				tLbl.Size = UDim2.new(1, 0, 0, 18)
				tLbl.BackgroundTransparency = 1
				tLbl.Text = tostring(titleText or "")
				tLbl.TextColor3 = Color3.fromRGB(236, 238, 245)
				tLbl.TextSize = 14
				tLbl.FontFace = fonts.medium
				tLbl.TextXAlignment = Enum.TextXAlignment.Left
				tLbl.TextTruncate = Enum.TextTruncate.AtEnd
				tLbl.LayoutOrder = 1
				tLbl.Parent = holder

				local dLbl
				if type(descText) == "string" and descText ~= "" then
					dLbl = Instance.new("TextLabel")
					dLbl.Size = UDim2.new(1, 0, 0, 0)
					dLbl.AutomaticSize = Enum.AutomaticSize.Y
					dLbl.BackgroundTransparency = 1
					dLbl.Text = descText
					dLbl.TextColor3 = theme.subText
					dLbl.TextSize = 12
					dLbl.FontFace = fonts.regular
					dLbl.TextWrapped = true
					dLbl.TextXAlignment = Enum.TextXAlignment.Left
					dLbl.LayoutOrder = 2
					dLbl.Parent = holder
				end

				return tLbl, dLbl
			end

			-- ---- 1. TOGGLE ----
			function section:addToggle(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.title or ("Toggle_" .. tostring(section.itemOrder + 1))
				end

				local rowTitle = ep.title or id
				local box = makeRowFrame("Toggle_" .. tostring(id), true, nil, rowTitle, ep.description)
				local topRow = makeRowContent(box, 34)

				local tLbl = makeTitleDesc(topRow, rowTitle, ep.description, 56, 0)

				local switch = Instance.new("Frame")
				switch.Size = UDim2.fromOffset(44, 22)
				switch.AnchorPoint = Vector2.new(1, 0.5)
				switch.Position = UDim2.new(1, 0, 0.5, 0)
				switch.BackgroundColor3 = Color3.fromRGB(54, 56, 68)
				switch.BorderSizePixel = 0
				switch.Parent = topRow
				createCorner(switch, 11)

				local knob = Instance.new("Frame")
				knob.Size = UDim2.fromOffset(18, 18)
				knob.Position = UDim2.fromOffset(2, 2)
				knob.BackgroundColor3 = Color3.fromRGB(240, 242, 248)
				knob.BorderSizePixel = 0
				knob.Parent = switch
				createCorner(knob, 9)

				local hit = Instance.new("TextButton")
				hit.Size = UDim2.fromScale(1, 1)
				hit.BackgroundTransparency = 1
				hit.Text = ""
				hit.Parent = topRow

				local listeners = {}
				local api = {
					value = ep.default == true,
				}
				if type(ep.callback) == "function" then
					table.insert(listeners, ep.callback)
				end

				local function renderToggle(val, instant)
					local swColor = val and theme.accent or Color3.fromRGB(54, 56, 68)
					local kbColor = val and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(224, 226, 236)
					local kbPos = val and UDim2.fromOffset(24, 2) or UDim2.fromOffset(2, 2)
					if instant then
						switch.BackgroundColor3 = swColor
						knob.BackgroundColor3 = kbColor
						knob.Position = kbPos
					else
						tweenObj(switch, 0.16, { BackgroundColor3 = swColor })
						tweenObj(knob, 0.16, { BackgroundColor3 = kbColor, Position = kbPos })
					end
				end

				function api:getValue()
					return self.value
				end

				function api:setValue(v, silent)
					local nextVal = (v == true)
					if self.value == nextVal then
						return
					end
					self.value = nextVal
					renderToggle(nextVal, false)
					if not silent then
						for _, fn in ipairs(listeners) do
							safeCall(fn, nextVal)
						end
					end
				end

				function api:onChanged(fn)
					if type(fn) == "function" then
						table.insert(listeners, fn)
					end
					return self
				end

				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				renderToggle(api.value, true)

				track(hit.MouseEnter:Connect(function()
					tweenObj(box, 0.12, { BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 0.96 })
				end))
				track(hit.MouseLeave:Connect(function()
					tweenObj(box, 0.12, { BackgroundTransparency = 1 })
				end))
				track(hit.MouseButton1Click:Connect(function()
					api:setValue(not api.value, false)
				end))

				window.options[tostring(id)] = api
				return api
			end

			-- ---- 2. BUTTON ----
			function section:addButton(eProps)
				local ep = normalizeProps(eProps)
				local btnTitle = ep.title or "Button"
				local box = makeRowFrame("Button_" .. tostring(btnTitle), true, nil, btnTitle, ep.description)
				local topRow = makeRowContent(box, 34)

				local isAccent = ep.accent == true
				if isAccent then
					box.BackgroundColor3 = theme.accent
					box.BackgroundTransparency = 0.91
				end

				local tLbl = makeTitleDesc(topRow, btnTitle, ep.description, 24, 0)
				if isAccent then
					tLbl.TextColor3 = theme.accent
				end

				local arrow = Instance.new("ImageLabel")
				arrow.Size = UDim2.fromOffset(15, 15)
				arrow.AnchorPoint = Vector2.new(1, 0.5)
				arrow.Position = UDim2.new(1, 0, 0.5, 0)
				arrow.BackgroundTransparency = 1
				applyIconToImage(arrow, "chevron-right")
				arrow.ImageColor3 = isAccent and theme.accent or theme.subText
				arrow.ScaleType = Enum.ScaleType.Fit
				arrow.Parent = topRow

				local hit = Instance.new("TextButton")
				hit.Size = UDim2.fromScale(1, 1)
				hit.BackgroundTransparency = 1
				hit.Text = ""
				hit.Parent = topRow

				local baseBg = isAccent and theme.accent or Color3.fromRGB(255, 255, 255)
				local baseAlpha = isAccent and 0.91 or 1
				local hoverBg = baseBg
				local hoverAlpha = isAccent and 0.85 or 0.96
				local flashAlpha = isAccent and 0.78 or 0.92

				local api = {}
				function api:fire()
					safeCall(ep.callback)
				end
				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				track(hit.MouseEnter:Connect(function()
					tweenObj(box, 0.12, { BackgroundColor3 = hoverBg, BackgroundTransparency = hoverAlpha })
				end))
				track(hit.MouseLeave:Connect(function()
					tweenObj(box, 0.12, { BackgroundColor3 = baseBg, BackgroundTransparency = baseAlpha })
				end))
				track(hit.MouseButton1Click:Connect(function()
					tweenObj(box, 0.06, { BackgroundTransparency = flashAlpha })
					task.delay(0.08, function()
						if box and box.Parent then
							tweenObj(box, 0.12, { BackgroundColor3 = hoverBg, BackgroundTransparency = hoverAlpha })
						end
					end)
					api:fire()
				end))

				return api
			end

			-- ---- 3. SLIDER ----
			function section:addSlider(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.title or ("Slider_" .. tostring(section.itemOrder + 1))
				end

				local minVal = tonumber(ep.min) or 0
				local maxVal = tonumber(ep.max) or 100
				if maxVal <= minVal then
					maxVal = minVal + 1
				end
				local rounding = tonumber(ep.rounding) or 0
				local suffix = tostring(ep.suffix or "")
				local defVal = math.clamp(tonumber(ep.default) or minVal, minVal, maxVal)

				local rowTitle = ep.title or id
				local box = makeRowFrame("Slider_" .. tostring(id), true, nil, rowTitle, ep.description)
				local inner = Instance.new("Frame")
				inner.Size = UDim2.new(1, 0, 0, 0)
				inner.AutomaticSize = Enum.AutomaticSize.Y
				inner.BackgroundTransparency = 1
				inner.Parent = box

				local il = Instance.new("UIListLayout")
				il.SortOrder = Enum.SortOrder.LayoutOrder
				il.Padding = UDim.new(0, 8)
				il.Parent = inner

				local topRow = makeRowContent(inner, 34)
				topRow.LayoutOrder = 1

				local tLbl = makeTitleDesc(topRow, rowTitle, ep.description, 64, 0)

				local valLbl = Instance.new("TextLabel")
				valLbl.AutomaticSize = Enum.AutomaticSize.X
				valLbl.Size = UDim2.new(0, 0, 0, 20)
				valLbl.AnchorPoint = Vector2.new(1, 0.5)
				valLbl.Position = UDim2.new(1, 0, 0.5, 0)
				valLbl.BackgroundTransparency = 1
				valLbl.Text = ""
				valLbl.TextColor3 = theme.subText
				valLbl.TextSize = 13
				valLbl.FontFace = fonts.mono
				valLbl.TextXAlignment = Enum.TextXAlignment.Right
				valLbl.Parent = topRow

				local trackHit = Instance.new("TextButton")
				trackHit.Size = UDim2.new(1, 0, 0, 20)
				trackHit.BackgroundTransparency = 1
				trackHit.Text = ""
				trackHit.LayoutOrder = 2
				trackHit.Parent = inner

				local bar = Instance.new("Frame")
				bar.Size = UDim2.new(1, -14, 0, 4)
				bar.Position = UDim2.new(0, 7, 0.5, -2)
				bar.BackgroundColor3 = Color3.fromRGB(52, 54, 66)
				bar.BorderSizePixel = 0
				bar.Parent = trackHit
				createCorner(bar, 999)

				local fill = Instance.new("Frame")
				fill.Size = UDim2.fromScale(0, 1)
				fill.BackgroundColor3 = theme.accent
				fill.BorderSizePixel = 0
				fill.Parent = bar
				createCorner(fill, 999)

				local knob = Instance.new("Frame")
				knob.Name = "Knob"
				knob.Size = UDim2.fromOffset(14, 14)
				knob.AnchorPoint = Vector2.new(0.5, 0.5)
				knob.Position = UDim2.fromScale(0, 0.5)
				knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
				knob.BorderSizePixel = 0
				knob.ZIndex = 2
				knob.Parent = bar
				createCorner(knob, 999)
				local knobStroke = createStroke(knob, Color3.fromRGB(0, 0, 0), 1)
				knobStroke.Transparency = 0.78

				local listeners = {}
				if type(ep.callback) == "function" then
					table.insert(listeners, ep.callback)
				end

				local function roundVal(n)
					local factor = 10 ^ rounding
					return math.floor(n * factor + 0.5) / factor
				end

				local api = {
					value = roundVal(defVal),
				}

				local function renderSlider(v)
					local ratio = math.clamp((v - minVal) / (maxVal - minVal), 0, 1)
					fill.Size = UDim2.fromScale(ratio, 1)
					knob.Position = UDim2.fromScale(ratio, 0.5)
					if rounding == 0 then
						valLbl.Text = tostring(math.floor(v)) .. suffix
					else
						valLbl.Text = string.format("%." .. rounding .. "f%s", v, suffix)
					end
				end

				function api:getValue()
					return self.value
				end

				function api:setValue(n, silent)
					local clamped = math.clamp(tonumber(n) or minVal, minVal, maxVal)
					local rounded = roundVal(clamped)
					self.value = rounded
					renderSlider(rounded)
					if not silent then
						for _, fn in ipairs(listeners) do
							safeCall(fn, rounded)
						end
					end
				end

				function api:onChanged(fn)
					if type(fn) == "function" then
						table.insert(listeners, fn)
					end
					return self
				end

				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				renderSlider(api.value)

				local sliding = false
				local hovering = false
				local function applyInputX(posX)
					local absPos = bar.AbsolutePosition.X
					local absSize = math.max(bar.AbsoluteSize.X, 1)
					local alpha = math.clamp((posX - absPos) / absSize, 0, 1)
					local raw = minVal + (maxVal - minVal) * alpha
					local nextV = roundVal(raw)
					if nextV ~= api.value then
						api:setValue(nextV, false)
					end
				end

				track(trackHit.MouseEnter:Connect(function()
					hovering = true
					if not sliding then
						tweenObj(knob, 0.12, { Size = UDim2.fromOffset(16, 16) })
					end
				end))
				track(trackHit.MouseLeave:Connect(function()
					hovering = false
					if not sliding then
						tweenObj(knob, 0.12, { Size = UDim2.fromOffset(14, 14) })
					end
				end))
				track(trackHit.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						sliding = true
						tweenObj(knob, 0.1, { Size = UDim2.fromOffset(17, 17) })
						tweenObj(valLbl, 0.1, { TextColor3 = theme.accent })
						applyInputX(input.Position.X)
					end
				end))
				track(userInputService.InputChanged:Connect(function(input)
					if sliding and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
						applyInputX(input.Position.X)
					end
				end))
				track(userInputService.InputEnded:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						if sliding then
							sliding = false
							tweenObj(knob, 0.12, { Size = hovering and UDim2.fromOffset(16, 16) or UDim2.fromOffset(14, 14) })
							tweenObj(valLbl, 0.12, { TextColor3 = theme.subText })
						end
					end
				end))

				window.options[tostring(id)] = api
				return api
			end

			-- ---- 4. DROPDOWN (Floating Overlay Popover, Single & Multi) ----
			function section:addDropdown(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.title or ("Dropdown_" .. tostring(section.itemOrder + 1))
				end

				local isMulti = ep.multi == true
				local allowNull = ep.allownull == true
				local values = type(ep.values) == "table" and ep.values or {}
				local dropWidth = tonumber(ep.width) or 168

				local rowTitle = ep.title or id
				local box = makeRowFrame("Dropdown_" .. tostring(id), true, nil, rowTitle, ep.description)
				local topRow = makeRowContent(box, 34)

				local tLbl = makeTitleDesc(topRow, rowTitle, ep.description, dropWidth + 12, 0)

				local headerBtn = Instance.new("TextButton")
				headerBtn.Size = UDim2.fromOffset(dropWidth, 32)
				headerBtn.AnchorPoint = Vector2.new(1, 0.5)
				headerBtn.Position = UDim2.new(1, 0, 0.5, 0)
				headerBtn.BackgroundColor3 = Color3.fromRGB(32, 33, 42)
				headerBtn.BorderSizePixel = 0
				headerBtn.AutoButtonColor = false
				headerBtn.Text = ""
				headerBtn.Parent = topRow
				createCorner(headerBtn, 9)
				local hdrStroke = createStroke(headerBtn, Color3.fromRGB(66, 69, 86), 1)
				hdrStroke.Transparency = 0.48

				local selLbl = Instance.new("TextLabel")
				selLbl.Size = UDim2.new(1, -30, 1, 0)
				selLbl.Position = UDim2.fromOffset(11, 0)
				selLbl.BackgroundTransparency = 1
				selLbl.Text = "Select..."
				selLbl.TextColor3 = theme.text
				selLbl.TextSize = 13
				selLbl.FontFace = fonts.regular
				selLbl.TextXAlignment = Enum.TextXAlignment.Left
				selLbl.TextTruncate = Enum.TextTruncate.AtEnd
				selLbl.Parent = headerBtn

				local chevron = Instance.new("ImageLabel")
				chevron.Size = UDim2.fromOffset(14, 14)
				chevron.AnchorPoint = Vector2.new(1, 0.5)
				chevron.Position = UDim2.new(1, -9, 0.5, 0)
				chevron.BackgroundTransparency = 1
				applyIconToImage(chevron, "chevron-down")
				chevron.ImageColor3 = theme.subText
				chevron.ScaleType = Enum.ScaleType.Fit
				chevron.Parent = headerBtn

				local listHolder = Instance.new("Frame")
				listHolder.Name = "DropdownPopup_" .. tostring(id)
				listHolder.Size = UDim2.fromOffset(dropWidth, 0)
				listHolder.BackgroundColor3 = Color3.fromRGB(28, 29, 38)
				listHolder.BorderSizePixel = 0
				listHolder.ClipsDescendants = true
				listHolder.Visible = false
				listHolder.ZIndex = 2
				listHolder.Parent = overlayLayer
				createCorner(listHolder, 11)
				local listStroke = createStroke(listHolder, Color3.fromRGB(78, 82, 102), 1)
				listStroke.Transparency = 0.35

				local optScroll = Instance.new("ScrollingFrame")
				optScroll.Size = UDim2.fromScale(1, 1)
				optScroll.BackgroundTransparency = 1
				optScroll.BorderSizePixel = 0
				optScroll.CanvasSize = UDim2.fromOffset(0, 0)
				optScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
				optScroll.ScrollBarThickness = 2
				optScroll.ScrollBarImageColor3 = theme.border
				optScroll.Parent = listHolder

				local optPad = Instance.new("UIPadding")
				optPad.PaddingTop = UDim.new(0, 4)
				optPad.PaddingBottom = UDim.new(0, 4)
				optPad.PaddingLeft = UDim.new(0, 4)
				optPad.PaddingRight = UDim.new(0, 4)
				optPad.Parent = optScroll

				local optLayout = Instance.new("UIListLayout")
				optLayout.SortOrder = Enum.SortOrder.LayoutOrder
				optLayout.Padding = UDim.new(0, 2)
				optLayout.Parent = optScroll

				local listeners = {}
				if type(ep.callback) == "function" then
					table.insert(listeners, ep.callback)
				end

				local api = {
					value = isMulti and {} or ep.default,
					multi = isMulti,
					values = values,
				}
				if isMulti and type(ep.default) == "table" then
					for k, v in pairs(ep.default) do
						if type(k) == "number" then
							api.value[tostring(v)] = true
						elseif v == true then
							api.value[tostring(k)] = true
						end
					end
				end

				local optRefs = {}
				local expanded = false

				local function closePopup()
					if not expanded then
						return
					end
					expanded = false
					listHolder.Visible = false
					listHolder.Size = UDim2.fromOffset(dropWidth, 0)
					tweenObj(chevron, 0.16, { Rotation = 0 })
					tweenObj(hdrStroke, 0.14, { Color = Color3.fromRGB(66, 69, 86), Transparency = 0.48 })
					if activeDropdownClose == closePopup then
						activeDropdownClose = nil
						overlayBackdrop.Visible = false
					end
				end

				local function openPopup()
					closeActiveDropdown()
					expanded = true
					activeDropdownClose = closePopup
					task.defer(function()
						if expanded and activeDropdownClose == closePopup then
							overlayBackdrop.Visible = true
						end
					end)

					local h = math.max(math.min(#api.values * 30 + 8, 158), 36)
					local ovPos = overlayLayer.AbsolutePosition
					local ovSize = overlayLayer.AbsoluteSize
					local absPos = headerBtn.AbsolutePosition
					local absSize = headerBtn.AbsoluteSize
					local relBtnX = absPos.X - ovPos.X
					local relBtnY = absPos.Y - ovPos.Y

					local x = math.clamp(relBtnX + absSize.X - dropWidth, 8, math.max(ovSize.X - dropWidth - 8, 8))
					local openDown = (relBtnY + absSize.Y + 3 + h <= ovSize.Y - 10)
					local y = openDown and (relBtnY + absSize.Y + 3) or math.max(relBtnY - 3 - h, 8)

					listHolder.Position = UDim2.fromOffset(x, openDown and (y - 4) or (y + 4))
					listHolder.Size = UDim2.fromOffset(dropWidth, math.max(h - 8, 24))
					listHolder.Visible = true
					tweenObj(listHolder, 0.16, {
						Position = UDim2.fromOffset(x, y),
						Size = UDim2.fromOffset(dropWidth, h),
					})
					tweenObj(chevron, 0.16, { Rotation = 180 })
					tweenObj(hdrStroke, 0.14, { Color = theme.accent, Transparency = 0 })
				end

				local function formatSelection()
					if isMulti then
						local picked = {}
						for _, v in ipairs(api.values) do
							local s = tostring(v)
							if api.value[s] then
								table.insert(picked, s)
							end
						end
						if #picked == 0 then
							selLbl.Text = "None"
							selLbl.TextColor3 = theme.subText
						else
							selLbl.Text = table.concat(picked, ", ")
							selLbl.TextColor3 = theme.text
						end
					else
						if api.value == nil or api.value == "" then
							selLbl.Text = "None"
							selLbl.TextColor3 = theme.subText
						else
							selLbl.Text = tostring(api.value)
							selLbl.TextColor3 = theme.text
						end
					end
				end

				local function refreshOptionVisuals()
					for valStr, ref in pairs(optRefs) do
						local selected = isMulti and (api.value[valStr] == true) or (tostring(api.value) == valStr)
						ref.selected = selected
						ref.btn.BackgroundColor3 = selected and theme.accent or Color3.fromRGB(255, 255, 255)
						ref.btn.BackgroundTransparency = selected and 0.86 or 1
						ref.lbl.TextColor3 = selected and theme.accent or theme.text
						ref.chk.Visible = selected
					end
					formatSelection()
				end

				local function rebuildOptions()
					for _, child in ipairs(optScroll:GetChildren()) do
						if child:IsA("TextButton") then
							child:Destroy()
						end
					end
					table.clear(optRefs)

					for i, v in ipairs(api.values) do
						local valStr = tostring(v)
						local oBtn = Instance.new("TextButton")
						oBtn.Size = UDim2.new(1, 0, 0, 28)
						oBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
						oBtn.BackgroundTransparency = 1
						oBtn.BorderSizePixel = 0
						oBtn.AutoButtonColor = false
						oBtn.Text = ""
						oBtn.LayoutOrder = i
						oBtn.Parent = optScroll
						createCorner(oBtn, 7)

						local oLbl = Instance.new("TextLabel")
						oLbl.Size = UDim2.new(1, -30, 1, 0)
						oLbl.Position = UDim2.fromOffset(10, 0)
						oLbl.BackgroundTransparency = 1
						oLbl.Text = valStr
						oLbl.TextColor3 = theme.text
						oLbl.TextSize = 13
						oLbl.FontFace = fonts.regular
						oLbl.TextXAlignment = Enum.TextXAlignment.Left
						oLbl.TextTruncate = Enum.TextTruncate.AtEnd
						oLbl.Parent = oBtn

						local chk = Instance.new("ImageLabel")
						chk.Size = UDim2.fromOffset(13, 13)
						chk.AnchorPoint = Vector2.new(1, 0.5)
						chk.Position = UDim2.new(1, -9, 0.5, 0)
						chk.BackgroundTransparency = 1
						applyIconToImage(chk, "check")
						chk.ImageColor3 = theme.accent
						chk.ScaleType = Enum.ScaleType.Fit
						chk.Visible = false
						chk.Parent = oBtn

						local ref = { btn = oBtn, lbl = oLbl, chk = chk, selected = false }
						optRefs[valStr] = ref

						oBtn.MouseEnter:Connect(function()
							if not ref.selected then
								tweenObj(oBtn, 0.1, { BackgroundTransparency = 0.95 })
							end
						end)
						oBtn.MouseLeave:Connect(function()
							if not ref.selected then
								tweenObj(oBtn, 0.1, { BackgroundTransparency = 1 })
							end
						end)

						oBtn.MouseButton1Click:Connect(function()
							if isMulti then
								local nextTbl = {}
								for k, b in pairs(api.value) do
									nextTbl[k] = b
								end
								nextTbl[valStr] = not nextTbl[valStr]
								if not nextTbl[valStr] then
									nextTbl[valStr] = nil
								end
								api:setValue(nextTbl, false)
							else
								if allowNull and api.value == v then
									api:setValue(nil, false)
								else
									api:setValue(v, false)
								end
								closePopup()
							end
						end)
					end

					if expanded then
						local h = math.max(math.min(#api.values * 30 + 8, 158), 36)
						listHolder.Size = UDim2.fromOffset(dropWidth, h)
					end
					refreshOptionVisuals()
				end

				function api:getValue()
					return self.value
				end

				function api:setValue(v, silent)
					if isMulti then
						local tbl = {}
						if type(v) == "table" then
							for k, val in pairs(v) do
								if type(k) == "number" then
									tbl[tostring(val)] = true
								elseif val == true then
									tbl[tostring(k)] = true
								end
							end
						end
						self.value = tbl
					else
						self.value = v
					end
					refreshOptionVisuals()
					if not silent then
						for _, fn in ipairs(listeners) do
							safeCall(fn, self.value)
						end
					end
				end

				function api:setValues(newValues)
					self.values = type(newValues) == "table" and newValues or {}
					rebuildOptions()
				end

				function api:onChanged(fn)
					if type(fn) == "function" then
						table.insert(listeners, fn)
					end
					return self
				end

				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				rebuildOptions()

				track(headerBtn.MouseButton1Click:Connect(function()
					if expanded then
						closePopup()
					else
						openPopup()
					end
				end))

				window.options[tostring(id)] = api
				return api
			end

			-- ---- 5. INPUT ----
			function section:addInput(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.title or ("Input_" .. tostring(section.itemOrder + 1))
				end

				local numeric = ep.numeric == true
				local finishedOnly = ep.finished == true
				local isFullWidth = ep.fullwidth == true
				local inputWidth = tonumber(ep.width) or 168

				local rowTitle = ep.title or id
				local box = makeRowFrame("Input_" .. tostring(id), true, nil, rowTitle, ep.description)
				local tLbl
				local inputFrame

				if isFullWidth then
					local inner = Instance.new("Frame")
					inner.Size = UDim2.new(1, 0, 0, 0)
					inner.AutomaticSize = Enum.AutomaticSize.Y
					inner.BackgroundTransparency = 1
					inner.Parent = box

					local il = Instance.new("UIListLayout")
					il.SortOrder = Enum.SortOrder.LayoutOrder
					il.Padding = UDim.new(0, 6)
					il.Parent = inner

					local topRow = makeRowContent(inner, 34)
					topRow.LayoutOrder = 1

					tLbl = makeTitleDesc(topRow, rowTitle, ep.description, 0, 0)

					inputFrame = Instance.new("Frame")
					inputFrame.Size = UDim2.new(1, 0, 0, 32)
					inputFrame.LayoutOrder = 2
					inputFrame.Parent = inner
				else
					local rowWrap = makeRowContent(box, 34)

					tLbl = makeTitleDesc(rowWrap, rowTitle, ep.description, inputWidth + 12, 0)

					inputFrame = Instance.new("Frame")
					inputFrame.Size = UDim2.fromOffset(inputWidth, 32)
					inputFrame.AnchorPoint = Vector2.new(1, 0.5)
					inputFrame.Position = UDim2.new(1, 0, 0.5, 0)
					inputFrame.Parent = rowWrap
				end

				inputFrame.BackgroundColor3 = Color3.fromRGB(32, 33, 42)
				inputFrame.BorderSizePixel = 0
				createCorner(inputFrame, 9)
				local inStroke = createStroke(inputFrame, Color3.fromRGB(66, 69, 86), 1)
				inStroke.Transparency = 0.48

				local textBox = Instance.new("TextBox")
				textBox.Size = UDim2.new(1, -20, 1, 0)
				textBox.Position = UDim2.fromOffset(10, 0)
				textBox.BackgroundTransparency = 1
				textBox.ClearTextOnFocus = false
				textBox.Text = tostring(ep.default or "")
				textBox.PlaceholderText = tostring(ep.placeholder or "Type here...")
				textBox.PlaceholderColor3 = theme.subText
				textBox.TextColor3 = theme.text
				textBox.TextSize = 13
				textBox.FontFace = fonts.regular
				textBox.TextXAlignment = Enum.TextXAlignment.Left
				textBox.Parent = inputFrame

				local listeners = {}
				if type(ep.callback) == "function" then
					table.insert(listeners, ep.callback)
				end

				local api = {
					value = textBox.Text,
				}

				function api:getValue()
					return self.value
				end

				function api:setValue(s, silent)
					local str = tostring(s or "")
					if numeric then
						str = str:gsub("[^%d%.%-]", "")
					end
					self.value = str
					if textBox.Text ~= str then
						textBox.Text = str
					end
					if not silent then
						for _, fn in ipairs(listeners) do
							safeCall(fn, str)
						end
					end
				end

				function api:onChanged(fn)
					if type(fn) == "function" then
						table.insert(listeners, fn)
					end
					return self
				end

				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				track(textBox.Focused:Connect(function()
					tweenObj(inStroke, 0.14, { Color = theme.accent, Transparency = 0 })
				end))

				if not finishedOnly then
					track(textBox:GetPropertyChangedSignal("Text"):Connect(function()
						local txt = textBox.Text
						if numeric then
							local clean = txt:gsub("[^%d%.%-]", "")
							if clean ~= txt then
								textBox.Text = clean
								return
							end
						end
						if api.value ~= txt then
							api.value = txt
							for _, fn in ipairs(listeners) do
								safeCall(fn, txt)
							end
						end
					end))
				end

				track(textBox.FocusLost:Connect(function()
					tweenObj(inStroke, 0.14, { Color = Color3.fromRGB(66, 69, 86), Transparency = 0.48 })
					if finishedOnly then
						api:setValue(textBox.Text, false)
					end
				end))

				window.options[tostring(id)] = api
				return api
			end

			-- ---- 6. KEYBIND ----
			function section:addKeybind(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.title or ("Keybind_" .. tostring(section.itemOrder + 1))
				end

				local defaultKey = resolveKeyCode(ep.default, nil)
				if defaultKey == false then
					defaultKey = nil
				end

				local rowTitle = ep.title or id
				local box = makeRowFrame("Keybind_" .. tostring(id), true, nil, rowTitle, ep.description)
				local topRow = makeRowContent(box, 34)

				local tLbl = makeTitleDesc(topRow, rowTitle, ep.description, 78, 0)

				local bindBtn = Instance.new("TextButton")
				bindBtn.Size = UDim2.fromOffset(68, 32)
				bindBtn.AnchorPoint = Vector2.new(1, 0.5)
				bindBtn.Position = UDim2.new(1, 0, 0.5, 0)
				bindBtn.BackgroundColor3 = Color3.fromRGB(32, 33, 42)
				bindBtn.BorderSizePixel = 0
				bindBtn.AutoButtonColor = false
				bindBtn.Text = keyCodeName(defaultKey)
				bindBtn.TextColor3 = theme.text
				bindBtn.TextSize = 12
				bindBtn.FontFace = fonts.mono
				bindBtn.Parent = topRow
				createCorner(bindBtn, 9)
				local bStroke = createStroke(bindBtn, Color3.fromRGB(66, 69, 86), 1)
				bStroke.Transparency = 0.48

				local changeListeners = {}
				if type(ep.changedcallback) == "function" then
					table.insert(changeListeners, ep.changedcallback)
				end

				local api = {
					value = defaultKey,
				}
				local listening = false

				function api:getValue()
					return self.value
				end

				function api:setValue(kc, silent)
					self.value = kc
					bindBtn.Text = keyCodeName(kc)
					if not silent then
						for _, fn in ipairs(changeListeners) do
							safeCall(fn, kc)
						end
					end
				end

				function api:onChanged(fn)
					if type(fn) == "function" then
						table.insert(changeListeners, fn)
					end
					return self
				end

				function api:setTitle(t)
					tLbl.Text = tostring(t)
				end

				track(bindBtn.MouseButton1Click:Connect(function()
					listening = true
					bindBtn.Text = "..."
					bindBtn.TextColor3 = theme.accent
					bStroke.Color = theme.accent
					bStroke.Transparency = 0
				end))

				track(userInputService.InputBegan:Connect(function(input, gameProcessed)
					if listening then
						if input.UserInputType == Enum.UserInputType.Keyboard then
							listening = false
							bindBtn.TextColor3 = theme.text
							bStroke.Color = Color3.fromRGB(66, 69, 86)
							bStroke.Transparency = 0.48
							if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
								api:setValue(nil, false)
							else
								api:setValue(input.KeyCode, false)
							end
						end
						return
					end
					if not gameProcessed and api.value and input.KeyCode == api.value then
						safeCall(ep.callback, api.value)
					end
				end))

				window.options[tostring(id)] = api
				return api
			end

			-- ---- 7. PARAGRAPH ----
			function section:addParagraph(eProps)
				local ep = normalizeProps(eProps)
				local pTitle = ep.title or "Info"
				local pContent = ep.content or ""
				local box = makeRowFrame("Paragraph", true, nil, pTitle, pContent)
				local boxConstraint = Instance.new("UISizeConstraint")
				boxConstraint.MinSize = Vector2.new(0, 58)
				boxConstraint.Parent = box

				local tLbl, dLbl = makeTitleDesc(box, pTitle, pContent, 0, 0)

				local api = {}
				function api:setTitle(t)
					tLbl.Text = tostring(t or "")
				end
				function api:setContent(c)
					if dLbl then
						dLbl.Text = tostring(c or "")
					end
				end
				return api
			end

			-- ---- 8. STAT ROW (Key / Value or Checkmark) ----
			function section:addStatRow(id, eProps)
				if type(id) == "table" then
					eProps = id
					id = nil
				end
				local ep = normalizeProps(eProps)
				if id == nil then
					id = ep.id or ep.label or ("Stat_" .. tostring(section.itemOrder + 1))
				end

				local rowH = (type(ep.rowheight) == "number" and ep.rowheight) or 42
				local iconSize = (type(ep.iconsize) == "number" and ep.iconsize) or 28
				local iconCorner = (type(ep.iconcorner) == "number" and ep.iconcorner) or 7
				local textLeft = iconSize + 10
				local labelScale = (type(ep.labelscale) == "number" and math.clamp(ep.labelscale, 0.15, 0.75)) or 0.55

				local rowLabel = ep.label or id
				local sep = addRowSeparator()
				local row = Instance.new("Frame")
				row.Name = "Stat_" .. tostring(id)
				row.Size = UDim2.new(1, 0, 0, rowH)
				row.BackgroundTransparency = 1
				row.BorderSizePixel = 0
				row.LayoutOrder = nextOrder()
				row.Parent = container
				registerSearchRow(row, sep, rowLabel, ep.value)

				local pad = Instance.new("UIPadding")
				pad.PaddingLeft = UDim.new(0, 16)
				pad.PaddingRight = UDim.new(0, 16)
				pad.Parent = row

				local iconColor = ep.iconcolor or Color3.fromRGB(255, 55, 95)
				local iconBg = nil

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(labelScale, 0, 1, 0)
				lbl.Position = UDim2.fromOffset(0, 0)
				lbl.BackgroundTransparency = 1
				lbl.Text = tostring(rowLabel)
				lbl.TextColor3 = Color3.fromRGB(236, 238, 245)
				lbl.TextSize = 14
				lbl.FontFace = fonts.medium
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextTruncate = Enum.TextTruncate.AtEnd
				lbl.Parent = row

				local isCheckMode = ep.checked ~= nil
				local valLbl = Instance.new("TextLabel")
				valLbl.Size = UDim2.new(1 - labelScale, isCheckMode and -26 or -4, 1, 0)
				valLbl.AnchorPoint = Vector2.new(1, 0)
				valLbl.Position = UDim2.new(1, isCheckMode and -26 or 0, 0, 0)
				valLbl.BackgroundTransparency = 1
				valLbl.Text = tostring(ep.value or "")
				valLbl.TextColor3 = ep.valuecolor or theme.subText
				valLbl.TextSize = 13
				valLbl.FontFace = fonts.mono
				valLbl.TextXAlignment = Enum.TextXAlignment.Right
				valLbl.TextTruncate = Enum.TextTruncate.AtEnd
				valLbl.Parent = row

				local checkBox = Instance.new("Frame")
				checkBox.Size = UDim2.fromOffset(18, 18)
				checkBox.AnchorPoint = Vector2.new(1, 0.5)
				checkBox.Position = UDim2.new(1, 0, 0.5, 0)
				checkBox.BackgroundColor3 = Color3.fromRGB(34, 36, 46)
				checkBox.BorderSizePixel = 0
				checkBox.Visible = isCheckMode
				checkBox.Parent = row
				createCorner(checkBox, 9)
				local chkStroke = createStroke(checkBox, Color3.fromRGB(68, 70, 86), 1)
				chkStroke.Transparency = 0.35

				local mark = Instance.new("ImageLabel")
				mark.Size = UDim2.fromOffset(11, 11)
				mark.AnchorPoint = Vector2.new(0.5, 0.5)
				mark.Position = UDim2.fromScale(0.5, 0.5)
				mark.BackgroundTransparency = 1
				applyIconToImage(mark, "check")
				mark.ImageColor3 = Color3.fromRGB(255, 255, 255)
				mark.ScaleType = Enum.ScaleType.Fit
				mark.Visible = false
				mark.Parent = checkBox

				local customIcon = nil
				local api = {}

				local function ensureStatIconBg()
					if iconBg and iconBg.Parent then
						return iconBg
					end
					iconBg = Instance.new("Frame")
					iconBg.Name = "IconBg"
					iconBg.Size = UDim2.fromOffset(iconSize, iconSize)
					iconBg.Position = UDim2.new(0, 0, 0.5, -math.floor(iconSize / 2))
					iconBg.BackgroundColor3 = iconColor
					iconBg.BackgroundTransparency = 0
					iconBg.BorderSizePixel = 0
					iconBg.ClipsDescendants = true
					iconBg.Parent = row
					createCorner(iconBg, iconCorner)
					api.iconBg = iconBg
					return iconBg
				end

				function api:setValue(v, color)
					valLbl.Text = tostring(v or "")
					if color then
						valLbl.TextColor3 = color
					end
				end
				function api:setChecked(b)
					local on = (b == true)
					checkBox.Visible = true
					valLbl.Size = UDim2.new(1 - labelScale, -26, 1, 0)
					valLbl.Position = UDim2.new(1, -26, 0, 0)
					checkBox.BackgroundColor3 = on and theme.accent or Color3.fromRGB(34, 36, 46)
					chkStroke.Color = on and theme.accent or Color3.fromRGB(68, 70, 86)
					chkStroke.Transparency = on and 0 or 0.35
					mark.Visible = on
				end
				function api:setLabel(t)
					lbl.Text = tostring(t or "")
				end
				function api:setIconColor(color)
					if color then
						iconColor = color
						if iconBg then
							iconBg.BackgroundColor3 = color
						end
					end
				end
				function api:setCustomIcon(inst)
					if customIcon and customIcon.Parent then
						customIcon:Destroy()
					end
					customIcon = inst
					if inst then
						local bg = ensureStatIconBg()
						bg.Visible = true
						inst.Parent = bg
						lbl.Size = UDim2.new(labelScale, -textLeft, 1, 0)
						lbl.Position = UDim2.fromOffset(textLeft, 0)
					else
						if iconBg then
							iconBg.Visible = false
						end
						lbl.Size = UDim2.new(labelScale, 0, 1, 0)
						lbl.Position = UDim2.fromOffset(0, 0)
					end
				end
				function api:clearCustomIcon()
					api:setCustomIcon(nil)
				end

				if isCheckMode then
					api:setChecked(ep.checked)
				end

				return api
			end

			-- ---- 9. DIVIDER ----
			function section:addDivider()
				return makeDivider(container, Color3.fromRGB(255, 255, 255), nextOrder(), 0, 0.93)
			end

			return section
		end

		-- ================= DYNAMIC GRID / STATUS CARDS =================
		local function calcGridCellWidth(cols, span, gap)
			local c = math.max(math.floor(tonumber(cols) or 2), 1)
			local s = math.clamp(math.floor(tonumber(span) or 1), 1, c)
			local scale = s / c
			local offset = -math.ceil((gap * (c - s)) / c)
			return UDim.new(scale, offset)
		end

		function tab:addGrid(gProps)
			if type(gProps) == "number" then
				gProps = { columns = gProps }
			end
			local gp = normalizeProps(gProps)
			local gridTitle = type(gp.title) == "string" and gp.title or ""
			local gridDesc = type(gp.description) == "string" and gp.description or ""
			local columns = math.max(math.floor(tonumber(gp.columns or gp.cols) or 2), 1)
			local gap = math.max(math.floor(tonumber(gp.gap or gp.padding) or 10), 0)
			local defaultCardHeight = tonumber(gp.cardheight or gp.rowheight or gp.height)
			if defaultCardHeight == nil then
				defaultCardHeight = 78
			end

			self.sectionCount += 1
			local order = self.sectionCount

			local gridGroup = Instance.new("Frame")
			gridGroup.Name = "GridGroup_" .. (gridTitle ~= "" and gridTitle or tostring(order))
			gridGroup.Size = UDim2.new(1, 0, 0, 0)
			gridGroup.AutomaticSize = Enum.AutomaticSize.Y
			gridGroup.BackgroundTransparency = 1
			gridGroup.LayoutOrder = order
			gridGroup.Parent = self.contentCol

			local groupLayout = Instance.new("UIListLayout")
			groupLayout.SortOrder = Enum.SortOrder.LayoutOrder
			groupLayout.Padding = UDim.new(0, 7)
			groupLayout.Parent = gridGroup

			local headerLbl, headerDesc
			if gridTitle ~= "" or gridDesc ~= "" then
				local header = Instance.new("Frame")
				header.Name = "Header"
				header.Size = UDim2.new(1, 0, 0, 22)
				header.BackgroundTransparency = 1
				header.LayoutOrder = 1
				header.Parent = gridGroup

				headerLbl = Instance.new("TextLabel")
				headerLbl.Size = (gridDesc ~= "") and UDim2.new(0.6, -8, 1, 0) or UDim2.new(1, -8, 1, 0)
				headerLbl.Position = UDim2.fromOffset(4, 0)
				headerLbl.BackgroundTransparency = 1
				headerLbl.Text = gridTitle
				headerLbl.TextColor3 = Color3.fromRGB(240, 242, 248)
				headerLbl.TextSize = 14
				headerLbl.FontFace = fonts.semiBold
				headerLbl.TextXAlignment = Enum.TextXAlignment.Left
				headerLbl.TextTruncate = Enum.TextTruncate.AtEnd
				headerLbl.Parent = header

				if gridDesc ~= "" then
					headerDesc = Instance.new("TextLabel")
					headerDesc.Size = UDim2.new(0.4, -8, 1, 0)
					headerDesc.AnchorPoint = Vector2.new(1, 0)
					headerDesc.Position = UDim2.new(1, -2, 0, 0)
					headerDesc.BackgroundTransparency = 1
					headerDesc.Text = gridDesc
					headerDesc.TextColor3 = theme.subText
					headerDesc.TextSize = 12
					headerDesc.FontFace = fonts.regular
					headerDesc.TextXAlignment = Enum.TextXAlignment.Right
					headerDesc.TextTruncate = Enum.TextTruncate.AtEnd
					headerDesc.Parent = header
				end
			end

			local gridWrap = Instance.new("Frame")
			gridWrap.Name = "GridContainer"
			gridWrap.Size = UDim2.new(1, 0, 0, 0)
			gridWrap.AutomaticSize = Enum.AutomaticSize.Y
			gridWrap.BackgroundTransparency = 1
			gridWrap.LayoutOrder = 2
			gridWrap.Parent = gridGroup

			local flexLayout = Instance.new("UIListLayout")
			flexLayout.FillDirection = Enum.FillDirection.Horizontal
			flexLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			flexLayout.VerticalAlignment = Enum.VerticalAlignment.Top
			flexLayout.SortOrder = Enum.SortOrder.LayoutOrder
			flexLayout.Padding = UDim.new(0, gap)
			pcall(function()
				flexLayout.Wraps = true
				flexLayout.ItemLineAlignment = Enum.ItemLineAlignment.Stretch
			end)
			flexLayout.Parent = gridWrap

			local grid = {
				group = gridGroup,
				container = gridWrap,
				columns = columns,
				gap = gap,
				cardHeight = defaultCardHeight,
				cardOrder = 0,
				cards = {},
				cardList = {},
				rows = {},
			}
			table.insert(self.sections, grid)

			local function applyCardSize(entry)
				local w = calcGridCellWidth(grid.columns, entry.span, grid.gap)
				local h = entry.height
				if h and h > 0 then
					entry.frame.AutomaticSize = Enum.AutomaticSize.None
					entry.frame.Size = UDim2.new(w.Scale, w.Offset, 0, h)
				else
					entry.frame.AutomaticSize = Enum.AutomaticSize.Y
					entry.frame.Size = UDim2.new(w.Scale, w.Offset, 0, 0)
				end
			end

			local function refreshAllCardSizes()
				flexLayout.Padding = UDim.new(0, grid.gap)
				for _, entry in ipairs(grid.cardList) do
					if entry.frame and entry.frame.Parent then
						applyCardSize(entry)
					end
				end
			end

			function grid:setColumns(n)
				self.columns = math.max(math.floor(tonumber(n) or 2), 1)
				refreshAllCardSizes()
				return self
			end

			function grid:setGap(px)
				self.gap = math.max(math.floor(tonumber(px) or 10), 0)
				refreshAllCardSizes()
				return self
			end

			function grid:setTitle(t)
				if headerLbl then
					headerLbl.Text = tostring(t or "")
				end
				return self
			end

			function grid:getCard(id)
				return self.cards[tostring(id)]
			end

			function grid:clear()
				for _, entry in ipairs(self.cardList) do
					if entry.frame and entry.frame.Parent then
						entry.frame:Destroy()
					end
				end
				table.clear(self.cardList)
				table.clear(self.cards)
				table.clear(self.rows)
				self.cardOrder = 0
				return self
			end

			function grid:addCard(id, cProps)
				if type(id) == "table" then
					cProps = id
					id = nil
				end
				local cp = normalizeProps(cProps)
				self.cardOrder += 1
				if id == nil then
					id = cp.id or cp.label or cp.title or ("Card_" .. tostring(self.cardOrder))
				end

				local cardSpan = math.max(math.floor(tonumber(cp.span or cp.colspan) or 1), 1)
				local cardHeight = tonumber(cp.height)
				if cardHeight == nil then
					cardHeight = self.cardHeight
				end
				local labelText = tostring(cp.label or cp.title or id)
				local valueText = tostring(cp.value or "-")
				local subText = type(cp.subtext or cp.description or cp.footer) == "string"
					and (cp.subtext or cp.description or cp.footer) or ""
				local useMono = cp.mono == true
				local accentColor = typeof(cp.accent or cp.color) == "Color3" and (cp.accent or cp.color) or theme.accent

				local card = Instance.new("Frame")
				card.Name = "Card_" .. tostring(id)
				card.BackgroundColor3 = Color3.fromRGB(22, 23, 29)
				card.BorderSizePixel = 0
				card.ClipsDescendants = true
				card.LayoutOrder = self.cardOrder
				card.Parent = gridWrap
				createCorner(card, 14)
				local cardStroke = createStroke(card, Color3.fromRGB(48, 50, 62), 1)
				cardStroke.Transparency = 0.5

				local pad = Instance.new("UIPadding")
				pad.PaddingTop = UDim.new(0, 11)
				pad.PaddingBottom = UDim.new(0, 11)
				pad.PaddingLeft = UDim.new(0, 13)
				pad.PaddingRight = UDim.new(0, 13)
				pad.Parent = card

				local innerLayout = Instance.new("UIListLayout")
				innerLayout.SortOrder = Enum.SortOrder.LayoutOrder
				innerLayout.Padding = UDim.new(0, 4)
				innerLayout.Parent = card

				local topRow = Instance.new("Frame")
				topRow.Name = "TopRow"
				topRow.Size = UDim2.new(1, 0, 0, 16)
				topRow.BackgroundTransparency = 1
				topRow.LayoutOrder = 1
				topRow.Parent = card

				local hasDot = (cp.dot == true) or (typeof(cp.dotcolor) == "Color3")
				local dot = Instance.new("Frame")
				dot.Name = "StatusDot"
				dot.Size = UDim2.fromOffset(7, 7)
				dot.Position = UDim2.new(0, 0, 0.5, -3)
				dot.BackgroundColor3 = typeof(cp.dotcolor) == "Color3" and cp.dotcolor or accentColor
				dot.BorderSizePixel = 0
				dot.Visible = hasDot
				dot.Parent = topRow
				createCorner(dot, 999)

				local hasIcon = cp.icon ~= nil and cp.icon ~= ""
				local iconImg = Instance.new("ImageLabel")
				iconImg.Name = "Icon"
				iconImg.Size = UDim2.fromOffset(14, 14)
				iconImg.AnchorPoint = Vector2.new(1, 0.5)
				iconImg.Position = UDim2.new(1, 0, 0.5, 0)
				iconImg.BackgroundTransparency = 1
				iconImg.ScaleType = Enum.ScaleType.Fit
				iconImg.ImageColor3 = resolveIconColor(cp.icon, cp.iconcolor, theme.subText)
				iconImg.Visible = false
				iconImg.Parent = topRow
				if hasIcon then
					iconImg.Visible = applyIconToImage(iconImg, cp.icon)
				end

				local labelLbl = Instance.new("TextLabel")
				labelLbl.Name = "Label"
				labelLbl.BackgroundTransparency = 1
				labelLbl.Text = cp.uppercase == true and string.upper(labelText) or labelText
				labelLbl.TextColor3 = typeof(cp.labelcolor) == "Color3" and cp.labelcolor or theme.subText
				labelLbl.TextSize = tonumber(cp.labelsize) or 11
				labelLbl.FontFace = fonts.semiBold
				labelLbl.TextXAlignment = Enum.TextXAlignment.Left
				labelLbl.TextYAlignment = Enum.TextYAlignment.Center
				labelLbl.TextTruncate = Enum.TextTruncate.AtEnd
				labelLbl.Parent = topRow

				local function refreshTopRowLayout()
					local leftPad = dot.Visible and 12 or 0
					local rightPad = iconImg.Visible and 20 or 0
					labelLbl.Position = UDim2.fromOffset(leftPad, 0)
					labelLbl.Size = UDim2.new(1, -(leftPad + rightPad), 1, 0)
				end
				refreshTopRowLayout()

				local valueLbl = Instance.new("TextLabel")
				valueLbl.Name = "Value"
				valueLbl.Size = UDim2.new(1, 0, 0, 0)
				valueLbl.AutomaticSize = Enum.AutomaticSize.Y
				valueLbl.BackgroundTransparency = 1
				valueLbl.Text = valueText
				valueLbl.TextColor3 = typeof(cp.valuecolor) == "Color3" and cp.valuecolor or Color3.fromRGB(240, 242, 248)
				valueLbl.TextSize = tonumber(cp.valuesize) or 18
				valueLbl.FontFace = useMono and fonts.mono or fonts.semiBold
				valueLbl.TextXAlignment = Enum.TextXAlignment.Left
				valueLbl.TextWrapped = cp.wrap == true
				valueLbl.TextTruncate = cp.wrap == true and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
				valueLbl.LayoutOrder = 2
				valueLbl.Parent = card

				local subLbl = Instance.new("TextLabel")
				subLbl.Name = "SubText"
				subLbl.Size = UDim2.new(1, 0, 0, 0)
				subLbl.AutomaticSize = Enum.AutomaticSize.Y
				subLbl.BackgroundTransparency = 1
				subLbl.Text = subText
				subLbl.TextColor3 = typeof(cp.subcolor) == "Color3" and cp.subcolor or theme.subText
				subLbl.TextSize = 11
				subLbl.FontFace = fonts.regular
				subLbl.TextXAlignment = Enum.TextXAlignment.Left
				subLbl.TextWrapped = true
				subLbl.Visible = subText ~= ""
				subLbl.LayoutOrder = 3
				subLbl.Parent = card

				local progTrack = Instance.new("Frame")
				progTrack.Name = "ProgressTrack"
				progTrack.Size = UDim2.new(1, 0, 0, 4)
				progTrack.BackgroundColor3 = Color3.fromRGB(44, 46, 58)
				progTrack.BorderSizePixel = 0
				progTrack.Visible = type(cp.progress) == "number"
				progTrack.LayoutOrder = 4
				progTrack.Parent = card
				createCorner(progTrack, 999)

				local progFill = Instance.new("Frame")
				progFill.Name = "ProgressFill"
				progFill.Size = UDim2.fromScale(type(cp.progress) == "number" and math.clamp(cp.progress, 0, 1) or 0, 1)
				progFill.BackgroundColor3 = accentColor
				progFill.BorderSizePixel = 0
				progFill.Parent = progTrack
				createCorner(progFill, 999)

				local searchEntry = {
					frame = card,
					divider = nil,
					searchText = string.lower(labelText .. " " .. valueText .. " " .. subText),
				}
				table.insert(self.rows, searchEntry)

				local layoutEntry = {
					id = tostring(id),
					frame = card,
					span = cardSpan,
					height = cardHeight,
				}
				table.insert(self.cardList, layoutEntry)
				applyCardSize(layoutEntry)

				local function updateSearchText()
					searchEntry.searchText = string.lower(
						tostring(labelLbl.Text) .. " " .. tostring(valueLbl.Text) .. " " .. tostring(subLbl.Text)
					)
				end

				local api = {
					frame = card,
				}

				function api:setLabel(text, color)
					local s = tostring(text or "")
					labelLbl.Text = cp.uppercase == true and string.upper(s) or s
					if typeof(color) == "Color3" then
						labelLbl.TextColor3 = color
					end
					updateSearchText()
					return self
				end

				function api:setValue(text, color)
					valueLbl.Text = tostring(text or "")
					if typeof(color) == "Color3" then
						valueLbl.TextColor3 = color
					end
					updateSearchText()
					return self
				end

				function api:setSubText(text, color)
					local s = tostring(text or "")
					subLbl.Text = s
					subLbl.Visible = s ~= ""
					if typeof(color) == "Color3" then
						subLbl.TextColor3 = color
					end
					updateSearchText()
					return self
				end

				function api:setDot(colorOrVisible)
					if typeof(colorOrVisible) == "Color3" then
						dot.BackgroundColor3 = colorOrVisible
						dot.Visible = true
					else
						dot.Visible = colorOrVisible == true
					end
					refreshTopRowLayout()
					return self
				end

				function api:setIcon(icon, color)
					if icon == nil or icon == false or icon == "" then
						iconImg.Visible = false
					else
						iconImg.Visible = applyIconToImage(iconImg, icon)
						if typeof(color) == "Color3" then
							iconImg.ImageColor3 = color
						else
							iconImg.ImageColor3 = resolveIconColor(icon, nil, theme.subText)
						end
					end
					refreshTopRowLayout()
					return self
				end

				function api:setProgress(alpha, color)
					if type(alpha) == "number" then
						progTrack.Visible = true
						tweenObj(progFill, 0.16, { Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1) })
						if typeof(color) == "Color3" then
							progFill.BackgroundColor3 = color
						end
					else
						progTrack.Visible = false
					end
					return self
				end

				function api:setSpan(span)
					layoutEntry.span = math.max(math.floor(tonumber(span) or 1), 1)
					applyCardSize(layoutEntry)
					return self
				end

				function api:setHeight(h)
					layoutEntry.height = tonumber(h) or 0
					applyCardSize(layoutEntry)
					return self
				end

				function api:setVisible(state)
					card.Visible = state == true
					return self
				end

				function api:destroy()
					if card and card.Parent then
						card:Destroy()
					end
					grid.cards[tostring(id)] = nil
					for i, item in ipairs(grid.cardList) do
						if item == layoutEntry then
							table.remove(grid.cardList, i)
							break
						end
					end
					for i, row in ipairs(grid.rows) do
						if row == searchEntry then
							table.remove(grid.rows, i)
							break
						end
					end
				end

				if type(cp.callback) == "function" then
					local hit = Instance.new("TextButton")
					hit.Name = "CardHit"
					hit.Size = UDim2.fromScale(1, 1)
					hit.BackgroundTransparency = 1
					hit.Text = ""
					hit.ZIndex = 5
					hit.Parent = card

					track(hit.MouseEnter:Connect(function()
						tweenObj(card, 0.12, { BackgroundColor3 = Color3.fromRGB(28, 29, 37) })
						tweenObj(cardStroke, 0.12, { Transparency = 0.2 })
					end))
					track(hit.MouseLeave:Connect(function()
						tweenObj(card, 0.12, { BackgroundColor3 = Color3.fromRGB(22, 23, 29) })
						tweenObj(cardStroke, 0.12, { Transparency = 0.5 })
					end))
					track(hit.MouseButton1Click:Connect(function()
						safeCall(cp.callback, api)
					end))
				end

				self.cards[tostring(id)] = api
				return api
			end

			grid.addStatus = grid.addCard

			local initialItems = gp.items or gp.cards
			if type(initialItems) == "table" then
				for _, item in ipairs(initialItems) do
					if type(item) == "table" then
						grid:addCard(item)
					end
				end
			end

			return grid
		end

		function tab:addLeftSection(title, icon)
			return self:addSection({ title = title, icon = icon })
		end

		function tab:addRightSection(title, icon)
			return self:addSection({ title = title, icon = icon })
		end

		local function getDefaultSection()
			if not tab.defaultSection then
				tab.defaultSection = tab:addSection({ title = "General", icon = tab.icon })
			end
			return tab.defaultSection
		end

		function tab:addToggle(id, eProps)
			return getDefaultSection():addToggle(id, eProps)
		end
		function tab:addButton(eProps)
			return getDefaultSection():addButton(eProps)
		end
		function tab:addSlider(id, eProps)
			return getDefaultSection():addSlider(id, eProps)
		end
		function tab:addDropdown(id, eProps)
			return getDefaultSection():addDropdown(id, eProps)
		end
		function tab:addInput(id, eProps)
			return getDefaultSection():addInput(id, eProps)
		end
		function tab:addKeybind(id, eProps)
			return getDefaultSection():addKeybind(id, eProps)
		end
		function tab:addParagraph(eProps)
			return getDefaultSection():addParagraph(eProps)
		end
		function tab:addStatRow(id, eProps)
			return getDefaultSection():addStatRow(id, eProps)
		end

		table.insert(self.tabs, tab)
		if #self.tabs == 1 then
			self:selectTab(tab)
		end

		return tab
	end

	if enableIntro then
		playSignatureIntro()
	else
		playWindowPopIn()
	end

	return window
end

return manualUI
