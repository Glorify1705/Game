local Brass = require("brass")
local P = require("paint")
local Sprites = require("sprites")
local Elements = require("elements")
local gfx = G.graphics
local Farewell = { duration = 2.8 }
local lines = {
	monk = "Keep your guard up. Both hands.",
	chemist = "The blue vial is for you.",
	dragoon = "I saw the sea from up there.",
	slinger = "One round left. Make it count.",
	chrono = "Just one more minute.",

	lance = "Tell Mira I still owe her that pastry.",
	mage = "Leave the ward lamps on. They'll need the light.",
	ward = "Shield spent. The line is yours.",
	turret = "I can see the academy from up here.",
	rider = "Take my horse. She knows the way home.",
	sun = "Just a little longer. I can hold the dawn.",
}

function Farewell.draw(g, l)
	local scene = g.farewell
	local u = scene.unit
	local t = g.effects and scene.age or 1
	local color = Elements.color[u.element]
	local ink, gold = 0x100d20, 0xffdc91
	local academy = g.arena.academy
	local edge = math.min(t, Farewell.duration - t)
	if edge < 0.1 then
		P.rect(0, 0, l.width, l.height, ink, 255 * edge / 0.1)
		return
	end
	local fade = math.min(1, (edge - 0.1) / 0.15)
	P.rect(0, 0, l.width, l.height, ink, 216)
	gfx.push()
	gfx.translate(l.width / 2, l.height / 2)
	gfx.scale(l.ui, l.ui)
	gfx.translate(-640, -400)
	local drift = math.exp(-5 * t)
	local x, y = 358 - 110 * drift, 467
	Brass.gradient(-l.width / l.ui, 174, 1280 + l.width / l.ui, 626, 0x19142f, 0x39223c)
	P.glow(x, 395, 378, 288, color, 125)
	Brass.gear(x, 395, 189, -0.16 * t, 28)
	P.glow(x, 395, 163, 170, color, 154)
	P.oval(x, y + 18, 121, 18, ink, 180)
	Sprites.draw(u.kind, x, y + 9 * t, 8, math.max(0, 0.4 - t * 2))
	for i = 1, 52 do
		local r = (i * 61 + t * (32 + i % 5 * 12)) % 420
		local px = x + (i * 117 % 520) - 260 + 24 * math.sin(t + i)
		P.star(px, 605 - r, 1 + i % 5, color, 186 * math.sin(r * math.pi / 420))
	end
	Brass.rule(0, 174, 1280)
	Brass.rule(0, 625, 1280)
	local left = 605 + 95 * drift
	Brass.title(academy and "OUT OF THE DRILL" or "FALLEN IN BATTLE", left, 275, 23, color)
	Brass.title(u.name, left, 312, 63, gold)
	Brass.rule(left, 412, 550)
	local words = academy and "You got me. Finish the drill for both of us." or lines[u.kind]
	Brass.title('"' .. words .. '"', left, 445, 28, 0xffedcc, nil, 570)
	if not academy then
		P.text("Lost for the rest of this run", left, 510, 21, color)
	end
	P.text("Click or press Space to continue", 640, 677, 19, 0xc8b9cf, "center")
	gfx.pop()
	if fade < 1 then
		P.rect(0, 0, l.width, l.height, ink, 255 * (1 - fade))
	end
end
return Farewell
