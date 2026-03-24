-- control/reactor.lua
-- Auto on/off logic, rod insertion calibration, turbine coil management.

local P = require("core/peripherals")
local Control = {}

-- ============================================================
-- ENERGY READING
-- Tries external batteries first; falls back to reactor buffer.
-- ============================================================
local function readEnergy(state)
	local batteries = state.peripherals.batteries
	local reactors = state.peripherals.reactors

	-- Try any external energy storage (Mekanism, Draconic, etc.)
	for _, bat in ipairs(batteries) do
		local stored = P.safeNum(bat.p, "getEnergyStored", nil)
		local capacity = P.safeNum(bat.p, "getMaxEnergyStored", nil)
		if stored ~= nil and capacity ~= nil and capacity > 0 then
			return stored, capacity
		end
	end

	-- Fallback: use first reactor's internal RF buffer
	if #reactors > 0 then
		local r = reactors[1].p
		local stored = P.safeNum(r, "getEnergyStored", 0)
		local capacity = P.safeNum(r, "getEnergyCapacity", 1)
		return stored, capacity
	end

	return 0, 1
end

-- ============================================================
-- ROD CALIBRATION
-- Sets reactor rods to match exact steam demand from turbines.
-- Formula: rodLevel = 100 - clamp((steamDemand / maxSteamRate) * 100, 0, 100)
-- ============================================================
local function calibrateRods(state)
	local reactors = state.peripherals.reactors
	local turbines = state.peripherals.turbines

	-- Sum the steam demand of all active turbines
	local totalDemand = 0
	for _, t in ipairs(turbines) do
		local active = P.safeBool(t.p, "getActive", false)
		if active then
			-- fluid intake rate = steam flow rate needed for current speed
			local flowRate = P.safeNum(t.p, "getFluidFlowRate", 0)
			totalDemand = totalDemand + flowRate
		end
	end
	state.telemetry.steamDemand = totalDemand

	for i, r in ipairs(reactors) do
		local maxRate = P.safeNum(r.p, "getMaxReactivity", 0)
		if maxRate <= 0 then
			-- Can't determine max, skip calibration for this reactor
		else
			-- Calculate insertion level (higher insertion = less output)
			local ratio = math.min(totalDemand / maxRate, 1.0)
			local rodLevel = math.floor((1.0 - ratio) * 100)
			rodLevel = math.max(0, math.min(100, rodLevel))

			-- Apply to all rods
			local rodCount = P.safeNum(r.p, "getNumberOfControlRods", 0)
			for rod = 0, rodCount - 1 do
				pcall(r.p.setControlRodLevel, r.p, rod, rodLevel)
			end
			state.telemetry.rodLevels[i] = rodLevel
		end
	end
end

-- ============================================================
-- AUTO CONTROL TICK
-- Called once per second from the control loop.
-- ============================================================
function Control.tick(state)
	local tel = state.telemetry

	-- Update energy telemetry
	local stored, capacity = readEnergy(state)
	tel.energyStored = stored
	tel.energyCapacity = capacity
	tel.energyPercent = (capacity > 0) and (stored / capacity * 100) or 0

	-- Collect per-reactor telemetry
	for i, r in ipairs(state.peripherals.reactors) do
		tel.reactorActive[i] = P.safeBool(r.p, "getActive", false)
		tel.steamProduced = tel.steamProduced + P.safeNum(r.p, "getHotFluidProducedLastTick", 0)
	end

	-- Collect per-turbine telemetry
	for i, t in ipairs(state.peripherals.turbines) do
		tel.turbineActive[i] = P.safeBool(t.p, "getActive", false)
		tel.turbineRPM[i] = P.safeNum(t.p, "getRotorSpeed", 0)
		tel.turbineCoilEngaged[i] = P.safeBool(t.p, "isCoilEngaged", false)
	end

	-- AUTO MODE LOGIC
	if state.mode == "auto" then
		local pct = tel.energyPercent
		local low = state.thresholds.low
		local high = state.thresholds.high

		if pct <= low then
			-- Turn everything on
			for _, r in ipairs(state.peripherals.reactors) do
				pcall(r.p.setActive, r.p, true)
			end
			for _, t in ipairs(state.peripherals.turbines) do
				pcall(t.p.setActive, t.p, true)
			end
			calibrateRods(state)
		elseif pct >= high then
			-- Turn everything off
			for _, r in ipairs(state.peripherals.reactors) do
				pcall(r.p.setActive, r.p, false)
			end
			for _, t in ipairs(state.peripherals.turbines) do
				pcall(t.p.setActive, t.p, false)
			end
		else
			-- In range: just maintain rod levels
			calibrateRods(state)
		end
	end

	state.ui.dirty = true
end

-- Manual toggle helpers used by the UI touch handler
function Control.toggleReactor(state, index)
	local r = state.peripherals.reactors[index]
	if r then
		local current = P.safeBool(r.p, "getActive", false)
		pcall(r.p.setActive, r.p, not current)
	end
end

function Control.toggleTurbine(state, index)
	local t = state.peripherals.turbines[index]
	if t then
		local current = P.safeBool(t.p, "getActive", false)
		pcall(t.p.setActive, t.p, not current)
	end
end

function Control.toggleCoil(state, index)
	local t = state.peripherals.turbines[index]
	if t then
		local current = P.safeBool(t.p, "isCoilEngaged", false)
		pcall(t.p.setCoilEngaged, t.p, not current)
	end
end

return Control
