return function(services)
	-- State.
	local Thread = {}
	local activeThreads = {}
	local anonymousThreads = {}
	local tokenCounter = 0

	local function nextToken()
		tokenCounter += 1
		return tokenCounter
	end

	local function yieldInterval(interval)
		if interval == "heartbeat" then
			services.RunService.Heartbeat:Wait()
		elseif interval == "render" then
			services.RunService.RenderStepped:Wait()
		elseif type(interval) == "number" and interval > 0 then
			task.wait(interval)
		else
			task.wait()
		end
	end

	---Stop and cancel a named thread if it is running.
	function Thread.stop(name)
		if type(name) ~= "string" or name == "" then
			return
		end

		local entry = activeThreads[name]
		if not entry then
			return
		end

		activeThreads[name] = nil
		if entry.thread and entry.thread ~= coroutine.running() then
			pcall(task.cancel, entry.thread)
		end
	end

	---Return true when a named thread is currently active.
	function Thread.isRunning(name)
		return activeThreads[name] ~= nil
	end

	---Spawn an isolated looping thread under a unique name.
	function Thread.spawnLoop(name, interval, fn)
		if type(name) ~= "string" or name == "" or type(fn) ~= "function" then
			return nil
		end

		Thread.stop(name)
		local token = nextToken()
		local entry = {
			thread = nil,
			token = token,
		}
		activeThreads[name] = entry

		entry.thread = task.spawn(function()
			while activeThreads[name] == entry and entry.token == token do
				local ok, err = pcall(fn)
				if not ok then
					warn("[Thread:" .. name .. "]", err)
				end
				if activeThreads[name] ~= entry or entry.token ~= token then
					break
				end
				yieldInterval(interval)
			end
		end)

		return entry.thread
	end

	---Spawn a one-shot isolated thread (named or anonymous).
	function Thread.spawn(name, fn)
		if type(name) == "function" then
			fn = name
			name = nil
		end
		if type(fn) ~= "function" then
			return nil
		end

		if type(name) == "string" and name ~= "" then
			Thread.stop(name)
			local token = nextToken()
			local entry = {
				thread = nil,
				token = token,
			}
			activeThreads[name] = entry

			entry.thread = task.spawn(function()
				local ok, err = pcall(fn)
				if not ok then
					warn("[Thread:" .. name .. "]", err)
				end
				if activeThreads[name] == entry and entry.token == token then
					activeThreads[name] = nil
				end
			end)

			return entry.thread
		end

		local co
		co = task.spawn(function()
			local ok, err = pcall(fn)
			if not ok then
				warn("[Thread]", err)
			end
			if co then
				anonymousThreads[co] = nil
			end
		end)
		anonymousThreads[co] = true
		return co
	end

	---Schedule a delayed one-shot isolated thread under a unique name.
	function Thread.delay(name, duration, fn)
		if type(name) ~= "string" or name == "" or type(fn) ~= "function" then
			return nil
		end

		Thread.stop(name)
		local token = nextToken()
		local entry = {
			thread = nil,
			token = token,
		}
		activeThreads[name] = entry

		entry.thread = task.delay(tonumber(duration) or 0, function()
			if activeThreads[name] ~= entry or entry.token ~= token then
				return
			end
			activeThreads[name] = nil
			local ok, err = pcall(fn)
			if not ok then
				warn("[Thread:" .. name .. "]", err)
			end
		end)

		return entry.thread
	end

	---Stop all managed named and anonymous threads.
	function Thread.stopAll()
		local names = {}
		for name in pairs(activeThreads) do
			table.insert(names, name)
		end
		for _, name in ipairs(names) do
			Thread.stop(name)
		end

		local current = coroutine.running()
		for co in pairs(anonymousThreads) do
			anonymousThreads[co] = nil
			if co ~= current then
				pcall(task.cancel, co)
			end
		end
	end

	---Clean up all threads on shutdown.
	function Thread.destroy()
		Thread.stopAll()
	end

	return Thread
end
