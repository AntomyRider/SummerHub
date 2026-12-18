return function(services)
	-- State.
	local FireCooldown = {}
	local percent = 100
	local weaponConfig = nil
	local originals = nil

	local function ensureOriginals(cfgTable)
		if originals then
			return
		end

		originals = {}
		for weaponId, entry in pairs(cfgTable) do
			if type(entry) == "table" and entry.kind == "gun" then
				originals[weaponId] = {
					rpm = type(entry.rpm) == "number" and entry.rpm or nil,
					cd = (type(entry.rr) == "table" and type(entry.rr.cd) == "number") and entry.rr.cd or nil,
				}
			end
		end
	end

	local function applyScale()
		weaponConfig = weaponConfig or services.getWeaponConfig()
		if not weaponConfig then
			return
		end

		ensureOriginals(weaponConfig)
		local factor = math.clamp(percent, 10, 100) / 100

		for weaponId, orig in pairs(originals) do
			local entry = weaponConfig[weaponId]
			if type(entry) == "table" then
				if orig.cd and type(entry.rr) == "table" then
					entry.rr.cd = orig.cd * factor
				end
				if orig.rpm and orig.rpm > 0 then
					entry.rpm = orig.rpm / factor
				end
			end
		end
	end

	---Set fire cooldown percentage (10% to 100%, where 100% is default).
	function FireCooldown.setPercent(value)
		local num = tonumber(value)
		if not num then
			return
		end
		percent = math.clamp(math.floor(num + 0.5), 10, 100)
		applyScale()
	end

	---Return the current fire cooldown percentage.
	function FireCooldown.getPercent()
		return percent
	end

	---Restore all weapon cooldowns and RPMs to their original values.
	function FireCooldown.reset()
		percent = 100
		if not weaponConfig or not originals then
			return
		end

		for weaponId, orig in pairs(originals) do
			local entry = weaponConfig[weaponId]
			if type(entry) == "table" then
				if orig.cd and type(entry.rr) == "table" then
					entry.rr.cd = orig.cd
				end
				if orig.rpm then
					entry.rpm = orig.rpm
				end
			end
		end
	end

	---Restore original weapon cooldowns on cleanup.
	function FireCooldown.destroy()
		FireCooldown.reset()
	end

	return FireCooldown
end
