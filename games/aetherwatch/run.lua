local Skills = require("skills")
local Heroes = require("loadout").heroes
local Run = {}
Run.__index = Run

local plans = {
	{ name = "Backstab", stat = "rear", amount = 1, base = "+1 rear damage" },
	{ name = "Heartplate", stat = "hp", amount = 2, base = "+2 max HP" },
	{ name = "Overdrive", stat = "atk", amount = 1, limit = 2, base = "+1 attack" },
	{ name = "Jet boots", stat = "steps", amount = 1, limit = 2, base = "+1 movement" },
	{ name = "Prism lens", stat = "range", amount = 1, limit = 1, base = "+1 range" },
	{ name = "War bonds", stat = "income", amount = 2, base = "+2 crowns per win" },
	{ name = "Mint press", stat = "gold", amount = 25, base = "+25 town gold per battle" },
}

function Run.new()
	return setmetatable({
		rng = G.random.non_deterministic(),
		cash = 8,
		owned = { true, true },
		fallen = {},
		crew = {},
		hired = {},
		mods = { rear = 0, hp = 0, atk = 0, steps = 0, range = 0, income = 0, gold = 0 },
	}, Run)
end

function Run:survivors()
	local count = 0
	for id in ipairs(Heroes) do
		if self.owned[id] then
			count = count + 1
		end
	end
	return count
end

-- Roster IDs are stable across changes to deployment order.
function Run:record_losses(battle)
	if battle.arena.academy then
		return
	end
	for i = 1, battle.allies do
		local u = battle.units[i]
		if u.hp == 0 and self.owned[u.hero] then
			self.owned[u.hero] = nil
			self.fallen[u.hero] = battle.arena.name
			battle.losses = true
			G.test.event("casualty", { hero = u.name })
		end
	end
end

function Run:memorial()
	local names = {}
	for i, hero in ipairs(Heroes) do
		if self.fallen[i] then
			table.insert(names, hero.name)
		end
	end
	return table.concat(names, ", ")
end

function Run:summary(effects)
	local parts = {}
	for _, plan in ipairs(plans) do
		local amount = self.mods[plan.stat]
		if amount > 0 then
			table.insert(
				parts,
				(effects and plan.base or plan.name)
					.. (amount > plan.amount and " x" .. amount / plan.amount or "")
			)
		end
	end
	if not effects then
		for _, c in ipairs(self.crew) do
			table.insert(parts, c.name)
		end
	end
	return #parts > 0 and table.concat(parts, "   /   ") or "No upgrades yet"
end

local function draw(rng, pool)
	local index = 1 + math.floor(G.random.sample(rng) * #pool)
	return table.remove(pool, index)
end

function Run:deal()
	local pool = {}
	for i in ipairs(Heroes) do
		if not self.owned[i] and not self.fallen[i] then
			table.insert(pool, i)
		end
	end
	self.stock = {}
	for i = 1, 4 do
		local card
		if i <= 2 and #pool > 0 then
			local id = draw(self.rng, pool)
			card = { hero = id, price = 4 }
		elseif i == 3 and #self.crew < 3 then
			card = { support = true, price = 4 }
		else
			card = { price = 5 }
		end
		self.stock[i] = card
	end
end

function Run:reward(extra)
	return 5 + math.min(2, math.floor(self.cash / 5)) + self.mods.income - (extra or 0)
end

function Run:buy(i)
	if self.pack then
		local choice = self.pack[i]
		if not choice then
			return false
		end
		if choice.stat then
			self.mods[choice.stat] = self.mods[choice.stat] + choice.amount
		else
			table.insert(self.crew, choice)
			self.hired[choice.name] = true
		end
		self.pack = nil
		return true
	end
	if i == "reroll" then
		if self.cash < 2 then
			return false
		end
		self.cash = self.cash - 2
		self:deal()
		return true
	end
	local card = self.stock[i]
	if not card or card.sold or self.fallen[card.hero] or self.cash < card.price then
		return false
	end
	self.cash = self.cash - card.price
	card.sold = true
	if card.hero then
		self.owned[card.hero] = true
	else
		local pool = {}
		if card.support then
			for _, row in ipairs(Skills.offers) do
				for _, c in ipairs(row) do
					if not self.hired[c.name] then
						table.insert(pool, c)
					end
				end
			end
		else
			for _, plan in ipairs(plans) do
				if
					not (self.final and plan.stat == "income")
					and (not plan.limit or self.mods[plan.stat] < plan.limit)
				then
					table.insert(pool, plan)
				end
			end
		end
		self.pack = {}
		for j = 1, 3 do
			self.pack[j] = draw(self.rng, pool)
		end
	end
	return true
end
return Run
