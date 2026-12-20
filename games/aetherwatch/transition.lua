local Cues = require("cues")
local P = require("paint")
local Brass = require("brass")
local gfx = G.graphics
local Transition = {}
local gold, ink, mint = 0xffc16e, 0x100e21, 0x71ffdd
-- Seconds before and after the screen change.
local times = {
	deploy = { 0.26, 0.48 },
	leave = { 0.25, 0.32 },
	fade = { 0.13, 0.19 },
	reveal = { 0, 0.26 },
	open = { 0.20, 0.36 },
	keep = { 0.24, 0.22 },
	reroll = { 0.14, 0.21 },
	hire = { 0.12, 0.19 },
}
local function ease(t)
	t = math.min(1, math.max(0, t))
	return t * t * (3 - 2 * t)
end

function Transition.start(g, kind, commit, selected)
	if kind == "deploy" then
		Cues.play("deploy")
	end
	if not g.effects then
		return commit()
	end
	local timing = times[kind]
	g.transition = {
		kind = kind,
		age = 0,
		cut = timing[1],
		duration = timing[1] + timing[2],
		commit = commit,
		selected = selected,
	}
	g.hot = nil
	if timing[1] == 0 then
		Transition.update(g, 0)
	end
end

-- Block input until the new view settles. A slow frame can cross both boundaries.
function Transition.update(g, dt)
	local t = g.transition
	t.age = t.age + dt
	if t.commit and t.age >= t.cut then
		local commit = t.commit
		t.commit = nil
		commit()
		g.hot = nil
	end
	if t.age >= t.duration then
		g.transition = nil
	end
end

local function curtain(l, t)
	local closing = t.age < t.cut
	local amount = closing and ease(t.age / t.cut)
		or 1 - ease((t.age - t.cut) / (t.duration - t.cut))
	local w, h = l.width, l.height
	local edge = math.min(h / 2, (h / 2 + 65 * l.ui) * amount)
	P.rect(0, 0, w, h, ink, 138 * amount)
	for _, sign in ipairs({ -1, 1 }) do
		local y = sign == 1 and 0 or h - edge
		local seam = sign == 1 and edge or h - edge
		Brass.gradient(0, y, w, edge, 0x321e35, ink)
		for j = 0, 23 do
			local x = j * w / 24
			P.rect(x, y, w / 48, edge, 0x895272, 30)
			P.rect(x, y, 2, edge, 0x060610, 122)
		end
		local lip = sign == 1 and seam - 8 * l.ui or seam
		P.rect(0, lip, w, 8 * l.ui, 0x995838)
		P.rect(0, lip + 3 * l.ui, w, 2 * l.ui, gold)
		for j = 1, 11 do
			local x = j * w / 12
			P.gem(x, lip + 4 * l.ui, 14 * l.ui, 9 * l.ui, gold)
			P.gem(x, lip + 4 * l.ui, 10 * l.ui, 6 * l.ui, ink)
		end
	end
	local a = ease((amount - 0.78) / 0.22)
	if a > 0 then
		gfx.push()
		gfx.translate(w / 2, h / 2)
		gfx.scale(l.ui * a, l.ui * a)
		P.glow(0, 0, 192, 117, gold, 72)
		Brass.gear(0, 0, 70, t.age * 2, 22)
		P.gem(0, 0, 24, 40, gold)
		P.gem(0, 0, 19, 34, mint)
		P.star(0, 0, 14, 0xfff2c5)
		gfx.pop()
	end
end

-- The outgoing offer rises, then the new cards unfold in sequence.
function Transition.card(t, b)
	local x, y = b.x + b.w / 2, b.y + b.h / 2
	gfx.push()
	if not t or not b.card then
		return
	end
	local opening = t.kind == "open" or t.kind == "keep" or t.kind == "reroll"
	if not opening and t.kind ~= "hire" then
		return
	end
	local before = t.age < t.cut
	local selected = before and b.id == t.selected
	local progress = before and t.age / t.cut or (t.age - t.cut) / (t.duration - t.cut)
	local p = before and ease(progress) or 1 - ease((progress - (b.id - 1) * 0.085) / 0.74)
	local sx, sy, dy = 1, 1, 0
	if selected then
		sx = 1 + 0.07 * math.sin(progress * math.pi)
		sy = sx
		dy = -18 * math.sin(progress * math.pi)
	elseif opening then
		sx = math.max(0.012, 1 - p)
		sy = 1 - 0.16 * p
		dy = 32 * p
	end
	gfx.translate(x, y + dy)
	gfx.scale(sx, sy)
	gfx.translate(-x, -y)
	if selected then
		P.glow(x, y, b.w * 0.85, b.h * 0.85, gold, 205 * p)
	end
end

function Transition.draw(g, l)
	local t = g.transition
	if not t then
		return
	end
	if t.kind == "deploy" or t.kind == "leave" then
		return curtain(l, t)
	end
	local before = t.age < t.cut
	local p = before and t.age / t.cut or (t.age - t.cut) / (t.duration - t.cut)
	local opacity = before and ease(p) or 1 - ease(p)
	if t.kind == "fade" or t.kind == "reveal" then
		P.rect(0, 0, l.width, l.height, ink, 255 * opacity)
		return
	end
	gfx.push()
	gfx.translate(l.margin, l.footer / 2)
	gfx.scale(l.ui, l.ui)
	local keep = t.kind == "keep"
	local x = keep and 272 + (t.selected - 1) * 366
		or type(t.selected) == "number" and 227 + (t.selected - 1) * 276
		or 640
	if t.kind ~= "hire" then
		P.rect(72, 175, 1136, 385, ink, 235 * opacity)
	end
	if t.kind ~= "reroll" then
		local tint = keep and mint or gold
		P.glow(x, 355, 160, 164, tint, 206 * opacity)
		for i = 1, 24 do
			local angle = i * math.pi / 12
			local r = before and 131 * (1 - p) or 170 * p
			P.star(
				x + math.cos(angle) * r,
				355 + math.sin(angle) * r,
				opacity * (4 + i % 6),
				tint,
				245 * opacity
			)
		end
	end
	gfx.pop()
end
return Transition
