local Cues = require("cues")
local Brass = require("brass")
local Scenarios = require("scenarios")
local Campaign = require("campaign")
local P = require("paint")
local Sprites = require("sprites")

local Menu = {}
local ink, gold, mint, ivory, muted = 0x121329, 0xffc16e, 0x71ffdd, 0xffedcc, 0xc4bbd9
local text, rect = P.text, P.rect

local function rows(g)
	if g.menu == "options" then
		return {
			{
				"volume",
				"Music volume",
				(g.muted or not g.music) and "Muted" or g.volume * 25 .. "%",
			},
			{ "effects", "Battle & UI effects", g.effects and "On" or "Off" },
			{ "sound", "Sound effects", Cues.level == 0 and "Muted" or Cues.level * 25 .. "%" },
			{ "pixels", "Retro pixels", g.pixelArt and "On" or "Off" },
			{ "back", "Back" },
		}
	elseif g.menu == "credits" then
		return { { "back", "Back" } }
	elseif g.menu == "scenarios" then
		local list = {}
		for i, a in ipairs(Scenarios) do
			list[i] = { a, a.name, a.size .. " x " .. a.size }
		end
		table.insert(list, { "back", "Back" })
		return list
	elseif g.menu == "chapters" then
		local list = {}
		for i, a in ipairs(Campaign.chapters) do
			list[i] = { i, a.name, i > g.unlocked and "Locked" or "0" .. i }
		end
		table.insert(list, { "back", "Back" })
		return list
	end
	local list = {
		{ "campaign", "Campaign", "Story   /   Eight chapters" },
		{ "scenarios", "Solo run", "Solo   /   " .. #Scenarios .. " battles" },
		{ "options", "Options" },
		{ "credits", "Credits" },
		{ "exit", "Exit" },
	}
	if g.run or g.reel then
		table.insert(list, 1, {
			"resume",
			"Resume run",
		})
	end
	return list
end

local function compact(g)
	return g.menu == "chapters" or g.menu == "scenarios"
end

local function row_y(g, i)
	if compact(g) then
		return 241 + (i - 1) * 48
	end
	if g.menu == "main" then
		return 253 + (i - 1) * 60
	end
	return (g.menu == "credits" and 603 or 266) + (i - 1) * 67
end

local function progress(t, start, duration)
	local f = math.max(0, math.min(1, (t - start) / duration))
	return f * f * (3 - 2 * f)
end

local function reveal(t, i)
	return progress(t, 0.72 + (i - 1) * 0.085, 0.24)
end

local duration = 1.36
local panelCenter = 68 + 603 / 2

local function panelOffset(g)
	return g.menu == "main" and 640 - panelCenter or 0
end

function Menu.open(g, page, startup)
	g.windup = startup and g.effects and 0 or nil
	g.menu = page
	g.focusAge = 1
	g.pointed = nil
	g.selected = 1
	g.menu_x, g.menu_y = G.input.mouse_position()
end

function Menu.update(g, click, dt)
	local input = G.input
	local list = rows(g)
	local l = require("layout").current()
	local mx, my = input.mouse_position()
	local x, y = (mx - l.margin) / l.ui - panelOffset(g), (my - l.footer / 2) / l.ui
	local pointed
	if x >= 105 and x < 632 then
		for i in ipairs(list) do
			if y >= row_y(g, i) and y < row_y(g, i) + (compact(g) and 44 or 55) then
				pointed = i
			end
		end
	end
	if g.windup then
		local t = g.windup
		-- Mouse presses on hidden or moving rows only finish the intro.
		if click and (not pointed or reveal(t, pointed) < 1) then
			g.windup = nil
			return
		end
		if
			click
			or not g.effects
			or input.is_action_pressed("wait")
			or input.is_action_pressed("up")
			or input.is_action_pressed("down")
			or input.is_action_pressed("confirm")
			or input.is_action_pressed("quit")
			or input.is_action_pressed("mode")
			or input.is_action_pressed("pick2")
		then
			g.windup = nil
		else
			t = t + dt
			g.windup = t < duration and t or nil
			if pointed and reveal(t, pointed) < 1 then
				pointed = nil
			end
		end
	end
	local oldFocus = g.selected
	g.pointed = pointed
	if pointed and (mx ~= g.menu_x or my ~= g.menu_y or click) then
		g.selected = pointed
	end
	g.menu_x, g.menu_y = mx, my
	local previous = g.selected
	if input.is_action_pressed("up") then
		g.selected = (g.selected - 2) % #list + 1
	end
	if input.is_action_pressed("down") then
		g.selected = g.selected % #list + 1
	end
	g.focusAge = oldFocus == g.selected and g.focusAge + dt or 0
	local id = "menu/" .. g.menu .. "/"
	if previous ~= g.selected and list[g.selected][3] ~= "Locked" then
		Brass.navigate()
	end
	local activated =
		Brass.click(pointed and id .. pointed, pointed and list[pointed][3] == "Locked")
	local action
	if input.is_action_pressed("quit") then
		action = g.menu == "main" and "resume" or "back"
	elseif activated or input.is_action_pressed("confirm") then
		if activated then
			g.selected = pointed
		end
		if list[g.selected][3] ~= "Locked" then
			Brass.press(id .. g.selected)
			action = list[g.selected][1]
		end
	elseif g.menu == "main" and input.is_action_pressed("mode") then
		action = "campaign"
	elseif g.menu == "main" and input.is_action_pressed("pick2") then
		action = "scenarios"
	end
	if action == "resume" then
		if g.run or g.reel then
			if g.reel and g.music then
				G.sound.resume(g.music)
			end
			g.menu = nil
		end
	elseif action == "campaign" then
		g.unlocked = Campaign.unlocked()
		if g.unlocked > 1 then
			Menu.open(g, "chapters")
		else
			g:begin_stage(1)
		end
	elseif action == "scenarios" then
		Menu.open(g, "scenarios")
	elseif type(action) == "table" then
		g:begin_stage(action)
	elseif type(action) == "number" then
		if action <= g.unlocked then
			g:begin_stage(action)
		end
	elseif action == "volume" then
		if not g.muted then
			g.volume = (g.volume + 1) % 5
		end
		g.muted = false
		G.save.set("options", "volume", g.volume)
		g:update_music()
	elseif action == "sound" then
		Cues.volume((Cues.level + 1) % 5)
		G.save.set("options", "sound", Cues.level)
	elseif action == "pixels" then
		g.pixelArt = not g.pixelArt
		G.save.set("options", "pixelArt", g.pixelArt)
	elseif action == "effects" then
		g.effects = not g.effects
		G.save.set("options", "effects", g.effects)
	elseif action == "exit" then
		G.system.quit()
	elseif action then
		Menu.open(g, action == "back" and "main" or action)
	end
end

local previews = {}
local function preview(g, map)
	if not previews[map] then
		-- Reuse board generation for bridges, obstacles and special tiles.
		local b = require("battle").new(5, { { 1, 2 } }, map)
		local tiles = {}
		local palette = {
			water = 0x237db2,
			bridge = gold,
			tower = 0x403450,
			forest = 0x29614e,
			road = 0xffd097,
		}
		for _, p in ipairs(b.order) do
			table.insert(tiles, { p.c - p.r, p.c + p.r - map.size - 1, palette[p.kind] or p.color })
		end
		previews[map] = tiles
	end
	local w = 226 / map.size
	Brass.frame(692, 125, 542, 539)
	text("SOLO RUN   /   " .. string.upper(map.region), 963, 158, 21, gold, "center")
	Brass.title(map.name, 963, 193, 42, ivory, "center", 465)
	for _, p in ipairs(previews[map]) do
		P.gem(963 + p[1] * w, 395 + p[2] * w / 2, w + 0.4, w / 2 + 0.2, p[3])
	end
	local function point(pos, color)
		local x, y = 963 + (pos[1] - pos[2]) * w, 395 + (pos[1] + pos[2] - map.size - 1) * w / 2
		P.gem(x, y, 12, 10, ink)
		P.star(x, y, 8, color)
	end
	if not map.flag and not map.defense then
		point(map.heroes[1], mint)
	end

	if map.defense then
		point(map.forts[map.defense.fort], mint)
	elseif map.flag then
		point(map.home, mint)
		point(map.flag, gold)
	elseif map.banner then
		point(map.banner, gold)
	end
	for i in pairs(map.targets or {}) do
		point(map.guards[i], gold)
	end
	text(map.objective, 963, 532, 28, gold, "center")
	Brass.title(map.tip, 963, 573, 20, ivory, "center", 478)
	local legend = map.defense and "Mint   Fort to protect"
		or map.flag and "Mint   Home base    /    Gold   Flag"
		or "Mint   Deployment    /    Gold   Objective"
	text(legend, 963, 616, 18, ivory, "center")
end

-- Measure prefixes once so individually animated letters retain the font's kerning.
local letters
local function wordmark(title, t, time)
	local gfx = G.graphics
	if not letters then
		local font = "Rye-Regular.ttf"
		local size = math.min(84, math.floor(84 * 525 / gfx.text_dimensions(font, 84, title)))
		local origin = panelCenter - gfx.text_dimensions(font, size, title) / 2
		letters = {}
		for i = 1, #title do
			local char = title:sub(i, i)
			local offset = gfx.text_dimensions(font, size, title:sub(1, i))
				- gfx.text_dimensions(font, size, char)
			letters[i] =
				{ char = char, x = origin + offset, y = 132 + (84 - size) / 2, size = size }
		end
	end
	local sweep = time and (time % 4.5) * 12 - 7 or -7
	for i, letter in ipairs(letters) do
		local settled = progress(t, 0.54 + 0.028 * i, 0.25)
		if settled > 0 then
			local lift = (1 - settled) * 22 * math.cos(settled * 2.4)
			local shine = math.max(0, 1 - math.abs(sweep - i) / 2.2)
			Brass.title(
				letter.char,
				letter.x,
				letter.y - lift,
				letter.size,
				0xffdc91,
				nil,
				nil,
				shine
			)
		end
	end
end

local function jewel(x, y, active)
	if active then
		P.glow(x, y, 34, 26, mint, 90)
	end
	P.gem(x, y, 11, 15, ink)
	P.gem(x, y, 9, 12, active and ivory or gold)
	P.gem(x, y, 6, 9, active and mint or 0x71383a)
	if active then
		P.star(x - 2, y - 3, 4, ivory)
	end
end

local function draw_panel(g, t, panel, hints)
	local gfx = G.graphics
	gfx.push()
	local main = g.menu == "main"
	gfx.translate(panelOffset(g), 0)
	if panel < 1 then
		gfx.translate(panelCenter, 402)
		gfx.scale(0.76 + 0.24 * panel, panel)
		gfx.translate(-panelCenter, -402)
	end
	Brass.frame(68, 76, 603, 652)
	local title = ({
		main = "Aetherwatch",
		options = "Options",
		credits = "Credits",
		chapters = "Chapters",
		scenarios = "Solo run",
	})[g.menu]
	G.graphics.set_text_spacing(4)
	text("THE CLOCKWORK SKY", main and panelCenter or 107, 113, 18, gold, main and "center" or nil)
	G.graphics.set_text_spacing(0)
	G.graphics.set_text_spacing(1.45)
	if main then
		wordmark(title, t, g.effects and g.time)
	else
		Brass.title(title, 104, 132, 84, 0xffdc91, nil, 525)
	end
	G.graphics.set_text_spacing(0)
	Brass.rule(106, 228, 524)
	if g.menu == "credits" then
		local lines = {
			"DESIGN & DEVELOPMENT",
			"Aetherwatch   /   Codex",
			"MUSIC & COMBAT AUDIO",
			"Title, battles and hits   /   ElevenLabs via fal.ai",
			"Opening score   /   The Iron Procession",
			"Original synthesis   /   Aetherwatch",
			"BUILT WITH",
			"Lua   +   SDL   +   OpenGL",
		}
		for i, s in ipairs(lines) do
			text(s, 109, 260 + 39 * (i - 1), 22, (i == 1 or i == 3 or i == 7) and gold or ivory)
		end
	elseif g.menu == "options" then
		Brass.key("M", 109, 605, gold, "Toggle music during play")
		text("Settings are saved automatically.", 109, 639, 22, muted)
	end
	local list = rows(g)
	for i, row in ipairs(list) do
		local f = g.windup and reveal(t, i) or 1
		if f > 0 then
			local y = row_y(g, i)
			if f < 1 then
				local h = 1 - (1 - f) * math.cos(f * 2.2)
				gfx.push()
				gfx.translate(369, y + 25)
				gfx.scale(0.82 + 0.18 * f, h)
				gfx.translate(-369, -y - 25)
			end
			local active = i == g.selected
			local locked = row[3] == "Locked"
			local hot = g.pointed == i and active
			local color = locked and muted or active and 0xfff2c5 or ivory
			Brass.button(
				"menu/" .. g.menu .. "/" .. i,
				105,
				y,
				527,
				compact(g) and 42 or 51,
				hot,
				active and "mint",
				locked
			)
			if compact(g) then
				y = y - 5
			end
			jewel(133, y + 25, active)
			if main then
				jewel(604, y + 25, active)
				local pulse = active
						and g.effects
						and math.sin(math.pi * progress(g.focusAge, 0, 0.32))
					or 0
				gfx.set_text_spacing(6 * (1 - f) + pulse * 1.8)
				Brass.title(row[2], 368.5, y + 7 - pulse * 2, 31, color, "center")
				gfx.set_text_spacing(0)
			else
				Brass.title(row[2], 158, y + 7, 31, color)
				if row[3] then
					Brass.title(row[3], 607, y + 14, 21, active and mint or gold, "right")
				else
					P.gem(605, y + 25, 6, 4, gold)
				end
			end
			gfx.pop()
			if f < 1 then
				gfx.pop()
				local x = 117 + 505 * f
				P.glow(x, y + 25, 58, 45, mint, 105 * math.sin(f * math.pi))
				P.star(x, y + 25, 12 * math.sin(f * math.pi), ivory)
			end
		end
	end
	if g.menu ~= "scenarios" and hints > 0 then
		gfx.push()
		gfx.translate(0, 15 * (1 - hints))
		if main then
			local selected = list[g.selected]
			if selected[3] then
				Brass.title(selected[3], panelCenter, #list == 6 and 609 or 579, 24, mint, "center")
			end
			Brass.key("Arrows", 324, 646, ivory, "Browse", "right")
			Brass.key("Enter", 354, 646, gold, "or click to select")
			Brass.key(
				"M",
				panelCenter,
				682,
				ivory,
				(g.muted or not g.music) and "Muted" or g.track_title,
				"center"
			)
		else
			Brass.key("Arrows", 108, 678, ivory, "Browse")
			Brass.key("Enter", 305, 678, gold, "or click to select")
		end
		gfx.pop()
	end
	gfx.pop()
end

local function draw_clock(g, t, slide, hints)
	local gfx = G.graphics
	local main = g.menu == "main"
	local x = main and 640 or 950
	local turn = progress(t, 0, 0.52)
	local scale = main and 1.26 + 0.74 * slide or 1
	gfx.push()
	gfx.translate(x, main and 400 or 408)
	gfx.scale(scale, scale)
	Brass.dial(0, 0, turn, 1 - progress(t, 0.6, 0.32))
	local flash = math.sin(math.pi * progress(t, 0.41, 0.4))
	if flash > 0.001 then
		P.glow(0, -135, 140, 140, mint, 200 * flash)
		P.star(0, -135, 52 * flash, ivory)
		for i = 1, 12 do
			local a = i * math.pi / 6
			local r = 26 + 118 * progress(t, 0.41, 0.4)
			P.star(math.cos(a) * r, math.sin(a) * r - 135, 5 * flash, gold)
		end
	end
	gfx.pop()
	local stage = progress(t, 0.64, 0.29)
	if main and stage > 0 then
		for side = -1, 1, 2 do
			gfx.push()
			gfx.translate(x + side * 468, 575)
			gfx.scale(stage, stage)
			P.oval(0, 9, 110, 25, ink, 210)
			P.oval(0, 0, 110, 25, gold)
			P.oval(0, 0, 106, 22, 0x272340)
			P.oval(0, 0, 89, 15, 0x172a3f)
			local entry = progress(t, 0.74, 0.28)
			if entry > 0 then
				P.glow(0, -65, 96, 124, mint, 52)
				Sprites.draw(
					side < 0 and "mage" or "ward",
					0,
					0,
					7 * entry,
					nil,
					Sprites.idle(g.time, side * 0.37),
					side > 0
				)
				for i = 1, 10 do
					local a = g.time * 0.3 + i * 1.7
					P.star(102 * math.sin(a), -72 + 85 * math.cos(a * 1.5), 3 + i % 3, gold, 170)
				end
			end
			gfx.pop()
		end
	elseif stage > 0 then
		gfx.push()
		gfx.translate(x, 575)
		gfx.scale(stage, stage)
		gfx.translate(-x, -575)
		P.oval(x, 586, 202, 38, ink, 210)
		P.oval(x, 575, 202, 38, gold)
		P.oval(x, 575, 198, 35, 0x272340)
		P.oval(x, 575, 163, 24, 0x172a3f)
		for i, kind in ipairs({ "mage", "lance", "ward" }) do
			local u = x + 116 * (i - 2)
			local entry = progress(t, i == 2 and 0.69 or 0.77, 0.29)
			if entry > 0 then
				gfx.push()
				gfx.translate(u, 575)
				local zoom = entry + 0.10 * math.sin(math.pi * entry)
				gfx.scale(zoom, zoom)
				gfx.translate(-u, -575)
				P.glow(u, 521, 80, 96, mint, 48)
				Sprites.draw(
					kind,
					u,
					573 + (i == 2 and 12 or 0),
					i == 2 and 7 or 5,
					nil,
					Sprites.idle(g.time, i * 0.37)
				)
				gfx.pop()
			end
		end
		for i = 1, 20 do
			local t = g.time * 0.25 + i * 1.7
			P.star(x + 193 * math.sin(t), 491 + 97 * math.cos(t * 1.5), 3 + i % 3, gold, 170)
		end
		gfx.pop()
	end
	if not main and hints > 0 then
		Brass.key(
			"M",
			x,
			678 + 15 * (1 - hints),
			ivory,
			(g.muted or not g.music) and "Muted" or g.track_title,
			"center"
		)
	end
end

function Menu.draw(g, l)
	local gfx = G.graphics
	gfx.push()
	gfx.translate(l.margin, l.footer / 2)
	gfx.scale(l.ui, l.ui)
	local t = g.windup or duration
	local slide = progress(t, 0.45, 0.4)
	local panel = progress(t, 0.49, 0.36)
	local hints = progress(t, 1.08, 0.28)
	if g.windup then
		rect(
			-l.margin / l.ui,
			-l.footer / (2 * l.ui),
			l.width / l.ui,
			l.height / l.ui,
			ink,
			155 * (1 - slide)
		)
	end
	if g.menu == "main" then
		draw_clock(g, t, slide, hints)
		if panel > 0 then
			draw_panel(g, t, panel, hints)
		end
		gfx.pop()
		return
	end
	draw_panel(g, t, panel, hints)
	if g.menu == "chapters" and Campaign.chapters[g.selected] then
		local chapter = Campaign.chapters[g.selected]
		Brass.frame(695, 120, 536, 560)
		Brass.title(
			"CHAPTER   /   " .. g.selected .. " OF " .. #Campaign.chapters,
			963,
			156,
			21,
			gold,
			"center"
		)
		Brass.title(chapter.name, 963, 196, 43, ivory, "center", 455)
		Brass.rule(742, 263, 441)
		for i = 1, 2 do
			Brass.title(
				i .. "   /   " .. chapter.maps[i].name,
				963,
				285 + (i - 1) * 42,
				27,
				mint,
				"center"
			)
		end
		P.glow(963, 456, 104, 87, gold, 78)
		Sprites.draw(chapter.kind, 963, 514, 5, nil, Sprites.idle(g.time, 1))
		Brass.title("3   /   Boss squad", 963, 542, 22, gold, "center")
		Brass.title(chapter.squad, 963, 576, 34, ivory, "center")
		Brass.title(chapter.tip, 963, 626, 20, mint, "center", 462)
		gfx.pop()
		return
	end
	if g.menu == "scenarios" and Scenarios[g.selected] then
		preview(g, Scenarios[g.selected])
		gfx.pop()
		return
	end
	draw_clock(g, t, slide, hints)
	gfx.pop()
end
return Menu
