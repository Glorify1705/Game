-- Clockwise on the isometric board. Combat uses grid coordinates so
-- elevation and camera motion never change which side is exposed.
local Facing = {}
local directions = {
	{ name = "SE", c = 1, r = 0 },
	{ name = "SW", c = 0, r = 1 },
	{ name = "NW", c = -1, r = 0 },
	{ name = "NE", c = 0, r = -1 },
}

function Facing.turn(dir, steps)
	return (dir - 1 + steps) % 4 + 1
end

function Facing.toward(from, to)
	local dc, dr = to.c - from.c, to.r - from.r
	if math.abs(dc) >= math.abs(dr) then
		return dc >= 0 and 1 or 3
	end
	return dr >= 0 and 2 or 4
end

function Facing.name(dir)
	return directions[dir].name
end

function Facing.screen(dir)
	local d = directions[dir]
	return d.c - d.r, d.c + d.r
end

function Facing.left(dir)
	return Facing.screen(dir) < 0
end

-- Ranged shots exactly on a diagonal count as side hits on either boundary.
function Facing.bonus(target, from)
	local d = directions[target.facing]
	local dc, dr = from.c - target.tile.c, from.r - target.tile.r
	local forward = dc * d.c + dr * d.r
	local side = math.abs(dc * d.r - dr * d.c)
	if forward > side then
		return 0
	end
	if forward < -side then
		return 2
	end
	return 1
end

function Facing.label(bonus)
	return bonus == 2 and "Rear +2" or bonus == 1 and "Flank +1" or "Front"
end

return Facing
