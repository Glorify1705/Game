-- Short, board-space bursts. Derive particle paths from age so camera
-- motion, rendering frequency and gameplay randomness are independent.
local P = require("paint")
local Feedback = {}
local sin, cos = math.sin, math.cos
local mint, gold, cream = 0x63ffde, 0xffb24e, 0xfff4c1
local function emit(g, kind, x, y, color, life, amount)
	if not g.effects then
		return
	end
	local list = g.bursts
	if #list >= 16 then
		table.remove(list, 1)
	end
	list[#list + 1] =
		{ kind = kind, x = x, y = y, color = color, life = life, amount = amount, age = 0 }
end

function Feedback.update(g, dt)
	local list = g.bursts
	for i = #list, 1, -1 do
		local e = list[i]
		e.age = e.age + dt
		if not g.effects or e.age >= e.life then
			table.remove(list, i)
		end
	end
	-- Includes fort recovery, tonics and all partner skills.
	for _, u in ipairs(g.battle.units) do
		if u.hp > u.displayHP then
			emit(g, "heal", u.tile.x, u.tile.y, mint, 0.78, u.hp - u.displayHP)
		end
		u.displayHP = u.hp
	end
end

function Feedback.step(g, m, i)
	local p, nextTile = m.path[i], m.path[i + 1]
	local flying = m.unit.kind == "gun" or m.unit.kind == "turret" or m.unit.kind == "eye"
	local c = flying and mint
		or p.kind == "forest" and 0xa9eb72
		or p.theme == "snow" and 0xd2f6ff
		or 0xffcc84
	emit(g, flying and "jet" or "dust", p.x, p.y, c, 0.38)
	if not nextTile then
		Feedback.focus(g, m.unit)
	end
end

function Feedback.focus(g, u)
	local p = u.tile
	emit(g, "ring", p.x, p.y, u.ally and mint or 0xff8e61, 0.4)
end

function Feedback.cast(g, u)
	local p = u.tile
	emit(g, "cast", p.x, p.y - 44, u.ally and mint or 0xff8359, 0.24)
end

function Feedback.impact(g, shot)
	local target = shot.target
	local x, y = target.tile.x, target.tile.y - 38
	local c = g.battle.active.range == 1 and gold or g.battle.active.ally and mint or 0xff694a
	emit(
		g,
		"spark",
		x,
		y,
		shot.critical and gold or c,
		0.38,
		shot.critical and 27 or shot.angle > 0 and 19 or 13
	)
	if target.hp == 0 then
		emit(g, "break", x, y, c, 0.62, 17)
	end
end

function Feedback.ground(g)
	for _, e in ipairs(g.bursts) do
		local f = e.age / e.life
		local a = 1 - f
		if e.kind == "ring" then
			local r = 25 + 44 * (1 - a * a)
			P.glow(e.x, e.y, r + 10, r * 0.55, e.color, 168 * a)
			P.edge(e.x, e.y, r, r / 2, e.color, 255 * a)
			P.edge(e.x, e.y, r - 3, r / 2 - 1.5, cream, 210 * a)
		elseif e.kind == "dust" or e.kind == "jet" then
			for i = 1, 8 do
				local angle = i * 2.4 + e.x
				local x = e.x + cos(angle) * (12 + f * 37)
				local y = e.y + sin(angle) * (5 + f * 14) - f * (9 + 5 * (i % 4))
				if e.kind == "jet" then
					P.star(x, y, 6 * a, e.color, 240 * a)
				else
					P.oval(x, y, (4 + 12 * f) * a, (3 + 9 * f) * a, e.color, 184 * a)
					P.gem(x, y - 4, 3 * a, 4 * a, cream, 218 * a)
				end
			end
		end
	end
end

function Feedback.draw(g)
	for _, e in ipairs(g.bursts) do
		local f = e.age / e.life
		local a = 1 - f
		local x, y = e.x, e.y
		if e.kind == "heal" then
			P.glow(x, y - 36, 57, 80, mint, 92 * a)
			for i = 1, 7 do
				local u = x + sin(i * 2.4 + f) * 41
				local v = y - 11 - i % 3 * 13 - f * 72
				local r = 4 + 3 * sin(i + f * 4) ^ 2
				P.rect(u - 2, v - r, 4, r * 2, mint, a * 255)
				P.rect(u - r, v - 2, 2 * r, 4, mint, a * 255)
			end
			P.text("+" .. e.amount .. " HP", x, y - 128 - 29 * f, 27, mint, "center")
		elseif e.kind == "cast" then
			for i = 1, 10 do
				local angle = i * 0.628 + f * 2
				P.star(
					x + 59 * a * cos(angle),
					y + 45 * a * sin(angle),
					4 + f * 4,
					e.color,
					230 * a
				)
			end
			P.glow(x, y, 53, 51, e.color, 145 * a)
		elseif e.kind == "spark" or e.kind == "break" then
			for i = 1, e.amount do
				local angle = i * 2.4 + x
				local dx, dy = cos(angle), sin(angle)
				local r = (1 - a * a) * (56 + i * 43 % 57)
				local u = x + r * dx
				local v = y + r * dy * 0.8 + f * f * 46 - f * 26
				if e.kind == "spark" then
					local w = 3 * a
					P.tri(
						u - dy * w,
						v + dx * w,
						u + dy * w,
						v - dx * w,
						u - 30 * dx * a,
						v - 24 * dy * a,
						e.color,
						255 * a
					)
					P.star(u, v, 7 * a, cream, 255 * a)
				else
					P.gem(u, v - f * 65, 6 * a, 10 * a, e.color, 239 * a)
					P.gem(u, v - f * 65, 3 * a, 6 * a, cream, 223 * a)
				end
			end
		end
	end
end
return Feedback
