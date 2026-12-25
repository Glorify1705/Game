local Classes = require("classes")
local Monsters = require("monsters")
local Elements = require("elements")
local Facing = require("facing")
local Layout = require("layout")
-- Board rules. Positions are references to cells so reachability, AI and
-- highlighting all use the same graph.
local Loadout = require("loadout")
local Skills = require("skills")
local Battle = {}
Battle.__index = Battle

local Arenas = require("arenas")

local function at(self, c, r)
	return self.grid[r] and self.grid[r][c]
end

local function distance(a, b)
	return math.abs(a.c - b.c) + math.abs(a.r - b.r)
end

function Battle.new(guard_hp, squads, stage, crew, mods)
	local arena = type(stage) == "table" and stage or Arenas[stage or 1]
	local self = setmetatable(
		{ cells = {}, order = {}, grid = {}, round = 1, units = {}, arena = arena },
		Battle
	)
	self.gold = arena.academy and 0 or #squads * 60
	local roads, lanes = {}, {}
	for _, r in ipairs(arena.roads) do
		roads[r] = true
	end
	for _, c in ipairs(arena.lanes) do
		lanes[c] = true
	end
	for r = 1, arena.size do
		self.grid[r] = {}
		for c = 1, arena.size do
			local z, water, landmark = arena.landscape(c, r)
			local road = roads[r] or lanes[c]
			local kind = water and (road and "bridge" or "water") or road and "road" or "plain"
			if kind == "plain" then
				for _, grove in ipairs(arena.woods) do
					local d = (c - grove[1]) ^ 2 + (r - grove[2]) ^ 2
					if d <= grove[3] ^ 2 + (c * 7 + r * 3) % 5 - 2 then
						kind = "forest"
					end
				end
			end
			local tile = {
				theme = arena.theme,
				landmark = landmark,
				vertical = lanes[c],
				c = c,
				r = r,
				z = z,
				kind = landmark and "tower" or kind,
				x = Layout.centerX + (c - r) * 64,
				y = Layout.centerY + 22 + (c + r - arena.size - 1) * 32 - z * 22,
				color = arena.colors[z + 1],
			}
			self.grid[r][c] = tile
			table.insert(self.cells, tile)
			table.insert(self.order, tile)
		end
	end
	local function mark(points, kind)
		for _, pos in ipairs(points) do
			local p = at(self, pos[1], pos[2])
			assert(p.kind ~= "water", kind .. " on water at " .. p.c .. "," .. p.r)
			p.kind = kind
			p.landmark = nil
		end
	end
	for _, pos in ipairs(arena.shops) do
		for _, delta in ipairs({ { -1, -1 }, { 0, -1 }, { 1, 0 }, { 0, 1 } }) do
			local p = at(self, pos[1] + delta[1], pos[2] + delta[2])
			if p and p.kind == "plain" then
				p.kind = "village"
			end
		end
	end
	mark(arena.shops, "shop")
	mark(arena.forts, "fort")
	mark(arena.tutorial and #squads == 1 and { arena.runes[1] } or arena.runes, "sigil")
	mark(arena.towers, "tower")
	if arena.theme == "sand" then
		for _, pos in ipairs(arena.towers) do
			at(self, pos[1], pos[2]).landmark = "palm"
		end
	end
	if arena.banner then
		self.banner = at(self, arena.banner[1], arena.banner[2])
		self.banner.kind = "banner"
	end
	if arena.flag then
		self.flag = at(self, arena.flag[1], arena.flag[2])
		self.flagStart = self.flag
		self.home = at(self, arena.home[1], arena.home[2])
	end
	if arena.defense then
		local pos = arena.forts[arena.defense.fort]
		self.stronghold = at(self, pos[1], pos[2])
		assert(self.stronghold.kind == "fort")
	end
	-- Keep the courtyard level with the uphill lip. Use the projected deck
	-- for drawing, movement and picking, but keep z for the combat rules.
	-- A campaign objective can replace a fort, as at the rail switch.
	self.forts = {}
	for _, p in ipairs(self.order) do
		if p.kind == "fort" then
			table.insert(self.forts, p)
		end
	end
	for _, p in ipairs(self.forts) do
		local right, left = at(self, p.c + 1, p.r), at(self, p.c, p.r + 1)
		local rise = math.max(p.z, right and right.z or p.z, left and left.z or p.z) - p.z
		p.foundation = 8 + 22 * rise
		p.y = p.y - p.foundation
		-- Props in front can project over the courtyard even on a diagonal.
		for dc = 0, 2 do
			for dr = 0, 2 do
				if dc + dr > 0 and math.abs(dc - dr) <= 1 then
					local q = at(self, p.c + dc, p.r + dr)
					if q and q.y - p.y < (dc == dr and 105 or 52) then
						q.inFrontOfFort = true
					end
				end
			end
		end
	end
	table.sort(self.order, function(a, b)
		local d = a.r + a.c - b.r - b.c
		return d < 0 or (d == 0 and a.c < b.c)
	end)
	for _, p in ipairs(self.cells) do
		p.neighbors, p.skyNeighbors = {}, {}
		p.tower = p.kind == "tower"
		p.rune = p.kind == "sigil"
		p.cost = p.kind == "forest" and 2 or 1
		p.blocked = p.tower or p.kind == "water"
		p.edgeRight = not at(self, p.c + 1, p.r)
		p.edgeLeft = not at(self, p.c, p.r + 1)
		for _, delta in ipairs({ { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, 0 } }) do
			local q = at(self, p.c + delta[1], p.r + delta[2])
			if q and q.kind ~= "water" and q.kind ~= "tower" then
				table.insert(p.skyNeighbors, q)
				if math.abs(p.z - q.z) <= 1 then
					table.insert(p.neighbors, q)
				end
			end
		end
	end
	local function unit(name, role, kind, c, r, hp, atk, range, steps, owner)
		local u = {
			id = #self.units + 1,
			element = Elements.of(kind),
			hits = 0,
			critPower = owner and #squads[owner] == 2 and 3 or 2,

			name = name,
			role = role,
			kind = kind,
			tile = at(self, c, r),
			hp = hp,
			max_hp = hp,
			atk = atk,
			range = range,
			steps = steps,
			ally = owner ~= nil,
			owner = owner,
		}
		assert(u.tile and not u.tile.unit and not u.tile.blocked, name .. " has an invalid spawn")
		u.tile.unit = u
		table.insert(self.units, u)
	end
	local formation = Monsters.formation(arena)
	local function summon(i, hp, atk)
		local kind = formation[i]
		local monster = Monsters.get(kind)
		local point = arena.guards[i]
		local ranged = monster.range > 1
		unit(
			monster.name,
			monster.role,
			kind,
			point[1],
			point[2],
			math.max(1, hp - (ranged and 1 or 0)),
			atk - (ranged and 1 or 0),
			monster.range,
			2
		)
		self.units[#self.units].monster = monster
	end
	local spawns = arena.heroes
	mods = mods or { hp = 0, atk = 0, steps = 0, range = 0, gold = 0 }
	self.rear = mods.rear or 0
	if not arena.academy then
		self.gold = self.gold + mods.gold
	end
	local used = {}
	for player, squad in ipairs(squads) do
		assert(#squad >= 1 and #squad <= Loadout.limit, "Invalid party size")
		for _, id in ipairs(squad) do
			local hero = Loadout.heroes[id]
			assert(hero and not used[id], "Invalid or duplicate hero")
			used[id] = true
			local pos = spawns[#self.units + 1]
			unit(
				hero.name,
				hero.role,
				hero.kind,
				pos[1],
				pos[2],
				hero.hp + mods.hp,
				hero.atk + mods.atk,
				hero.range + mods.range,
				hero.steps + mods.steps,
				player
			)
			self.units[#self.units].hero = id
		end
	end
	self.allies = #self.units
	self.extra = Loadout.extra(self.allies)
	if arena.boss then
		local boss = arena.boss
		local rank = arena.rank
		-- Scale the whole formation as the company stacks forge upgrades.
		local plating = math.floor(rank * 2 / 3)
		local training = math.floor(rank / 3)
		local ranged = ({ gun = 4, sun = 2, scholar = 3, mage = 3 })[boss.kind]
		local pos = arena.guards[1]
		unit(
			boss.leader,
			"Captain",
			boss.kind,
			pos[1],
			pos[2],
			guard_hp + 2 + rank * 2 + math.min(3, rank - 1) * 2 + plating,
			2 + 2 * training,
			ranged or 1,
			boss.kind == "rider" and 4 or 3
		)
		self.captain = self.units[#self.units]
		self.captain.trait = boss.trait
		self.captain.element = boss.element or self.captain.element
		local count = rank >= 7 and 5 or rank >= 4 and 4 or 3
		for i = 2, count do
			local point = arena.guards[i]
			local shooter = i % 2 == 1
			local hp = guard_hp + plating + math.floor(rank / 2)
			local atk = (rank >= 5 and 3 or 2) + training
			if formation and formation[i] then
				summon(i, hp, atk)
			else
				unit(
					(shooter and "Gunner " or "Guard ") .. (i - 1),
					"Escort",
					shooter and (arena.academy and "scholar" or "gun")
						or (arena.academy and "duelist" or "guard"),
					point[1],
					point[2],
					hp - (shooter and 1 or 0),
					atk,
					shooter and 3 or 1,
					2
				)
			end
		end
	elseif arena.academy then
		local friends = { "Mira", "Tavi", "Nell", "Bram", "Sol" }
		local count = arena.tutorial and 2 or 3
		for i = 1, count do
			local pos = arena.guards[i]
			local ranged = i % 2 == 0
			local hp = arena.tutorial and ({ 5, 2, 5, 3 })[i] or (ranged and 4 or 5)
			unit(
				friends[i],
				"Cadet",
				ranged and "scholar" or "duelist",
				pos[1],
				pos[2],
				hp,
				2,
				ranged and 3 or 1,
				2
			)
		end
	else
		local names = { "Cog I", "Cog II", "Vesper", "Cog III", "Dusk", "Warden" }
		for i, pos in ipairs(arena.guards) do
			if i <= 3 or i == 6 then
				local priority = arena.targets and arena.targets[i]
				if arena.flag and i == 6 then
					unit("Sentinel", "Flag guard", "gun", pos[1], pos[2], guard_hp + 2, 2, 3, 2)
					self.units[#self.units].sentry = true
				elseif priority then
					local ranged = arena.theme == "iron"
					unit(
						priority,
						"Priority target",
						ranged and "gun" or arena.theme == "glass" and "scholar" or "guard",
						pos[1],
						pos[2],
						guard_hp + (i == 6 and 2 or 0),
						2,
						arena.theme == "iron" and 5 or 3,
						0
					)
					self.units[#self.units].priority = true
				elseif formation and formation[i] then
					summon(i, guard_hp, 2)
				elseif i == 3 then
					unit(names[i], "Hex artillery", "gun", pos[1], pos[2], 5, 2, 3, 2)
				else
					unit(
						names[i],
						"Brass guard",
						"guard",
						pos[1],
						pos[2],
						guard_hp + (i == 6 and 2 or 0),
						2,
						1,
						2
					)
				end
			end
		end
	end
	if arena.rank and not arena.boss and arena.rank >= 3 then
		for _, u in ipairs(self.units) do
			if not u.ally then
				u.hp = u.hp + math.floor((arena.rank - 1) / 2)
				u.max_hp = u.hp
				if arena.rank >= 6 then
					u.atk = u.atk + 1
				end
			end
		end
	end
	-- Deploy looking toward the nearest opponent, including north-south maps.
	for _, u in ipairs(self.units) do
		local nearest = math.huge
		for _, v in ipairs(self.units) do
			if u.ally ~= v.ally then
				local dist = distance(u.tile, v.tile)
				if dist < nearest then
					u.facing = Facing.toward(u.tile, v.tile)
					nearest = dist
				end
			end
		end
	end
	self.enemies = #self.units - self.allies
	for i = self.allies + 1, #self.units do
		local enemy = self.units[i]
		enemy.hp = enemy.hp + math.floor(enemy.hp * self.extra * Loadout.hpPercent / 100 + 0.5)
		enemy.max_hp = enemy.hp
	end
	Skills.apply(self, squads, crew)
	Classes.setup(self, squads[1])
	self.active = self.units[1]
	return self
end

function Battle:partner(chosen)
	local u = self.active
	if not u.owner or u.origin then
		return
	end
	for offset = 1, self.allies - 1 do
		local v = self.units[(u.id - 1 + offset) % self.allies + 1]
		if (not chosen or chosen == v) and v.owner == u.owner and v.hp > 0 and not v.done then
			return v
		end
	end
end

function Battle:cell(c, r)
	return at(self, c, r)
end

function Battle:reachable(u)
	-- Process in ascending cost so a cheaper detour around woods wins.
	local buckets = { [0] = { u.tile } }
	local cost = { [u.tile] = 0 }
	local prev, options = {}, {}
	local steps = u.rooted and 0 or u.steps * (u.haste and 2 or 1)
	for n = 0, steps do
		for _, p in ipairs(buckets[n] or {}) do
			if cost[p] == n then
				table.insert(options, p)
				local neighbors = u.kind == "dragoon" and p.skyNeighbors or p.neighbors
				for _, q in ipairs(neighbors) do
					local next_cost = n + (u.pathfinder and 1 or q.cost)
					if not q.unit and next_cost <= steps and next_cost < (cost[q] or math.huge) then
						prev[q], cost[q] = p, next_cost
						buckets[next_cost] = buckets[next_cost] or {}
						table.insert(buckets[next_cost], q)
					end
				end
			end
		end
	end
	return prev, options, cost
end

function Battle:damage(u, target, from)
	from = from or u.tile
	if
		target
		and not u.disrupted
		and not target.air
		and target.hp > 0
		and target.ally ~= u.ally
		and distance(from, target.tile) <= u.range
	then
		local high = u.range > 1 and from.z > target.tile.z and 1 or 0
		local cover = target.tile.kind == "forest" and 1 or 0
		local base = u.atk + (from.rune and 2 or 0) + high - cover
		local angle = Facing.bonus(target, from)
		local bonus = Skills.modifier(self, u, target, from)
		if self.captain then
			if target.trait == "guard" and not target.hit then
				bonus = bonus - 1
			elseif target.trait == "armor" and angle == 0 then
				bonus = bonus - 2
			elseif
				u.trait == "sniper" and distance(from, target.tile) == u.range
				or u.trait == "charge" and from ~= (u.origin or u.tile)
			then
				bonus = bonus + 1
			elseif
				u.trait == "hunt" and target.hp < target.max_hp
				or u.trait == "fury" and u.hp * 2 <= u.max_hp
			then
				bonus = bonus + 2
			elseif
				not u.ally
				and u ~= self.captain
				and self.captain.trait == "aura"
				and self.captain.hp > 0
			then
				bonus = bonus + 1
			end
		end
		local monsterBonus = Monsters.modifier(self, u, target, angle)
		local amount = math.max(1, base + bonus + monsterBonus)
		if u.ally and angle == 2 then
			amount = amount + self.rear
		end
		local affinity, critical = 0, false
		if not self.arena.tutorial then
			affinity = Elements.modifier(u.element, target.element)
			critical = u.hits == 2
		end
		local damage = math.max(1, amount + angle + affinity) + (critical and u.critPower or 0)
		if target.ward then
			damage = math.max(0, damage - 3)
		end
		return damage, amount - math.max(1, base), angle, affinity, critical, monsterBonus
	end
end

function Battle:relocate(u, p)
	u.tile.unit = nil
	u.tile = p
	p.unit = u
end

function Battle:turn(steps)
	local u = self.active
	u.facing = Facing.turn(u.facing, steps)
	u.manual = true
end

function Battle:move(p)
	local u = self.active
	if u.origin then
		return
	end
	local prev = self:reachable(u)
	if not prev[p] then
		return
	end
	local path = { p }
	while prev[path[1]] do
		table.insert(path, 1, prev[path[1]])
	end
	u.previous_facing, u.previous_manual = u.facing, u.manual
	if not u.manual then
		u.facing = Facing.toward(path[#path - 1], p)
	end
	u.origin = u.tile
	self:relocate(u, p)
	return path
end

function Battle:undo()
	local u = self.active
	if u.origin and not u.traded then
		self:relocate(u, u.origin)
		u.facing, u.manual = u.previous_facing, u.previous_manual
		u.origin = nil
	end
end

function Battle:inflict(source, target, amount)
	target.hp = math.max(0, target.hp - amount)
	if target.hp == 0 and target.ally then
		Classes.rescue(self, target)
	end
	if target.hp == 0 then
		if target == self.carrier then
			self.carrier, self.flag = nil, target.tile
		end
		target.tile.unit = nil
		if source.ally and not self.arena.academy then
			self.gold = self.gold + 20
		end
	end
	Skills.hit(self, source, target)
end

function Battle:strike(target)
	local amount, bonus, angle, affinity, critical, monsterBonus = self:damage(self.active, target)
	if not amount then
		return
	end
	if not self.active.manual then
		self.active.facing = Facing.toward(self.active.tile, target.tile)
	end
	self.active.hits = (self.active.hits + 1) % 3
	target.ward = nil
	self:inflict(self.active, target, amount)
	if Monsters.burning(self.active) then
		self.active.hp = self.active.hp - 2
	end

	if self.active.trait == "drain" then
		self.active.hp = math.min(self.active.max_hp, self.active.hp + 2)
	end
	return amount, bonus, angle, affinity, critical, monsterBonus
end

-- Commit objectives only after movement, reactions and ability effects resolve.
-- An unconfirmed move can still be undone.
local function resolveObjective(b, u, ready, other)
	local fort = b.stronghold
	if fort and fort.unit and not fort.unit.ally then
		return "Defeat", "The fort was breached"
	end
	if u.ally and u.hp > 0 and not u.air then
		if u.tile == b.flag then
			b.carrier, b.flag = u, nil
		end
		if u == b.carrier and u.tile == b.home then
			return "Victory", "Flag returned"
		end
		if u.tile == b.banner then
			return "Victory", "Banner secured"
		end
	end
	if fort and not u.ally and other and not ready and b.round >= b.arena.defense.rounds then
		return "Victory", "Fort held"
	end
end

function Battle:finish()
	local u = self.active
	if u.hp > 0 and u.tile.kind == "fort" then
		u.hp = math.min(u.max_hp, u.hp + 2)
	end
	if u.hp > 0 then
		Skills.finish(u)
	end
	u.rooted, u.haste, u.disrupted = nil, nil, nil
	u.manual, u.previous_facing, u.previous_manual = nil, nil, nil
	u.traded = false
	u.origin = nil
	u.done = true
	local ready, other, priority
	for _, v in ipairs(self.units) do
		if v.hp > 0 then
			priority = priority or v.priority
			if v.ally ~= u.ally then
				other = other or v
			elseif not v.done then
				ready = ready or v
			end
		end
	end
	self.outcome, self.reason = resolveObjective(self, u, ready, other)
	if self.outcome then
		return
	end
	if self.arena.targets and not priority then
		self.outcome = "Victory"
	elseif not other then
		self.outcome = u.ally and "Victory" or "Defeat"
	elseif ready then
		self.active = ready
	else
		for _, v in ipairs(self.units) do
			v.done = false
		end
		self.active = other
		if not other.ally then
			-- Remember health before the enemy phase for Rewind.
			for i = 1, self.allies do
				self.units[i].startHP = self.units[i].hp
			end
		else
			self.round = self.round + 1
			Classes.round(self)
			local alive, objective = false, false
			for _, v in ipairs(self.units) do
				if not v.ally and v.hp > 0 then
					alive = true
					objective = objective or v.priority
				end
			end
			if not alive or self.arena.targets and not objective then
				self.outcome = "Victory"
			end
		end
	end
end

-- Consider legal attack positions first, then close the gap. Prefer
-- finishing blows and powered tiles, and keep the gunner at range.
function Battle:plan(unit)
	local u = unit or self.active
	local _, options = self:reachable(u)
	-- Keep a gunner at the flag until someone steals it.
	if u.sentry and self.flag == self.flagStart then
		options = { u.tile }
	end
	-- Distance along the board keeps units moving toward bridges across gaps.
	local route, queue = {}, {}
	-- Attackers advance on the fort even if a hero tries to draw them away.
	-- In simulations, assign one defender to anchor it and one runner to the flag.
	local runner
	for i = 1, self.allies do
		if self.units[i].hp > 0 then
			runner = self.units[i]
			break
		end
	end
	local destination
	if self.stronghold and (not u.ally or u == runner) then
		destination = self.stronghold
	elseif u == self.carrier then
		destination = self.home
	elseif u == runner and self.flag then
		destination = self.flag
	elseif not u.ally and self.carrier and not self.carrier.air then
		destination = self.carrier.tile
	end
	if destination then
		route[destination] = 0
		queue[1] = destination
	end
	for _, v in ipairs(self.units) do
		if not destination and v.ally ~= u.ally and v.hp > 0 and not v.air then
			route[v.tile] = 0
			table.insert(queue, v.tile)
		end
	end
	local head = 1
	while head <= #queue do
		local cell = queue[head]
		head = head + 1
		for _, q in ipairs(cell.neighbors) do
			local step = u.pathfinder and 1 or cell.cost
			if route[cell] + step < (route[q] or math.huge) then
				route[q] = route[cell] + step
				table.insert(queue, q)
			end
		end
	end
	local best = -math.huge
	local goal, victim
	for _, p in ipairs(options) do
		for _, v in ipairs(self.units) do
			if v.hp > 0 and v.ally ~= u.ally and not v.air then
				local d = distance(p, v.tile)
				local amount = self:damage(u, v, p)
				local score = -(route[p] or 100) * 20 - d + (p.rune and 3 or 0)
				if amount then
					score = 100 + amount * 10 - v.hp + d + (v.hp <= amount and 80 or 0)
				end
				if p.kind == "forest" or (p.kind == "fort" and u.hp < u.max_hp) then
					score = score + 2
				end
				if destination then
					-- Prioritize progress, then take the best shot along that route.
					score = (amount and score or 0) - (route[p] or 100) * 1000
					if amount and v.tile == destination then
						score = score + 400
					end
				end
				if score > best then
					best, goal, victim = score, p, v
				end
			end
		end
	end
	-- An airborne squad has no valid attack target. The fort is still exposed.
	if not victim and destination then
		goal = u.tile
		for _, p in ipairs(options) do
			if (route[p] or math.huge) < (route[goal] or math.huge) then
				goal = p
			end
		end
	end
	return goal or u.tile, victim
end

return Battle
