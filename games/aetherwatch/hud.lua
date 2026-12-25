local Classes = require("classes")
local Monsters = require("monsters")
local Elements = require("elements")
local Facing = require("facing")
local Brass = require("brass")
local Skills = require("skills")
local Loadout = require("loadout")
local Campaign = require("campaign")
local Shop = require("shop")
local Terrain = require("terrain")

local Maps = require("scenarios")
local P = require("paint")
local Sprites = require("sprites")
local Hud = {}
local rect, text, gem, line = P.rect, P.text, P.gem, P.line
local INK, GOLD, CREAM, MUTED, MINT, RED =
	0x131329, 0xf2b96a, 0xffedcc, 0xb8abca, 0x71ffdd, 0xff8069

local function crest(x, y)
	for i = 1, 12 do
		local angle = i * math.pi / 6
		gem(x + math.cos(angle) * 23, y + math.sin(angle) * 23, 4, 5, GOLD)
	end
	P.dot(x, y, 23, GOLD)
	P.dot(x, y, 20, INK)
	P.ring(x, y, 16, 0x966049)
	gem(x, y, 10, 17, MINT)
	P.tri(x, y - 17, x + 10, y, x, y + 17, 0x298699)
	P.star(x - 3, y - 6, 5, CREAM)
end

local frame = Brass.frame

local function card_pos(id)
	id = (id - 1) % 6 + 1
	return 88 + (id - 1) % 3 * 374, 211 + math.floor((id - 1) / 3) * 172
end

local function draft_buttons(d)
	return {
		{
			x = 306,
			y = 631,
			w = 208,
			h = 54,
			action = "page",
			key = "Tab",
			label = "Roster " .. d.page .. " / 2",
		},
		{
			x = 932,
			y = 67,
			w = 252,
			h = 54,
			action = "menu",
			key = "Esc",
			label = "Menu",
		},
		{
			x = 826,
			y = 624,
			w = 358,
			h = 68,
			action = "confirm",
			label = "Deploy",
		},
		{
			x = 96,
			y = 631,
			w = 198,
			h = 54,
			action = "back",
			key = "Z",
			label = "Exchange",
		},
	}
end

local hireButtons = {
	{ action = "cancel", key = "Esc", label = "Cancel", x = 399 },
	{ action = "hire", key = "Enter", label = "Hire", x = 651 },
}

function Hud.draft_button(d, x, y)
	if d.recruit then
		for _, btn in ipairs(hireButtons) do
			if x >= btn.x and x < btn.x + 230 and y >= 451 and y < 511 then
				return btn.action
			end
		end
		return nil
	end
	for i = 1 + (d.page - 1) * 6, math.min(#d.heroes, d.page * 6) do
		local cx, cy = card_pos(i)
		if x >= cx and x < cx + 356 and y >= cy and y < cy + 156 then
			return i
		end
	end
	for _, btn in ipairs(draft_buttons(d)) do
		if
			not btn.hidden
			and x >= btn.x
			and y >= btn.y
			and x < btn.x + btn.w
			and y < btn.y + btn.h
		then
			return btn.action
		end
	end
end

-- Each stat has a distinct silhouette as well as a color and a label.
local function stat(x, y, label, value, tint)
	local c = tint or GOLD
	rect(x, y, 100, 27, 0x100e21, 165)
	rect(x, y + 26, 100, 1, 0x79536a)
	local u, v = x + 13, y + 13
	if label == "HP" then
		c = tint or 0xff8c8a
		P.dot(u - 3, v - 2, 4, c)
		P.dot(u + 3, v - 2, 4, c)
		P.tri(u - 7, v - 1, u + 7, v - 1, u, v + 7, c)
	elseif label == "ATK" then
		P.quad(u - 5, v + 3, u + 3, v - 6, u + 7, v - 7, u - 2, v + 5, c)
		line(u - 7, v, u, v + 7, c)
		line(u - 7, v + 7, u - 3, v + 3, c)
	elseif label == "MOV" then
		c = MINT
		for j = -1, 1, 2 do
			local a = u + j * 3
			P.quad(a - 4, v - 6, a, v - 6, a + 4, v, a, v, c)
			P.quad(a - 4, v + 6, a, v + 6, a + 4, v, a, v, c)
		end
	else
		c = 0xadcaff
		P.ring(u, v, 6, c)
		gem(u, v, 3, 3, c)
	end
	Brass.title(label, x + 26, y + 3, 18, c)
	Brass.title(tostring(value), x + 91, y - 1, 24, CREAM, "right")
end

function Hud.draft(d, layout, hot, time)
	local gfx = G.graphics
	rect(0, 0, layout.width, layout.height, INK, 118)
	gfx.push()
	gfx.translate(layout.margin, layout.footer / 2)
	gfx.scale(layout.ui, layout.ui)
	frame(58, 38, 1164, 716)
	crest(123, 94)
	text("A E T H E R W A T C H    /    " .. d.arena.name, 171, 61, 19, GOLD)
	Brass.title("Field company", 169, 79, 41, CREAM)
	Brass.title(d.run.cash .. " crowns", 484, 92, 23, GOLD)
	local formation = Monsters.formation(d.arena)
	if formation then
		local x = 863
		for i = 1, #d.arena.guards do
			local kind = formation[i]
			if kind then
				Sprites.draw(kind, x, 120, 2, nil, Sprites.idle(time, i))
				x = x - 57
			end
		end
		Brass.key("I", x - 25, 87, GOLD, "Scout", "right")
	end
	local tint = MINT
	local count = #d.picks
	Brass.rule(88, 142, 1104)
	local last = d.run:survivors() == 1
	Brass.title(last and "Last hero" or "Choose 2 to 4 heroes", 94, 161, 29, tint)
	Brass.title(
		last and "Last stand   /   If this hero falls, the run ends"
			or "Each extra hero   /   +"
				.. Loadout.hpPercent
				.. "% enemy HP   /   -1 crown on victory",
		425,
		165,
		21,
		GOLD,
		nil,
		575
	)
	Brass.title(
		count .. (last and " / 1 selected" or " / 4 selected"),
		1184,
		166,
		22,
		CREAM,
		"right"
	)
	for i = 1 + (d.page - 1) * 6, math.min(#d.heroes, d.page * 6) do
		local hero = d.heroes[i]
		local x, y = card_pos(i)
		local owner = d:slot(i)
		local disabled = d:disabled(i)
		local offer = d:offer(i)
		local accent = owner == 1 and MINT or owner and GOLD or hot == i and CREAM or MUTED
		local style = owner == 1 and "mint" or (owner or offer) and "gold" or "card"
		Brass.button("draft/" .. i, x, y, 356, 156, hot == i, style, disabled)
		P.glow(x + 58, y + 77, 58, 70, accent, 55)
		P.oval(x + 57, y + 125, 39, 9, 0x0e1122)
		Sprites.draw(hero.kind, x + 56, y + 123, 4, nil, Sprites.idle(time, i * 0.37))
		if d.run.fallen[i] then
			rect(x + 9, y + 8, 338, 140, INK, 157)
			Brass.title(hero.name, x + 115, y + 23, 31, CREAM)
			Brass.rule(x + 115, y + 69, 203)
			Brass.title("Fallen in battle", x + 115, y + 80, 22, RED)
			Brass.title(d.run.fallen[i], x + 115, y + 108, 19, MUTED, nil, 210)
		else
			Brass.title(hero.name, x + 115, y + 8, 33, CREAM, nil, offer and 110 or 143)
			local element = Elements.of(hero.kind)
			Brass.title(hero.role, x + 116, y + 46, 21, MUTED)
			Brass.title(element, x + 328, y + 46, 20, Elements.color[element], "right")
			if owner then
				Brass.title("#" .. owner, x + 335, y + 16, 23, accent, "right")
			elseif offer then
				Brass.title(
					"Hire / " .. offer.price .. " crowns",
					x + 338,
					y + 17,
					18,
					disabled and RED or GOLD,
					"right",
					108
				)
				Brass.key(Loadout.key(i):upper(), x + 16, y + 12, GOLD)
			elseif not d.run.owned[i] then
				Brass.title("Off duty", x + 335, y + 16, 19, MUTED, "right")
			else
				Brass.key(Loadout.key(i):upper(), x + 336, y + 16, accent, nil, "right")
			end
			stat(x + 116, y + 80, "HP", hero.hp + d.run.mods.hp)
			stat(x + 226, y + 80, "ATK", hero.atk + d.run.mods.atk)
			stat(x + 116, y + 112, "MOV", hero.steps + d.run.mods.steps)
			stat(x + 226, y + 112, "RNG", hero.range + d.run.mods.range)
		end
		gfx.pop()
	end
	local extra = Loadout.extra(count)
	Brass.title(
		"Enemy HP  +"
			.. extra * Loadout.hpPercent
			.. "%    /    "
			.. (d.run.final and "Final battle" or "Win  +" .. d.run:reward(extra) .. " crowns"),
		1184,
		556,
		22,
		MINT,
		"right"
	)
	text(
		last and "No bond    /    Crit +2"
			or "First two share a bond.    /    Crit +" .. (extra == 0 and 3 or 2),
		1184,
		587,
		21,
		MUTED,
		"right"
	)
	local picks = d.picks
	local candidate = picks[2]
		or (type(hot) == "number" and not d.run.fallen[hot] and not d:slot(hot) and hot)
	local bond = Skills.bond(picks[1], candidate)
	if bond then
		Brass.title((picks[2] and "BOND   /   " or "PREVIEW   /   ") .. bond[1], 96, 556, 23, GOLD)
		text(bond[2], 96, 587, 21, CREAM)
	else
		local hires = {}
		for _, card in ipairs(d.run.stock) do
			if card.hero and not card.sold and not d.run.fallen[card.hero] then
				table.insert(
					hires,
					"[" .. Loadout.key(card.hero):upper() .. "] " .. d.heroes[card.hero].name
				)
			end
		end
		local guide = last and "Deploy alone or hire a partner."
			or count == 0 and "Pick a leader, then hover a partner to preview their bond."
			or "Choose a partner to unlock a bond."
		Brass.title(guide, 96, 556, 22, CREAM, nil, 620)
		Brass.title(
			#hires > 0
					and "Hire   /   " .. table.concat(hires, "     ") .. "     /     Click a gold card or press its key"
				or "Visit the Exchange for new offers.",
			96,
			587,
			20,
			GOLD,
			nil,
			620
		)
	end
	local links = Classes.links(picks)
	local names = {}
	for _, link in ipairs(links) do
		table.insert(names, link[4])
	end
	Brass.title(
		#links > 0 and table.concat(names, " + ") or d.run:summary(),
		534,
		643,
		21,
		MINT,
		nil,
		277
	)
	for _, btn in ipairs(draft_buttons(d)) do
		if not btn.hidden then
			local disabled = d:disabled(btn.action)
			Brass.button(
				"draft/" .. btn.action,
				btn.x,
				btn.y,
				btn.w,
				btn.h,
				hot == btn.action,
				btn.action == "confirm" and "mint",
				disabled
			)
			if btn.key then
				Brass.key(btn.key, btn.x + btn.w / 2, btn.y + 13, CREAM, btn.label, "center")
			else
				Brass.title(
					btn.label,
					btn.x + btn.w / 2,
					btn.y + btn.h / 2 - 17,
					28,
					disabled and MUTED or CREAM,
					"center"
				)
			end
			gfx.pop()
		end
	end
	local kit = d.heroes[hot] and Classes.kits[d.heroes[hot].kind]
	local offer = d:offer(hot)
	local tip = hot == "back" and "Hire heroes, recruit specialists or upgrade your company."
		or offer and (offer.price > d.run.cash and "Not enough crowns to hire " .. d.heroes[hot].name or "Click to hire " .. d.heroes[hot].name .. " for " .. offer.price .. " crowns")
		or d.heroes[hot] and not d.run.owned[hot] and not d.run.fallen[hot] and "Off duty   /   Refresh offers at the Exchange with R"
		or d.heroes[hot] and Classes.offer(hot, d.run)
		or kit and kit[1].name .. "   /   " .. kit[1].help
		or d.arena.story
	Brass.title(tip, 96, 709, 21, MUTED, nil, 640)
	Brass.key("K", 757, 706, GOLD, "Party synergies")
	Brass.key("Enter", 1182, 706, MINT, "Deploy", "right")
	if d.recruit then
		local hero = d.heroes[d.recruit]
		local price = d:offer(d.recruit).price
		rect(
			-layout.margin / layout.ui,
			-layout.footer / (2 * layout.ui),
			layout.width / layout.ui,
			layout.height / layout.ui,
			INK,
			191
		)
		frame(350, 247, 580, 306)
		Brass.title("Hire " .. hero.name .. "?", 640, 281, 39, CREAM, "center")
		Brass.title(
			price .. " crowns   /   " .. (d.run.cash - price) .. " left after hiring",
			640,
			345,
			25,
			GOLD,
			"center"
		)
		Brass.title(
			count < Loadout.limit and "Joins your roster and this squad."
				or "Squad full. Joins your reserves.",
			640,
			392,
			22,
			MINT,
			"center"
		)
		for _, btn in ipairs(hireButtons) do
			Brass.button(
				"draft/" .. btn.action,
				btn.x,
				451,
				230,
				60,
				hot == btn.action,
				btn.action == "hire" and "mint" or "card"
			)
			Brass.key(btn.key, btn.x + 115, 467, CREAM, btn.label, "center")
			gfx.pop()
		end
	end
	gfx.pop()
end

local function overlay(l, height)
	rect(0, 0, l.width, l.height, INK, 160)
	G.graphics.push()
	G.graphics.translate(l.margin, l.footer / 2)
	G.graphics.scale(l.ui, l.ui)
	height = height or 716
	G.graphics.translate(0, (716 - height) / 2)
	frame(58, 38, 1164, height)
end

function Hud.links(d, l)
	overlay(l)
	Brass.title("Party synergies", 95, 73, 44, CREAM)
	Brass.key("K", 1180, 91, GOLD, "Release to return", "right")
	Brass.title(
		"Deploy both heroes in any slots. All matching effects stack with your leader bond.",
		96,
		145,
		24,
		GOLD
	)
	for i, pair in ipairs(Classes.pairs) do
		local y = 198 + 100 * (i - 1)
		local a, b = d.heroes[pair[2]], d.heroes[pair[3]]
		local active = d:slot(pair[2]) and d:slot(pair[3])
		Brass.gradient(94, y, 1090, 88, 0x342d46, 0x17182e)
		Sprites.draw(a.kind, 141, y + 72, 2)
		Sprites.draw(b.kind, 192, y + 72, 2, nil, nil, true)
		Brass.title(a.name .. " + " .. b.name, 245, y + 26, 25, active and MINT or CREAM)
		Brass.title(pair[4], 490, y + 9, 26, GOLD)
		Brass.title(pair[5], 490, y + 46, 22, CREAM, nil, 580)
		if active then
			Brass.title("Active", 1160, y + 29, 21, MINT, "right")
		end
	end
	G.graphics.pop()
end

function Hud.intel(g, l)
	local formation = Monsters.formation(g.arena)
	local rows = 0
	for _ in pairs(formation) do
		rows = rows + 1
	end
	overlay(l, 233 + 161 * rows)
	Brass.title("Field bestiary", 95, 67, 46, CREAM)
	Brass.title(g.arena.name .. "   /   Enemy forces", 96, 125, 23, GOLD)
	Brass.key("I", 1180, 90, GOLD, "Release to return", "right")
	Brass.rule(95, 165, 1090)
	local y = 185
	for i = 1, #g.arena.guards do
		local kind = formation[i]
		if kind then
			local m = Monsters.get(kind)
			local element = Elements.of(kind)
			local tint = Elements.color[element]
			Brass.gradient(95, y, 1090, 151, 0x382d46, 0x19172a)
			rect(95, y, 4, 151, tint)
			P.glow(183, y + 77, 87, 79, tint, 102)
			P.oval(184, y + 132, 50, 10, INK)
			Sprites.draw(kind, 184, y + 129, 4, nil, Sprites.idle(g.time, i))
			Brass.title(m.name, 276, y + 19, 33, CREAM)
			Brass.title(m.role, 277, y + 65, 22, MUTED)
			Brass.title(element .. "   /   Range " .. m.range, 277, y + 99, 22, tint)
			rect(505, y + 20, 1, 111, 0x806353)
			Brass.title(m.skill, 535, y + 19, 29, GOLD)
			text(m.rule, 535, y + 64, 22, CREAM, nil, 624)
			text(m.counter, 535, y + 101, 21, tint, nil, 624)
			y = y + 161
		end
	end
	Brass.rule(95, y + 16, 1090)
	Brass.title(
		g.arena.boss and g.arena.boss.tip or "These creatures cannot be hired.",
		98,
		y + 32,
		22,
		MINT
	)
	G.graphics.pop()
end

function Hud.skills(g, l)
	overlay(l)
	if g.arena.boss then
		Brass.title(g.arena.boss.tip, 98, 694, 22, MINT)
	end
	Brass.title("Company skills", 95, 73, 44, CREAM)
	Brass.key("K", 1180, 91, GOLD, "Release to return", "right")
	Brass.rule(94, 137, 1092)
	local y = 155
	local function plate(tint)
		Brass.gradient(94, y, 1090, 86, 0x342d46, 0x17182e)
		rect(94, y, 3, 86, tint)
		rect(97, y + 85, 1087, 1, 0x705042)
		rect(402, y + 12, 1, 62, 0x705042)
		P.glow(151, y + 43, 56, 45, tint, 54)
	end
	for i, picks in ipairs(g.squads) do
		local bond = Skills.bond(picks[1], picks[2])
		local first, second = Loadout.heroes[picks[1]], Loadout.heroes[picks[2]]
		local tint = i == 1 and MINT or GOLD
		plate(tint)
		Sprites.draw(first.kind, 132, y + 68, 2)
		if second then
			Sprites.draw(second.kind, 181, y + 68, 2, nil, nil, true)
		end
		Brass.title(second and "Bonded" or "Last hero", 226, y + 13, 21, tint)
		Brass.title(
			second and first.name .. " + " .. second.name or first.name,
			226,
			y + 42,
			23,
			CREAM,
			nil,
			166
		)
		Brass.title(bond and bond[1] or "Fighting alone", 430, y + 8, 28, GOLD)
		Brass.title(
			bond and bond[2] or "Support skills and forge upgrades remain active.",
			430,
			y + 45,
			22,
			CREAM,
			nil,
			731
		)
		y = y + 97
	end
	Brass.title("Company support", 98, y, 26, GOLD)
	Brass.rule(327, y + 16, 850)
	y = y + 46
	if #g.crew == 0 then
		Brass.title(
			"Use a Guild charter at the Exchange to recruit a specialist.",
			98,
			y + 15,
			24,
			MUTED
		)
	end
	for _, card in ipairs(g.crew) do
		local awake = Skills.awake(card, g.squads)
		local tint = awake and MINT or MUTED
		plate(tint)
		Sprites.draw(card.kind, 151, y + 69, 2)
		Brass.title(card.name, 218, y + 9, 27, CREAM)
		Brass.title(card.title, 218, y + 44, 22, GOLD)
		Brass.title(card.base, 430, y + 10, 24, CREAM)
		Brass.title(card.extra, 430, y + 45, 21, tint)
		gem(917, y + 44, 9, 12, 0x9d683b)
		gem(917, y + 44, 6, 9, awake and MINT or INK)
		local match = Loadout.heroes[card.match[1]].name
			.. " or "
			.. Loadout.heroes[card.match[2]].name
		Brass.title(awake and "Linked" or "Needs " .. match, 940, y + 29, 22, tint, nil, 230)
		y = y + 97
	end
	Brass.title(
		"Fire beats Gale   /   Gale beats Frost   /   Frost beats Fire      +1 strong, -1 resisted      /      Every third hit +2 (duos +3)",
		98,
		602,
		22,
		MINT,
		nil,
		1080
	)
	local names = {}
	for _, link in ipairs(g.battle.links) do
		table.insert(names, link[4])
	end
	Brass.title(
		(#names > 0 and table.concat(names, " + ") .. "     /     " or "") .. g.run:summary(true),
		98,
		650,
		23,
		GOLD,
		nil,
		1080
	)
	G.graphics.pop()
end

local TURNS = {
	{ x = 715, key = "Q", action = "turn_left" },
	{ x = 779, key = "E", action = "turn_right" },
}
local BUTTONS = {
	{ x = 849, w = 128, key = "TAB", label = "Switch", action = "switch" },
	{ x = 987, w = 107, key = "Z", label = "Undo", action = "undo" },
	{ x = 1104, w = 148, key = "SPACE", label = "Wait", action = "wait" },
}

function Hud.button(x, y)
	if y >= 741 and y <= 782 then
		for _, btn in ipairs(TURNS) do
			if x >= btn.x and x < btn.x + 56 then
				return btn.action
			end
		end
	end
	if y < 717 or y > 779 then
		return
	end
	for _, btn in ipairs(BUTTONS) do
		if x >= btn.x and x < btn.x + btn.w then
			return btn.action
		end
	end
end

function Hud.market_button(l, x, y)
	local u = (x - l.margin) / l.ui
	return u >= 855 and u <= 1044 and y >= 20 * l.ui and y <= 78 * l.ui
end

function Hud.ability_button(kit, x, y)
	if y >= 641 and y < 689 then
		for i in ipairs(kit) do
			local left = 26 + (i - 1) * 235
			if x >= left and x < left + 225 then
				return i
			end
		end
	end
end

local function abilities(game)
	local b = game.battle
	local kit = b.active.kit
	for i, a in ipairs(kit) do
		local x = 26 + (i - 1) * 235
		local cd = Classes.remaining(b, i)
		local enabled = Classes.available(b, i)
		Brass.button(
			"ability/" .. i,
			x,
			641,
			225,
			48,
			game.hotAbility == i,
			game.ability == i and "mint" or "gold",
			not enabled
		)
		Brass.key(tostring(i), x + 12, 651, GOLD)
		local status = cd == math.huge and "Spent"
			or cd > 0 and cd .. " rd"
			or not enabled and "Moved"
			or ""
		Brass.title(
			a.name,
			x + 50,
			651,
			21,
			enabled and CREAM or MUTED,
			nil,
			status == "" and 163 or 107
		)
		if status ~= "" then
			Brass.title(status, x + 212, 653, 17, GOLD, "right")
		end
		G.graphics.pop()
	end
	local a = kit[game.ability or game.hotAbility]
	if a or kit.passive then
		rect(26, 607, 695, 32, INK, 232)
		local cd = a and (a.cd == math.huge and "Once per battle" or "Every " .. a.cd .. " rounds")
		local u = b.active
		local help = a and a.help
		if a and u.stars and u.kind == "dragoon" then
			help = "Falling Stars   /   Instant dive within 4 tiles. Splash 2."
		elseif a and u.shock and a == kit[2] and u.kind == "monk" then
			help = "Battering Ram   /   Push 2 tiles. Collision deals 4 extra damage."
		elseif a and u.salve and a == kit[1] and u.kind == "chemist" then
			help = "Sun Balm   /   Heal 4 HP and 2 HP to adjacent allies."
		end
		local passive = u.spent and "Emergency Dose   /   Spent" or kit.passive
		Brass.title(a and help .. "   /   " .. cd or passive, 38, 610, 20, MINT, nil, 669)
	end
end

local function hint(game)
	local b = game.battle
	local u = b.active
	if game.ability then
		local a = u.kit[game.ability]
		return a.friendly and "Select a highlighted ally" or "Select a golden target", GOLD
	end
	if game.shot and game.shot.ability then
		return u.kit[game.shot.ability].name, GOLD
	end
	if game.shot and not game.shot.amount then
		return u.name .. " attacks " .. game.shot.target.name, GOLD
	end
	if game.shot and game.shot.amount then
		return u.name .. " hits " .. game.shot.target.name .. " for " .. game.shot.amount, GOLD
	end
	if game.motion then
		return u.name .. " is moving", MUTED
	end
	if not u.ally then
		return b.arena.academy and "Rival squad acting..." or "Guardians are acting...", RED
	end
	if game.hot == "turn_left" or game.hot == "turn_right" then
		return game.hot == "turn_left" and "Turn left" or "Turn right", GOLD
	end
	local goal, tip = Campaign.lesson(b)
	if goal then
		return tip, GOLD
	end
	if u.tile == b.flag then
		return "Wait here to take the flag", GOLD
	elseif u == b.carrier and u.tile == b.home then
		return "Wait here to return the flag", MINT
	end
	if u.tile == b.banner then
		return "Wait here to take the flag", GOLD
	end
	local p = game.hover
	if p and p.unit and not p.unit.ally then
		local v = p.unit
		local amount, _, angle = b:damage(u, v)
		local prefix = v.name .. "  " .. v.hp .. " HP   "
		if amount then
			return Facing.label(angle)
				.. "   /   Hit for "
				.. amount
				.. (amount >= v.hp and (b.arena.academy and "  Tag" or "  KO") or ""),
				RED
		end
		return prefix .. "Out of range", MUTED
	end
	if p and p == b.stronghold then
		return "Keep enemies off this fort", MINT
	elseif p and p == b.flag then
		return "End a turn here to take the flag", GOLD
	elseif p and p == b.home then
		return "Bring the flag here and wait", MINT
	end
	if p and p.tower then
		return p.landmark and "Obstacle  /  Blocks movement" or "Aether pylon  /  Blocks movement",
			GOLD
	end
	if p and p.rune and game.moves[p] then
		return b.perks.Lux and "Power sigil  /  +4 attack here" or "Power sigil  /  +2 attack here",
			MINT
	end
	if p and p.unit and p.unit ~= u and not u.origin then
		return p.unit.name .. (p.unit.done and " has acted" or "  /  Click to select"), MUTED
	end
	if u.origin then
		for _, v in ipairs(b.units) do
			if b:damage(u, v) then
				return "Click a red target to attack", RED
			end
		end
		return u.traded and "No target in range. Wait." or "No target in range. Wait or undo.",
			CREAM
	end
	for _, v in ipairs(b.units) do
		if b:damage(u, v) then
			return "Move or click a red target", CREAM
		end
	end
	return "Click a blue tile to move", MINT
end

function Hud.draw(game, layout)
	local gfx = G.graphics
	gfx.push()
	gfx.translate(layout.margin, 0)
	gfx.scale(layout.ui, layout.ui)
	G.graphics.set_text_spacing(0.35)
	local b = game.battle
	local u = b.active
	local enemy = not u.ally
	local left = 0
	for _, v in ipairs(b.units) do
		if not v.ally and v.hp > 0 then
			left = left + 1
		end
	end
	Brass.gradient(-layout.margin / layout.ui, 0, layout.width / layout.ui, 95, 0x332942, 0x121325)
	crest(60, 54)
	if game:ready() and game.hover and game.hover.unit and game.hover.unit.monster then
		Brass.key("I", 102, 13, GOLD, game.hover.unit.monster.skill .. "   /   Scout")
	elseif u.ally and not b.arena.tutorial then
		Brass.key("K", 102, 13, GOLD, u.skill and u.skill[1] or "Company skills")
	else
		Brass.title(
			b.arena.academy and "Cadet   /   Academy" or "Lt.   /   Arcane Wars",
			103,
			17,
			20,
			GOLD
		)
	end
	Brass.title(b.arena.name, 101, 40, 38, CREAM, nil, 307)
	local progress = game.scenario and (game.leg .. " / " .. #Maps)
		or ("Ch " .. game.stage .. "   /   " .. game.encounter .. " of 3")
	local objective = b.arena.objective or "Defeat the guardians"
	if b.stronghold then
		objective = objective .. "   " .. b.round .. "/" .. b.arena.defense.rounds
	elseif b.carrier then
		objective = b.carrier.name .. "   /   Return to beacon"
	elseif b.flag and b.flag ~= b.flagStart then
		objective = "Recover the flag"
	end
	Brass.title(progress .. "   /   " .. objective, 640, 24, 24, CREAM, "center", 405)
	for i = 1, b.enemies do
		local x = 640 + (i - (b.enemies + 1) / 2) * 26
		gem(x, 65, 9, 7, 0x73425a)
		gem(x, 65, 6, 5, i <= left and RED or INK)
	end
	local near = game:ready() and Shop.near(u)
	Brass.button(
		"market",
		855,
		20,
		189,
		56,
		near and not game.shopping and Hud.market_button(layout, G.input.mouse_position()),
		near and "gold",
		not near
	)
	if near and not b.arena.academy then
		Brass.key("B", 950, 34, CREAM, "Shop   " .. b.gold .. " G", "center")
	else
		Brass.title(b.arena.academy and "Practice" or b.gold .. " G", 950, 34, 23, GOLD, "center")
	end
	gfx.pop()
	Brass.title(string.format("ROUND  %02d", b.round), 1246, 22, 20, GOLD, "right")
	local phase = enemy and (b.arena.academy and "Rivals" or "Guardians") or "Your turn"
	Brass.title(phase, 1246, 43, 30, enemy and RED or MINT, "right")
	Brass.rule(0, 91, 1280)
	gfx.pop()
	gfx.push()
	gfx.translate(layout.margin, layout.footer)
	gfx.scale(layout.ui, layout.ui)
	if u.kit and game:ready() and not game.shopping then
		abilities(game)
	end
	if game.forecast and game:ready() then
		local f = game.forecast
		local action = f.breach and "Breach fort"
			or f.target and (f.target.name .. "   /   " .. f.damage .. " damage")
			or f.goal == f.enemy.tile and "Hold position"
			or "Move only"
		rect(754, 642, 498, 44, INK, 238)
		Brass.title(
			"Forecast   /   " .. f.enemy.name .. "   /   " .. action,
			1003,
			650,
			21,
			(f.breach or f.target) and RED or GOLD,
			"center",
			478
		)
	end
	local start, width = -layout.margin / layout.ui, layout.width / layout.ui
	Brass.gradient(start, 696, width, 104, 0x302840, 0x101122)
	Brass.rule(start, 695, width)
	rect(27, 707, 89, 86, GOLD)
	rect(29, 709, 85, 82, INK)
	P.glow(71, 748, 43, 41, MINT, 85)
	Sprites.draw(u.kind, 70, 789, 3)
	Brass.title(u.name, 133, 710, 30, CREAM, nil, 148)
	if b.arena.tutorial then
		Brass.title(u.role, 134, 741, 19, GOLD)
	else
		Brass.title(
			u.element .. (u.hits == 2 and "  CRIT +" .. u.critPower or "  " .. u.hits .. "/3"),
			134,
			741,
			19,
			Elements.color[u.element]
		)
	end
	Brass.title("HP " .. u.hp .. "/" .. u.max_hp, 134, 764, 20, enemy and RED or MINT)
	rect(290, 719, 1, 57, 0x79536a)
	stat(306, 718, "ATK", u.atk + (u.tile.rune and 2 or 0), u.tile.rune and MINT or GOLD)
	stat(306, 751, "RNG", u.range)
	rect(421, 719, 1, 57, 0x79536a)
	local s, c = hint(game)
	Brass.title(s, 439, 716, 23, c, nil, 268)
	local hover = game.hover and game.hover.unit
	local _, _, lesson = Campaign.lesson(b)
	if game:ready() and (game.hot == "turn_left" or game.hot == "turn_right") then
		text("Free turn   /   Flank +1   Rear +2", 439, 752, 18, MINT, nil, 268)
	elseif lesson and game:ready() then
		text(lesson, 439, 752, 18, MUTED, nil, 268)
	elseif game:ready() and hover and not hover.ally then
		local stats = hover.name
			.. "  "
			.. hover.element
			.. (hover.hits == 2 and " CRIT" or "")
			.. "  "
			.. hover.hp
			.. " HP   ATK "
			.. (hover.atk + (hover.tile.rune and 2 or 0))
			.. "   RNG "
			.. hover.range
		if hover.tile.kind == "forest" and b.perks.Tavi ~= 2 then
			stats = stats .. " Cover"
		elseif u.range > 1 and u.tile.z > hover.tile.z then
			stats = stats .. " +1 downhill"
		end
		text(stats, 439, 752, 18, MUTED, nil, 268)
	else
		local p = game.hover
		local help = p and p.landmark and "Solid terrain   /   Find a route"
			or p and p.kind == "forest" and u.pathfinder and "Forest   /   1 move, -1 damage"
			or p and ("H" .. p.z .. "  " .. Terrain.help[p.kind])
		if help then
			text(help, 439, 752, 18, MUTED, nil, 268)
		elseif u.ally and not b.arena.tutorial then
			Brass.key("K", 439, 750, MUTED, "Hold for skills")
		else
			Brass.key("F", 445, 750, MUTED, "Map")
			Brass.title("Wheel zoom / Arrows pan", 540, 752, 17, MUTED, nil, 166)
		end
	end
	Brass.title(
		"Face  " .. Facing.name(u.facing),
		775,
		708,
		22,
		u.manual and MINT or GOLD,
		"center"
	)
	for _, btn in ipairs(TURNS) do
		local enabled = game:allowed(btn.action) and not game.shopping
		Brass.button(btn.action, btn.x, 741, 56, 41, game.hot == btn.action, nil, not enabled)
		Brass.title(btn.key, btn.x + 28, 747, 21, enabled and CREAM or MUTED, "center")
		gfx.pop()
	end
	for _, btn in ipairs(BUTTONS) do
		local enabled = game:allowed(btn.action) and not game.shopping
		local wait = btn.action == "wait"
		Brass.button(
			btn.action,
			btn.x,
			717,
			btn.w,
			62,
			game.hot == btn.action,
			wait and "gold",
			not enabled
		)
		local x = btn.x + btn.w / 2
		Brass.title(btn.label, x, 720, 23, enabled and CREAM or MUTED, "center")
		Brass.key(btn.key, x, 747, enabled and (wait and GOLD or MINT) or MUTED, nil, "center")
		gfx.pop()
	end
	G.graphics.set_text_spacing(0)
	gfx.pop()
	if b.outcome then
		local f = game.effects and math.min(1, game.outcome_time / 0.36) or 1
		-- The pixel canvas already scales window coordinates to the render target.
		rect(0, 0, layout.width, layout.height, 0x131329, 145 * f * (2 - f) + 0.5)
		gfx.push()
		gfx.translate(layout.margin, layout.footer / 2)
		gfx.scale(layout.ui, layout.ui)
		local won = b.outcome == "Victory"
		local wiped = not won and game.run:survivors() == 0
		if f < 1 then
			local scale = 1 - (1 - f) ^ 3 + 0.07 * math.sin(math.pi * f)
			if won then
				for i = 1, 26 do
					local a = i * math.pi / 13
					P.star(
						640 + (240 + f * 198) * math.cos(a),
						392 + (89 + f * 134) * math.sin(a),
						6,
						GOLD,
						255 * (1 - f)
					)
				end
			end
			gfx.translate(640, 392 + (won and 1 or -1) * 90 * (1 - f) ^ 2)
			gfx.scale(math.max(0.01, scale), math.max(0.01, scale))
			gfx.translate(-640, -392)
		end
		frame(350, 282, 580, 220)
		crest(640, 293)
		Brass.title(
			b.arena.academy
					and b.outcome == "Victory"
					and (b.arena.tutorial and "Drill passed" or b.arena.boss and "Exam passed" or "Hill secured")
				or b.arena.boss and b.outcome == "Victory" and "Chapter clear"
				or wiped and "Company lost"
				or b.outcome,
			640,
			328,
			44,
			b.outcome == "Victory" and MINT or RED,
			"center"
		)
		text(
			wiped and "Fallen   /   " .. game.run:memorial()
				or (b.reason or b.arena.name) .. "   /   Round " .. b.round,
			640,
			390,
			22,
			CREAM,
			"center",
			520
		)
		local next_step = wiped and "Run ended   /   Main menu"
			or b.losses and "Regroup   /   Brass Exchange"
			or b.arena.tutorial and "Retry"
			or "Retry   /   L  Loadout"
		if b.outcome == "Victory" then
			next_step = game.run.final and (game.scenario and "Run complete" or "Epilogue")
				or ("+" .. game.run:reward(b.extra) .. " crowns   /   Continue")
		end
		Brass.key("Enter", 640, 443, GOLD, next_step, "center")
		gfx.pop()
	end
end
return Hud
