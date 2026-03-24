-- ui/renderer.lua
-- Double-buffered terminal wrapper. Only redraws cells that changed.
-- Eliminates flicker by never writing pixels that haven't changed.

local Renderer = {}

-- Creates a new buffer bound to a terminal (monitor or term)
function Renderer.newBuffer(target)
	local w, h = target.getSize()
	local buf = {
		target = target,
		w = w,
		h = h,
		-- front = what is currently on screen
		-- back  = what we want to draw next
		front = {},
		back = {},
	}
	-- Initialize both buffers with blank cells
	for y = 1, h do
		buf.front[y] = {}
		buf.back[y] = {}
		for x = 1, w do
			buf.front[y][x] = { ch = " ", fg = colors.white, bg = colors.black }
			buf.back[y][x] = { ch = " ", fg = colors.white, bg = colors.black }
		end
	end
	return buf
end

-- Write a string into the back-buffer at (x, y) with given colors
function Renderer.write(buf, x, y, text, fg, bg)
	fg = fg or colors.white
	bg = bg or colors.black
	for i = 1, #text do
		local cx = x + i - 1
		if cx >= 1 and cx <= buf.w and y >= 1 and y <= buf.h then
			buf.back[y][cx] = { ch = text:sub(i, i), fg = fg, bg = bg }
		end
	end
end

-- Fill a rectangle in the back-buffer
function Renderer.fillRect(buf, x, y, w, h, ch, fg, bg)
	ch = ch or " "
	fg = fg or colors.white
	bg = bg or colors.black
	for dy = 0, h - 1 do
		for dx = 0, w - 1 do
			local rx, ry = x + dx, y + dy
			if rx >= 1 and rx <= buf.w and ry >= 1 and ry <= buf.h then
				buf.back[ry][rx] = { ch = ch, fg = fg, bg = bg }
			end
		end
	end
end

-- Flush back-buffer to screen, writing only changed cells
function Renderer.flush(buf)
	local t = buf.target
	local lastY, lastX = -1, -1
	local lastFG, lastBG = -1, -1

	for y = 1, buf.h do
		for x = 1, buf.w do
			local b = buf.back[y][x]
			local f = buf.front[y][x]
			if b.ch ~= f.ch or b.fg ~= f.fg or b.bg ~= f.bg then
				if y ~= lastY or x ~= lastX then
					t.setCursorPos(x, y)
				end
				if b.fg ~= lastFG then
					t.setTextColor(b.fg)
					lastFG = b.fg
				end
				if b.bg ~= lastBG then
					t.setBackgroundColor(b.bg)
					lastBG = b.bg
				end
				t.write(b.ch)
				-- Update front buffer
				buf.front[y][x] = { ch = b.ch, fg = b.fg, bg = b.bg }
				lastX = x + 1
				lastY = y
			end
		end
	end
end

-- Force a full redraw on next flush (e.g. after monitor resize)
function Renderer.invalidate(buf)
	for y = 1, buf.h do
		for x = 1, buf.w do
			buf.front[y][x] = { ch = "\0", fg = 0, bg = 0 }
		end
	end
end

return Renderer
