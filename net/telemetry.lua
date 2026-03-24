-- net/telemetry.lua
-- Serialises and broadcasts state telemetry over a wireless modem.
-- Remote monitors listen on channel 1 and display the received table.

local Telemetry = {}

local CHANNEL = 1

function Telemetry.broadcast(state)
	local modem = state.peripherals.modem
	if not modem then
		return
	end

	local payload = {
		type = "reactor_telemetry",
		energy = state.telemetry.energyPercent,
		reactors = state.telemetry.reactorActive,
		turbines = {
			active = state.telemetry.turbineActive,
			rpm = state.telemetry.turbineRPM,
		},
		rods = state.telemetry.rodLevels,
		steam = state.telemetry.steamProduced,
		mode = state.mode,
	}

	pcall(modem.transmit, modem, CHANNEL, CHANNEL, textutils.serialise(payload))
end

-- Minimal remote listener (run this on a separate computer)
function Telemetry.remoteListener()
	local modem = peripheral.find("modem")
	if not modem then
		error("No modem found")
	end
	modem.open(CHANNEL)

	local mon = peripheral.find("monitor") or term
	while true do
		local _, _, ch, _, msg = os.pullEvent("modem_message")
		if ch == CHANNEL then
			local ok, data = pcall(textutils.unserialise, msg)
			if ok and type(data) == "table" and data.type == "reactor_telemetry" then
				mon.clear()
				mon.setCursorPos(1, 1)
				mon.write(string.format("Energy: %.1f%%", data.energy))
				mon.setCursorPos(1, 2)
				mon.write(string.format("Steam:  %d mb/t", data.steam or 0))
				mon.setCursorPos(1, 3)
				mon.write(string.format("Mode:   %s", data.mode or "?"))
				-- Turbine summary
				local y = 5
				if data.turbines then
					for i, active in ipairs(data.turbines.active or {}) do
						mon.setCursorPos(1, y)
						mon.write(
							string.format(
								"T%02d: %s  RPM: %.0f",
								i,
								active and "ON " or "OFF",
								(data.turbines.rpm and data.turbines.rpm[i]) or 0
							)
						)
						y = y + 1
					end
				end
			end
		end
	end
end

return Telemetry
