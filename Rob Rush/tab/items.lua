return function(window, autoRoot, autoSell, itemHud, config)
	local function getCfg(key, fallback)
		if config and type(config.get) == "function" then
			return config.get(key, fallback)
		end
		return fallback
	end

	local itemsTab = window:addTab({
		title = "Items",
		icon = "package",
		category = "Criminal",
	})

	local hudSection = itemsTab:addSection({
		title = "HUD",
	})

	local autoRootSection = itemsTab:addSection({
		title = "Auto Root",
	})

	local autoSellSection = itemsTab:addSection({
		title = "Auto Sell",
	})

	local itemsHudToggle = hudSection:addToggle("itemsHud", {
		title = "Items HUD",
		description = "Show bag item icons and xCount on the middle-right of the screen.",
		default = getCfg("itemsHud", false),
		callback = function(state)
			if config then
				config.save("itemsHud", state)
			end
			if itemHud and type(itemHud.setEnabled) == "function" then
				itemHud.setEnabled(state)
			end
		end,
	})

	local autoRootToggle = autoRootSection:addToggle("autoRoot", {
		title = "Auto Root",
		description = "Automatically loot nearby items, shelves, boxes, and containers.",
		default = getCfg("autoRoot", false),
		callback = function(state)
			if config then
				config.save("autoRoot", state)
			end
			if autoRoot and type(autoRoot.setEnabled) == "function" then
				autoRoot.setEnabled(state)
			end
		end,
	})

	local autoReplaceToggle = autoRootSection:addToggle("autoReplace", {
		title = "Replace Lowest Item",
		description = "Drop the lowest-value item in bag when full to loot higher-value items.",
		default = getCfg("autoReplace", true),
		callback = function(state)
			if config then
				config.save("autoReplace", state)
			end
			if autoRoot and type(autoRoot.setAutoReplace) == "function" then
				autoRoot.setAutoReplace(state)
			end
		end,
	})

	local autoHoldToggle = autoRootSection:addToggle("autoHold", {
		title = "Auto Hold",
		description = "Automatically hold prompts with HoldDuration > 0 (Search / Break Cashbox).",
		default = getCfg("autoHold", false),
		callback = function(state)
			if config then
				config.save("autoHold", state)
			end
			if autoRoot and type(autoRoot.setAutoHold) == "function" then
				autoRoot.setAutoHold(state)
			end
		end,
	})

	local rootRange = autoRootSection:addSlider("rootRange", {
		title = "Root Range",
		description = "Maximum distance in studs to auto-loot nearby targets.",
		min = 4,
		max = 12,
		rounding = 0,
		suffix = " studs",
		default = getCfg("rootRange", 8),
		callback = function(value)
			if config then
				config.save("rootRange", value)
			end
			if autoRoot and type(autoRoot.setRange) == "function" then
				autoRoot.setRange(value)
			end
		end,
	})

	local rootFilter = autoRootSection:addDropdown("rootFilter", {
		title = "Root Filter",
		values = { "All", "Valuables", "Guns & Ammo", "Meds & Armor" },
		default = getCfg("rootFilter", "All"),
		callback = function(selected)
			if selected ~= nil then
				local mode = tostring(selected)
				if config then
					config.save("rootFilter", mode)
				end
				if autoRoot and type(autoRoot.setFilter) == "function" then
					autoRoot.setFilter(mode)
				end
			end
		end,
	})

	local rootMinValue = autoRootSection:addSlider("rootMinValue", {
		title = "Min Item Price",
		description = "Minimum item worth ($) required to pick up or replace.",
		min = 0,
		max = 50000,
		rounding = 0,
		suffix = " $",
		default = getCfg("rootMinValue", 0),
		callback = function(value)
			if config then
				config.save("rootMinValue", value)
			end
			if autoRoot and type(autoRoot.setMinValue) == "function" then
				autoRoot.setMinValue(value)
			end
		end,
	})

	local autoSellToggle = autoSellSection:addToggle("autoSell", {
		title = "Auto Sell",
		description = "Automatically sell bag items when near a Fence or Looty Sands Van.",
		default = getCfg("autoSell", false),
		callback = function(state)
			if config then
				config.save("autoSell", state)
			end
			if autoSell and type(autoSell.setEnabled) == "function" then
				autoSell.setEnabled(state)
			end
		end,
	})

	local sellFilterDropdown = autoSellSection:addDropdown("sellFilter", {
		title = "Sell Filter",
		values = { "Valuables", "All" },
		default = getCfg("sellFilter", "Valuables"),
		callback = function(selected)
			if selected ~= nil then
				local mode = tostring(selected)
				if config then
					config.save("sellFilter", mode)
				end
				if autoSell and type(autoSell.setFilter) == "function" then
					autoSell.setFilter(mode)
				end
			end
		end,
	})

	local keepSmgAmmo = autoSellSection:addSlider("keepSmgAmmo", {
		title = "Keep SMG Ammo",
		description = "Keep up to this much SMG ammo and sell any excess.",
		min = 0,
		max = 480,
		rounding = 0,
		default = getCfg("keepSmgAmmo", 120),
		callback = function(value)
			if config then
				config.save("keepSmgAmmo", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("smg", value)
			end
		end,
	})

	local keepArAmmo = autoSellSection:addSlider("keepArAmmo", {
		title = "Keep AR Ammo",
		description = "Keep up to this much Assault Rifle ammo and sell any excess.",
		min = 0,
		max = 480,
		rounding = 0,
		default = getCfg("keepArAmmo", 120),
		callback = function(value)
			if config then
				config.save("keepArAmmo", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("ar", value)
			end
		end,
	})

	local keepPistolAmmo = autoSellSection:addSlider("keepPistolAmmo", {
		title = "Keep Pistol Ammo",
		description = "Keep up to this much Pistol ammo and sell any excess.",
		min = 0,
		max = 480,
		rounding = 0,
		default = getCfg("keepPistolAmmo", 60),
		callback = function(value)
			if config then
				config.save("keepPistolAmmo", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("pistol", value)
			end
		end,
	})

	local keepSgAmmo = autoSellSection:addSlider("keepSgAmmo", {
		title = "Keep SG Ammo",
		description = "Keep up to this much Shotgun ammo and sell any excess.",
		min = 0,
		max = 240,
		rounding = 0,
		default = getCfg("keepSgAmmo", 32),
		callback = function(value)
			if config then
				config.save("keepSgAmmo", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("sg", value)
			end
		end,
	})

	local keepMeds = autoSellSection:addSlider("keepMeds", {
		title = "Keep Meds",
		description = "Keep up to this many medical items (AFAK) and sell any excess.",
		min = 0,
		max = 20,
		rounding = 0,
		default = getCfg("keepMeds", 3),
		callback = function(value)
			if config then
				config.save("keepMeds", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("meds", value)
			end
		end,
	})

	local keepArmor = autoSellSection:addSlider("keepArmor", {
		title = "Keep Armor",
		description = "Keep up to this many armor plates/vests and sell any excess.",
		min = 0,
		max = 20,
		rounding = 0,
		default = getCfg("keepArmor", 3),
		callback = function(value)
			if config then
				config.save("keepArmor", value)
			end
			if autoSell and type(autoSell.setKeepLimit) == "function" then
				autoSell.setKeepLimit("armor", value)
			end
		end,
	})

	return {
		tab = itemsTab,
		sections = {
			hud = hudSection,
			autoRoot = autoRootSection,
			autoSell = autoSellSection,
		},
		controls = {
			itemsHud = itemsHudToggle,
			autoRoot = autoRootToggle,
			autoReplace = autoReplaceToggle,
			autoHold = autoHoldToggle,
			rootRange = rootRange,
			rootFilter = rootFilter,
			rootMinValue = rootMinValue,
			autoSell = autoSellToggle,
			sellFilter = sellFilterDropdown,
			keepSmgAmmo = keepSmgAmmo,
			keepArAmmo = keepArAmmo,
			keepPistolAmmo = keepPistolAmmo,
			keepSgAmmo = keepSgAmmo,
			keepMeds = keepMeds,
			keepArmor = keepArmor,
		},
	}
end
