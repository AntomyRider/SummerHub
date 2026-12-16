return function(services)
	-- State.
	local Spread = {}
	local enabled = false
	local gunFeel = nil
	local originals = nil

	local function ensureOriginals(target)
		if originals then
			return
		end
		originals = {
			SPREAD_EASE = target.SPREAD_EASE,
			spread = target.spread,
			spreadStep = target.spreadStep,
			fakeShot = target.fakeShot,
			fakeSpread = target.fakeSpread,
			crosshairStep = target.crosshairStep,
		}
	end

	---Enable no spread so bullets and pellets always fire straight.
	function Spread.enable()
		if enabled then
			return
		end

		gunFeel = gunFeel or services.getGunFeel()
		if not gunFeel then
			return
		end

		ensureOriginals(gunFeel)
		enabled = true

		gunFeel.SPREAD_EASE = 0
		gunFeel.spread = function()
			return 0
		end
		gunFeel.spreadStep = function() end
		gunFeel.fakeShot = function() end
		gunFeel.fakeSpread = function()
			return 0
		end
		gunFeel.crosshairStep = function(...)
			local _, aimType = originals.crosshairStep(...)
			return 0, aimType
		end

		services.setComputeShotHook("spread", {
			priority = 10,
			after = function(shot)
				if type(shot) == "table" then
					shot.spreadX = 0
					shot.spreadY = 0
					if type(shot.pellets) == "table" and shot.dir then
						for i = 1, #shot.pellets do
							shot.pellets[i] = shot.dir
						end
					end
				end
			end,
		})
	end

	---Disable no spread and restore original GunFeel values and methods.
	function Spread.disable()
		enabled = false
		services.setComputeShotHook("spread", nil)

		if not gunFeel or not originals then
			return
		end

		for key, value in pairs(originals) do
			gunFeel[key] = value
		end
	end

	---Toggle no spread state.
	function Spread.setEnabled(state)
		if state == true then
			Spread.enable()
		else
			Spread.disable()
		end
	end

	---Return whether no spread is currently enabled.
	function Spread.isEnabled()
		return enabled
	end

	---Restore original functions on cleanup.
	function Spread.destroy()
		Spread.disable()
	end

	return Spread
end
