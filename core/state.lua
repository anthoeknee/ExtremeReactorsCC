-- core/state.lua
-- Single source of truth. All modules receive this table by reference.

local State = {}

function State.new()
	return {
		-- Runtime flags
		mode = "auto", -- "auto" | "manual"
		running = true,

		-- Thresholds (overwritten by config on load)
		thresholds = {
			low = 20, -- turn ON below this %
			high = 90, -- turn OFF above this %
		},

		-- Discovered peripherals (populated by peripherals.lua)
		peripherals = {
			reactors = {}, -- list of wrapped reactor objects
			turbines = {}, -- list of wrapped turbine objects
			batteries = {}, -- list of energy storage peripherals
			monitors = {}, -- list of advanced monitors
			modem = nil,
		},

		-- Live telemetry (updated each control tick)
		telemetry = {
			energyStored = 0,
			energyCapacity = 1,
			energyPercent = 0,
			reactorActive = {},
			turbineActive = {},
			turbineRPM = {},
			turbineCoilEngaged = {},
			rodLevels = {},
			steamProduced = 0,
			steamDemand = 0,
		},

		-- UI state
		ui = {
			turbinePage = 1,
			turbinesPerPage = 6,
			dirty = true, -- triggers a redraw
			width = 51,
			height = 19,
		},

		-- Localization strings (loaded by i18n)
		lang = {},
	}
end

return State
