return function(window, autoRoot, itemHud)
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

	local itemsHudToggle = hudSection:addToggle("itemsHud", {
		title = "Items HUD",
		description = "Show bag item icons and xCount on the middle-right of the screen.",
		default = false,
		callback = function(state)
			if itemHud and type(itemHud.setEnabled) == "function" then
				itemHud.setEnabled(state)
			end
		end,
	})

	local autoRootToggle = autoRootSection:addToggle("autoRoot", {
		title = "Auto Root",
		description = "Automatically loot nearby items, shelves, boxes, and containers.",
		default = false,
		callback = function(state)
			if autoRoot and type(autoRoot.setEnabled) == "function" then
				autoRoot.setEnabled(state)
			end
		end,
	})

	local autoReplaceToggle = autoRootSection:addToggle("autoReplace", {
		title = "Replace Lowest Item",
		description = "Drop the lowest-value item in bag when full to loot higher-value items.",
		default = true,
		callback = function(state)
			if autoRoot and type(autoRoot.setAutoReplace) == "function" then
				autoRoot.setAutoReplace(state)
			end
		end,
	})

	local autoHoldToggle = autoRootSection:addToggle("autoHold", {
		title = "Auto Hold",
		description = "Automatically hold prompts with HoldDuration > 0 (Search / Break Cashbox).",
		default = false,
		callback = function(state)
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
		default = 8,
		callback = function(value)
			if autoRoot and type(autoRoot.setRange) == "function" then
				autoRoot.setRange(value)
			end
		end,
	})

	local rootFilter = autoRootSection:addDropdown("rootFilter", {
		title = "Root Filter",
		values = { "All", "Valuables", "Guns & Ammo", "Meds & Armor" },
		default = "All",
		callback = function(selected)
			if autoRoot and type(autoRoot.setFilter) == "function" and selected ~= nil then
				autoRoot.setFilter(tostring(selected))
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
		default = 0,
		callback = function(value)
			if autoRoot and type(autoRoot.setMinValue) == "function" then
				autoRoot.setMinValue(value)
			end
		end,
	})

	return {
		tab = itemsTab,
		sections = {
			hud = hudSection,
			autoRoot = autoRootSection,
		},
		controls = {
			itemsHud = itemsHudToggle,
			autoRoot = autoRootToggle,
			autoReplace = autoReplaceToggle,
			autoHold = autoHoldToggle,
			rootRange = rootRange,
			rootFilter = rootFilter,
			rootMinValue = rootMinValue,
		},
	}
end
