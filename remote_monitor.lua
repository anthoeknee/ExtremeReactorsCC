-- remote_monitor.lua
-- Run this on a SEPARATE computer with a wireless modem + Advanced Monitor.
-- Listens on channel 1 for telemetry broadcasts from the main reactor controller
-- and renders a live read-only dashboard on the attached monitor.

-- ─── Bootstrap ───────────────────────────────────────────────────────────────

local CHANNEL = 1
local TIMEOUT = 15 -- seconds before marking controller as "lost"
local BLINK_RATE = 0.5 -- seconds for the status blink indicator

-- ─── Peripheral Discovery ────────────────────────────────────────────────────

local modem = peripheral.find("modem", function(_, m)
	return m.isWireless()
end)
if not modem then
	error("No wireless modem found. Attach one to this computer.", 0)
end
modem.open(CHANNEL)

local mon = peripheral.find("monitor")
if not mon then
	-- Fall back to the computer's own terminal if no monitor is attached
	mon = term.current()
	print("[WARN] No monitor found, rendering on terminal.")
end

-- ─── Renderer Helpers ────────────────────────────────────────────────────────

local function setColors(fg, bg)
	mon.setTextColor(fg)
	mon.setBackgroundColor(bg)
end

local function writeAt(x, y, text, fg, bg)
	mon.setCursorPos(x, y)
	setColors(fg or colors.white, bg or colors.black)
	mon.write(text)
end

local function fillRow(y, w, bg)
	mon.setCursorPos(1, y)
	mon.setBackgroundColor(bg)
	mon.write(string.rep(" ", w))
end

local function progressBar(x, y, w, pct, fgFill, bgFill, bgEmpty)
	local filled = math.floor(pct / 100 * w)
	filled = math.max(0, math.min(filled, w))
	mon.setCursorPos(x, y)
	mon.setBackgroundColor(fgFill)
	mon.write(string.rep(" ", filled))
	mon.setBackgroundColor(bgEmpty)
	mon.write(string.rep(" ", w - filled))
	-- Percentage label centered on bar
	local label = string.format("%d%%", math.floor(pct))
	local lx = x + math.floor((w - #label) / 2)
	local inFill = (lx - x) < filled
	writeAt(lx, y, label, colors.white, inFill and fgFill or bgEmpty)
end

-- Dynamic text scale: aim for ≥51 columns on large monitors
local function configureScale()
	if mon == term.current() then
		return
	end
	local w, _ = mon.getSize()
	if w >= 7 then
		pcall(mon.setTextScale, mon, 0.5)
	elseif w >= 5 then
		pcall(mon.setTextScale, mon, 1.0)
	else
		pcall(mon.setTextScale, mon, 1.5)
	end
end

-- ─── State ───────────────────────────────────────────────────────────────────

local latest = nil -- last received telemetry table
local lastReceived = 0 -- os.clock() of last message
local blinkOn = false -- toggled each BLINK_RATE tick for a live indicator
local turbinePage = 1
local TURBINES_PER_PAGE = 8

-- ─── Draw ─────────────────────────────────────────────────────────────────────

local function draw()
	configureScale()
	local W, H = mon.getSize()
	mon.setBackgroundColor(colors.gray)
	mon.clear()

	-- ── Title bar ──────────────────────────────────────────────────────────
	fillRow(1, W, colors.blue)
	local title = "[ Reactor Remote Monitor ]"
	writeAt(math.floor((W - #title) / 2) + 1, 1, title, colors.yellow, colors.blue)

	-- ── Connection status ──────────────────────────────────────────────────
	local age = os.clock() - lastReceived
	local connected = latest ~= nil and age < TIMEOUT
	local dot = blinkOn and "●" or "○"
	local connText = connected and (dot .. " LIVE  |  last update: " .. string.format("%.0fs ago", age))
		or "✖ NO SIGNAL  (waiting for controller...)"
	writeAt(2, 2, connText, connected and colors.lime or colors.red, colors.gray)

	if not connected then
		writeAt(2, 4, "Ensure the main reactor controller is", colors.white, colors.gray)
		writeAt(2, 5, "running and within modem range.", colors.white, colors.gray)
		return
	end

	local d = latest

	-- ── Energy bar ─────────────────────────────────────────────────────────
	writeAt(2, 4, "Energy:", colors.white, colors.gray)
	local barW = W - 11
	local epct = d.energy or 0
	local fillC = epct >= 60 and colors.green or epct >= 30 and colors.orange or colors.red
	progressBar(11, 4, barW, epct, fillC, fillC, colors.black)

	-- ── Mode & Steam ───────────────────────────────────────────────────────
	local modeColor = d.mode == "auto" and colors.lime or colors.orange
	writeAt(2, 5, string.format("Mode: %-8s", (d.mode or "?"):upper()), modeColor, colors.gray)
	writeAt(W - 20, 5, string.format("Steam: %d mb/t", d.steam or 0), colors.cyan, colors.gray)

	-- ── Reactor rows ───────────────────────────────────────────────────────
	local y = 7
	fillRow(y - 1, W, colors.black)
	writeAt(2, y - 1, "  REACTORS", colors.white, colors.black)
	fillRow(y, W, colors.gray)

	if d.reactors then
		for i, active in ipairs(d.reactors) do
			local sfg = active and colors.lime or colors.red
			local stat = active and "[ONLINE]" or "[OFFLINE]"
			local rods = d.rods and d.rods[i] or 0
			writeAt(2, y, string.format("Reactor %d", i), colors.white, colors.gray)
			writeAt(14, y, stat, sfg, colors.gray)
			writeAt(25, y, string.format("Rods: %d%%", rods), colors.yellow, colors.gray)
			y = y + 1
			if y >= H - (TURBINES_PER_PAGE + 4) then
				break
			end
		end
	end

	-- ── Turbine table ──────────────────────────────────────────────────────
	y = y + 1
	fillRow(y - 1, W, colors.black)

	local turbineActive = (d.turbines and d.turbines.active) or {}
	local turbineRPM = (d.turbines and d.turbines.rpm) or {}
	local totalTurbines = #turbineActive
	local totalPages = math.max(1, math.ceil(totalTurbines / TURBINES_PER_PAGE))
	turbinePage = math.min(turbinePage, totalPages)

	local pageLabel = string.format("  TURBINES  (Page %d/%d)", turbinePage, totalPages)
	writeAt(2, y - 1, pageLabel, colors.white, colors.black)
	writeAt(W - 4, y - 1, turbinePage < totalPages and " >> " or "    ", colors.black, colors.cyan)
	writeAt(W - 9, y - 1, turbinePage > 1 and " << " or "    ", colors.black, colors.cyan)

	local pageStart = (turbinePage - 1) * TURBINES_PER_PAGE + 1
	local pageEnd = math.min(pageStart + TURBINES_PER_PAGE - 1, totalTurbines)

	-- Column headers
	writeAt(2, y, "#", colors.lightGray, colors.gray)
	writeAt(6, y, "STATUS", colors.lightGray, colors.gray)
	writeAt(17, y, "RPM", colors.lightGray, colors.gray)
	writeAt(27, y, "COIL", colors.lightGray, colors.gray)
	y = y + 1

	for i = pageStart, pageEnd do
		local active = turbineActive[i] or false
		local rpm = turbineRPM[i] or 0
		local rowBg = (i % 2 == 0) and colors.lightGray or colors.gray
		fillRow(y, W, rowBg)

		local sfg = active and colors.lime or colors.red
		local stat = active and "ONLINE " or "OFFLINE"

		writeAt(2, y, string.format("%-3d", i), colors.white, rowBg)
		writeAt(6, y, stat, sfg, rowBg)
		writeAt(17, y, string.format("%7.1f", rpm), colors.yellow, rowBg)

		-- Coil status (only present if controller sends it)
		local coilData = d.turbines and d.turbines.coil
		if coilData then
			local coil = coilData[i] or false
			writeAt(27, y, coil and "ENGAGED" or "idle   ", coil and colors.yellow or colors.gray, rowBg)
		end

		y = y + 1
		if y >= H then
			break
		end
	end

	-- ── Status bar ─────────────────────────────────────────────────────────
	fillRow(H, W, colors.black)
	writeAt(
		2,
		H,
		string.format("Ch:%d  Turbines:%d  Reactors:%d", CHANNEL, totalTurbines, d.reactors and #d.reactors or 0),
		colors.lightGray,
		colors.black
	)
end

-- ─── Event Loops ─────────────────────────────────────────────────────────────

-- Receives modem messages and updates the latest telemetry
local function receiveLoop()
	while true do
		local _, _, ch, _, msg = os.pullEvent("modem_message")
		if ch == CHANNEL then
			local ok, data = pcall(textutils.unserialise, msg)
			if ok and type(data) == "table" and data.type == "reactor_telemetry" then
				latest = data
				lastReceived = os.clock()
			end
		end
	end
end

-- Redraws the screen on a timer (handles the blink indicator & staleness check)
local function drawLoop()
	while true do
		draw()
		os.sleep(BLINK_RATE)
		blinkOn = not blinkOn
	end
end

-- Handles monitor touch for turbine pagination
local function touchLoop()
	while true do
		local _, _, tx, ty = os.pullEvent("monitor_touch")
		local _, H = mon.getSize()
		local W, _ = mon.getSize()

		-- Hit test pagination buttons (drawn on the turbine header row)
		-- We approximate the row position; the draw loop re-syncs on next tick
		if tx >= W - 4 then
			turbinePage = turbinePage + 1 -- clamp applied in draw()
		elseif tx >= W - 9 and tx < W - 4 then
			turbinePage = math.max(1, turbinePage - 1)
		end
	end
end

-- Handle peripheral plug/unplug (modem or monitor swapped at runtime)
local function hotplugLoop()
	while true do
		local event, name = os.pullEvent()
		if event == "peripheral" or event == "peripheral_detach" then
			-- Re-discover monitor in case it was swapped
			local newMon = peripheral.find("monitor")
			if newMon then
				mon = newMon
				configureScale()
			end
			-- Re-open modem channel in case modem was reconnected
			local newModem = peripheral.find("modem", function(_, m)
				return m.isWireless()
			end)
			if newModem then
				modem = newModem
				pcall(modem.open, modem, CHANNEL)
			end
		elseif event == "terminate" then
			mon.setBackgroundColor(colors.black)
			mon.clear()
			error("Remote monitor terminated.", 0)
		end
	end
end

-- ─── Launch ──────────────────────────────────────────────────────────────────

-- Initial draw while waiting for first packet
draw()

local ok, err = pcall(parallel.waitForAny, receiveLoop, drawLoop, touchLoop, hotplugLoop)

if not ok then
	term.setBackgroundColor(colors.black)
	term.setTextColor(colors.red)
	term.clear()
	term.setCursorPos(1, 1)
	print("Remote Monitor Error:")
	print(err)
	print("\nPress any key to restart...")
	os.pullEvent("key")
	os.reboot()
end
