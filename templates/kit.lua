-- Shared controls and drawing helpers. Gameplay uses an 800x600 design space.
local Kit = {}
local gfx = G.graphics

Kit.mint = { 74, 245, 196 }
Kit.gold = { 255, 207, 72 }
Kit.red = { 255, 94, 113 }
Kit.white = { 238, 245, 255 }
Kit.muted = { 152, 178, 218 }
Kit.panel = { 30, 45, 75 }
Kit.dark = { 10, 18, 36 }

function Kit.positive(name, fallback)
	local value = G.system.param(name, fallback)
	assert(type(value) == "number" and value > 0, name .. " must be positive")
	return value
end

function Kit.bind()
	G.input.bind("left", { "key:a", "key:left" })
	G.input.bind("right", { "key:d", "key:right" })
	G.input.bind("restart", { "key:r" })
	G.input.bind("quit", { "key:escape" })
end

function Kit.axis(negative, positive)
	local a = G.input.is_action_down(negative) and 1 or 0
	local b = G.input.is_action_down(positive) and 1 or 0
	return b - a
end

function Kit.clamp(value, low, high)
	return math.max(low, math.min(value, high))
end

function Kit.color(c)
	gfx.set_color(c[1], c[2], c[3], 255)
end

function Kit.box(x, y, w, h, c)
	Kit.color(c)
	gfx.draw_rect(x, y, x + w, y + h)
end

function Kit.dot(x, y, r, c)
	Kit.color(c)
	gfx.draw_circle(x, y, r)
end

function Kit.text(message, x, y, size, c)
	Kit.color(c)
	gfx.draw_text("debug_font.ttf", size, message, x, y)
end

-- The playfield stays centered. The grid and HUD extend to the window edges.
local function layout()
	local w, h = G.window.dimensions()
	local scale = math.min(w / 800, h / 600)
	return scale, (w - 800 * scale) / 2, (h - 600 * scale) / 2
end

function Kit.world_point(x, y)
	local scale, left, top = layout()
	return (x - left) / scale, (y - top) / scale
end

function Kit.window_point(x, y)
	local scale, left, top = layout()
	return left + x * scale, top + y * scale
end

function Kit.begin_world()
	gfx.clear(10, 18, 36, 255)
	local scale, left, top = layout()
	gfx.push()
	gfx.translate(left, top)
	gfx.scale(scale, scale)
	local dx, dy = left / scale, top / scale
	Kit.color({ 20, 32, 56 })
	for x = -40 * math.floor(dx / 40), 800 + dx, 40 do
		gfx.draw_line(x, -dy, x, 600 + dy)
	end
	for y = -40 * math.floor(dy / 40), 600 + dy, 40 do
		gfx.draw_line(-dx, y, 800 + dx, y)
	end
end

function Kit.end_world()
	gfx.pop()
end

function Kit.hud(title, stats, controls, ending)
	local scale, left, top = layout()
	local dx, dy = left / scale, top / scale
	gfx.push()
	gfx.translate(left, 0)
	gfx.scale(scale, scale)
	Kit.box(-dx, 0, 800 + 2 * dx, 58, Kit.panel)
	Kit.box(-dx, 0, 7, 58, Kit.mint)
	Kit.text(title, 24 - dx, 14, 32, Kit.mint)
	Kit.text(stats, 410 + dx, 17, 24, Kit.white)
	Kit.box(-dx, 552 + 2 * dy, 800 + 2 * dx, 48, Kit.panel)
	Kit.text(controls, 24 - dx, 566 + 2 * dy, 20, Kit.muted)
	Kit.text("R restart   Esc quit", 566 + dx, 566 + 2 * dy, 20, Kit.white)
	if ending then
		gfx.translate(0, dy)
		Kit.box(210, 236, 380, 128, Kit.dark)
		Kit.box(210, 236, 380, 5, Kit.gold)
		Kit.text(ending, 252, 256, 36, Kit.gold)
		Kit.text("Press R to play again", 252, 307, 24, Kit.white)
	end
	gfx.pop()
end

return Kit
