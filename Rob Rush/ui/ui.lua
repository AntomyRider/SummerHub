return function(services, esp, recoil, spread, tracers, aimbot, aura, fpsBoost, targetHud, autoRoot, itemHud, import)
	local UI_URL = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/UI/Ios.lua"
	local uiLib = assert(loadstring(services.httpGet(UI_URL), "UI/Ios.lua"))()

	local window = uiLib:createWindow({
		title = "Summer Hub",
		icon = "124076689637243",
	})

	local generalTab = import("tab/general.lua")(window, esp, recoil, spread, tracers)
	local aimbotTab = import("tab/aimbot.lua")(window, aimbot, aura, targetHud)
	local settingTab = import("tab/setting.lua")(window, fpsBoost)
	local itemsTab = import("tab/items.lua")(window, autoRoot, itemHud)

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
			setting = settingTab,
			items = itemsTab,
		},
		destroy = destroy,
	}
end
