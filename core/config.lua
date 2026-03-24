-- core/config.lua
-- Loads/saves settings to disk. Merges defaults with saved values.

local Config = {}
local CONFIG_FILE = "reactor_config.json"

local DEFAULTS = {
	thresholds = { low = 20, high = 90 },
	language = "en",
	telemetry = { channel = 1, interval = 5 },
	ui = { turbinesPerPage = 6 },
}

function Config.load(state)
	local cfg = DEFAULTS

	if fs.exists(CONFIG_FILE) then
		local f = fs.open(CONFIG_FILE, "r")
		if f then
			local ok, loaded = pcall(textutils.unserialiseJSON, f.readAll())
			f.close()
			if ok and loaded then
				-- Deep merge loaded over defaults
				for k, v in pairs(loaded) do
					if type(v) == "table" and type(cfg[k]) == "table" then
						for k2, v2 in pairs(v) do
							cfg[k][k2] = v2
						end
					else
						cfg[k] = v
					end
				end
			end
		end
	end

	-- Apply to state
	state.thresholds = cfg.thresholds
	state.ui.turbinesPerPage = cfg.ui.turbinesPerPage
	state.config = cfg
	return cfg
end

function Config.save(state)
	local f = fs.open(CONFIG_FILE, "w")
	if f then
		f.write(textutils.serialiseJSON(state.config))
		f.close()
	end
end

return Config
