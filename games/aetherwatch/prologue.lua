local P = require("paint")
local Brass = require("brass")
local gfx = G.graphics
local Prologue = {}
local shots = {
	{
		"The Vigil",
		"In the kingdom of Aster, we buried Ilyon, the last great magician.",
		"To the faithful of the First Light, he was our prophet.",
	},
	{
		"The Occupation",
		"On the eve of his feast, the king of Veyr sent his Iron League",
		"across the border. By dawn they held the tomb.",
	},
	{
		"The Experiment",
		"The League's physicists wound copper coils around his grave.",
		"They meant to draw the magic from his bones.",
	},
	{
		"The Sun Engine",
		"When they closed the circuit, every lamp in Veyr went white.",
		"In Aster, every temple bell began to toll.",
	},
	{
		"The Great Arcane Wars",
		"Our queen declared war to reclaim Ilyon's grave.",
		"I was sixteen. My first class at the Academy started that morning.",
	},
}
local duration = 6
local interludes = {
	[2] = {
		"Graduation",
		"Captain Sen pinned our stars on us as the first shells fell.",
		"We left the academy to cut the copper line feeding Ilyon's tomb.",
	},
	[3] = {
		"The Midnight Freight",
		"One train slipped through the blockade. We followed its blue sparks",
		"through the snow to a signal tower above Frostbite Pass.",
	},
	[4] = {
		"The Glass Sea",
		"The train carried no copper. Its wagons were filled with glass",
		"fused from desert sand by the first pulse of the Sun Engine.",
	},
	[5] = {
		"City of Bells",
		"The bells of Aurelia rang without a hand on the ropes.",
		"The buried copper lines had reached the imperial forum.",
	},
	[6] = {
		"The Broken Crown",
		"The king of Veyr ordered the experiment stopped. His Regent took the crown.",
		"The last royal messengers fled west to Roseglass Keep.",
	},
	[7] = {
		"The Last Hymn",
		"In the cathedral vaults, the Iron Choir tuned the coils to a funeral hymn.",
		"Every note drew another spark from the prophet's bones.",
	},
	[8] = {
		"The Second Circuit",
		"We silenced the choir. The Regent wired the city itself to the tomb.",
		"To free Ilyon we would have to put out every light in Veyr.",
	},
	[9] = {
		"First Light",
		"When we cut the final wire, the stars returned above the capital.",
		"At dawn, cadets from both kingdoms stood watch at Ilyon's grave.",
	},
}

local function terrace(t, ending)
	local x = 290 - t * 21
	P.rect(0, 542, 1280, 96, 0x161227)
	P.rect(0, 542, 1280, 6, 0xd49b58)
	for i = 0, 10 do
		local u = x - 300 + i * 146
		P.rect(u, 560, 138, 78, 0x34223b)
		P.gem(u + 69, 600, 32, 35, 0x17152b)
		P.gem(u + 69, 600, 9, 14, 0xa8604a)
	end
	local pole = x + 472
	P.rect(pole, 125, 8, 420, 0xf6be72)
	P.gem(pole + 4, 113, 13, 26, 0xffdb91)
	for i = 0, 75 do
		local y = 141 + math.sin(i * 0.1 - 4 * t) * i * 0.22
		P.rect(pole + 8 + 4 * i, y, 5, 155 - i * 0.65, ending and 0xeac991 or 0x953451)
		P.rect(pole + 8 + 4 * i, y + 148 - i * 0.65, 5, 6, 0xffbd61)
		P.rect(
			pole + 8 + 4 * i,
			y,
			5,
			152 - i * 0.65,
			0x260d29,
			45 + 42 * math.cos(i * 0.1 - 4 * t)
		)
	end
	local sprites = require("sprites")
	for i, kind in ipairs({ ending and "duelist" or "lance", ending and "guard" or "scholar" }) do
		sprites.draw(kind, x + (i - 1) * 314, 541, 9, nil, sprites.idle(t, i), i == 2)
	end
end

local function train(t)
	P.rect(0, 500, 1280, 31, 0x100e21)
	for i = 0, 7 do
		local x = i * 286 + (t * 405) % 286 - 572
		P.rect(x, 353, 279, 128, 0x16152c)
		Brass.gradient(x + 3, 363, 273, 89, 0x64374b, 0x251f38)
		P.rect(x, 450, 279, 6, 0xffad67)
		for j = 0, 5 do
			local w = x + j * 44 + 12
			P.rect(w, 377, 33, 47, 0x120d23)
			P.rect(w + 4, 381, 25, 39, 0xffbb6c)
			P.glow(w + 16, 401, 39, 58, 0xff8225, 70)
		end
		for j = 0, 1 do
			Brass.gear(x + 44 + j * 188, 481, 24, t * 12, 12)
		end
	end
	for i = 0, 2 do
		local x = i * 820 - ((t * 224) % 820)
		P.rect(x, 38, 36, 600, 0x121024)
		P.rect(x + 32, 38, 5, 600, 0x693142)
	end
end
function Prologue.finished(game, dt)
	game.reel = game.reel + dt
	return game.reel >= (game.stage == 1 and #shots * duration or duration)
end
function Prologue.prepare(game)
	local t = game.reel
	local stage = game.stage

	local offset = ({ 0, 0, 24, 0, 24, 6, 12, 18, 0 })[stage]
	if stage ~= 2 and stage ~= 4 then
		if not game.vault then
			game.vault = gfx.new_canvas(1280, 600)
		end
		gfx.set_canvas(game.vault)
		gfx.set_blend_mode("replace")
		gfx.attach_shader("reliquary.frag")
		gfx.send_uniform("reel", t + offset)
		P.rect(0, 0, 1280, 600, 0xffffff)
		gfx.attach_shader()
		gfx.set_canvas()
	end
end

function Prologue.draw(game, l)
	local t, stage = game.reel, game.stage
	local shot = interludes[stage] or shots[math.floor(t / duration) + 1]
	gfx.set_blend_mode("alpha")
	P.rect(0, 0, l.width, l.height, 0x070611)
	gfx.push()
	gfx.translate(l.margin, l.footer / 2)
	gfx.scale(l.ui, l.ui)
	gfx.set_color("white")
	if stage == 2 or stage == 4 then
		gfx.draw_canvas(game.sky, -t * 9, 0, 0, 1350, 738)
		P.rect(0, 0, 1280, 38, 0x070611)
		P.rect(0, 638, 1280, 162, 0x070611)
	else
		gfx.draw_canvas(game.vault, 0, 38, 0, 1280, 600)
	end
	if stage == 2 or stage == 9 then
		terrace(t, stage == 9)
	elseif stage == 5 then
		for i = 1, 4 do
			local x = 220 * i - 120 + t * 45
			local y = 518 + 13 * math.sin(t + i)
			P.glow(x, y, 163, 131, 0xff5d28, 112)
			for j = 1, 8 do
				local h = (t * 134 + j * 71) % 174
				P.glow(x + math.sin(j * 5 + t) * 48, y - h, 48, 64, 0xff7625, 172 - h * 0.9)
			end
		end
	elseif stage == 3 then
		P.rect(0, 38, 1280, 600, 0x102453, 142)
		train(t)
	elseif stage == 4 then
		P.rect(0, 38, 1280, 600, 0xe98338, 102)
		for i = 1, 5 do
			local y = 364 + i * 57
			local x = 640 + 510 * math.cos(i * 4) - t * i * 10
			P.oval(x, y, 1100, 102, ({ 0xf2b779, 0xd58155, 0xad5240, 0x733147, 0x3d2440 })[i])
		end
		for i = 1, 14 do
			local x = (i * 719 - t * 66) % 1500 - 100
			local h = 35 + i * 11
			P.gem(x, 550, 0.22 * h, h, 0x431f3b)
			P.tri(x, 550 - h, x + 0.22 * h, 550, x, 550 + h, 0xffb575)
		end
		P.rect(0, 638, 1280, 162, 0x070611)
	elseif stage == 6 then
		P.rect(0, 38, 1280, 600, 0x580c26, 110)
		for i = -2, 2 do
			local x = 640 + i * 73
			local h = 156 - 38 * math.abs(i)
			local y = 416 + t * 13
			P.tri(x - 44, y, x + 44, y, x, y - h, 0xe7a04d)
			P.gem(x, y - h, 14, 26, 0xffdd72)
			P.gem(x, y - h + 1, 10, 19, 0x922134)
		end
		P.rect(450, 416 + t * 13, 380, 22, 0xfac460)
	elseif stage == 7 then
		for i = 1, 5 do
			local r = 34 + (i * 44 + t * 45) % 227
			P.ring(640, 324, r, 0xb7ffed, 180 - r * 0.6)
		end
		for i = 1, 5 do
			require("sprites").draw(
				"scholar",
				120 + i * 174,
				602 + 18 * math.cos(i + t),
				5,
				nil,
				nil,
				i > 3
			)
		end
	elseif stage == 8 then
		for _, sign in ipairs({ -1, 1 }) do
			Brass.gear(640 + sign * (510 + t * 21), 520, 182, sign * t * 0.35, 30)
		end
	end
	for i = 1, 32 do
		local x = (i * 853 + t * (5 + i % 22)) % 1280
		local y = 620 - (i * 113 + t * (14 + i % 33)) % 560
		local r = 1 + i % 3
		P.glow(x, y, r * 3, r * 3, 0xffac46, 84)
		P.dot(x, y, r * 0.57, 0xffde84, 150 + 90 * math.sin(t * 2 + i))
	end
	P.rect(0, 638, 1280, 2, 0xb8763d)
	P.gem(640, 639, 12, 5, 0xffc16e)
	Brass.title(shot[1], 640, 654, 32, 0xffc16e, "center")
	Brass.title(shot[2], 640, 699, 28, 0xffedcc, "center", 1190)
	Brass.title(shot[3], 640, 736, 28, 0xffedcc, "center", 1190)
	local phase = t % duration
	P.rect(
		0,
		38,
		1280,
		762,
		0x070611,
		255 * math.max(0, 1 - math.min(phase, duration - phase) * 2.6)
	)
	Brass.key("Space", 1254, 5, 0xffcc86, "Skip film", "right")
	gfx.pop()
end
return Prologue
