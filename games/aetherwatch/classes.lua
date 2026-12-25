local Classes = {}
local function ability(name, help, cd, friendly)
	return { name = name, help = help, cd = cd, friendly = friendly }
end
local kits = {
	lance = {
		ability("Skewer", "Strike an adjacent foe. Hit the foe directly behind for 3.", 2),
		ability("Relief", "Swap places with an adjacent ally.", 2, true),
	},
	mage = {
		ability("Disrupt", "Cancel the next attack. The enemy can still move.", 3),
		ability("Arc Ward", "Block 3 damage from the next hit this round.", 2, true),
	},
	monk = {
		ability("Flurry", "Hit twice. Bonuses apply once.", 2),
		ability("Dragon Palm", "Push 2 tiles. Collision deals 2 extra damage.", 2),
		passive = "Inner Furnace   /   +2 damage at half HP or less",
	},
	chemist = {
		ability("Restorative Flask", "Restore 4 HP to a wounded ally.", 2, true),
		ability("Volatile Mixture", "Strike and splash adjacent enemies for 2.", 2),
		passive = "Emergency Dose   /   Save an ally within 2 tiles once per battle",
	},
	dragoon = {
		ability("Meteor Dive", "Leap up to 4 tiles. Land next round with splash damage.", 3),
		passive = "Highborn   /   Ignore elevation while moving",
	},
	slinger = {
		ability("Fan the Hammer", "Shoot up to 3 foes for reduced damage.", 2),
		ability("Called Shot", "Guaranteed critical. Requires standing still.", 3),
		passive = "Quickdraw   /   Shoot the first foe entering range each round",
	},
	chrono = {
		ability("Haste", "Double an ally's next movement allowance.", 2, true),
		ability("Stasis", "Root a foe for its next turn. It can still attack.", 2),
		ability(
			"Rewind",
			"Return to round start. Recover up to 4 HP lost since last turn.",
			math.huge,
			true
		),
	},
}
local pairsList = {
	{ "trigrams", 5, 7, "Eight Trigrams", "Jin and Kestrel hit again after moving 3 tiles" },
	{ "stars", 9, 11, "Falling Stars", "Meteor Dive lands immediately" },
	{ "salve", 6, 8, "Sun Balm", "Flasks also heal adjacent allies for 2" },
	{ "volley", 4, 10, "Covering Fire", "Quickdraw gains 2 damage" },
	{ "shock", 1, 7, "Battering Ram", "Dragon Palm collisions deal 4 damage" },
}
Classes.kits = kits
Classes.pairs = pairsList
function Classes.links(picks)
	local present = {}
	for _, id in ipairs(picks) do
		present[id] = true
	end
	local links = {}
	for _, pair in ipairs(pairsList) do
		if present[pair[2]] and present[pair[3]] then
			table.insert(links, pair)
		end
	end
	return links
end

function Classes.offer(id, run)
	local heroes = require("loadout").heroes
	local tip
	for _, pair in ipairs(pairsList) do
		local other = pair[2] == id and pair[3] or pair[3] == id and pair[2]
		if other and not run.fallen[other] then
			local label = heroes[other].name
				.. " + "
				.. heroes[id].name
				.. "    /    "
				.. pair[4]
				.. "    /    "
				.. pair[5]
			if run.owned[other] then
				return label
			end
			tip = label
		end
	end
	return tip
end

local function distance(p, q)
	return math.abs(p.c - q.c) + math.abs(p.r - q.r)
end
local function note(b, v, label, source)
	table.insert(
		b.notes,
		{ tile = v.tile, label = label, age = 0, source = source and source.tile }
	)
end
function Classes.setup(b, picks)
	b.notes = {}
	b.links = Classes.links(picks)
	for i = 1, b.allies do
		local u = b.units[i]
		u.kit = not b.arena.tutorial and kits[u.kind] or nil
		u.cooldowns = {}
		u.start, u.startHP = u.tile, u.hp
		for _, link in ipairs(b.links) do
			if u.hero == link[2] or u.hero == link[3] then
				u[link[1]] = true
			end
		end
	end
end
function Classes.remaining(b, i)
	local u = b.active
	if not u.kit or not u.kit[i] then
		return math.huge
	end
	return math.max(0, (u.cooldowns[i] or 0) - b.round)
end
function Classes.available(b, i)
	return Classes.remaining(b, i) == 0
		and not (b.active.kind == "slinger" and i == 2 and b.active.origin)
end
function Classes.valid(b, i, v)
	local u = b.active
	if not v or v.hp <= 0 or v.air or not Classes.available(b, i) then
		return false
	end
	local d = distance(u.tile, v.tile)
	if u.kind == "lance" then
		return d == 1
			and (
				(i == 1 and not v.ally)
				or (i == 2 and v.ally and math.abs(u.tile.z - v.tile.z) <= 1)
			)
	elseif u.kind == "mage" then
		return d <= u.range
			and ((i == 1 and not v.ally and not v.disrupted) or (i == 2 and v.ally and not v.ward))
	end
	if u.kit[i].friendly then
		if not v.ally or d > u.range then
			return false
		end
		if u.kind == "chemist" then
			return v.hp < v.max_hp
		end
		if v == u then
			return false
		end
		if i == 1 then
			return not v.haste
		end
		return (v.tile ~= v.start or v.hp < v.startHP) and (not v.start.unit or v.start.unit == v)
	end
	if v.ally then
		return false
	end
	if u.kind == "dragoon" then
		return d <= 4
	end
	if u.kind == "monk" and i == 2 then
		return d == 1
	end
	return d <= u.range
end

local function behind(b, u, v)
	local p = b:cell(2 * v.tile.c - u.tile.c, 2 * v.tile.r - u.tile.r)
	return p and p.unit and not p.unit.ally and p.unit
end

function Classes.preview(b, i, v)
	if not Classes.valid(b, i, v) then
		return
	end
	local u = b.active
	if u.kind == "lance" then
		if i == 2 then
			return "Swap places"
		end
		return b:damage(u, v) .. (behind(b, u, v) and " + 3 behind" or " damage")
	elseif u.kind == "mage" then
		return i == 1 and "Move only" or "Block 3"
	end
	if u.kind == "chrono" then
		if i == 3 then
			return "Rewind +" .. math.min(4, math.max(0, v.startHP - v.hp)) .. " HP"
		end
		return i == 1 and "Move x2" or "Root 1 turn"
	end
	if u.kind == "chemist" and i == 1 then
		return "+" .. math.min(4, v.max_hp - v.hp) .. " HP"
	end
	if u.kind == "dragoon" then
		return (u.stars and "Now" or "Next round") .. " / " .. (u.atk + 2)
	end
	local amount, _, _, _, critical = b:damage(u, v)
	if u.kind == "monk" then
		return i == 1 and amount .. " + " .. u.atk .. " dmg" or amount .. " + push"
	end
	if u.kind == "slinger" then
		if i == 1 then
			return math.max(1, amount - 1) .. " dmg"
		end
		return "Crit / " .. (amount + (critical and 0 or u.critPower))
	end
	return amount .. " + splash"
end

local function heal(b, v, n)
	local hp = v.hp
	v.hp = math.min(v.max_hp, hp + n)
	if v.hp > hp then
		note(b, v, "+" .. (v.hp - hp) .. " HP")
	end
end

function Classes.rescue(b, v)
	for i = 1, b.allies do
		local u = b.units[i]
		if
			u.kind == "chemist"
			and u ~= v
			and u.hp > 0
			and not u.spent
			and distance(u.tile, v.tile) <= 2
		then
			u.spent = true
			v.hp = 1
			note(b, v, "Emergency Dose")
			return
		end
	end
end

local function hit(b, u, v, n)
	b:inflict(u, v, n)
	note(b, v, "-" .. n, u.kind == "slinger" and u or nil)
end
local function splash(b, u, center)
	for _, v in ipairs(b.units) do
		if not v.ally and v.hp > 0 and distance(center, v.tile) == 1 then
			hit(b, u, v, 2)
		end
	end
end

local function land(b, u)
	local v = u.air
	u.air = nil
	local p = v.tile
	for _, q in ipairs(p.skyNeighbors) do
		if not q.unit then
			b:relocate(u, q)
			break
		end
	end
	if v.hp > 0 then
		hit(b, u, v, u.atk + 2)
	end
	splash(b, u, p)
	note(b, u, "Meteor Dive")
end
function Classes.round(b)
	for i = 1, b.allies do
		local u = b.units[i]
		if u.air then
			land(b, u)
		end
	end
	for i = 1, b.allies do
		local u = b.units[i]
		u.ward = nil
		u.start = u.tile
	end
end

function Classes.react(b, enemy)
	for i = 1, b.allies do
		local u = b.units[i]
		if
			u.kind == "slinger"
			and u.hp > 0
			and u.fired ~= b.round
			and enemy.hp > 0
			and enemy.origin
			and distance(u.tile, enemy.origin) > u.range
			and distance(u.tile, enemy.tile) <= u.range
		then
			u.fired = b.round
			hit(b, u, enemy, u.atk + (u.volley and 2 or 0))
			note(b, u, "Quickdraw")
			return true
		end
	end
end

local function push(b, u, v)
	local dc, dr = v.tile.c - u.tile.c, v.tile.r - u.tile.r
	for _ = 1, 2 do
		local q = b:cell(v.tile.c + dc, v.tile.r + dr)
		if not q or q.blocked or q.unit or math.abs(q.z - v.tile.z) > 1 then
			hit(b, u, v, u.shock and 4 or 2)
			break
		end
		b:relocate(v, q)
	end
end

function Classes.cast(b, i, v)
	if not Classes.valid(b, i, v) then
		return false
	end
	local u = b.active
	u.cooldowns[i] = b.round + u.kit[i].cd
	if u.kind == "lance" then
		if i == 1 then
			local second = behind(b, u, v)
			note(b, v, "-" .. b:strike(v))
			if second then
				hit(b, u, second, 3)
			end
		else
			u.tile, v.tile = v.tile, u.tile
			u.tile.unit, v.tile.unit = u, v
			note(b, v, "Relief")
		end
	elseif u.kind == "mage" then
		if i == 1 then
			v.disrupted = true
			note(b, v, "Disrupted")
		else
			v.ward = true
			note(b, v, "Arc Ward")
		end
	elseif u.kind == "monk" then
		note(b, v, "-" .. b:strike(v))
		if v.hp > 0 then
			if i == 1 then
				hit(b, u, v, u.atk)
			else
				push(b, u, v)
			end
		end
	elseif u.kind == "chemist" then
		if i == 1 then
			heal(b, v, 4)
			if u.salve then
				for j = 1, b.allies do
					local w = b.units[j]
					if w.hp > 0 and not w.air and distance(w.tile, v.tile) == 1 then
						heal(b, w, 2)
					end
				end
			end
		else
			note(b, v, "-" .. b:strike(v))
			splash(b, u, v.tile)
		end
	elseif u.kind == "dragoon" then
		u.air = v
		if u.stars then
			land(b, u)
		else
			note(b, u, "Ascension")
		end
	elseif u.kind == "slinger" then
		if i == 2 then
			u.hits = 2
			note(b, v, "-" .. b:strike(v))
		else
			local shots = 0
			local function shoot(target)
				local amount = b:damage(u, target)
				if shots < 3 and amount then
					shots = shots + 1
					hit(b, u, target, math.max(1, amount - 1))
				end
			end
			shoot(v)
			u.hits = (u.hits + 1) % 3
			for _, target in ipairs(b.units) do
				if target ~= v then
					shoot(target)
				end
			end
		end
	elseif i == 1 then
		v.haste = true
		note(b, v, "Haste")
	elseif i == 2 then
		v.rooted = true
		note(b, v, "Stasis")
	else
		b:relocate(v, v.start)
		heal(b, v, math.min(4, math.max(0, v.startHP - v.hp)))
		note(b, v, "Rewind")
	end
	return true
end
return Classes
