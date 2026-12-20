-- Terrain is authored in column,row coordinates. A crossing cuts through the
-- whole river, leaving the rest of the water impassable.
local function valley(c, r)
	local river = 10 + math.floor(1.7 * math.sin(r * 0.43))
	return math.min(2, math.floor(math.abs(c - river) / 4)), c == river or c == river + 1
end

local function rails(c, r)
	local shore = math.max(0, math.abs(c - 11.5) - 2.5)
	return math.min(3, math.floor(shore / 3) + (r <= 3 and 1 or 0)), c >= 10 and c <= 13
end

local function citadel(c, r)
	local d = math.max(math.abs(c - 13), math.abs(r - 12))
	return math.max(0, 3 - math.floor(d / 2)), d == 7 or d == 8
end

local function courtyard(c, r)
	return math.max(0, math.floor((math.max(math.abs(c - 10), math.abs(r - 11)) - 3) / 3)), false
end

local function hill(c, r)
	local d = math.max(math.abs(c - 13), math.abs(r - 10))
	return math.max(0, 2 - math.floor(d / 3)), false
end

return {
	{
		name = "First Bell",
		academy = true,
		tutorial = true,
		objective = "Tag your friends",
		track = "meridian.ogg",
		title = "Glass Meridian",
		size = 20,
		landscape = courtyard,
		story = "Learn to move and tag a sparring partner.",
		colors = { 0xb3a292, 0x859f75, 0x72956a },
		heroes = { { 8, 11 }, { 8, 9 }, { 8, 13 }, { 9, 15 } },
		guards = { { 11, 11 }, { 11, 9 }, { 11, 13 }, { 11, 15 } },
		roads = { 6, 16 },
		lanes = { 6, 14 },
		woods = {
			{ 4, 6, 2 },
			{ 3, 12, 2 },
			{ 16, 8, 2 },
			{ 16, 14, 2 },
			{ 9, 4, 2 },
			{ 12, 18, 2 },
		},
		shops = {},
		forts = {},
		runes = { { 10, 11 }, { 10, 13 } },
		towers = { { 7, 7 }, { 13, 7 }, { 13, 15 }, { 7, 15 } },
	},
	{
		name = "Banner Hill",
		academy = true,
		banner = { 13, 10 },
		objective = "Take the banner",
		track = "viaduct.ogg",
		title = "Midnight Viaduct",
		size = 20,
		landscape = hill,
		story = "Finish a turn on the banner or tag every rival.",
		colors = { 0x7b976b, 0xa8ae73, 0xc5a777 },
		heroes = { { 7, 12 }, { 6, 13 }, { 7, 8 }, { 6, 7 } },
		guards = { { 12, 11 }, { 13, 8 }, { 15, 12 }, { 11, 7 }, { 15, 9 } },
		roads = { 7, 10, 13 },
		lanes = { 6, 13 },
		woods = {
			{ 4, 4, 3 },
			{ 9, 9, 2 },
			{ 9, 15, 2 },
			{ 15, 6, 2 },
			{ 16, 15, 3 },
			{ 4, 16, 2 },
		},
		shops = {},
		forts = { { 8, 10 }, { 12, 13 } },
		runes = { { 10, 11 }, { 11, 8 } },
		towers = { { 11, 12 }, { 14, 7 }, { 16, 11 }, { 9, 6 } },
	},
	{
		name = "Prism Foundry",
		track = "meridian.ogg",
		title = "Glass Meridian",
		story = "Cross the river and retake the foundry.",
		size = 20,
		landscape = valley,
		colors = { 0x769a72, 0x8fac76, 0xbabd80 },
		heroes = { { 4, 12 }, { 3, 13 }, { 4, 8 }, { 3, 7 } },
		guards = { { 12, 11 }, { 15, 6 }, { 17, 13 }, { 13, 16 }, { 17, 4 } },
		roads = { 5, 11, 16 },
		lanes = { 4, 15 },
		woods = {
			{ 3, 4, 3 },
			{ 7, 8, 2 },
			{ 5, 16, 3 },
			{ 13, 3, 2 },
			{ 17, 9, 3 },
			{ 14, 17, 3 },
			{
				19,
				15,
				2,
			},
		},
		shops = { { 5, 12 }, { 5, 8 }, { 16, 12 } },
		forts = { { 7, 11 }, { 13, 6 }, { 15, 15 } },
		runes = { { 8, 5 }, { 12, 11 }, { 11, 16 }, { 17, 11 } },
		towers = { { 2, 9 }, { 6, 14 }, { 14, 8 }, { 16, 3 }, { 19, 11 }, { 9, 18 } },
	},
	{
		name = "Moonrail Viaduct",
		tint = 0x13256b,
		track = "viaduct.ogg",
		title = "Midnight Viaduct",
		story = "Seize the three bridges across the midnight canal.",
		size = 22,
		landscape = rails,
		colors = { 0x587587, 0x668e96, 0x8ca5aa, 0xacc4d2 },
		heroes = { { 5, 14 }, { 4, 15 }, { 5, 7 }, { 4, 8 } },
		guards = { { 15, 12 }, { 18, 5 }, { 19, 17 }, { 16, 7 }, { 17, 15 } },
		roads = { 5, 12, 18 },
		lanes = { 5, 17 },
		woods = {
			{ 2, 6, 3 },
			{ 7, 3, 2 },
			{ 7, 9, 3 },
			{ 2, 18, 3 },
			{ 8, 20, 3 },
			{ 16, 3, 2 },
			{
				19,
				9,
				3,
			},
			{
				16,
				16,
				2,
			},
			{
				21,
				19,
				3,
			},
		},
		shops = { { 6, 14 }, { 6, 7 }, { 18, 13 } },
		forts = { { 9, 5 }, { 14, 12 }, { 9, 18 } },
		runes = { { 8, 12 }, { 16, 5 }, { 15, 18 }, { 20, 12 } },
		towers = {
			{ 4, 3 },
			{ 8, 6 },
			{ 9, 11 },
			{ 9, 13 },
			{ 14, 6 },
			{ 14, 17 },
			{ 16, 19 },
			{
				20,
				14,
			},
		},
	},
	{
		name = "Sun Engine",
		tint = 0x9b281c,
		track = "engine.ogg",
		title = "The Sun Engine",
		story = "Storm the moat and climb the reactor steps.",
		size = 24,
		landscape = citadel,
		colors = { 0x7e8363, 0xab7164, 0xca905d, 0xf0bb76 },
		heroes = { { 8, 21 }, { 9, 22 }, { 18, 21 }, { 17, 22 } },
		guards = { { 10, 14 }, { 16, 13 }, { 14, 8 }, { 8, 9 }, { 18, 10 }, { 13, 12 } },
		roads = { 12 },
		lanes = { 9, 17 },
		woods = {
			{ 3, 3, 4 },
			{ 10, 2, 3 },
			{ 17, 3, 2 },
			{ 22, 5, 3 },
			{ 3, 15, 3 },
			{ 9, 15, 2 },
			{ 16, 8, 2 },
			{ 16, 16, 2 },
			{ 4, 22, 3 },
			{ 13, 22, 3 },
			{ 22, 18, 3 },
		},
		shops = { { 9, 21 }, { 17, 21 }, { 14, 14 } },
		forts = { { 9, 17 }, { 17, 17 }, { 13, 7 }, { 13, 13 } },
		runes = { { 9, 12 }, { 13, 15 }, { 17, 12 }, { 12, 9 } },
		towers = {
			{ 7, 7 },
			{ 7, 17 },
			{ 19, 7 },
			{ 19, 17 },
			{ 11, 11 },
			{ 15, 11 },
			{ 12, 14 },
			{
				14,
				10,
			},
		},
	},
}
