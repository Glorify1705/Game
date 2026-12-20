local Brass = require("brass")
local P = require("paint")
local Shop = {}
local stock = {
	{ name = "Crystal tonic", detail = "Restore 5 HP", cost = 20 },
	{ name = "Rune edge", detail = "+1 attack", cost = 40, stat = "atk" },
	{ name = "Wind boots", detail = "+1 movement", cost = 30, stat = "steps" },
}

function Shop.near(u)
	if not u.ally then
		return false
	end
	if u.tile.kind == "shop" then
		return true
	end
	for _, q in ipairs(u.tile.neighbors) do
		if q.kind == "shop" then
			return true
		end
	end
	return false
end

local function available(b, item)
	local u = b.active
	if not item or not Shop.near(u) or b.gold < item.cost or b.outcome then
		return false
	end
	if item.stat then
		return not u[item.stat .. "_bought"]
	end
	return u.hp < u.max_hp
end

function Shop.buy(b, i)
	local item = stock[i]
	if not available(b, item) then
		return false
	end
	local u = b.active
	b.gold = b.gold - item.cost
	if item.stat then
		u[item.stat] = u[item.stat] + 1
		u[item.stat .. "_bought"] = true
	else
		u.hp = math.min(u.max_hp, u.hp + 5)
	end
	-- A purchase locks in the walk to the shop, but leaves the attack available.
	u.traded = true
	return true
end

local function pointed()
	local l = require("layout").current()
	local x, y = G.input.mouse_position()
	x, y = (x - l.margin) / l.ui, (y - l.footer / 2) / l.ui
	if x < 338 or x > 942 then
		return
	end
	if y >= 530 and y <= 592 then
		return "return"
	end
	for i = 1, #stock do
		local top = 296 + (i - 1) * 70
		if y >= top and y < top + 60 then
			return i
		end
	end
end

function Shop.update(game)
	local input = G.input
	local hot = pointed()
	local click = Brass.click(
		hot and "store/" .. hot,
		hot ~= "return" and not available(game.battle, stock[hot])
	)
	if
		input.is_action_pressed("quit")
		or input.is_action_pressed("shop")
		or input.is_mouse_pressed("right")
	then
		game.shopping = false
		return
	end
	if click and hot == "return" then
		Brass.press("store/return")
		game.shopping = false
		return
	end
	for i = 1, #stock do
		if input.is_action_pressed("pick" .. i) or (click and hot == i) then
			if Shop.buy(game.battle, i) then
				Brass.press("store/" .. i, "confirm")
				game:refresh()
			end
			return
		end
	end
end

function Shop.draw(game, l)
	local b = game.battle
	local g = G.graphics
	local gold, white, mint = 0xffc16e, 0xffedcc, 0x71ffdd
	P.rect(0, 0, l.width, l.height, 0x100e25, 165)
	g.push()
	g.translate(l.margin, l.footer / 2)
	g.scale(l.ui, l.ui)
	Brass.frame(305, 185, 670, 430)
	local hot = pointed()
	Brass.title("Aether market", 340, 204, 40, gold)
	P.text(b.gold .. " gold", 940, 212, 28, gold, "right")
	P.text(
		b.active.name .. "   /   Gear lasts this battle. Buying commits movement.",
		340,
		258,
		18,
		white
	)
	for i, item in ipairs(stock) do
		local y = 296 + (i - 1) * 70
		local ok = available(b, item)
		local c = ok and white or 0xa195b2
		Brass.button("store/" .. i, 338, y, 604, 58, hot == i, nil, not ok)
		Brass.key(tostring(i), 354, y + 16, c, item.name)
		P.text(item.detail, 610, y + 18, 21, ok and mint or c)
		local label = item.cost .. " G"
		if item.stat and b.active[item.stat .. "_bought"] then
			label = "Owned"
		elseif not item.stat and b.active.hp == b.active.max_hp then
			label = "Full"
		end
		Brass.title(label, 925, y + 16, 23, ok and gold or c, "right")
		g.pop()
	end
	Brass.button("store/return", 338, 530, 604, 59, hot == "return", "mint")

	Brass.key("B", 640, 546, mint, "Return to battle", "center")
	g.pop()
	g.pop()
end
return Shop
