local Fort = require("fort")
-- Render each solid prop once. Use a low silhouette near actors.
local P = require("paint")
local rect, tri, quad, gem, oval, line = P.rect, P.tri, P.quad, P.gem, P.oval, P.line
local ink, cream, gold = 0x29223e, 0xffedbe, 0xffbb57
local x, y = 64, 150
local cache = {}
local Landmarks = {}

local function block(b, w, h, left, right, top)
	local a = b - h
	for _, s in ipairs({ -1, 1 }) do
		quad(x, b, x + s * w, b - w / 2, x + s * w, a - w / 2, x, a, s < 0 and left or right)
		line(x, b, x + s * w, b - w / 2, ink)
		line(x + s * w, b - w / 2, x + s * w, a - w / 2, ink)
	end
	gem(x, a - w / 2, w, w / 2, top)
	return a
end

local function roof(b, w, h, left, right)
	tri(x, b, x - w, b - w / 2, x, b - h, left)
	tri(x, b, x + w, b - w / 2, x, b - h, right)
	line(x - w, b - w / 2, x, b - h, ink)
	line(x + w, b - w / 2, x, b - h, ink)
	line(x, b, x, b - h, gold)
end

local function build(kind, v)
	local b = y + 20
	if kind == "peak" then
		local tip = 40 - v * 11
		tri(2, y, 60, tip, 124, y, 0x394764)
		tri(2, y, 60, tip, 69, y + 19, 0x8098bb)
		tri(68, y + 19, 60, tip, 124, y, 0x49577e)
		tri(12, y, 60, tip, 42, y - 24, 0xbcd6ee)
		tri(30, tip + 58, 60, tip, 65, tip + 78, 0xf3feff)
		tri(65, tip + 78, 60, tip, 94, tip + 59, 0xb3d5f4)
		tri(33, tip + 53, 52, tip + 42, 47, tip + 92, 0xf6feff)
		tri(66, tip + 46, 94, tip + 59, 85, tip + 85, 0x95b5df)
		tri(73, y + 12, 94, y - 53, 122, y, 0x6684ab)
		tri(81, y - 16, 94, y - 53, 108, y - 21, 0xd8eeff)
	elseif kind == "crag" then
		local a = block(b, 60, 16 + v * 6, 0x566790, 0x37476a, 0xcfeaff)
		block(a - 12, 36, 13, 0x799abc, 0x6279a2, 0xf1faff)
	elseif kind == "ruins" or kind == "terrace" then
		local a = block(b, 60, 22, 0xe99751, 0xab6041, 0xffdb83)
		if kind == "terrace" then
			block(a - 4, 56, 25, 0xe99751, 0xab6041, 0xffdb83)
		end
	elseif kind == "pyramid" then
		local a = b
		for i = 0, 6 do
			a = block(a, 57 - i * 8, 11, 0xffcf75, 0xae5a3b, 0xffeb9a) - 4
		end
		gem(x, a, 6, 11, 0x71ffdd)
	elseif kind == "arch" then
		block(b, 54, 12, cream, 0xb8876d, 0xffdd9e)
		for _, s in ipairs({ -1, 1 }) do
			local u = x + s * 34
			rect(u - 11, 64, 22, 80, 0xb88366)
			rect(u - 10, 66, 12, 78, cream)
			rect(u - 14, 75, 27, 7, 0xd9a074)
		end
		for i = 0, 16 do
			local angle = i * math.pi / 16
			rect(
				x + 31 * math.cos(angle) - 7,
				81 - 31 * math.sin(angle),
				15,
				17,
				i % 2 == 0 and cream or 0xe2ab79
			)
		end
		block(65, 51, 13, cream, 0xcb8d71, 0x52b7c4)
	elseif kind == "palm" then
		for _, s in ipairs({ 1, -1 }) do
			local a = x + s * 18
			local t = y - 65 - s * 19
			quad(a - 6, y, a + 5, y, a + 4 + s * 10, t, a - 2 + s * 10, t, 0x783a3a)
			for j = 0, 6 do
				local f = j / 7
				rect(a + s * 10 * f - 4, y + (t - y) * f, 7, 3, 0xe79245)
			end
			a = a + s * 10
			for i = -2, 2 do
				local z = a + i * 19
				local h = t - 32 + math.abs(i) * 13
				tri(a, t, z, h, z + i * 3, h + 24, 0x155453)
				tri(a, t, z, h, z - i * 4, h + 16, 0x67bf64)
			end
			gem(a, t, 6, 7, gold)
		end
	elseif kind == "obelisk" then
		local a = block(b, 41, 18, 0xd68b4b, 0x864443, cream)
		a = block(a - 11, 20, 81, 0xffce70, 0xc47041, cream)
		roof(a, 20, 32, 0xfff0a7, 0xe09747)
		for j = 1, 4 do
			gem(x - 9, a + j * 15, 5, 7, 0x764648)
		end
	elseif kind == "column" then
		block(b, 28, 13, 0xfde0af, 0xb88472, cream)
		rect(47, 45, 34, 98, 0xb18679)
		rect(49, 45, 20, 98, cream)
		for j = 0, 3 do
			rect(52 + j * 7, 49, 2, 90, 0xe6bb90)
		end
		block(57, 32, 14, cream, 0xd8a473, 0xfff3ca)
	elseif kind == "villa" or kind == "temple" then
		local temple = kind == "temple"
		local a = block(b, 51, temple and 65 or 34 + v * 10, 0xffddae, 0xca896e, cream)
		for _, s in ipairs({ -1, 1 }) do
			for i = 1, 3 do
				local u = x + s * (i * 14 - 3)
				local t = a - i * 7 + 8
				if temple then
					rect(u - 6, t, 12, 51, 0x874a44)
					rect(u - 5, t, 6, 51, cream)
					rect(u - 6, t, 10, 4, gold)
				else
					rect(u - 4, t, 8, 14, 0x69394a)
					rect(u - 3, t + 2, 4, 7, 0xffbd66)
					rect(u - 4, t + 14, 9, 3, 0xab5940)
				end
			end
		end
		block(a + 5, 55, 8, 0x983a36, 0x762d38, 0xf07842)
		roof(
			a - 3,
			55,
			temple and 54 or 40,
			temple and 0x65bbad or 0xee683b,
			temple and 0x327983 or 0xb53430
		)
		if temple then
			gem(x, a - 57, 7, 12, gold)
		end
	elseif kind == "arcade" or kind == "belfry" then
		local bell = kind == "belfry"
		local a = block(b, 51, bell and 52 or 12, 0xdabd8c, 0x957562, cream)
		if bell then
			for _, s in ipairs({ -1, 1 }) do
				gem(x + s * 24, a + 11, 6, 18, ink)
				gem(x + s * 24, a + 11, 3, 13, gold)
			end
		end
		for _, s in ipairs({ -1, 1 }) do
			local u = x + s * 32
			rect(u - 9, a - 65, 18, 48, 0xa3785c)
			rect(u - 8, a - 65, 10, 48, cream)
			rect(u - 12, a - 60, 24, 6, gold)
			tri(u, a - 64, u, a - 35, x, a - 64, 0xc49a70)
		end
		if not bell then
			-- Iron screens distinguish the blocked arcades from open gates.
			rect(x - 23, a - 52, 46, 35, 0x363046)
			for i = -2, 2 do
				rect(x + i * 9 - 1, a - 51, 3, 34, 0xb3875b)
			end
			gem(x, a - 34, 9, 13, gold)
			gem(x, a - 34, 6, 9, 0x317269)
		else
			line(x, a - 66, x, a - 42, ink)
			oval(x, a - 25, 5, 6, ink)
			oval(x, a - 46, 13, 12, 0xf9b449)
			quad(x - 12, a - 48, x + 12, a - 48, x + 18, a - 30, x - 18, a - 30, 0xe78f33)
			rect(x - 9, a - 49, 5, 18, cream)
			rect(x - 20, a - 32, 40, 4, gold)
		end
		block(a - 46, 52, 8, 0x904b36, 0x60333e, cream)
		roof(a - 54, 52, bell and 56 or 37, 0x429486, 0x235464)
		if bell then
			gem(x, a - 109, 5, 9, gold)
		end
	elseif kind == "sarcophagus" then
		local a = block(b, 49, 12, 0x687287, 0x3d3b55, 0xa19aac)
		a = block(a - 6, 39, 28, 0x525372, 0x35324c, 0x877c93)
		for _, s in ipairs({ -1, 1 }) do
			gem(x + s * 18, a + 4, 6, 10, ink)
			gem(x + s * 18, a + 4, 3, 6, 0x76ffe4)
		end
		block(a + 3, 44, 8, 0xb29674, 0x84615d, 0xd3c2af)
		gem(x, a - 27, 32, 16, 0x524761)
		P.star(x, a - 27, 11, gold)
	elseif kind == "brazier" then
		local a = block(b, 38, 18, 0x777890, 0x43435e, 0xc0ab88)
		a = block(a - 10, 19, 50, 0x5a5d83, 0x383459, 0xb69472)
		block(a + 4, 32, 13, 0xca9361, 0x82534d, gold)
		oval(x, a - 25, 24, 11, ink)
		P.glow(x, a - 49, 52, 54, 0x39ffe0, 124)
		for i = -1, 1 do
			gem(x + 12 * i, a - 45, 11, i == 0 and 36 or 21, 0x28ded8)
		end
		gem(x, a - 42, 10, 23, 0xdffff2)
	elseif kind == "pew" then
		block(b, 46, 23, 0x9a5543, 0x5d3242, 0xe89a58)
		block(b - 8, 37, 21, 0x743449, 0x482039, 0xb77157)
	elseif kind == "rose" or kind == "spire" then
		local rose = kind == "rose"
		local a = block(b, rose and 49 or 31, rose and 100 or 87, 0x714b88, 0x453765, 0xe0b6da)
		if rose then
			oval(x, 80, 48, 48, ink)
			P.ring(x, 80, 45, 45, gold)
			P.ring(x, 80, 39, 39, 0xff87ba)
			for i = 1, 12 do
				local f = i * math.pi / 6
				gem(
					x + 28 * math.cos(f),
					80 + 28 * math.sin(f),
					6,
					10,
					i % 2 == 0 and 0x61f4ff or 0xff779f
				)
			end
			P.star(x, 80, 17, cream)
		else
			roof(a, 33, 66, 0x3b8294, 0x252754)
			gem(x, a - 65, 6, 13, gold)
			for _, s in ipairs({ -1, 1 }) do
				gem(x + s * 14, a + 27, 10, 33, ink)
				gem(x + s * 14, a + 27, 6, 25, s == 1 and 0xff77bf or 0x75fbff)
			end
		end
	else
		Fort.wall(kind, x, y)
	end
end

local function isWall(kind)
	return kind == "turret" or kind == "wall" or kind == "battery" or kind == "rampart"
end

function Landmarks.prepare(b)
	local arena = b and b.arena
	if not arena or not arena.theme or cache[arena.theme] then
		return
	end
	local gfx = G.graphics
	local set = {}
	cache[arena.theme] = set
	for _, p in ipairs(b.cells) do
		local k = p.landmark
		if k and not set[k] then
			local frames = {}
			set[k] = frames
			if isWall(k) then
				frames.low = gfx.new_canvas(128, 180, { filter = "nearest" })
				gfx.set_canvas(frames.low)
				gfx.clear(0, 0, 0, 0)
				Fort.wall(k, x, y, true)
			end
			for i = 1, (k == "peak" or k == "villa" or k == "crag") and 3 or 1 do
				local canvas = gfx.new_canvas(128, 180, { filter = "nearest" })
				gfx.set_canvas(canvas)
				gfx.clear(0, 0, 0, 0)
				gem(x, y, 62, 29, ink, 130)
				build(k, i)
				frames[i] = canvas
			end
		end
	end
	gfx.set_canvas()
end
function Landmarks.draw(p, compact)
	local frames = cache[p.theme][p.landmark]
	local scale = compact and not frames.low and 0.46 or 1
	G.graphics.set_color("white")
	G.graphics.draw_canvas(
		compact and frames.low or frames[(p.c * 7 + p.r * 2 + p.c * p.r) % #frames + 1],
		p.x - x * scale,
		p.y - y * scale,
		0,
		128 * scale,
		180 * scale
	)
end
return Landmarks
