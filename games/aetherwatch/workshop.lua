local Classes = require("classes")
local Monsters = require("monsters")
local Cues = require("cues")
local Brass = require("brass")
local Menu = require("menu")
local Layout = require("layout")
local Maps = require("scenarios")
local Sprites = require("sprites")
local Heroes = require("loadout").heroes
local P = require("paint")
local Transition = require("transition")
local Workshop = {}
local gfx, input = G.graphics, G.input
local gold, mint, cream, muted = 0xffc16e, 0x71ffdd, 0xffedcc, 0xbcb6d8

local function items(run)
	local buttons = {}
	local pack = run.pack
	for i, c in ipairs(pack or run.stock) do
		local step = pack and 366 or 276
		buttons[i] = {
			id = i,
			x = 96 + (i - 1) * step,
			y = 183,
			w = step - 14,
			h = 365,
			card = c,
			disabled = c.sold or (not pack and c.price > run.cash),
		}
	end
	if not pack then
		buttons[5] = {
			id = "reroll",
			x = 96,
			y = 645,
			w = 300,
			h = 62,
			key = "R",
			label = "Reroll   /   2 crowns",
			disabled = run.cash < 2,
		}
		buttons[6] = {
			id = "draft",
			x = 876,
			y = 645,
			w = 308,
			h = 62,
			key = "Enter",
			label = "Field company",
		}
	end
	return buttons
end

function Workshop.update(g)
	local l = Layout.current()
	local x, y = input.mouse_position()
	x, y = (x - l.margin) / l.ui, (y - l.footer / 2) / l.ui
	g.hot = nil
	for _, b in ipairs(items(g.run)) do
		if not b.disabled and x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then
			g.hot = b.id
		end
	end
	local action = Brass.click(g.hot and "market/" .. g.hot) and g.hot
	if input.is_action_pressed("quit") then
		return Menu.open(g, "main")
	end
	if not g.run.pack then
		if input.is_action_pressed("confirm") then
			action = "draft"
		end
		if input.is_action_pressed("restart") then
			action = "reroll"
		end
	end
	for i = 1, 4 do
		if input.is_action_pressed("pick" .. i) then
			action = i
		end
	end
	if action == "draft" then
		Brass.press("market/draft", "confirm")
		Transition.start(g, "fade", function()
			g.workshop = false
			g.hot = nil
		end)
	elseif action then
		local run = g.run
		local card = (run.pack or run.stock)[action]
		local kind
		if run.pack then
			if not card then
				return
			end
			kind = "keep"
		elseif action == "reroll" then
			if run.cash < 2 then
				return
			end
			kind = "reroll"
		else
			if not card or card.sold or card.price > run.cash then
				return
			end
			kind = card.hero and "hire" or "open"
		end
		Brass.press("market/" .. action, "confirm")
		Transition.start(g, kind, function()
			if run:buy(action) then
				g.hot = nil
				if kind == "open" then
					Cues.play("pack")
				end
			end
		end, action)
	end
end

local function seal(x, y, t, color, wrapped)
	P.glow(x, y, 85, 91, color, 78)
	if wrapped then
		P.rect(x - 49, y - 65, 98, 134, 0x120f20)
		Brass.gradient(x - 46, y - 63, 92, 126, 0x533558, 0x161834)
		for _, sign in ipairs({ -1, 1 }) do
			P.rect(x - 46, y + sign * 57 - 3, 92, 6, gold)
			for j = -40, 40, 8 do
				P.rect(x + j, y + sign * 57 - 3, 3, 6, 0xa66241)
			end
			P.rect(x + sign * 43, y - 54, 2, 108, gold)
		end
	end
	Brass.gear(x, y, 39, t * 0.45, 14)
	P.gem(x, y, 23, 33, cream)
	P.gem(x, y, 20, 30, color)
	P.tri(x, y - 29, x + 20, y, x, y + 29, 0x251632, 130)
	P.star(x - 7, y - 9, 10, cream)
end

local tints = {
	hp = 0xff8391,
	atk = 0xffa45c,
	steps = mint,
	range = 0x88cfff,
	rear = 0xd099ff,
	income = 0xf7dc73,
	gold = gold,
}
local function draw_card(g, b)
	local c = b.card
	local pack = g.run.pack
	local hero = Heroes[c.hero]
	local person = hero or (pack and c.kind and c)
	local color = tints[c.stat] or person and mint or c.support and 0xf7a3ec or gold
	local x, y = b.x + b.w / 2, b.y
	local function line(s, offset, size, tint)
		Brass.title(s, x, y + offset, size, tint or cream, "center", b.w - 24)
	end
	Brass.key(tostring(b.id), b.x + 15, y + 15, color)
	line(hero and "HERO" or (c.support or c.kind) and "SUPPORT" or "ARSENAL", 17, 19, color)
	P.oval(x, y + 191, 72, 12, 0x100e21)
	if person then
		P.glow(x, y + 126, 91, 85, color, 60)
		Sprites.draw(person.kind, x, y + 190, 5, nil, Sprites.idle(g.time, b.id))
	else
		seal(x, y + 122 + math.sin(g.time * 2 + b.id) * 3, g.time, color, not pack)
	end
	line(
		person and person.name or c.name or (c.support and "Guild charter" or "Forge order"),
		205,
		31
	)
	if pack then
		line(c.base, 248, 23, color)
		if c.match then
			line(
				"Deploy " .. Heroes[c.match[1]].name .. " or " .. Heroes[c.match[2]].name,
				289,
				20,
				gold
			)
			line(c.extra, 318, 21)
		else
			line(
				c.stat == "income" and "Next market onward"
					or c.stat == "gold" and "Wartime shops"
					or "All deployed heroes",
				301,
				22,
				muted
			)
		end
	else
		line(
			hero
					and (hero.role .. (Classes.kits[hero.kind] and " / " .. Classes.kits[hero.kind][1].name or ""))
				or (c.support and "3 random specialists" or "3 random upgrades"),
			243,
			20,
			color
		)
		if hero then
			line(
				hero.hp
					.. " HP    "
					.. hero.atk
					.. " ATK    "
					.. hero.range
					.. " RNG    "
					.. hero.steps
					.. " MOV",
				270,
				17,
				muted
			)
		else
			line(c.support and "Choose 1, no squad slot" or "Choose 1 for this run", 270, 18, cream)
		end
		Brass.rule(b.x + 18, y + 302, b.w - 36)
		line(
			c.sold and (hero and "Hired" or "Claimed")
				or (hero and "Hire" or "Open") .. " / " .. c.price .. " crowns",
			312,
			26,
			c.sold and muted or b.disabled and 0xff968a or gold
		)
	end
	if c.sold then
		P.rect(b.x + 9, y + 8, b.w - 18, 292, 0x100e21, 145)
	end
end

function Workshop.draw(g, l)
	local run = g.run
	P.rect(0, 0, l.width, l.height, 0x100e21, 107)
	gfx.push()
	gfx.translate(l.margin, l.footer / 2)
	gfx.scale(l.ui, l.ui)
	Brass.frame(52, 36, 1176, 716)
	local progress = g.scenario and "SOLO   /   " .. g.leg .. " OF " .. #Maps
		or "CHAPTER "
			.. g.stage
			.. "   /   "
			.. (
				g.arena.boss and "BOSS   " .. g.arena.boss.squad
				or "BATTLE " .. g.encounter .. " OF 3"
			)
	Brass.title(progress .. "   /   " .. g.draft.arena.name, 96, 68, 22, mint, nil, 745)
	Brass.title(
		run.pack and (run.pack[1].stat and "Choose one upgrade" or "Choose one specialist")
			or "The Brass Exchange",
		94,
		96,
		48,
		cream
	)
	if g.arena.boss then
		Brass.title(g.arena.boss.tip, 1180, 56, 18, mint, "right", 469)
	end
	Brass.title(run.cash .. (run.cash == 1 and " crown" or " crowns"), 1180, 74, 36, gold, "right")
	Brass.title(
		run.final and "Final battle"
			or "Base win   +" .. run:reward() .. "   /   Save 5 for +1, up to +2",
		1180,
		122,
		20,
		muted,
		"right"
	)
	Brass.rule(96, 161, 1088)
	for _, b in ipairs(items(run)) do
		Transition.card(g.transition, b)
		Brass.button(
			"market/" .. b.id,
			b.x,
			b.y,
			b.w,
			b.h,
			g.hot == b.id,
			b.card and "card" or b.id == "draft" and "mint" or "gold",
			b.disabled
		)
		if b.card then
			draw_card(g, b)
		else
			Brass.key(b.key, b.x + b.w / 2, b.y + 17, cream, b.label, "center")
		end
		gfx.pop()
		gfx.pop()
	end
	Brass.title(
		run:survivors() .. " heroes   /   " .. #run.crew .. " of 3 specialists",
		96,
		570,
		22,
		gold
	)
	local names = run:memorial()
	local warning = g.arena.academy and "Training   /   No permanent losses"
		or "Fallen heroes are lost for this run"
	Brass.title(
		names ~= "" and "Fallen   /   " .. names or warning,
		1180,
		570,
		22,
		names ~= "" and 0xff968a or muted,
		"right",
		715
	)
	local offer = not run.pack and run.stock[g.hot]
	local tip
	if run.pack then
		tip = run.pack[1].stat
				and "Choose one bonus for the rest of this run. The other two plans are discarded."
			or "Choose one specialist for the run. Their bonus applies automatically and uses no squad slot."
	elseif offer and offer.hero then
		tip = Classes.offer(offer.hero, run) or "Hire this hero, then select them in Field company."
	elseif offer then
		tip = offer.support
				and "Choose one of three specialists. They support your squad without taking a hero slot."
			or "Choose one of three upgrades. The bonus lasts for the rest of this run."
	end
	Brass.title(tip or run:summary(), 96, 599, 22, tip and mint or cream, nil, 1088)
	if Monsters.formation(g.arena) then
		Brass.key("Esc", 535, 661, muted, "Menu", "center")
		Brass.key("I", 730, 661, gold, "Scout", "center")
	else
		Brass.key("Esc", 640, 661, muted, "Menu", "center")
	end
	gfx.pop()
end
return Workshop
