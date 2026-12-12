return function(services, config, import)
	local Utils = {}

	local ctx = {
		services = services,
		config = config,
		Utils = Utils,
	}

	import("tabs/utils/pets.lua")(ctx)
	import("tabs/utils/rewards.lua")(ctx)

	return Utils
end
