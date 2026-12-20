-- Art is drawn in a 64 x 64 pixel grid, anchored at (32, 51).
local P = require("paint")
local rect, tri, quad, gem, line = P.rect, P.tri, P.quad, P.gem, P.line
local ink, wood, oak, brass, light = 0x202038, 0x583140, 0x9d5743, 0xeaa342, 0xffec98
local Scenery = {}
local cache = {}

-- Each tier has a dark rim, a cool underside and a broken sunlit edge.
local leaves = {
	{ 0x142e3a, 0x155052, 0x207060, 0x50a96b, 0xa2d978 },
	{ 0x1d2944, 0x194257, 0x1e6866, 0x36998a, 0x85d8ae },
	{ 0x222f3d, 0x28504c, 0x497844, 0x89b441, 0xd2dd62 },
	{ 0x40263f, 0x78394c, 0xb35344, 0xe98a40, 0xffce5d },
}
local function trunk(x, y)
	rect(x - 3, y - 14, 6, 15, ink)
	rect(x - 2, y - 14, 4, 14, wood)
	rect(x - 2, y - 12, 1, 11, 0xd4864e)
	rect(x - 4, y - 1, 8, 2, ink)
	rect(x - 3, y - 2, 3, 2, oak)
end

local function pine(x, y, h, pal)
	trunk(x, y)
	for i = 0, 3 do
		local w = math.floor(h * 0.34) - i * 2
		local b = y - 5 - math.floor(i * h * 0.2)
		local t = b - math.floor(h * 0.47)
		tri(x - w - 1, b, x, t - 2, x + w + 1, b, pal[1])
		tri(x - w - 1, b, x + w + 1, b, x + 2, b + 3, pal[1])
		tri(x - w, b - 1, x, t, x + w, b - 1, pal[2])
		tri(x - w + 1, b - 1, x, t, x + 2, b, pal[3])
		tri(x - w + 1, b - 2, x, t, x - 2, b - 5, pal[4])
		rect(x - math.floor(w / 2), b - 5, 3, 1, pal[5])
		for j = -1, 1 do
			local a = x + j * math.floor(w / 2)
			tri(a - 3, b - 3, a + 2, b - 4, a - 1, b + 1, pal[3 - j])
		end
	end
end

local function crown(x, y, pal)
	trunk(x, y)
	-- Small offset lobes give each tree a scalloped canopy.
	for i, lobe in ipairs({
		{ 0, -11, 10 },
		{ -7, -14, 7 },
		{ 7, -15, 7 },
		{ -3, -19, 9 },
		{
			4,
			-21,
			8,
		},
		{
			-2,
			-25,
			6,
		},
	}) do
		local a, b, r = x + lobe[1], y + lobe[2], lobe[3]
		local lit = i % 2 == 0
		gem(a, b, r + 1, r, pal[1])
		rect(a - r, b - 3, 2 * r, 7, pal[2])
		gem(a, b - 1, r, r - 1, pal[3])
		rect(a - r + 1, b - 4, r, 5, pal[lit and 4 or 3])
		gem(a - 2, b - 4, r - 2, 4, pal[4])
		rect(a - 4, b - 6, 4, 2, pal[5])
		rect(a - 6, b - 4, 2, 1, pal[5])
		rect(a + 1, b - 3, 2, 2, pal[3])
		rect(a + 3, b, 2, 2, pal[2])
	end
end

local function forest(v, compact)
	local gold = v == 5 and 4 or 3
	local primary = leaves[v % 2 + 1]
	if compact then
		pine(14, 51, 19, primary)
		pine(49, 53, 17, leaves[gold])
	else
		pine(34, 45, 38, primary)
		if v == 1 or v == 4 then
			pine(15, 52, 29, leaves[1])
			crown(43, 55, leaves[2])
		elseif v == 2 then
			crown(20, 52, leaves[1])
			pine(47, 53, 27, leaves[2])
		else
			pine(46, 52, 30, leaves[1])
			crown(21, 54, leaves[gold])
		end
		rect(31, 56, 5, 2, 0x254440)
		rect(33, 55, 2, 1, light)
	end
end

-- Copper, glazed tile and slate roofs, from deep shade to ridge highlight.
local roofs = {
	{ 0x632b46, 0xa23f43, 0xd05c37, 0xff9850 },
	{ 0x203756, 0x265770, 0x308084, 0x61c6af },
	{ 0x362f59, 0x534272, 0x865380, 0xd6857a },
}
local function cottage(v, shop, compact)
	local roof = roofs[shop and 1 or v]
	local x = compact and 19 or 32
	local y = compact and 50 or 58
	local w = compact and 10 or 20
	local h = compact and 8 or 18
	local e = y - h
	local ridge = e - w
	local half = w / 2
	-- Side walls meet at the front corner. The gable faces left.
	for s = -1, 1, 2 do
		local a = x + s * w
		quad(x, y, a, y - half, a, e - half, x, e, ink)
		quad(
			x + s,
			y - 2,
			a - s,
			y - half - 2,
			a - s,
			e - half + 1,
			x + s,
			e + 1,
			s == -1 and 0xffce80 or 0xad6151
		)
		for i = 1, 3 do
			local u = x + s * math.floor(i * w / 4)
			local b = y - math.floor(i * w / 8)
			rect(u - 1, b - h, 2, h - 1, wood)
		end
		line(x, y - 3, a, y - half - 3, wood)
		line(x, y - h / 2, a, y - half - h / 2, oak)
	end
	tri(x - w, e - half, x - half, ridge - half / 2, x, e, ink)
	tri(x - w + 2, e - half, x - half, ridge - half / 2 + 2, x - 2, e, 0xf5b462)
	rect(x - half - 1, ridge - half / 2 + 2, 2, w - 2, wood)
	-- Shaded far slope and the broad tiled face.
	quad(
		x - w - 3,
		e - half,
		x - half,
		ridge - half / 2 - 2,
		x + half,
		ridge - half * 1.5 - 2,
		x,
		e - w,
		ink
	)
	quad(
		x - w - 1,
		e - half - 1,
		x - half,
		ridge - half / 2,
		x + half,
		ridge - half * 1.5,
		x,
		e - w,
		roof[1]
	)
	quad(
		x - half,
		ridge - half / 2 - 2,
		x + half,
		ridge - half * 1.5 - 2,
		x + w + 3,
		e - half,
		x + 1,
		e + 2,
		ink
	)
	local bands = compact and 3 or 5
	for i = 0, bands - 1 do
		local f = i / bands
		local a = x - half + (half + 1) * f
		local b = ridge - half / 2 + w * f
		local dx, dy = (half + 1) / bands, w / bands
		quad(a, b, a + w, b - half, a + w + dx, b - half + dy, a + dx, b + dy, roof[i % 2 + 2])
		line(a, b, a + w, b - half, roof[4])
		for j = 1, 3 do
			local offset = (j * 0.25 - i % 2 * 0.12) * w
			line(a + offset, b - offset / 2, a + offset + dx, b - offset / 2 + dy, roof[1])
		end
	end
	line(x - half, ridge - half / 2 - 1, x + half, ridge - half * 1.5 - 1, brass)
	line(x - half, ridge - half / 2, x + 1, e, light)
	line(x - w - 1, e - half, x - half, ridge - half / 2, brass)
	line(x, e, x + w + 1, e - half, brass)
	if compact then
		return
	end
	-- Brass-capped flue, lit attic and mullioned windows.
	local chimney = x + 7
	rect(chimney, ridge - 12, 6, 13, ink)
	rect(chimney + 1, ridge - 10, 3, 10, oak)
	rect(chimney - 1, ridge - 13, 8, 4, ink)
	rect(chimney, ridge - 12, 6, 2, brass)
	gem(x - 10, e - 11, 5, 5, wood)
	gem(x - 10, e - 11, 3, 3, light)
	rect(x - 15, y - 19, 10, 14, wood)
	rect(x - 14, y - 18, 8, 12, ink)
	rect(x - 13, y - 16, 6, 10, 0x864641)
	rect(x - 12, y - 15, 4, 4, light)
	rect(x - 9, y - 10, 1, 1, brass)
	for i = 0, 1 do
		local a, b = x + 3 + i * 8, y - 14 - i * 4
		rect(a - 1, b - 1, 8, 10, wood)
		rect(a, b, 6, 7, brass)
		rect(a, b, 5, 5, light)
		rect(a + 2, b, 1, 7, wood)
		rect(a, b + 3, 6, 1, wood)
	end
	if shop then
		for j = 0, 4 do
			local a, b = x + 1 + j * 4, e + 4 - j * 2
			local c = j % 2 == 0 and 0xf54551 or 0xffedb8
			quad(a, b, a + 4, b - 2, a + 9, b + 2, a + 5, b + 4, c)
			rect(a + 5, b + 3, 4, 3, c)
			rect(a + 5, b + 6, 4, 1, wood)
		end
		rect(x + 23, e - 8, 2, 17, wood)
		gem(x + 24, e - 9, 3, 5, 0x6dfff4)
	end
end

local function layer(kind, v, compact)
	local gfx = G.graphics
	local canvas = gfx.new_canvas(64, 64, { filter = "nearest" })
	gfx.set_canvas(canvas)
	gfx.clear(0, 0, 0, 0)
	gem(34, 52, 22, 8, 0x19243e, 96)
	if kind == "forest" then
		forest(v, compact)
	else
		cottage(v, kind == "shop", compact)
	end
	return canvas
end

function Scenery.prepare()
	if cache.forest then
		return
	end
	for kind, n in pairs({ forest = 5, village = 3, shop = 1 }) do
		local set = {}
		cache[kind] = set
		for v = 1, n do
			set[v] = layer(kind, v, false)
		end
		set.small = layer(kind, 1, true)
	end
	G.graphics.set_canvas()
end

function Scenery.draw(p, compact)
	local set = cache[p.kind]
	local variant = 1 + (p.c * 13 + p.r * 7 + p.r * p.c) % #set
	local x, y = p.x, p.y
	G.graphics.set_color("white")
	G.graphics.draw_canvas(compact and set.small or set[variant], x - 64, y - 102, 0, 128, 128)
end

return Scenery
