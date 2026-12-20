-- These deployment slots belong to the enemy army, outside the hero pool.
local Monsters = {}
local species = {
	fiend = {
		name = "Ash Fiend",
		role = "Furnace demon",
		range = 1,
		skill = "Bloodfire",
		rule = "+1 damage above half HP. Each empowered hit costs it 2 HP.",
		counter = "Use Frost to weaken it before it reaches you.",
	},
	maw = {
		name = "Rime Maw",
		role = "Glacial beast",
		range = 1,
		skill = "Ice carapace",
		rule = "Blocks 2 damage from the front while above half HP.",
		counter = "Flank it or bring Gale attacks to crack its armor.",
	},
	eye = {
		name = "Storm Eye",
		role = "Aether wraith",
		range = 3,
		skill = "Chain break",
		rule = "+2 damage against a hero with no ally one tile away.",
		counter = "Keep heroes side by side. Fire burns through its veil.",
	},
}

local bosses = {
	[2] = { [2] = "fiend" },
	[3] = { [2] = "maw" },
	[4] = { [2] = "fiend", [3] = "eye" },
	[5] = { [3] = "eye", [4] = "maw" },
	[6] = { [2] = "maw", [4] = "fiend" },
	[7] = { [2] = "maw", [3] = "eye", [4] = "fiend" },
	[8] = { [2] = "fiend", [3] = "eye", [4] = "maw" },
}
local solo = {
	sand = { [2] = "fiend" },
	snow = { [2] = "maw" },
	castle = { [3] = "eye" },
	iron = { [1] = "fiend" },
	glass = { [1] = "eye" },
}
function Monsters.formation(arena)
	if arena.boss then
		return bosses[arena.rank]
	end
	if not arena.rank then
		return solo[arena.theme]
	end
end

function Monsters.get(kind)
	return species[kind]
end

function Monsters.burning(unit)
	return unit.kind == "fiend" and unit.hp > 2 and unit.hp * 2 > unit.max_hp
end

function Monsters.modifier(b, u, target, angle)
	if target.kind == "maw" and angle == 0 and target.hp * 2 > target.max_hp then
		return -2
	elseif Monsters.burning(u) then
		return 1
	elseif u.kind == "eye" then
		for i = 1, b.allies do
			local ally = b.units[i]
			if
				ally.hp > 0
				and math.abs(ally.tile.c - target.tile.c)
						+ math.abs(ally.tile.r - target.tile.r)
					== 1
			then
				return 0
			end
		end
		return 2
	end
	return 0
end

return Monsters
