local Brass = require("brass")
local Campaign = require("campaign")
local Sprites = require("sprites")
local P = require("paint")
local gfx = G.graphics
local Dialogue = {}

local cast = { Vela = "lance", Orin = "mage", Mira = "duelist", Tavi = "scholar", Sen = "duelist" }
-- The first speaker stands on the left, the second on the right.
local scenes = {
	{
		"Mira",
		"Vela",
		"You still owe me a pastry for yesterday's match.",
		"Double or nothing. You and Tavi against Orin and me.",
		"Done. And Vela? The gold tiles work for both teams.",
	},
	{
		"Sen",
		"Vela",
		"See that smoke beyond the foundry? My brother works that shift.",
		"Then we take the bridge on foot. Tell the guns to hold.",
		"I already did. I wanted to hear you give the order.",
	},
	{
		"Orin",
		"Vela",
		"That courier has my scarf. I gave it to a boy on the last train.",
		"Can you catch him before he crosses the river?",
		"If you keep their gunners busy. I want to know where that train went.",
	},
	{
		"Tavi",
		"Orin",
		"Put your ear to the glass. What do you hear?",
		"The academy bell. We're three hundred miles from home.",
		"Every shard rings at once. Imagine what a whole desert could do.",
	},
	{
		"Vela",
		"Mira",
		"The caravan has room for twelve more. How many are left?",
		"Thirteen. Give my seat to the little girl with the red boots.",
		"Give her mine. We'll walk together.",
	},
	{
		"Mira",
		"Vela",
		"The Regent's men have the king's seal. How do we spot the real messengers?",
		"Ask them where we buried the academy bell.",
		"We never buried it. Oh. I'll take the west gate.",
	},
	{
		"Orin",
		"Tavi",
		"I know that hymn. My mother sang it when we lit a candle for Ilyon.",
		"Listen to the last measure. They've cut out the rest.",
		"The silence between verses? That's when we break the circuit.",
	},
	{
		"Vela",
		"Orin",
		"When the engine stops, the city goes dark. Are the ward lamps ready?",
		"Mira has a candle in every window from the forum to the rail yard.",
		"Then let's give the old man his sleep.",
	},
}
local gold, cream, mint = 0xffc16e, 0xffedcc, 0x71ffdd
function Dialogue.start(g)
	local scene = scenes[g.stage]
	-- The academy officers take over briefings from fallen graduates.
	local speakers = { scene[1], scene[2] }
	for i, name in ipairs(speakers) do
		if name == "Vela" and g.run.fallen[1] then
			speakers[i] = "Tavi"
		elseif name == "Orin" and g.run.fallen[2] then
			speakers[i] = "Sen"
		end
	end
	local opening
	if g.run.fallen[2] then
		opening = ({
			[3] = "That courier has Orin's scarf. He gave it to a boy on the last train.",
			[4] = "Orin said the glass could sing. Put your ear to it.",
			[7] = "I know that hymn. Orin used to hum it on watch.",
		})[g.stage]
	end
	g.dialogue = { line = 1, age = 0, speakers = speakers, opening = opening }
end

function Dialogue.advance(g, dt, advance, skip)
	local d = g.dialogue
	d.age = d.age + dt
	if skip or advance and d.line == #scenes[g.stage] - 2 then
		return true
	end
	if advance then
		d.line = d.line + 1
		d.age = 0
		Brass.press("conversation")
	end
	return false
end

function Dialogue.draw(g, l)
	local d = g.dialogue
	local scene = scenes[g.stage]
	local speaker = (d.line - 1) % 2 + 1
	local rise = g.effects and (1 - math.min(1, d.age / 0.24)) ^ 3 or 0
	P.rect(0, 0, l.width, l.height, 0x120e21, 98)
	gfx.push()
	gfx.translate(l.margin, l.footer / 2)
	gfx.scale(l.ui, l.ui)
	Brass.title("CHAPTER   /   0" .. g.stage, 640, 76, 22, gold, "center")
	Brass.title(Campaign.chapters[g.stage].name, 640, 109, 55, cream, "center")
	Brass.rule(348, 196, 584)
	for i = 1, 2 do
		local active = i == speaker
		local x = 640 + (i == 1 and -211 or 211)
		local focus = active and 1 - rise or (d.line > 1 and rise or 0)
		local y = 482
		local tint = i == 1 and mint or gold
		P.oval(x, 485, 146, 22, 0x100e21)
		P.oval(x, 484, 140, 19, active and tint or 0x675066)
		P.oval(x, 480, 135, 17, 0x242139)
		P.glow(x, 370, 209, 200, tint, 91 * focus)
		Sprites.draw(cast[d.speakers[i]], x, y, 7 + 2 * focus, nil, Sprites.idle(g.time, i), i == 2)
		if active then
			P.gem(x, 216 + rise * 12, 10, 14, tint)
			P.star(x, 216 + rise * 12, 6, cream)
		end
	end
	Brass.frame(91, 515, 1098, 212)
	local tint = speaker == 1 and mint or gold
	Brass.title(d.speakers[speaker], 136, 540, 34, tint)
	Brass.title(d.line .. " / " .. (#scene - 2), 1140, 548, 22, gold, "right")
	Brass.title(
		d.line == 1 and d.opening or scene[d.line + 2],
		136,
		587 + rise * 9,
		29,
		cream,
		nil,
		1000
	)
	Brass.rule(135, 644, 1008)
	Brass.key("Space", 136, 664, gold, "Skip dialogue")
	Brass.key("Enter", 1142, 664, tint, "or click to continue", "right")
	gfx.pop()
end
return Dialogue
