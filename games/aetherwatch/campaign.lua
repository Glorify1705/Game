local Arenas = require("arenas")
local P = require("paint")

local Campaign = {}

local Maps = require("scenarios")
-- Each chapter owns its encounter variants. Solo maps stay unchanged.
Campaign.chapters = {
	{
		name = "The Academy",
		maps = { Arenas[1], Arenas[2], Arenas[1] },
		squad = "Gold Class",
		leader = "Sen",
		kind = "duelist",
		trait = "guard",
		tip = "Sen blocks 1 damage on the first hit.",
	},
	{
		name = "The Copper Line",
		maps = { Arenas[3], Maps[1], Arenas[4] },
		squad = "Rail Guard",
		leader = "Voss",
		kind = "gun",
		trait = "sniper",
		tip = "Voss deals +1 damage at maximum range.",
	},
	{
		name = "Whiteout",
		maps = { Arenas[3], Arenas[4], Maps[2] },
		squad = "Frost Lancers",
		leader = "Skell",
		kind = "rider",
		trait = "charge",
		tip = "Skell deals +1 damage after moving.",
	},
	{
		name = "The Glass Sea",
		maps = { Maps[2], Maps[4], Maps[1] },
		squad = "Dune Court",
		leader = "Asha",
		kind = "sun",
		trait = "drain",
		tip = "Asha heals 2 HP on every hit.",
	},
	{
		name = "City of Bells",
		maps = { Maps[1], Maps[4], Maps[3] },
		squad = "Praetorians",
		leader = "Corvin",
		kind = "ward",
		trait = "armor",
		tip = "Corvin blocks 2 damage from the front.",
	},
	{
		name = "The Broken Crown",
		maps = { Maps[5], Maps[7], Maps[4] },
		squad = "Thorn Knights",
		leader = "Rook",
		kind = "lance",
		trait = "hunt",
		tip = "Rook deals +2 damage to wounded heroes.",
	},
	{
		name = "The Last Hymn",
		maps = { Maps[6], Maps[8], Maps[5] },
		squad = "Iron Choir",
		leader = "Lyra",
		element = "Gale",
		kind = "scholar",
		trait = "aura",
		tip = "Lyra gives her escorts +1 attack while alive.",
	},
	{
		name = "The Sun Engine",
		maps = { Arenas[4], Maps[6], Arenas[5] },
		squad = "Solar Legion",
		leader = "Regent",
		element = "Fire",
		kind = "mage",
		trait = "fury",
		tip = "The Regent gains +2 attack at half health.",
	},
}

function Campaign.arena(stage, index)
	local chapter = Campaign.chapters[stage]
	local a = {}
	for key, value in pairs(chapter.maps[index]) do
		a[key] = value
	end
	a.rank = stage
	if index == 3 then
		a.boss = chapter
		a.defense, a.flag, a.home = nil, nil, nil
		a.tutorial, a.banner, a.targets = nil, nil, nil
		a.objective = "Beat " .. chapter.squad
		a.story = "Defeat the entire squad. " .. chapter.tip
		a.track, a.title = "engine.ogg", "The Sun Engine"
		if stage == 1 then
			a.name = "Officer Trials"
			a.heroes = { { 5, 11 }, { 5, 12 }, { 4, 10 }, { 4, 13 } }
			a.guards = { { 14, 10 }, { 12, 12 }, { 15, 13 } }
		elseif stage == 3 then
			a.heroes = { { 14, 23 }, { 15, 24 }, { 16, 23 }, { 14, 24 } }
		end
	elseif index == 1 and (stage == 3 or stage == 5) then
		if stage == 3 then
			a.heroes = { a.heroes[3], a.heroes[4], a.heroes[1], a.heroes[2] }
			a.targets = { [2] = "Courier" }
			a.objective = "Intercept the courier"
			a.story = "Stop the courier at the north crossing."
		else
			a.banner = nil
			a.heroes = { { 10, 15 }, { 9, 14 }, { 10, 16 }, { 9, 15 } }
			a.defense = { fort = 1, rounds = 4 }
			a.objective = "Guard the caravan"
			a.story = "Keep raiders off the fort for four rounds while the caravan escapes."
		end
	elseif index == 2 and (stage == 3 or stage == 4 or stage == 5 or stage == 8) then
		-- Approach from the other flank on return visits.
		a.heroes = { a.heroes[3], a.heroes[4], a.heroes[1], a.heroes[2] }
		if stage == 3 then
			a.flag, a.home = { 16, 12 }, { 6, 9 }
			a.guards =
				{ a.guards[1], a.guards[2], a.guards[3], a.guards[4], a.guards[5], { 17, 12 } }
			a.objective = "Capture the flag"
			a.story = "Bring the signal flag across the canal to the mint beacon."
		elseif stage == 5 then
			a.banner = nil
			a.targets = { [6] = "Castellan" }
			a.objective = "Defeat the castellan"
			a.story = "Enter through the west gate and defeat the castellan."
		elseif stage == 8 then
			a.targets = nil
			a.objective = "Silence the cathedral"
			a.story = "Defeat the entire garrison protecting the engine."
		end
	elseif stage == 8 then
		a.targets = { [1] = "Signalman", [3] = "Engineer" }
		a.objective = "Stop the convoy"
		a.story = "Defeat both officers before storming the cathedral."
	end
	return a
end

function Campaign.unlocked()
	local previous = G.save.get("campaign", "stage1")
	local earned = G.save.get("campaign", "chapter1") or 1
	return math.min(#Campaign.chapters, math.max(earned, previous and previous + 2 or 1))
end

function Campaign.win(stage)
	if stage < #Campaign.chapters and stage + 1 > Campaign.unlocked() then
		G.save.set("campaign", "chapter1", stage + 1)
	end
end

-- The drill uses the same movement, damage and turn rules as the campaign.
function Campaign.lesson(b)
	local u = b.active
	if not b.arena.tutorial or not u.ally or b.outcome then
		return
	end
	if u.range == 1 and not u.origin then
		return b:cell(10, u.tile.r),
			"Move onto the gold sigil",
			"Click the ring. Sigils give +2 ATK."
	end
	local rival = b.units[#b.units - b.enemies + u.id]
	return rival.tile,
		"Click " .. rival.name .. " to tag",
		u.range == 1 and "Attack ends this hero's turn." or "Cast from here. No move needed."
end

function Campaign.marker(game, position)
	local b = game.battle
	local p = Campaign.lesson(b)
	if p and game:ready() then
		local pulse = math.sin(game.time * 5)
		P.edge(p.x, p.y, 60, 30, 0xfff4ae)
		P.edge(p.x, p.y, 56, 28, 0xffc453)
		local y = p.y - (p.unit and 110 or 40) + pulse * 5
		P.tri(p.x - 15, y, p.x + 15, y, p.x, y + 17, 0x211932)
		P.tri(p.x - 10, y + 2, p.x + 10, y + 2, p.x, y + 13, 0xffdf65)
	end
	local goal = b.stronghold or b.home
	if goal then
		local x, y = goal.x, goal.y
		local mint, ink = 0x71ffdd, 0x151833
		P.edge(x, y, 62, 31, mint)
		P.edge(x, y, 58, 29, mint)
		y = y - 136 + math.sin(game.time * 3) * 4
		P.glow(x, y, 52, 45, mint, 95)
		P.tri(x - 9, y + 26, x + 9, y + 26, x, y + 37, mint)
		if b.stronghold then
			for size = 24, 20, -4 do
				local color = size == 24 and mint or ink
				P.rect(x - size, y - size, size * 2, size, color)
				P.tri(x - size, y, x + size, y, x, y + size, color)
			end
			P.rect(x - 12, y - 7, 24, 5, mint)
			P.rect(x - 2, y - 16, 5, 23, mint)
		else
			P.gem(x, y, 27, 26, ink)
			P.gem(x, y, 22, 21, mint)
			P.gem(x, y, 14, 13, ink)
			P.star(x, y, 10, mint)
		end
	end
	local flag = b.banner or b.flag
	if flag or b.carrier then
		local x, y
		if b.carrier then
			x, y = position(game, b.carrier)
			x = x + 33
		else
			x, y = flag.x + 29, flag.y
			P.edge(flag.x, flag.y, 60, 30, 0xffdf65)
		end
		P.rect(x - 2, y - 102, 5, 102, 0x362039)
		P.rect(x - 1, y - 102, 2, 102, 0xffdb80)
		P.gem(x, y - 104, 6, 9, 0xffdf65)
		local f = math.sin(game.time * 3) * 4
		P.quad(x + 2, y - 96, x + 52, y - 96 + f, x + 52, y - 62 + f, x + 2, y - 62, 0xffc453)
		P.gem(x + 24, y - 79 + f / 2, 9, 12, 0x852d4b)
	end
end
return Campaign
