-- Standalone missions. The third landscape result is a solid landmark.
local abs, max, min, floor = math.abs, math.max, math.min, math.floor
local function dunes(c, r)
	local d = (c - 15) ^ 2 + (r - 11) ^ 2
	local z = min(3, floor((abs(c - 15) + abs(r - 11)) / 5))
	if d <= 8 then
		return 0, true
	end
	local ruin = min((c - 5) ^ 2 + (r - 4) ^ 2, (c - 19) ^ 2 + (r - 20) ^ 2)
	if ruin <= 4 then
		return z, false, ruin == 0 and "pyramid" or ruin == 1 and "terrace" or "ruins"
	end
	if (c == 8 or c == 20) and r % 5 == 2 then
		return z, false, "obelisk"
	end
	return z, false
end
local function pass(c, r)
	local center = 13 + floor(3 * math.sin(r * 0.37))
	local d = abs(c - center)
	local ridge = d >= 5 and r % 7 ~= 0
	local z = min(4, floor((27 - r) / 9) + floor(d / 3))
	if ridge then
		return z, false, (c * 17 + r * 31 + c * r) % 7 < 3 and "peak" or "crag"
	end
	return z, false
end
local function capital(c, r)
	local d = max(abs(c - 22), abs(r - 15))
	local z = max(0, 3 - floor(d / 2))
	if c == 12 or c == 13 then
		return 0, true
	end
	if d <= 5 then
		if d == 4 and c ~= 22 and r ~= 15 and (c + r) % 2 == 1 then
			return z, false, "column"
		end
	elseif c == 8 and r >= 4 and r <= 26 and r % 5 ~= 0 then
		return z, false, "arch"
	elseif c % 5 >= 2 and c % 5 <= 4 and r % 5 >= 2 and r % 5 <= 4 then
		if (c % 5 == 3 and r % 5 == 3) or (r > 22 and c > 21) then
			return z, false, "temple"
		end
		if (c * 13 + r * 7) % 9 == 0 then
			return z, false, "column"
		end
		return z, false, "villa"
	end
	return z, false
end
local function castle(c, r)
	local d = max(abs(c - 12), abs(r - 11))
	if d == 8 then
		return 0, true
	end
	local z = max(0, 3 - floor(d / 2))
	if (d == 7 or d == 3) and c ~= 12 and r ~= 11 then
		return z, false, abs(c - 12) == abs(r - 11) and "turret" or "wall"
	end
	return z, false
end
local function bastion(c, r)
	local z = max(0, min(3, floor((c - 5) / 5)))
	if (c == 10 and abs(r - 7) > 1 and abs(r - 20) > 1) or (c == 17 and abs(r - 13) > 1) then
		return z, false, r % 4 == 1 and "battery" or "rampart"
	end
	if (c == 7 or c == 14 or c == 24) and (r == 4 or r == 22) then
		return z, false, "battery"
	end
	if c >= 20 and c <= 23 and (r == 10 or r == 16) then
		return z, false, "rampart"
	end
	return z, false
end
local function nave(c, r)
	local z = max(0, 3 - floor(r / 3))
	local d = abs(c - 13)
	if (d == 3 or d == 9) and r % 4 == 0 then
		return z, false, "spire"
	end
	if d >= 5 and d <= 7 and r % 3 == 0 and r >= 9 then
		return z, false, "pew"
	end
	if r == 2 and d % 3 == 0 then
		return z, false, "rose"
	end
	return z, false
end

-- The cloister has four entrances. The side galleries bypass the garden pool.
local function abbey(c, r)
	local x, y = abs(c - 13), abs(r - 13)
	local d = max(x, y)
	local z = max(0, 3 - floor(r / 3))
	if d == 7 and min(x, y) > 1 then
		return z, false, x == y and "belfry" or "arcade"
	end
	if x == 3 and r == 4 then
		return z, false, "belfry"
	end
	return z, x <= 2 and y <= 2
end

-- Three crossings force a choice between the near bank and a deep flank.
local function crypt(c, r)
	if c == 8 or c == 9 or c == 15 or c == 16 then
		return 0, true
	end
	local d = abs(c - 12)
	local north = d + abs(r - 5)
	local south = abs(c - 20) + abs(r - 19)
	local z = max(0, 2 - floor(min(north, south) / 2))
	if north == 2 and r == 5 or south == 2 and r == 19 or d == 6 and r == 12 then
		return z, false, "brazier"
	end
	if (d == 7 or d == 9 or d == 1) and (r == 3 or r == 9 or r == 15 or r == 21) then
		return z, false, "sarcophagus"
	end
	return z, false
end

local maps = {
	{
		name = "Amber Oasis",
		theme = "sand",
		region = "Oasis",
		tip = "Skirt the pool and take the flag from the south.",
		size = 24,
		landscape = dunes,
		colors = { 0xf4d588, 0xe6b567, 0xd59053, 0xb96648 },
		objective = "Claim the spring",
		banner = { 15, 14 },
		story = "End a turn at the oasis flag or clear the dunes.",
		heroes = { { 5, 16 }, { 4, 15 }, { 5, 7 }, { 4, 8 } },
		guards = { { 14, 14 }, { 18, 9 }, { 17, 16 }, { 14, 7 }, { 20, 13 }, { 19, 11 } },
		roads = { 18 },
		lanes = { 5 },
		woods = {},
		shops = { { 6, 16 }, { 6, 7 } },
		forts = { { 11, 14 }, { 16, 7 } },
		runes = { { 10, 16 }, { 12, 9 }, { 18, 12 } },
		towers = { { 12, 12 }, { 16, 8 }, { 18, 10 }, { 13, 14 }, { 14, 8 }, { 17, 14 } },
	},
	{
		name = "Frostbite Pass",
		theme = "snow",
		region = "Mountain pass",
		tip = "Keep enemies off the marked fort for five rounds.",
		size = 26,
		landscape = pass,
		colors = { 0x708ead, 0x8baeca, 0xb6d6e3, 0xd6e9f3, 0xf4faff },
		objective = "Hold the fort",
		defense = { fort = 1, rounds = 5 },
		story = "Keep enemies off the shield for five rounds.",
		heroes = { { 13, 18 }, { 14, 18 }, { 13, 19 }, { 14, 19 } },
		guards = { { 13, 14 }, { 12, 11 }, { 14, 6 }, { 11, 16 }, { 16, 8 }, { 16, 5 } },
		roads = {},
		lanes = {},
		woods = { { 14, 21, 2 }, { 11, 12, 2 }, { 17, 6, 2 } },
		shops = { { 15, 23 } },
		forts = { { 12, 17 }, { 12, 9 } },
		runes = { { 15, 19 }, { 10, 13 }, { 15, 7 } },
		towers = {},
	},
	{
		name = "Aurelia",
		theme = "city",
		region = "Imperial city",
		tip = "Cross upriver to flank the prefect in the forum.",
		size = 31,
		landscape = capital,
		colors = { 0xe2c29a, 0xeed6ad, 0xf6dfc6, 0xffecc6 },
		objective = "Defeat the prefect",
		targets = { [6] = "Prefect" },
		story = "Cross the river and strike the prefect in the forum.",
		heroes = { { 5, 16 }, { 5, 17 }, { 5, 10 }, { 5, 9 } },
		guards = { { 15, 15 }, { 20, 10 }, { 22, 17 }, { 16, 20 }, { 23, 13 }, { 22, 15 } },
		roads = { 5, 10, 15, 20, 25, 30 },
		lanes = { 5, 10, 15, 20, 25, 30 },
		woods = {},
		shops = { { 6, 16 }, { 6, 10 }, { 16, 15 }, { 26, 20 } },
		forts = { { 10, 15 }, { 18, 10 }, { 21, 20 } },
		runes = { { 12, 15 }, { 15, 10 }, { 19, 15 }, { 23, 16 } },
		towers = {},
	},
	{
		name = "Roseglass Keep",
		theme = "castle",
		region = "Castle",
		tip = "Breach both walls or circle to the west gate.",
		size = 24,
		landscape = castle,
		colors = { 0x75a376, 0x9db784, 0xd5b995, 0xefd6af },
		objective = "Take the throne",
		banner = { 12, 11 },
		story = "Hold the throne at turn end or clear the keep.",
		heroes = { { 12, 22 }, { 11, 22 }, { 2, 11 }, { 2, 12 } },
		guards = { { 12, 16 }, { 15, 11 }, { 13, 12 }, { 8, 11 }, { 12, 8 }, { 12, 10 } },
		roads = { 11 },
		lanes = { 12 },
		woods = { { 3, 20, 3 }, { 21, 4, 3 }, { 20, 21, 3 } },
		shops = { { 13, 22 }, { 2, 10 } },
		forts = { { 12, 15 }, { 8, 10 } },
		runes = { { 12, 19 }, { 4, 11 }, { 12, 13 }, { 14, 11 } },
		towers = {},
	},
	{
		name = "Iron Bastion",
		theme = "iron",
		region = "Fortress",
		tip = "Split at the outer wall and regroup at the inner gate.",
		size = 26,
		landscape = bastion,
		colors = { 0x62586a, 0x786677, 0x907478, 0xac8776 },
		objective = "Silence both guns",
		targets = { [3] = "Mortar", [6] = "Cannon" },
		story = "Destroy both marked guns behind the staggered walls.",
		heroes = { { 5, 8 }, { 4, 7 }, { 5, 19 }, { 4, 20 } },
		guards = { { 13, 9 }, { 17, 13 }, { 21, 7 }, { 14, 17 }, { 16, 15 }, { 21, 19 } },
		roads = { 7, 13, 20 },
		lanes = { 5, 14, 19 },
		woods = {},
		shops = { { 6, 8 }, { 6, 19 } },
		forts = { { 11, 7 }, { 11, 20 }, { 18, 13 } },
		runes = { { 9, 7 }, { 9, 20 }, { 15, 13 }, { 19, 10 }, { 19, 16 } },
		towers = {},
	},
	{
		name = "Starfall Cathedral",
		theme = "glass",
		region = "Cathedral",
		tip = "Use the side aisles to reach the two singers first.",
		size = 25,
		landscape = nave,
		colors = { 0x574673, 0x715783, 0x896197, 0xc497bb },
		objective = "Break the choir",
		targets = { [2] = "Cantor", [3] = "Chanter", [6] = "Prelate" },
		story = "Defeat the three marked singers to break the spell.",
		heroes = { { 12, 22 }, { 13, 23 }, { 14, 22 }, { 15, 23 } },
		guards = { { 13, 16 }, { 8, 10 }, { 18, 10 }, { 11, 11 }, { 14, 8 }, { 13, 5 } },
		roads = { 7, 13, 19 },
		lanes = { 12, 13, 14 },
		woods = {},
		shops = { { 11, 22 }, { 15, 22 } },
		forts = { { 9, 14 }, { 17, 14 }, { 13, 9 } },
		runes = { { 13, 18 }, { 7, 11 }, { 19, 11 }, { 13, 6 } },
		towers = {},
	},
	{
		name = "Vesper Abbey",
		theme = "abbey",
		region = "Abbey",
		tip = "Bring the gold flag back to the mint beacon.",
		size = 25,
		landscape = abbey,
		colors = { 0x789775, 0x97ac85, 0xd8bb8a, 0xf5daaa },
		objective = "Capture the flag",
		flag = { 13, 4 },
		home = { 13, 21 },
		story = "Take the gold flag and return it to the mint beacon.",
		heroes = { { 12, 22 }, { 14, 22 }, { 13, 22 }, { 13, 23 } },
		guards = { { 13, 17 }, { 9, 10 }, { 16, 8 }, { 18, 13 }, { 8, 13 }, { 13, 5 } },
		roads = { 4, 8, 18, 22 },
		lanes = { 4, 9, 17, 22 },
		woods = { { 9, 13, 2 }, { 17, 13, 2 }, { 3, 7, 2 }, { 23, 7, 2 } },
		shops = { { 11, 22 } },
		forts = { { 4, 13 }, { 22, 13 } },
		runes = { { 12, 18 }, { 10, 11 }, { 16, 15 }, { 13, 8 } },
		towers = {},
	},
	{
		name = "The Drowned Vault",
		theme = "crypt",
		region = "Flooded crypt",
		tip = "Split at the bridges to strike both raised tombs.",
		size = 23,
		landscape = crypt,
		colors = { 0x485770, 0x667386, 0x8d8894 },
		objective = "Defeat both wardens",
		targets = { [2] = "Sexton", [6] = "Keeper" },
		story = "Silence both wardens across the flooded vault.",
		heroes = { { 4, 10 }, { 4, 14 }, { 4, 9 }, { 4, 15 } },
		guards = { { 10, 12 }, { 12, 5 }, { 14, 12 }, { 19, 6 }, { 19, 18 }, { 20, 19 } },
		roads = { 6, 12, 18 },
		lanes = { 4, 12, 20 },
		woods = {},
		shops = { { 3, 12 } },
		forts = { { 12, 12 }, { 18, 12 } },
		runes = { { 7, 6 }, { 7, 18 }, { 12, 8 }, { 17, 18 }, { 17, 12 } },
		towers = {},
	},
}
for i, a in ipairs(maps) do
	local track = ({
		"meridian",
		"viaduct",
		"meridian",
		"engine",
		"engine",
		"viaduct",
		"meridian",
		"viaduct",
	})[i]
	a.track = track .. ".ogg"
	a.title = ({
		meridian = "Glass Meridian",
		viaduct = "Midnight Viaduct",
		engine = "The Sun Engine",
	})[track]
end
return maps
