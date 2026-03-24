-- ui/layout.lua
-- Defines UI panels and returns a list of hit-testable buttons
-- for the current state. Call build() each frame, then hitTest() on touch.

local R = require("ui/renderer")
local Layout = {}

local function clr(c)
	return colors[c] or colors.white
end

-- Draw a labeled button; returns a hit-region descriptor
local function button(buf, x, y, label, fg, bg)
	R.write(buf, x, y, label, fg, bg)
	return { x1 = x, y1 = y, x2 = x + #label - 1, y2 = y, label = label }
end

-- Draw a horizontal progress bar
local function progressBar(buf, x, y, w, value, maxVal, fg, bg, emptyBg)
	local filled = math.floor((value / math.max(maxVal, 1)) * w)
	R.fillRect(buf, x, y, filled, 1, " ", fg, fg)
	R.fillRect(buf, x + filled, y, w - filled, 1, " ", emptyBg, emptyBg)
	-- Percentage label centered on bar
	local pct = string.format("%d%%", math.floor(value / math.max(maxVal, 1) * 100))
	local lx = x + math.floor((w - #pct) / 2)
	R.write(buf, lx, y, pct, colors.white, filled >= (lx - x + 1) and fg or emptyBg)
end

-- Main UI build function. Returns a list of buttons for hit testing.
function Layout.build(buf, state, t)
	local tel = state.telemetry
	local ui = state.ui
	local W = buf.w
	local hits = {} -- list of { x1,y1,x2,y2, action, index }

	-- ── Background ──────────────────────────────────────────
	R.fillRect(buf, 1, 1, W, buf.h, " ", colors.white, colors.gray)

	-- ── Title bar ───────────────────────────────────────────
	R.fillRect(buf, 1, 1, W, 1, " ", colors.white, colors.blue)
	local title = t("title")
	R.write(buf, math.floor((W - #title) / 2) + 1, 1, title, colors.yellow, colors.blue)

	-- ── Energy bar ──────────────────────────────────────────
	R.write(buf, 2, 3, t("lbl_energy"), colors.white, colors.gray)
	local barW = W - 12
	progressBar(buf, 11, 3, barW, tel.energyPercent, 100, colors.green, colors.lime, colors.red)

	-- ── Mode buttons ────────────────────────────────────────
	local autoFG = (state.mode == "auto") and colors.black or colors.gray
	local manFG = (state.mode == "manual") and colors.black or colors.gray
	local autoBG = (state.mode == "auto") and colors.lime or colors.green
	local manBG = (state.mode == "manual") and colors.orange or colors.brown

	local b1 = button(buf, 2, 5, t("btn_auto"), autoFG, autoBG)
	local b2 = button(buf, 10, 5, t("btn_manual"), manFG, manBG)
	b1.action = "setMode"
	b1.value = "auto"
	b2.action = "setMode"
	b2.value = "manual"
	table.insert(hits, b1)
	table.insert(hits, b2)

	-- ── Reactor rows ─────────────────────────────────────────
	local ry = 7
	for i, _ in ipairs(state.peripherals.reactors) do
		local active = tel.reactorActive[i] or false
		local rods = tel.rodLevels[i] or 0
		local label = t("lbl_reactor", i)
		local status = active and t("status_online") or t("status_offline")
		local sfg = active and colors.lime or colors.red

		R.write(buf, 2, ry, label, colors.white, colors.gray)
		R.write(buf, 14, ry, status, sfg, colors.gray)
		R.write(buf, 24, ry, t("lbl_rods", rods), colors.yellow, colors.gray)

		if state.mode == "manual" then
			local tog = button(
				buf,
				W - 7,
				ry,
				active and t("btn_off") or t("btn_on"),
				colors.black,
				active and colors.red or colors.lime
			)
			tog.action = "toggleReactor"
			tog.index = i
			table.insert(hits, tog)
		end
		ry = ry + 1
		if ry > buf.h - 5 then
			break
		end
	end

	-- ── Turbine pagination ───────────────────────────────────
	local turbines = state.peripherals.turbines
	local perPage = ui.turbinesPerPage
	local totalPages = math.max(1, math.ceil(#turbines / perPage))
	ui.turbinePage = math.min(ui.turbinePage, totalPages)
	local pageStart = (ui.turbinePage - 1) * perPage + 1
	local pageEnd = math.min(pageStart + perPage - 1, #turbines)

	local ty = ry + 1
	-- Pagination controls
	R.write(buf, 2, ty, t("lbl_page", ui.turbinePage, totalPages), colors.cyan, colors.gray)
	if ui.turbinePage > 1 then
		local prev = button(buf, W - 9, ty, t("btn_prev"), colors.black, colors.cyan)
		prev.action = "turbinePrev"
		table.insert(hits, prev)
	end
	if ui.turbinePage < totalPages then
		local nxt = button(buf, W - 4, ty, t("btn_next"), colors.black, colors.cyan)
		nxt.action = "turbineNext"
		table.insert(hits, nxt)
	end
	ty = ty + 1

	for i = pageStart, pageEnd do
		local active = tel.turbineActive[i] or false
		local rpm = tel.turbineRPM[i] or 0
		local coil = tel.turbineCoilEngaged[i] or false
		local label = t("lbl_turbine", i)
		local sfg = active and colors.lime or colors.red

		R.write(buf, 2, ty, label, colors.white, colors.gray)
		R.write(buf, 14, ty, active and t("status_online") or t("status_offline"), sfg, colors.gray)
		R.write(buf, 24, ty, t("lbl_rpm", rpm), colors.yellow, colors.gray)

		if state.mode == "manual" then
			-- Turbine toggle
			local tog = button(
				buf,
				W - 14,
				ty,
				active and t("btn_off") or t("btn_on"),
				colors.black,
				active and colors.red or colors.lime
			)
			tog.action = "toggleTurbine"
			tog.index = i
			table.insert(hits, tog)

			-- Coil toggle
			local coilBtn = button(
				buf,
				W - 7,
				ty,
				coil and " COIL " or " coil ",
				colors.black,
				coil and colors.yellow or colors.gray
			)
			coilBtn.action = "toggleCoil"
			coilBtn.index = i
			table.insert(hits, coilBtn)
		end

		ty = ty + 1
		if ty > buf.h - 1 then
			break
		end
	end

	-- ── Status bar ───────────────────────────────────────────
	R.fillRect(buf, 1, buf.h, W, 1, " ", colors.white, colors.black)
	local steam = t("lbl_steam", tel.steamProduced)
	R.write(buf, 2, buf.h, steam, colors.cyan, colors.black)

	return hits
end

-- Check if a touch at (x, y) hits any button. Returns the button or nil.
function Layout.hitTest(hits, x, y)
	for _, h in ipairs(hits) do
		if x >= h.x1 and x <= h.x2 and y >= h.y1 and y <= h.y2 then
			return h
		end
	end
	return nil
end

return Layout
