local P = require("paint")
local Sky = {}
local rect, oval, line, tri, dot, ring = P.rect, P.oval, P.line, P.tri, P.dot, P.ring
local sin, cos = math.sin, math.cos

-- Distant foundries and suspended arc lamps.
local function spire(x, y, w, c, d, light)
	rect(x - w / 2, y, w, 690 - y, c)
	rect(x, y, w / 2, 690 - y, d)
	oval(x, y, w * 0.45, w * 0.73, c)
	tri(x - w * 0.45, y, x, y - w * 1.72, x + w * 0.45, y, c)
	tri(x + w * 0.30, y, x, y - w * 1.72, x + w * 0.45, y, d)
	rect(x - 1, y - w * 2, 2, w * 0.5, c)
	for i = 0, 1 do
		rect(x - w * 0.6, y + 0.46 * i * w, 1.2 * w, 0.12 * w, d)
	end
	for i = -1, 1 do
		rect(x + i * w / 4 - w * 0.045, y + w * 0.81, w * 0.09, w * 0.32, light, 170)
	end
	P.gem(x, y - w * 2, w * 0.055, w * 0.14, light)
end

local function gear(x, y, r, c, a)
	ring(x, y, r, c, a)
	ring(x, y, r - 5, c, a)
	ring(x, y, r * 0.72, c, a)
	for i = 1, 36 do
		local angle = i * math.pi / 18
		local u, v = cos(angle), sin(angle)
		local b = i % 3 == 0 and r * 0.72 or r - 5
		line(x + b * u, y + b * v, x + (r + 5) * u, y + (r + 5) * v, c, a)
		if i % 3 == 0 then
			P.gem(x + r * u, y + r * v, 3, 6, c, a)
		end
	end
end

local function wire(x, y, xx, yy, h)
	local px, py = x, y
	for i = 1, 24 do
		local t = i / 24
		local u, v = x + (xx - x) * t, y + (yy - y) * t + 4 * h * t * (1 - t)
		line(px, py, u, v, 0x312646)
		if i % 5 == 2 then
			line(u, v, u, v + 15, 0x322342)
			P.glow(u, v + 15, 14, 14, 0xffb561, 92)
			P.gem(u, v + 15, 4, 7, 0x57304c)
			P.gem(u, v + 15, 2, 4, 0xffda89)
		end
		px, py = u, v
	end
end

function Sky.draw()
	-- Twilight, lit by the arc furnace under the city.
	local stops = {
		{ 0, 25, 23, 50 },
		{ 155, 65, 52, 108 },
		{ 295, 175, 92, 127 },
		{ 376, 251, 167, 126 },
		{
			525,
			97,
			62,
			106,
		},
		{
			700,
			30,
			24,
			51,
		},
	}
	for i = 2, #stops do
		local a, b = stops[i - 1], stops[i]
		G.graphics.set_color(a[2], a[3], a[4], 255)
		G.graphics.draw_gradient_rect(0, a[1], 1280, b[1], b[2], b[3], b[4], 255)
	end
	for i = 1, 88 do
		local x, y = (i * 607) % 1280, (i * i * 97) % 268
		P.star(x, y, 1 + i % 3, 0xffeecd, 105 + i % 6 * 20)
	end
	P.glow(990, 215, 168, 168, 0xffc2a4, 134)
	dot(990, 215, 67, 0xffd4ae)
	dot(990, 215, 62, 0xffe7bd)
	gear(990, 215, 88, 0xffdbaa, 158)
	for i = 1, 36 do
		local x, y = (i * 313) % 1330, 205 + (i * 71) % 153
		oval(x, y, 50 + (i * 47) % 96, 2 + i % 5, 0xffb397, 45)
		oval(x - 29, y - 7, 36 + i % 32, 2, 0xffd4ad, 53)
	end
	for i = 0, 24 do
		local x, y = i * 55, 366 - (i * 97) % 76
		rect(x - 34, y, 60, 180, 0x965674)
		spire(x, y, 19 + (i * 37) % 30, 0x965674, 0x824d74, 0xffc791)
	end
	for i = 0, 15 do
		local x, y = i * 84, 419 - (i * 43) % 83
		spire(x, y, 24 + (i * 19) % 41, 0x5d416a, 0x533865, 0xffbc83)
	end
	for k = 0, 1 do
		local x = k * 1080
		rect(x - 160, 433, 542, 21, 0x3c305a)
		for i = -2, 3 do
			rect(x + i * 96, 451, 17, 200, 0x3c305a)
			tri(x + i * 96 + 16, 451, x + i * 96 + 52, 451, x + i * 96 + 16, 490, 0x3c305a)
			tri(x + i * 96, 451, x + i * 96 - 35, 451, x + i * 96, 490, 0x3c305a)
		end
	end
	gear(111, 355, 96, 0x452f57, 190)
	spire(78, 336, 82, 0x382c51, 0x2c2449, 0xffc473)
	spire(155, 416, 47, 0x382c51, 0x2c2449, 0xffbc72)
	spire(1198, 328, 64, 0x382c51, 0x2c2449, 0xffca82)
	spire(1276, 380, 84, 0x332647, 0x2b2341, 0xffca82)
	wire(-20, 223, 78, 271, 40)
	wire(78, 271, 308, 346, 78)
	wire(1034, 370, 1198, 270, 74)
	wire(1198, 270, 1310, 163, 68)
	for i = 0, 18 do
		local x = i * 75
		local y = 524 + (i * 41) % 69
		rect(x - 45, y, 90, 700 - y, 0x282344)
		tri(x - 45, y, x, y - 43, x + 45, y, 0x282344)
		for j = 0, 2 do
			rect(x - 20 + j * 14, y + 10, 5, 11, 0xf98968, 175)
		end
	end
	for i = 1, 52 do
		rect(0, 483 + i * 4, 1280, 4, 0x151729, i * 4)
	end
end
return Sky
