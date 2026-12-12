return function(services, config, movement, helper, home, import)
	local Events = {}

	local ctx = {
		services = services,
		config = config,
		movement = movement,
		helper = helper,
		home = home,
		Events = Events,
	}

	import("tabs/events/snowstorm.lua")(ctx)

	return Events
end
