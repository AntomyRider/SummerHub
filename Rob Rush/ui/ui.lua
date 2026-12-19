return function(services, esp, recoil, spread, tracers, aimbot, aura, fpsBoost, targetHud, autoRoot, autoSell, itemHud, instantEquip, autoEquip, autoReload, fireCooldown, noStun, noFallDamage, noKnockback, playerMod, vehicleFly, vehicleTune, config, import)
	local UI_URL = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/UI/Ios.lua"
	local uiLib = assert(loadstring(services.httpGet(UI_URL), "UI/Ios.lua"))()

	local window = uiLib:createWindow({
		title = "Summer Hub",
		icon = "124076689637243",
	})

	local generalTab = import("tab/general.lua")(window, esp, recoil, spread, tracers, noStun, noFallDamage, noKnockback, config)
	local aimbotTab = import("tab/aimbot.lua")(window, aimbot, aura, targetHud, config)
	local weaponTab = import("tab/weapon.lua")(window, instantEquip, autoEquip, autoReload, fireCooldown, config)
	local playerTab = import("tab/player.lua")(window, playerMod, config)
	local vehicleTab = import("tab/vehicle.lua")(window, vehicleFly, vehicleTune, config)
	local settingTab = import("tab/setting.lua")(window, fpsBoost, config)
	local itemsTab = import("tab/items.lua")(window, autoRoot, autoSell, itemHud, config)

	local function destroy()
		if window and window.screenGui and window.screenGui.Parent then
			window.screenGui:Destroy()
		end
	end

	return {
		window = window,
		tabs = {
			general = generalTab,
			aimbot = aimbotTab,
			weapon = weaponTab,
			player = playerTab,
			vehicle = vehicleTab,
			setting = settingTab,
			items = itemsTab,
		},
		destroy = destroy,
	}
end
