-- Hand-pixelled field pieces. A row is 26 pixels, pivoted at the boots.
local Sprites = {}
local gfx = G.graphics
local COLORS = {
	k = 0x19152e,
	v = 0x39324a,
	s = 0x66526a,
	m = 0x9784a1,
	b = 0x8e442f,
	c = 0xd4783a,
	g = 0xffbf57,
	y = 0xffeb95,
	w = 0xfff7dd,
	d = 0x21415b,
	t = 0x217385,
	a = 0x24c7be,
	i = 0x91ffed,
	p = 0x56317f,
	l = 0x9255d0,
	h = 0xd6a1ff,
	r = 0x8f2341,
	o = 0xe24345,
	f = 0xff8863,
	n = 0xf8b47e,
}

local ART = {
	lance = [[
......kkkkkk..............
....kkiaaaaakk............
..kkiaattttaiak...........
.kattkkkddkktak...........
ktkk...kkkkkgk............
......kgggyygykk..........
.....kbgwwwwwmmyk.........
....kbgwwwwwmssggk........
....kggwwwwmmskgck.....ki.
....kckggyyyygggkk....kia.
....kgckbbbbgggkk....kiak.
.....kgkkkiikkikk...kiwtk.
.....kbkkkaakkakk..kiwak..
..kkkkktkkvvvvkk..kiwak...
.kiaiaaaaiiaakk..kgygk....
kaatttttaaagggkkkbgck.....
ktdkkkbbyggcvgkgkgkk......
kk..kcgwygygigkcgkk.......
....kbgmgvcgaggbkk........
...katkkbcbgbckk..........
..katdkgyyygygk...........
..ktddkkbvvkbck...........
.kdddkksmmkkvmk...........
.kkk.kbggckkbgck..........
.....kgwggkkygggk.........
.....kkkkkkkkkkkk.........
]],
	mage = [[
.......kkkk...............
.....kkhhplk..............
....khllppplk.............
...klpkklpllhk............
..kpk..klplllhk...........
..kgk.kpplpllllk.....kk...
...kkkpbgggggggk....kikk..
...klplkkcgggyggk..kiaak..
.kkhlllllllllhhhkk.katdk..
klhhhhhhhhhhhhhhhhkkgagk..
.kkkkwwmwwwmmmmkkk.kgygk..
....kwmwkkwkkwsk..kgbgck..
....kmwwkiknkimk...kgyk...
....kmmwnnnnnwsk...kck....
...kwwsmggyygkmwk..kgk....
...kmskglphilgkskk.kgk....
...kpkhlplgagplkkgkgck....
..kllhlplpgyglplkbgkgk....
..khllggkpglglpkk..kgk....
..kplpbbplggpllhk..kck....
.kpllpklplglglpllk.kck....
.klpplplplglglpppk.kgk....
kglpppppplglglpppgkkgk....
.kgggggggggggggggk.kbk....
..kkkbcckkkkgbbkk..kkk....
.....kkkk..kkkk...........
]],
	guard = [[
......kkk..kkk............
.....kgygkkgygk...........
.....kgkgccgkgk...........
......kkkggkkk............
.........kck..............
.......kkkkkkk............
.....kkggyygcbkk..........
....kcggooffoocbk.........
...kbggoofffoorcbk........
...kgygooooorrrogbk.......
...kbbbbbbbbbbbbbbk.......
...kygggggggggggcck.......
..kckkkkkkkkkkkkcbk.......
..kgkkrrowwfrrkkbbk.......
.kkgkkkrofforkkvckkkk.....
kgckksskkkkkksskkgygck....
kgygckbbbbbbbbkkgyyggck...
kcgcckygggggggkcgoggcbk...
kbbgckbkgofogkkcgfgcbk....
.kvgckvkgbrbgkvkkgbkk.....
.kgykkkbbggbbkkkgcgck.....
kgcgckkvkkkkvkkggbcck.....
kbkbkkcgckkcgckkbkkbk.....
kk.kkygggkkbgggkkkkkk.....
...kgbccckkgcccbk.........
...kkkkkkkkkkkkkk.........
]],
	gun = [[
............kk............
...........kfgk...........
...........kook...........
....kk.....krk......kk....
...kygk..kkkkkk....kgk....
...kgfgkkgfoggbkkkgygk....
...kgocggfoogggyggcogk....
...kbbggoorrbbbbgggbbk....
....kkgggggygggggcbkk.....
.....kbbkkkkkkkkkbck......
.....kgkkfffoorkkvck......
.....kgkofwwforksvck......
.....kbkkffoorksskbk......
......kgkkkkkkkvgcbk......
....kkkgggggggggcbkk......
..kkggggggcbrrbkkgggkk....
.kcyykkkbbgcgogkbggyggk...
kgogkroogkgckbkkgbbgogk...
kgfgkroffkgckgckggoggck...
kgrgkroogkgckokkkggcbk....
.kccckkkbbckkfk.kbbkk.....
..kkkggggkk.kkk..kk.......
.....kkkk.................
..........kfk.............
...........o..............
..........................
]],
}

local monsters = require("monster_art")
for kind, rows in pairs(monsters) do
	ART[kind] = rows
end

-- Rebuilt machines have cool metal plating and luminous crystal cores.
ART.duelist = ART.lance:gsub(".", { d = "r", t = "o", a = "f", i = "y", g = "m", y = "w" })
ART.scholar = ART.mage:gsub(".", { p = "r", l = "o", h = "f", a = "y", i = "w" })
ART.ward = ART.guard:gsub(".", { b = "d", c = "t", g = "m", y = "w", r = "t", o = "a", f = "i" })
ART.turret = ART.gun:gsub(".", { b = "v", c = "p", g = "l", y = "h", r = "d", o = "a", f = "i" })
ART.rider = ART.lance:gsub(".", { d = "p", t = "l", a = "h", i = "w", g = "a", y = "i" })
ART.sun = ART.mage:gsub(".", { p = "b", l = "c", h = "y", g = "w", a = "g", i = "y" })

for kind, rows in pairs(require("class_art")) do
	ART[kind] = rows
end
-- Poses share a boot pivot. Each pose is painted only once, including the
-- mask used by hit flashes. Frame 1 is also used for static UI portraits.
local cache = {}
local function pixel(x, y, key)
	local c = COLORS[key]
	gfx.set_color(math.floor(c / 65536), math.floor(c / 256) % 256, c % 256, 255)
	gfx.draw_rect(x + 3, y + 4, x + 4, y + 5)
end

local function round(n)
	return math.floor(n + 0.5)
end

local function paint(kind, frame)
	local knight = kind == "monk"
		or kind == "dragoon"
		or kind == "slinger"
		or kind == "lance"
		or kind == "rider"
		or kind == "duelist"
	local mage = kind == "chrono"
		or kind == "chemist"
		or kind == "mage"
		or kind == "sun"
		or kind == "scholar"
	local guard = kind == "guard" or kind == "ward"
	local flying = kind == "gun" or kind == "turret"
	local walk = frame > 6
	local phase = walk and (frame - 7) * math.pi / 4 or (frame - 1) * math.pi / 3
	local swing = math.sin(phase)
	local wind = round(0.92 * math.cos(phase))
	local rise = walk and round(math.abs(swing)) or round(swing)
	local lean = walk and 1 or 0
	local stride = walk and math.cos(phase) or 0
	-- Offset boots on alternate half cycles, keeping the hips in place.
	-- Use a narrower passing pose so the near foot clears the far foot.
	local y = 0
	for row in ART[kind]:gmatch("[^\n]+") do
		for i = 1, #row do
			local key = row:sub(i, i)
			if key ~= "." then
				local x = i - 1
				local foot = (knight and y >= 22 and x >= 5)
					or (mage and y >= 24 and x < 19)
					or (guard and y >= 23 and x < 17)
				if monsters[kind] then
					local side = x < 12 and -1 or 1
					local dx, dy = 0, 0
					if kind == "eye" then
						if x < 5 or x > 20 then
							dy = round(swing * 2)
						elseif y >= 20 then
							dx = wind
						elseif y <= 4 then
							dy = -wind
						elseif y >= 10 and y <= 15 and x >= 8 and x <= 17 and frame == 5 then
							key = y == 12 and "i" or "p"
						end
					elseif y >= 21 then
						dx = round(stride * side * 2)
						dy = -round(math.max(0, swing * side) * (walk and 2 or 0))
					else
						dy = -rise
						if y == 20 and rise > 0 then
							pixel(x, y, key)
						end
						if kind == "fiend" and y < 12 and (x < 4 or x > 21) then
							dx = side * wind
						elseif kind == "maw" and y < 8 then
							dx = wind
						elseif kind == "maw" and y >= 18 and x >= 14 then
							dy = dy + math.max(0, wind)
						end
					end
					pixel(x + dx, y + dy, key)
				elseif foot and walk then
					local side = x < (guard and 9 or 11) and -1 or 1
					local dx = round(stride * side * (mage and 3 or 2))
					local lift = round(math.max(0, swing * side) * 2)
					if not mage and y == 22 then
						dx = round(dx / 2)
					end
					pixel(x + dx, y - lift, key)
				else
					local dx, dy = 0, 0
					if flying then
						-- Tilt into flight, recoil the cannon and flare the jet.
						dx = walk and round((15 - y) / 6) or 0
						if y >= 22 then
							dy = math.min(0, wind)
						elseif y >= 15 and x <= 10 then
							dx = dx + wind
						elseif y == 11 and x >= 9 and x <= 12 and frame == 5 then
							key = "k"
						end
					else
						local waist = mage and 19 or 18
						if y <= waist then
							dy = -rise
							dx = lean
						end
						if knight then
							if y < 5 then
								dx = dx + wind
							end
							if (y >= 14 and y <= 17 and x < 6) or (y >= 19 and x < 5) then
								dy = wind - lean
							elseif x >= 17 and y <= 17 then
								dy = dy + round(stride * 2)
							end
						elseif mage then
							if x >= 19 then
								dy = wind - lean
							elseif y <= 4 then
								dx = dx + wind
							elseif y >= 19 and y <= 23 then
								dx = round(stride * (y - 18) * 0.35)
							elseif frame == 5 and y == 12 and (x == 9 or x == 13) then
								key = "n"
							end
						else
							if y <= 3 then
								dx = dx + wind
							end
							if y >= 15 and (x <= 4 or x >= 16) then
								dy = round((x <= 4 and 1 or -1) * (walk and stride or swing))
							elseif y == 13 and x >= 7 and x <= 11 and frame == 5 then
								key = "k"
							end
						end
						-- Bridge the belt seam when the upper body rises.
						if y == waist and rise > 0 then
							pixel(x, y, key)
						end
					end
					pixel(x + dx, y + dy, key)
				end
			end
		end
		y = y + 1
	end
	if flying then
		local flame = kind == "turret" and "i" or "f"
		for j = 0, (walk and 5 or 2) + wind do
			pixel(11 - (walk and math.floor(j / 2) or 0), 22 + j, j < 2 and "w" or flame)
		end
	end
end

function Sprites.idle(t, offset)
	return 1 + math.floor((t + offset) * 4) % 6
end

function Sprites.prepare()
	if next(cache) then
		return
	end
	for kind in pairs(ART) do
		cache[kind] = {}
		for frame = 1, 14 do
			local layer = gfx.new_canvas(32, 34, { filter = "nearest" })
			gfx.set_canvas(layer)
			gfx.clear(0, 0, 0, 0)
			paint(kind, frame)
			cache[kind][frame] = layer
		end
	end
	gfx.set_canvas()
end

function Sprites.draw(kind, x, y, scale, flash, frame, left)
	local layer = cache[kind][frame or 1]
	if left then
		gfx.push()
		gfx.translate(math.floor(x), 0)
		gfx.scale(-1, 1)
		x = 0
	end
	x, y = math.floor(x) - 15 * scale, math.floor(y) - 30 * scale
	if flash and flash > 0 then
		G.effects.flash(layer, x, y, flash, scale)
		G.effects.bloom(layer, x, y, 2.8 * flash, scale, 0.32)
	else
		gfx.set_color("white")
		gfx.draw_canvas(layer, x, y, 0, 32 * scale, 34 * scale)
	end
	if left then
		gfx.pop()
	end
end
return Sprites
