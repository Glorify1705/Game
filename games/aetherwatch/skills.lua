-- A bond belongs to a deployed pair. Recruits serve the entire company.
local Skills = {}
local bonds = {
	[12] = { "Crossfire", "+1 damage against wounded foes" },
	[13] = { "Shield wall", "Adjacent partners take 1 less damage" },
	[14] = { "First volley", "+1 damage against foes at full HP" },
	[15] = { "Joust", "+2 damage 3+ tiles from start" },
	[16] = { "Dawn pact", "Hits heal your partner for 2 HP" },
	[23] = { "Stone skin", "Each hero takes 2 less on their first hit" },
	[24] = { "Siege lens", "+1 range for both heroes" },
	[25] = { "Slipstream", "+1 move for both heroes" },
	[26] = { "Conduit", "+2 damage on sigils or high ground" },
	[34] = { "Bulwark", "+3 max HP for both heroes" },
	[35] = { "Outriders", "Woods cost 1 move and heal 2 HP at turn end" },
	[36] = { "Sanctuary", "Heal 1 HP at turn end near your partner (2 tiles)" },
	[45] = { "Ambush", "+2 damage from woods or bridges" },
	[46] = { "Deadeye", "+1 damage at maximum range" },
	[56] = { "Sun eater", "Recover 2 HP on each hit you land" },
}
local comrades = { "Comrades", "+1 max HP for both partners" }
function Skills.bond(a, b)
	if not a or not b then
		return
	end
	if math.max(a, b) > 6 then
		return comrades, "comrades"
	end
	local key = math.min(a, b) * 10 + math.max(a, b)
	return bonds[key], key
end

-- Either listed hero awakens the second effect.
Skills.offers = {
	{
		{
			name = "Mira",
			kind = "duelist",
			title = "Riposte",
			base = "+1 damage at 1 tile",
			match = { 1, 5 },
			extra = "Melee hits heal 1 HP",
		},
		{
			name = "Tavi",
			kind = "scholar",
			title = "Far spark",
			base = "+1 damage at 3+ tiles",
			match = { 2, 4 },
			extra = "Ignore forest cover",
		},
		{
			name = "Nell",
			kind = "ward",
			title = "Iron oath",
			base = "+2 max HP",
			match = { 3, 6 },
			extra = "+1 move",
		},
	},
	{
		{
			name = "Bram",
			kind = "rider",
			title = "Trailblazer",
			base = "Woods cost 1 move",
			match = { 4, 5 },
			extra = "+1 damage from woods",
		},
		{
			name = "Sol",
			kind = "sun",
			title = "Afterglow",
			base = "Kills heal team 1 HP",
			match = { 1, 6 },
			extra = "Heal 2 HP instead",
		},
		{
			name = "Ada",
			kind = "turret",
			title = "Salvage",
			base = "+20 gold per kill",
			match = { 2, 3 },
			extra = "Start with +40 gold",
		},
	},
	{
		{
			name = "Lux",
			kind = "mage",
			title = "Overload",
			base = "+2 damage on sigils",
			match = { 2, 6 },
			extra = "+1 ranged reach",
		},
		{
			name = "Pax",
			kind = "lance",
			title = "Last stand",
			base = "+2 damage at 50% HP or less",
			match = { 1, 3 },
			extra = "Also take 1 less damage",
		},
		{
			name = "Kit",
			kind = "gun",
			title = "Momentum",
			base = "+1 damage after moving",
			match = { 4, 5 },
			extra = "Also gain +1 move",
		},
	},
}
function Skills.awake(card, squads)
	for _, squad in ipairs(squads) do
		for _, id in ipairs(squad) do
			if id == card.match[1] or id == card.match[2] then
				return true
			end
		end
	end
	return false
end

function Skills.apply(b, squads, crew)
	b.crew = crew or {}
	b.perks = {}
	if b.arena.tutorial then
		return
	end
	local perks = b.perks
	for _, card in ipairs(b.crew) do
		perks[card.name] = Skills.awake(card, squads) and 2 or 1
	end
	if perks.Ada == 2 then
		b.gold = b.gold + 40
	end
	local offset = 0
	for _, squad in ipairs(squads) do
		for i = 1, #squad do
			local u = b.units[offset + i]
			local key
			if i <= 2 and squad[2] then
				u.skill, key = Skills.bond(squad[1], squad[2])
				u.bond = key
				u.partner = b.units[offset + 3 - i]
			end
			u.steps = u.steps
				+ (key == 25 and 1 or 0)
				+ (perks.Nell == 2 and 1 or 0)
				+ (perks.Kit == 2 and 1 or 0)
			u.max_hp = u.hp
				+ (key == 34 and 3 or key == "comrades" and 1 or 0)
				+ (perks.Nell and 2 or 0)
			u.hp = u.max_hp
			u.range = u.range + (key == 24 and 1 or 0) + (perks.Lux == 2 and u.range > 1 and 1 or 0)
			u.pathfinder = key == 35 or perks.Bram
		end
		offset = offset + #squad
	end
end

local function distance(a, b)
	return math.abs(a.c - b.c) + math.abs(a.r - b.r)
end
local function near(u, n)
	return u.partner.hp > 0 and distance(u.tile, u.partner.tile) <= n
end

-- Pure so hover previews, planning and impact all agree.
function Skills.modifier(b, u, v, p)
	local t = b.perks
	if not u.ally then
		local shield = v.bond == 13 and near(v, 1) and 1 or v.bond == 23 and not v.hit and 2 or 0
		return -shield - (t.Pax == 2 and v.hp * 2 <= v.max_hp and 1 or 0)
	end
	local k = u.bond
	local d = distance(p, v.tile)
	local moved = distance(u.origin or u.tile, p)
	local bonus = 0
	if k == 12 and v.hp < v.max_hp or k == 14 and v.hp == v.max_hp or k == 46 and d == u.range then
		bonus = 1
	elseif
		k == 15 and moved >= 3
		or k == 26 and (p.rune or p.z > v.tile.z)
		or k == 45 and (p.kind == "forest" or p.kind == "bridge")
	then
		bonus = 2
	end
	if u.kind == "monk" and u.hp * 2 <= u.max_hp then
		bonus = bonus + 2
	end
	if u.trigrams and d == 1 and moved >= 3 then
		bonus = bonus + u.atk
	end
	if t.Mira and d == 1 or t.Tavi and d >= 3 then
		bonus = bonus + 1
	end
	if t.Tavi == 2 and v.tile.kind == "forest" then
		bonus = bonus + 1
	end
	if t.Bram == 2 and p.kind == "forest" then
		bonus = bonus + 1
	end
	if t.Lux and p.rune then
		bonus = bonus + 2
	end
	if t.Pax and u.hp * 2 <= u.max_hp then
		bonus = bonus + 2
	end
	if t.Kit and moved > 0 then
		bonus = bonus + 1
	end
	return bonus
end
local function heal(u, n)
	if u.hp > 0 then
		u.hp = math.min(u.max_hp, u.hp + n)
	end
end
function Skills.hit(b, u, v)
	v.hit = true
	if not u.ally then
		return
	end
	if u.bond == 16 then
		heal(u.partner, 2)
	end
	if u.bond == 56 then
		heal(u, 2)
	end
	if b.perks.Mira == 2 and distance(u.tile, v.tile) == 1 then
		heal(u, 1)
	end
	if v.hp == 0 then
		if b.perks.Ada then
			b.gold = b.gold + 20
		end
		if b.perks.Sol then
			for _, ally in ipairs(b.units) do
				if ally.ally then
					heal(ally, b.perks.Sol)
				end
			end
		end
	end
end
function Skills.finish(u)
	if u.bond == 35 and u.tile.kind == "forest" then
		heal(u, 2)
	end
	if u.bond == 36 and near(u, 2) then
		heal(u, 1)
	end
end
return Skills
