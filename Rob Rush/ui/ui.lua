return function(services, esp, recoil, spread, reload, tracers, aimbot, fpsBoost, import)
	local UI_URL = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/UI/Ios.lua"
	local uiLib = assert(loadstring(services.httpGet(UI_URL), "UI/Ios.lua"))()

	local window = uiLib:createWindow({
		title = "Summer Hub",
		icon = "124076689637243",
	})

	local generalTab = import("tab/general.lua")(window, esp, recoil, spread, reload, tracers)
	local aimbotTab = import("tab/aimbot.lua")(window, aimbot)
	local settingTab = import("tab/setting.lua")(window, fpsBoost)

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
		},
		destroy = destroy,
	}
end
