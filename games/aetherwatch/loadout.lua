-- Only roster IDs travel from the draft to the battle.
local Loadout = {}
Loadout.__index = Loadout

Loadout.limit = 4
Loadout.hpPercent = 25
function Loadout.extra(count)
	return math.max(0, count - 2)
end

Loadout.heroes = {
	{ name = "Vela", role = "Rune lancer", kind = "lance", hp = 9, atk = 3, range = 1, steps = 3 },
	{ name = "Orin", role = "Arc weaver", kind = "mage", hp = 6, atk = 2, range = 3, steps = 3 },
	{
		name = "Bastion",
		role = "Ward golem",
		kind = "ward",
		hp = 12,
		atk = 3,
		range = 1,
		steps = 2,
	},
	{ name = "Pip", role = "Sky turret", kind = "turret", hp = 5, atk = 2, range = 4, steps = 2 },
	{
		name = "Kestrel",
		role = "Wind rider",
		kind = "rider",
		hp = 7,
		atk = 3,
		range = 1,
		steps = 4,
	},
	{ name = "Iris", role = "Sun caster", kind = "sun", hp = 6, atk = 3, range = 2, steps = 2 },
	{ name = "Jin", role = "Martial artist", kind = "monk", hp = 9, atk = 2, range = 1, steps = 4 },
	{ name = "Rue", role = "Chemist", kind = "chemist", hp = 6, atk = 2, range = 3, steps = 3 },
	{ name = "Asta", role = "Sky lancer", kind = "dragoon", hp = 8, atk = 4, range = 1, steps = 3 },
	{
		name = "Flint",
		role = "Gunslinger",
		kind = "slinger",
		hp = 6,
		atk = 2,
		range = 4,
		steps = 3,
	},
	{ name = "Nox", role = "Chronomancer", kind = "chrono", hp = 5, atk = 1, range = 3, steps = 3 },
}

function Loadout.key(id)
	return id == 10 and "0" or id == 11 and "x" or tostring(id)
end

function Loadout.new(run)
	local page = 2
	for id = 1, 6 do
		if run.owned[id] then
			page = 1
			break
		end
	end
	return setmetatable({ run = run, page = page, picks = {} }, Loadout)
end

function Loadout:slot(id)
	for i, n in ipairs(self.picks) do
		if n == id then
			return i
		end
	end
end

-- Both screens use the same stock, including prices, rerolls and sold offers.
function Loadout:offer(id)
	if not id or self.run.owned[id] or self.run.fallen[id] then
		return
	end
	for i, card in ipairs(self.run.stock) do
		if card.hero == id and not card.sold then
			return card, i
		end
	end
end

function Loadout:disabled(id)
	if type(id) == "number" then
		if not self.run.owned[id] then
			local offer = self:offer(id)
			return not offer or offer.price > self.run.cash
		end
		return not self:slot(id) and #self.picks >= Loadout.limit
	end
	return id == "confirm" and (#self.picks == 0 or #self.picks == 1 and self.run:survivors() ~= 1)
end

function Loadout:toggle(id)
	if not self.run.owned[id] then
		return false
	end
	local slot = self:slot(id)
	if slot then
		table.remove(self.picks, slot)
	elseif #self.picks < Loadout.limit then
		table.insert(self.picks, id)
	else
		return false
	end
	return true
end
return Loadout
