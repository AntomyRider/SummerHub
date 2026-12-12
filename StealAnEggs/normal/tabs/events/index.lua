return function(services, config, movement, helper, home, findPath, import)
	if type(findPath) == "function" and import == nil then
		import = findPath
		findPath = nil
	end

	local Events = {}

	local ctx = {
		services = services,
		config = config,
		movement = movement,
		helper = helper,
		home = home,
		findPath = findPath,
		Events = Events,
	}

	import("tabs/events/snowstorm.lua")(ctx)
	import("tabs/events/christmas.lua")(ctx)

	return Events
end
