local P = require("paint")
local Terrain = {}
local gem, tri, rect, line = P.gem, P.tri, P.rect, P.line
local ink, gold = 0x302435, 0xffca67
local colors = {
	village = 0xc9a87e,
	forest = 0x39765e,
	water = 0x2584a2,
	bridge = 0x9b5b39,
	road = 0xd2ac78,
	shop = 0xd3ac84,
	fort = 0x69728c,
	sigil = 0xa58371,
}
Terrain.help = {
	banner = "Banner  /  End turn to win",
	village = "Town   /   Shop at the G sign",
	forest = "Forest   /   2 move, -1 damage",
	water = "River   /   Find a bridge",
	road = "Road   /   1 move",
	bridge = "Bridge   /   1 move",
	shop = "Market   /   B on or beside it",
	fort = "Fort   /   +2 HP at turn end",
	sigil = "Power sigil   /   +2 attack",
	tower = "Pylon   /   Blocks movement",
	plain = "Open land   /   1 move",
}

function Terrain.surface(p, y)
	local x = p.x
	local k = p.kind
	local seed = (p.c * 97 + p.r * 53) % 13
	local color = colors[k] or p.color
	if p.theme == "crypt" and k == "road" then
		color = 0x716379
	elseif p.theme == "abbey" and k == "road" then
		color = 0xdfc99f
	elseif p.theme == "castle" and k == "road" then
		color = 0xa73d52
	elseif p.theme == "glass" and k == "road" then
		color = 0x992854
	end
	if p.theme == "city" and k == "road" then
		color = 0xf7daa4
	end
	if p.theme == "iron" and k == "road" then
		color = 0xaa6343
	end
	gem(x, y, 62, 31, color)
	P.edge(x, y, 59, 29, 0x372948, 50)
	if p.theme == "crypt" and (k == "plain" or k == "road") then
		P.edge(x, y, 53, 26, 0x25253d, 165)
		if k == "road" then
			P.edge(x, y, 43, 21, 0xc49e78)
			gem(x, y, 9, 4, 0x88ffeb)
		end
	elseif (p.theme == "abbey" or p.theme == "castle") and k == "road" then
		local trim = p.theme == "abbey" and 0x428679 or gold
		P.edge(x, y, 51, 25, trim)
		gem(x, y, 15, 7, trim)
		gem(x, y, 7, 3, 0xffedbe)
	elseif p.theme == "glass" and (k == "road" or k == "plain") then
		P.edge(x, y, 53, 26, k == "road" and gold or 0xb996c3)
		if (p.c + p.r) % 2 == 0 then
			gem(x, y, 13, 7, k == "road" and gold or 0xbb96ce)
		end
	elseif p.theme == "iron" and (k == "plain" or k == "road") then
		P.edge(x, y, 49, 24, 0x34283a, 100)
		for _, s in ipairs({ -1, 1 }) do
			gem(x + s * 42, y, 4, 2, 0xebb175)
		end
	elseif p.theme == "sand" and k == "plain" then
		for i = -1, 1 do
			local a = x + seed * 2 - 12
			line(a - 24, y + i * 6 + 5, a + 6, y + i * 6 - 5, 0xffe298)
			line(a + 6, y + i * 6 - 5, a + 19, y + i * 6 - 4, 0xc88456)
		end
	elseif p.theme == "snow" and k == "plain" then
		gem(x + seed - 8, y + 3, 15, 5, 0xf3fdff, 140)
	elseif p.theme == "city" and (k == "plain" or k == "road") then
		P.edge(x, y, 45, 22, 0xb57e62, 110)
	elseif k == "water" then
		gem(x, y, 63, 31, 0x19618a)
		gem(x, y, 57, 28, seed < 6 and 0x287da0 or 0x237598)
		for j = -1, 1 do
			local a = x + ((seed * 7 + j * 15) % 47) - 24
			rect(a - 8, y + j * 9, 18, 2, 0x86f4ed, 180)
			rect(a + 10, y + j * 9 - 2, 5, 2, 0x86f4ed, 125)
		end
	elseif k == "bridge" then
		local s = p.vertical and -1 or 1
		for i = 0, 6 do
			local a = i * 9
			line(x + a * s, y - 31 + a / 2, x + (a - 62) * s, y + a / 2, ink)
			line(x + a * s, y - 29 + a / 2, x + (a - 62) * s, y + 2 + a / 2, 0xffbc64)
		end
		for _, v in ipairs({ -1, 1 }) do
			rect(x + v * 48 - 4, y - 10, 8, 14, ink)
			rect(x + v * 48 - 3, y - 10, 6, 5, gold)
		end
	elseif k == "road" then
		for i = -1, 1 do
			local a = x + i * 19
			gem(a, y + (i * seed) % 13 - 6, 10, 5, 0xb58358)
			gem(a, y + (i * seed) % 13 - 7, 9, 4, 0xe6c895)
		end
	elseif k == "plain" or k == "forest" then
		for i = 1, 3 do
			local a = x + (i * 19 + seed * 11) % 57 - 28
			local b = y + (i * 11 + seed * 7) % 25 - 12
			tri(a - 4, b - 5, a, b, a + 5, b - 8, 0x27473b, 112)
			if seed == 3 then
				gem(a, b - 7, 3, 3, 0xffe797)
			end
		end
	end
end

-- Baked once with the terrain. In this transform a square is exactly one
-- projected tile. Its vertical axis runs from northwest to southeast.
local gfx = G.graphics
local directions = { { -1, 0 }, { 0, -1 }, { 1, 0 }, { 0, 1 } }
local shade = 0x211737
local half = 64 / math.sqrt(2)
local function wash(depth, color, alpha)
	P.color(color, alpha)
	gfx.draw_gradient_rect(
		-half,
		-half,
		half,
		-half + depth,
		math.floor(color / 65536),
		math.floor(color / 256) % 256,
		color % 256,
		0
	)
end

function Terrain.light(b, p)
	local x, y = p.x, p.y + (p.foundation or 0)
	local c, r = p.c, p.r
	local sun = p.theme == "snow" and 0xd0faff or p.theme == "glass" and 0xff8db2 or 0xffde8d
	local light = math.sin(c * 0.59 + r * 0.37) + 0.55 * math.cos(r * 0.73 - c * 0.19)
	local strength = math.max(0, math.min(1, 0.43 + 0.24 * light + 0.095 * p.z))
	gem(x, y, 63, 31.5, shade, 96 * (1 - strength))
	gfx.push()
	gfx.translate(x, y)
	gfx.scale(1, 0.5)
	gfx.rotate(-math.pi / 4)
	wash(half * 2, sun, 24 + 58 * strength)
	for i, d in ipairs(directions) do
		local q = b:cell(c + d[1], r + d[2])
		local drop = q and q.z - p.z or -1
		if drop > 0 then
			wash(44, shade, 140)
		elseif drop < 0 then
			wash(9, i <= 2 and 0xfff0b9 or 0x0f0e26, 145)
		elseif q.tower or q.kind == "forest" or q.kind == "village" or q.kind == "fort" then
			wash(26, shade, 67)
		end
		gfx.rotate(math.pi / 2)
	end
	gfx.pop()
end

local heights = { forest = 68, village = 64, shop = 75, fort = 84, tower = 92 }
function Terrain.shadow(b, p)
	local height = heights[p.kind]
	local x, y = p.x, p.y
	if height then
		local q = b:cell(p.c + 1, p.r)
		-- Shorten shadows at the map edge and where a ridge meets the prop.
		local reach = q and math.max(0, math.min(74, height * 0.74 + 18 * (p.z - q.z))) or 0
		if reach > 0 then
			local dy = reach * 0.42
			P.glow(x + reach * 0.72, y + dy * 0.72, 60, 28, 0x160e33, 135)
			P.quad(
				x - 33,
				y + 8,
				x + 25,
				y - 14,
				x + reach + 25,
				y + dy - 10,
				x + reach - 18,
				y + dy + 9,
				shade,
				72
			)
			P.oval(x + reach, y + dy, 24, 11, shade, 53)
		end
		P.glow(x, y + 1, 61, 29, 0x100e29, 195)
	end
	if p.rune or p.tower and not p.landmark then
		P.glow(x, y, 99, 52, 0x50fdff, 96)
	elseif p.kind == "shop" or p.kind == "village" then
		P.glow(x - 13, y + 11, 69, 34, 0xff9c32, 107)
	elseif p.landmark == "spire" then
		P.glow(x, y, 98, 45, 0x9b72ff, 112)
	end
end

local Scenery = require("scenery")
local Fort = require("fort")
function Terrain.prepare()
	Scenery.prepare()
	Fort.prepare()
end
Terrain.landmark = Scenery.draw
return Terrain
