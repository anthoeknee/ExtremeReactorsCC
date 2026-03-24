-- core/peripherals.lua
-- Discovers, wraps, and provides safe-call access to all peripherals.

local Peripherals = {}

-- Peripheral type identifiers used by BiggerReactors / ExtremeReactors
local REACTOR_TYPES = { "BiggerReactors_Reactor", "bigreactors:reactor", "extremereactors:reactorcontrollerport" }
local TURBINE_TYPES = { "BiggerReactors_Turbine", "bigreactors:turbine", "extremereactors:turbinecontrollerport" }
local BATTERY_TYPES = { "energy_storage", "mekanism_energy", "draconic_energy", "rftools_energy", "enderio_capacitor" }
local MONITOR_TYPE = "monitor"
local MODEM_TYPE = "modem"

-- Safely call a method on a wrapped peripheral.
-- Returns (true, result...) on success, or (false, nil) on failure.
local function safeCall(periph, method, ...)
	if periph == nil then
		return false, nil
	end
	local ok, result = pcall(periph[method], periph, ...)
	if not ok then
		return false, nil
	end
	return true, result
end

-- Safely call and return a number, defaulting to `default` on failure.
local function safeNum(periph, method, default, ...)
	local ok, val = safeCall(periph, method, ...)
	if not ok or val == nil then
		return default
	end
	return tonumber(val) or default
end

-- Safely call and return a boolean, defaulting to `default` on failure.
local function safeBool(periph, method, default, ...)
	local ok, val = safeCall(periph, method, ...)
	if not ok or val == nil then
		return default
	end
	return val
end

-- Find all peripherals matching any of a list of type strings.
local function findByTypes(types)
	local found = {}
	local names = peripheral.getNames()
	for _, name in ipairs(names) do
		for _, t in ipairs(types) do
			if peripheral.hasType(name, t) then
				local wrapped = peripheral.wrap(name)
				if wrapped then
					table.insert(found, { name = name, p = wrapped })
				end
				break
			end
		end
	end
	return found
end

-- Scan all attached peripherals and populate the state table.
function Peripherals.discover(state)
	local p = state.peripherals

	p.reactors = findByTypes(REACTOR_TYPES)
	p.turbines = findByTypes(TURBINE_TYPES)
	p.monitors = findByTypes({ MONITOR_TYPE })
	p.batteries = findByTypes(BATTERY_TYPES)

	-- Find first wireless modem
	p.modem = nil
	for _, name in ipairs(peripheral.getNames()) do
		if peripheral.hasType(name, MODEM_TYPE) then
			local m = peripheral.wrap(name)
			if m and safeBool(m, "isWireless", false) then
				p.modem = m
				pcall(m.open, m, 1) -- open channel 1 for telemetry
				break
			end
		end
	end

	-- Set up monitors: pick the largest for primary UI display
	table.sort(p.monitors, function(a, b)
		local wa, ha = safeNum(a.p, "getSize", 1)
		local wb, hb = safeNum(b.p, "getSize", 1)
		return (wa * ha) > (wb * hb)
	end)

	-- Configure primary monitor text scale
	if #p.monitors > 0 then
		local mon = p.monitors[1].p
		local w, h = safeNum(mon, "getSize", 51), safeNum(mon, "getSize", 19)
		-- Dynamic scale: aim for ~51 wide at scale 0.5 on large monitors
		local scale = 1.0
		if w >= 7 then
			scale = 0.5
		elseif w >= 5 then
			scale = 1.0
		else
			scale = 1.5
		end
		pcall(mon.setTextScale, mon, scale)
		w, h = mon.getSize()
		state.ui.width = w or 51
		state.ui.height = h or 19
	end

	state.ui.dirty = true
	return state
end

-- Expose safe call helpers for other modules
Peripherals.safeCall = safeCall
Peripherals.safeNum = safeNum
Peripherals.safeBool = safeBool

return Peripherals
