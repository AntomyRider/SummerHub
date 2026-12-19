-- Constants.
local USE_LOCAL = true
local LOCAL_DIR = "Murder Mystery 2/kaitan/"
local REMOTE_BASE = "https://raw.githubusercontent.com/AntomyRider/SummerHub/refs/heads/main/Murder%20Mystery%202/kaitan/"
local TWEEN_SPEED = 60
local IDLE_WAIT = 0.1

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- Clean up previous execution when re-running.
if shared and shared.MM2Kaitan and type(shared.MM2Kaitan.destroy) == "function" then
	pcall(shared.MM2Kaitan.destroy)
end

-- Fetch remote source via custom request function with HttpGet fallback.
local function httpGet(url)
	local requestFn = request or http_request or (syn and syn.request)
	if type(requestFn) == "function" then
		local ok, response = pcall(requestFn, {
			Url = url,
			Method = "GET",
		})
		if ok and type(response) == "table" and type(response.Body) == "string" and response.Body ~= "" then
			return response.Body
		end
	end

	return game:HttpGet(url, true)
end

---Load a module from local workspace or remote repository.
---@param relPath string
local function import(relPath)
	local src = nil
	if USE_LOCAL and type(isfile) == "function" and type(readfile) == "function" then
		local localPath = LOCAL_DIR .. relPath
		if isfile(localPath) then
			src = readfile(localPath)
		elseif isfile(relPath) then
			src = readfile(relPath)
		end
	end

	if src == nil then
		src = httpGet(REMOTE_BASE .. relPath)
	end

	return assert(loadstring(src, relPath))()
end

---Handle initialization errors.
---@param err string
local function onInitializeError(err)
	warn("[MM2Kaitan] Failed to initialize:", err)
	warn(debug.traceback())
end

---Initialize modules and start the coin collection loop.
local function initializeScript()
	local movement = import("movement.lua")
	local workspaceHelper = import("workspace.lua")
	local playerHelper = import("player.lua")

	local state = {
		running = true,
	}

	function state.destroy()
		state.running = false
		movement.stop()
	end

	if shared then
		shared.MM2Kaitan = state
	end

	task.spawn(function()
		while state.running do
			if not playerHelper.inGame() then
				movement.stop()
				task.wait(IDLE_WAIT)
				continue
			end

			local coin = workspaceHelper.getCoin()
			if coin then
				movement.tweenTo(coin, TWEEN_SPEED, function()
					return not state.running or not coin.Parent or not playerHelper.inGame()
				end)
				task.wait()
			else
				task.wait(IDLE_WAIT)
			end
		end
	end)
end

xpcall(initializeScript, onInitializeError)
