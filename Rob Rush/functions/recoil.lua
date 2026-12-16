return function(services)
	-- State.
	local Recoil = {}
	local enabled = false
	local gunFeel = nil
	local originals = nil

	local function ensureOriginals(target)
		if originals then
			return
		end
		originals = {
			recoilShot = target.recoilShot,
			recoilStep = target.recoilStep,
			kickShot = target.kickShot,
			kickStep = target.kickStep,
			pointKick = target.pointKick,
			pointStep = target.pointStep,
		}
	end

	---Enable 100% no recoil by neutralizing recoil, camera kick, and point kick.
	function Recoil.enable()
		if enabled then
			return
		end

		gunFeel = gunFeel or services.getGunFeel()
		if not gunFeel then
			return
		end

		ensureOriginals(gunFeel)
		enabled = true

		gunFeel.recoilShot = function() end
		gunFeel.recoilStep = function()
			return Vector2.zero
		end
		gunFeel.kickShot = function() end
		gunFeel.kickStep = function()
			return 0, 0
		end
		gunFeel.pointKick = function() end
		gunFeel.pointStep = function()
			return 0, 0
		end
	end

	---Disable no recoil and restore original GunFeel methods.
	function Recoil.disable()
		enabled = false
		if not gunFeel or not originals then
			return
		end

		for key, fn in pairs(originals) do
			gunFeel[key] = fn
		end
	end

	---Toggle no recoil state.
	function Recoil.setEnabled(state)
		if state == true then
			Recoil.enable()
		else
			Recoil.disable()
		end
	end

	---Return whether no recoil is currently enabled.
	function Recoil.isEnabled()
		return enabled
	end

	---Restore original functions on cleanup.
	function Recoil.destroy()
		Recoil.disable()
	end

	return Recoil
end
