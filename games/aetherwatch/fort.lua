-- All widths are half-diagonals in board pixels. Stack masonry courses
-- about a common footprint so capstones overhang equally on both faces.
local P = require("paint")
local Fort = {}
local ink, bronze, gold, cream = 0x211b36, 0x944936, 0xf7a747, 0xffeb9a
local stone = { 0xb1aac0, 0x595477, 0xeae0ce, 0x867f9c, 0x393956 }
local iron = { 0x80768a, 0x403950, 0xb2a1a3, 0x52475e, 0x262339 }
local cache = {}

local function block(x, y, w, h, l, r, top)
	local a = y - h
	P.quad(x - w, y, x, y + w / 2, x, a + w / 2, x - w, a, l)
	P.quad(x, y + w / 2, x + w, y, x + w, a, x, a + w / 2, r)
	P.gem(x, a, w, w / 2, top)
	P.line(x - w, y, x, y + w / 2, ink)
	P.line(x, y + w / 2, x + w, y, ink)
	P.line(x - w, y, x - w, a, ink)
	P.line(x + w, y, x + w, a, ink)
	return a
end

-- Draw a strip flush with the sunlit (-1) or shaded (+1) face.
local function strip(x, y, s, u, v, w, h, c)
	local a, b = x + s * u, y + v - u / 2
	local f, g = a + s * w, b - w / 2
	P.quad(a, b, f, g, f, g + h, a, b + h, c)
end

local function masonry(x, y, w, h, pal)
	local a = block(x, y, w, h, pal[1], pal[2], pal[3])
	for _, s in ipairs({ -1, 1 }) do
		local b = a + w / 2
		local joint = s < 0 and pal[4] or pal[5]
		for row = 1, math.floor((h - 1) / 8) do
			local dy = row * 8
			strip(x, b, s, 1, dy, w - 2, 1, joint)
			for u = 6 + row % 2 * 8, w - 2, 16 do
				strip(x, b, s, u, dy - 7, 1, 7, joint)
			end
		end
		strip(x, b, s, 1, 0, w - 2, 3, joint)
		strip(x, b, s, 1, h - 4, w - 2, 4, joint)
	end
	P.line(x, a + w / 2, x, y + w / 2, pal[3])
	return a
end

local function cap(x, y, w, pal)
	local a = block(x, y, w + 1, 4, bronze, ink, gold)
	a = block(x, a, w + 3, 5, pal[3], pal[4], pal[3])
	P.gem(x, a, w - 2, w / 2 - 1, ink)
	P.gem(x, a + 1, w - 5, (w - 5) / 2, pal[4])
	local count = w > 30 and 4 or 2
	local r = (w - 3) / count
	for _, side in ipairs({ -1, 1 }) do
		block(x, a + side * (w - 3) / 2, r * 0.64, 8, pal[1], pal[2], pal[3])
		for i = 1, count - 1 do
			local u = r * i
			for _, s in ipairs({ -1, 1 }) do
				block(x + s * u, a + side * (w - 3 - u) / 2, r * 0.64, 8, pal[1], pal[2], pal[3])
			end
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		block(x + s * (w - 3), a, r * 0.64, 8, pal[1], pal[2], pal[3])
	end
end

local function spire(x, y, w, h, red)
	block(x, y, w, 4, bronze, ink, gold)
	local tip = y - h
	for _, s in ipairs({ -1, 1 }) do
		local lit = s < 0
		P.tri(
			x,
			y - 3 + w / 2,
			x + s * w,
			y - 3,
			x,
			tip,
			lit and (red and 0xd3543b or 0x298f97) or (red and 0x812d45 or 0x253763)
		)
		P.tri(
			x + s * w,
			y - 3,
			x + s * w * 0.67,
			y - 3 + w * 0.165,
			x,
			tip,
			lit and (red and 0xff8650 or 0x69dbcd) or ink
		)
		P.line(x + s * w, y - 3, x, tip, ink)
		P.line(x, y - 3 + w / 2, x + s * w, y - 3, bronze)
	end
	P.line(x, y - 3 + w / 2, x, tip, cream)
	P.gem(x, tip, 5, 8, ink)
	P.gem(x, tip, 3, 6, gold)
end

local function slit(x, y, h)
	P.rect(x - 3, y, 6, h, ink)
	P.rect(x - 1, y + 2, 2, h - 5, cream)
	P.rect(x - 3, y + h, 6, 2, bronze)
end

local function seal(x, y)
	P.gem(x, y, 14, 16, ink)
	P.gem(x, y, 12, 14, gold)
	P.gem(x, y, 10, 12, 0x124351)
	P.rect(x - 2, y - 8, 4, 16, 0x64ffda)
	P.rect(x - 7, y - 2, 14, 4, 0x64ffda)
end

local function build(size)
	local x, y = 64, 100
	if size ~= "full" then
		-- Open up the courtyard for the actor and the movement path.
		for _, s in ipairs({ -1, 1 }) do
			local u = x + s * 37
			block(u, y, 12, 16, stone[1], stone[2], stone[3])
			cap(u, y - 16, 12, stone)
		end
		seal(x + (size == "left" and -43 or 43), y - 13)
		return
	end
	P.gem(x + 4, y + 2, 54, 26, ink, 140)
	block(x, y, 52, 5, stone[4], stone[5], stone[3])
	P.gem(x, y - 5, 47, 23, bronze)
	P.gem(x, y - 5, 44, 22, 0x49455f)
	local a = masonry(x, y - 18, 20, 39, stone)
	for _, s in ipairs({ -1, 1 }) do
		slit(x + s * 9, a + 9, 15)
	end
	spire(x, a, 24, 31, false)
	for _, s in ipairs({ -1, 1 }) do
		local u = x + s * 32
		local b = masonry(u, y - 6, 16, 36, stone)
		slit(u - 7, b + 9, 14)
		slit(u + 7, b + 9, 14)
		cap(u, b, 16, stone)
	end
	-- Gatehouse, recessed arch and iron portcullis on the southwest wall.
	local roof = masonry(x, y + 1, 30, 29, stone)
	block(x, roof, 32, 4, bronze, ink, gold)
	P.gem(x, roof - 4, 27, 13, stone[4])
	P.edge(x, roof - 4, 23, 11, stone[3])
	P.gem(x, roof - 4, 16, 8, ink)
	P.gem(x, roof - 6, 12, 6, bronze)
	P.gem(x, roof - 7, 9, 5, gold)
	P.gem(x, roof - 9, 5, 7, 0x62f9de)
	local base = y + 16
	for i = -10, 10 do
		local h = 14 + math.sqrt(100 - i * i)
		strip(x, base, -1, 15 + i, -h, 1, h, cream)
		if math.abs(i) <= 7 then
			local depth = 13 + math.sqrt(49 - i * i)
			strip(x, base, -1, 15 + i, -depth, 1, depth, ink)
			if i % 4 == 0 then
				strip(x, base, -1, 15 + i, -depth, 1, depth - 5, bronze)
			end
		end
	end
	strip(x, base, -1, 9, -11, 13, 2, gold)
	for i = 0, 2 do
		local u, v = x - 15 - i * 3, y + 8 + i * 2
		P.quad(u - 10, v - 5, u + 10, v + 5, u + 7, v + 8, u - 13, v - 2, stone[3])
		P.line(u - 13, v - 2, u + 7, v + 8, stone[2])
	end
	seal(x + 14, y - 10)
end

function Fort.foundation(p)
	local x, y = p.x, p.y
	block(x, y + p.foundation, 59, p.foundation, stone[4], stone[5], stone[1])
	for _, s in ipairs({ -1, 1 }) do
		strip(x, y + 29, s, 1, 1, 57, 3, s < 0 and gold or bronze)
	end
	P.gem(x, y, 56, 28, ink)
	P.gem(x, y, 52, 26, 0x5d6483)
	P.edge(x, y, 47, 23, stone[3])
end

function Fort.prepare()
	if cache.full then
		return
	end
	local gfx = G.graphics
	for _, size in ipairs({ "full", "left", "right" }) do
		local canvas = gfx.new_canvas(128, 128, { filter = "nearest" })
		gfx.set_canvas(canvas)
		gfx.clear(0, 0, 0, 0)
		build(size)
		cache[size] = canvas
	end
	gfx.set_canvas()
end

function Fort.draw(p, compact, coverRight)
	G.graphics.set_color("white")
	local low = coverRight and cache.left or cache.right
	G.graphics.draw_canvas(compact and low or cache.full, p.x - 64, p.y - 100)
end

-- Solid wall segments and corner towers use the same masonry at a larger scale.
function Fort.wall(kind, x, y, low)
	local red = kind == "battery" or kind == "rampart"
	local tall = kind == "battery" or kind == "turret"
	local pal = red and iron or stone
	block(x, y, 59, 7, pal[4], pal[5], pal[1])
	if low then
		cap(x, y - 7, 53, pal)
		return
	end
	local a = masonry(x, y - 7, 54, tall and 66 or 35, pal)
	for _, s in ipairs({ -1, 1 }) do
		for i = 1, 3 do
			slit(x + s * i * 13, a + 35 - i * 6.5, 16)
		end
	end
	if tall then
		for _, s in ipairs({ -1, 1 }) do
			strip(x, a + 27, s, 0, 32, 54, 5, ink)
			strip(x, a + 27, s, 0, 32, 54, 3, s < 0 and gold or bronze)
		end
		spire(x, a, 58, 60, red)
	else
		cap(x, a, 54, pal)
	end
end
return Fort
