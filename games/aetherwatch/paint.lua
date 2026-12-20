local P = {}
local gfx = G.graphics
local floor = math.floor
function P.color(c, a)
	gfx.set_color(floor(c / 65536), floor(c / 256) % 256, c % 256, a and floor(a) or 255)
end
function P.rect(x, y, w, h, c, a)
	P.color(c, a)
	gfx.draw_rect(x, y, x + w, y + h)
end
function P.line(x, y, xx, yy, c, a)
	P.color(c, a)
	gfx.draw_line(x, y, xx, yy)
end
function P.oval(x, y, w, h, c, a)
	P.color(c, a)
	gfx.draw_ellipse(x, y, w, h)
end
function P.glow(x, y, rx, ry, c, a)
	P.color(c, a)
	gfx.draw_radial_gradient(x, y, rx, ry, floor(c / 65536), floor(c / 256) % 256, c % 256, 0)
end
function P.dot(x, y, r, c, a)
	P.color(c, a)
	gfx.draw_circle(x, y, r)
end
function P.ring(x, y, r, c, a)
	P.color(c, a)
	gfx.draw_circle_outline(x, y, r)
end
function P.tri(x, y, u, v, s, t, c, a)
	P.color(c, a)
	gfx.draw_triangle(x, y, u, v, s, t)
end
function P.quad(x, y, u, v, s, t, i, j, c, a)
	P.color(c, a)
	gfx.draw_triangle(x, y, u, v, s, t)
	gfx.draw_triangle(x, y, s, t, i, j)
end
function P.gem(x, y, w, h, c, a)
	P.quad(x, y - h, x + w, y, x, y + h, x - w, y, c, a)
end
function P.edge(x, y, w, h, c, a)
	P.color(c, a)
	gfx.draw_line(x, y - h, x + w, y)
	gfx.draw_line(x + w, y, x, y + h)
	gfx.draw_line(x, y + h, x - w, y)
	gfx.draw_line(x - w, y, x, y - h)
end
function P.star(x, y, r, c, a)
	P.gem(x, y, r, 1, c, a)
	P.gem(x, y, 1, r * 1.4, c, a)
end
-- Reserve the ornate type for large text. Body lettering needs open counters
-- even when the HUD scales down to fit a narrow window.
function P.text(s, x, y, size, c, align, limit)
	local font = "LiberationSans-Regular.ttf"
	local w = (align or limit) and gfx.text_dimensions(font, size, s)
	if limit and w > limit then
		local fit = math.max(1, floor(size * limit / w))
		y = y + (size - fit) * 0.5
		size = fit
		w = gfx.text_dimensions(font, size, s)
	end
	if align == "center" then
		x = x - w / 2
	elseif align == "right" then
		x = x - w
	end
	gfx.set_text_weight(size >= 28 and 0.54 or 0.30)
	gfx.set_text_shadow(9, 6, 21, 212, 0.7, 1.7)
	P.color(c)
	gfx.draw_text(font, size, s, floor(x), floor(y))
	gfx.clear_text_shadow()
	gfx.set_text_weight(0)
end
return P
