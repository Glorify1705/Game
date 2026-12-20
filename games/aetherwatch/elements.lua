local Elements = {}
local kinds = {
	monk = "Fire",
	chemist = "Frost",
	dragoon = "Gale",
	slinger = "Fire",
	chrono = "Frost",

	fiend = "Fire",
	maw = "Frost",
	eye = "Gale",
	lance = "Fire",
	sun = "Fire",
	guard = "Fire",
	duelist = "Fire",
	mage = "Frost",
	ward = "Frost",
	scholar = "Frost",
	turret = "Gale",
	rider = "Gale",
	gun = "Gale",
}
local beats = { Fire = "Gale", Gale = "Frost", Frost = "Fire" }
Elements.color = { Fire = 0xff9572, Frost = 0x96dfff, Gale = 0x71ffdd }

function Elements.of(kind)
	return assert(kinds[kind], kind)
end

function Elements.modifier(a, b)
	return a == b and 0 or beats[a] == b and 1 or -1
end

function Elements.label(affinity, critical, power)
	local text = affinity > 0 and "Weak +1" or affinity < 0 and "Resist -1" or ""
	if critical then
		return (text == "" and "" or text .. "   ") .. "CRIT +" .. power
	end
	return text
end

return Elements
