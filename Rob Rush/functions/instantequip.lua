return function(services)
	-- State.
	local InstantEquip = {}
	local enabled = false
	local weaponConfig = nil
	local originals = nil

	local function ensureOriginals(cfgTable)
		if originals then
			return
		end

		originals = {}
		for weaponId, entry in pairs(cfgTable) do
			if type(entry) == "table" and type(entry.take) == "number" then
				originals[weaponId] = entry.take
			end
		end
	end

	---Enable instant weapon equip by removing draw delay (take = 0).
	function InstantEquip.enable()
		if enabled then
			return
		end

		weaponConfig = weaponConfig or services.getWeaponConfig()
		if not weaponConfig then
			return
		end

		ensureOriginals(weaponConfig)
		enabled = true

		for weaponId in pairs(originals) do
			local entry = weaponConfig[weaponId]
			if type(entry) == "table" then
				entry.take = 0
			end
		end
	end

	---Disable instant weapon equip and restore original draw delays.
	function InstantEquip.disable()
		enabled = false
		if not weaponConfig or not originals then
			return
		end

		for weaponId, origTake in pairs(originals) do
			local entry = weaponConfig[weaponId]
			if type(entry) == "table" then
				entry.take = origTake
			end
		end
	end

	---Toggle instant equip state.
	function InstantEquip.setEnabled(state)
		if state == true then
			InstantEquip.enable()
		else
			InstantEquip.disable()
		end
	end

	---Return whether instant equip is currently enabled.
	function InstantEquip.isEnabled()
		return enabled
	end

	---Restore original draw delays on cleanup.
	function InstantEquip.destroy()
		InstantEquip.disable()
	end

	return InstantEquip
end
