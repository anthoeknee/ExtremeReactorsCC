-- startup.lua
-- Bootstraps all modules and drives the three parallel coroutines.

local State = require("core/state")
local Config = require("core/config")
local Peripherals = require("core/peripherals")
local I18n = require("i18n/init")
local Control = require("control/reactor")
local Renderer = require("ui/renderer")
local Layout = require("ui/layout")
local Telemetry = require("net/telemetry")

-- ─── Initialise ──────────────────────────────────────────────────────────────
local state = State.new()
Config.load(state)
Peripherals.discover(state)
state.lang = I18n.load(state.config.language)
local t = state.lang -- shorthand

-- Build renderer buffer on primary monitor (or fallback to terminal)
local primaryTarget = (#state.peripherals.monitors > 0) and state.peripherals.monitors[1].p or term.current()

local buf = Renderer.newBuffer(primaryTarget)
local hits = {} -- current frame's button hit regions

-- ─── Coroutine 1: Control Loop (1 Hz) ────────────────────────────────────────
local function controlLoop()
	while state.running do
		Control.tick(state)
		os.sleep(1)
	end
end

-- ─── Coroutine 2: UI Loop (event-driven) ─────────────────────────────────────
local function uiLoop()
	while state.running do
		-- Redraw if dirty flag is set
		if state.ui.dirty then
			hits = Layout.build(buf, state, t)
			Renderer.flush(buf)
			state.ui.dirty = false
		end

		-- Wait for events with a 0.05s timeout so dirty redraws aren't delayed
		local event, p1, p2, p3 = os.pullEvent()

		if event == "monitor_touch" then
			local hit = Layout.hitTest(hits, p2, p3)
			if hit then
				if hit.action == "setMode" then
					state.mode = hit.value
					state.ui.dirty = true
				elseif hit.action == "toggleReactor" then
					Control.toggleReactor(state, hit.index)
					state.ui.dirty = true
				elseif hit.action == "toggleTurbine" then
					Control.toggleTurbine(state, hit.index)
					state.ui.dirty = true
				elseif hit.action == "toggleCoil" then
					Control.toggleCoil(state, hit.index)
					state.ui.dirty = true
				elseif hit.action == "turbinePrev" then
					state.ui.turbinePage = math.max(1, state.ui.turbinePage - 1)
					state.ui.dirty = true
				elseif hit.action == "turbineNext" then
					local total = math.ceil(#state.peripherals.turbines / state.ui.turbinesPerPage)
					state.ui.turbinePage = math.min(total, state.ui.turbinePage + 1)
					state.ui.dirty = true
				end
			end
		elseif event == "peripheral" then
			-- A new peripheral was attached: re-scan everything
			Peripherals.discover(state)
			buf = Renderer.newBuffer(primaryTarget) -- resize buffer if monitor changed
			Renderer.invalidate(buf)
			state.ui.dirty = true
		elseif event == "peripheral_detach" then
			-- Something fell off: re-scan and let safeCall handle nil gracefully
			Peripherals.discover(state)
			state.ui.dirty = true
		elseif event == "monitor_resize" then
			buf = Renderer.newBuffer(primaryTarget)
			Renderer.invalidate(buf)
			state.ui.dirty = true
		elseif event == "terminate" then
			state.running = false
		end
	end
end

-- ─── Coroutine 3: Telemetry Loop (every 5s) ──────────────────────────────────
local function telemetryLoop()
	local interval = state.config.telemetry.interval or 5
	while state.running do
		Telemetry.broadcast(state)
		os.sleep(interval)
	end
end

-- ─── Launch ──────────────────────────────────────────────────────────────────
-- Wrap everything in a protected call so any unhandled error
-- prints a message instead of silently dying.
local ok, err = pcall(parallel.waitForAny, controlLoop, uiLoop, telemetryLoop)
if not ok then
	term.setBackgroundColor(colors.black)
	term.setTextColor(colors.red)
	term.clear()
	term.setCursorPos(1, 1)
	print("FATAL ERROR:")
	print(err)
	print("\nPress any key to restart...")
	os.pullEvent("key")
	os.reboot()
end
