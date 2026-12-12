return function(services, config, import)
	local Shop = {}

	local ctx = {
		services = services,
		config = config,
		Shop = Shop,
	}

	import("tabs/shop/upgrade.lua")(ctx)
	import("tabs/shop/trail.lua")(ctx)

	return Shop
end
