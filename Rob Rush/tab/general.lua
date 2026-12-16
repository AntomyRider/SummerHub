return function(window, esp)
	local generalTab = window:addTab({
		title = "General",
		icon = "eye",
		category = "General",
	})

	local espSection = generalTab:addSection({
		title = "ESP",
	})

	local espPlayers = espSection:addToggle("espPlayers", {
		title = "ESP Players",
		description = "Highlight Police (Blue) and Criminal (Red) players.",
		default = false,
		callback = function(state)
			if esp and type(esp.setEnabled) == "function" then
				esp.setEnabled(state)
			end
		end,
	})

	return {
		tab = generalTab,
		section = espSection,
		controls = {
			espPlayers = espPlayers,
		},
	}
end
