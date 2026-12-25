local Classes = require("classes")
local Elements = require("elements")
local Facing = require("facing")
local Fort = require("fort")
local Landmarks = require("landmarks")
local Campaign = require("campaign")
local Terrain = require("terrain")
local P = require("paint")
local Sprites = require("sprites")
local Feedback = require("feedback")
local Field = {}
local rect, oval, line, tri, dot, gem, edge, quad =
	P.rect, P.oval, P.line, P.tri, P.dot, P.gem, P.edge, P.quad
local INK, GOLD, LIGHT, MINT = 0x211b34, 0xe9a856, 0xffdf91, 0x62f9de
local sin, cos = math.sin, math.cos

-- Stone blocks above brass ribs. The last row and column expose the
-- mechanisms that hold this part of the foundry aloft.
local function wall(p, side)
	local x, y = p.x, p.y + (p.foundation or 0)
	local outer = (side == 1 and p.edgeRight) or (side == -1 and p.edgeLeft)
	local h = outer and 90 + p.z * 22 or 28
	local function band(a, b, c)
		quad(x, y + 32 + a, x + 64 * side, y + a, x + 64 * side, y + b, x, y + 32 + b, c)
	end
	band(0, h, INK)
	band(1, 14, side == 1 and 0x584562 or 0x73647a)
	band(14, 18, side == 1 and 0x976044 or 0xe29957)
	band(18, h - 5, side == 1 and 0x34304b or 0x463a56)
	if outer then
		band(h - 18, h - 15, 0xa26147)
		for i = 0, 2 do
			local u, v = x + (9 + i * 21) * side, y + 28 - i * 10.5
			rect(u - 5, v + 23, 10, h - 47, INK)
			rect(u - 3, v + 24, 6, h - 50, 0x96604e)
			rect(u - 3, v + 24, 2, h - 50, 0xffba61)
			rect(u - 5, v + 30, 10, 4, 0xc47a49)
		end
		local u = x + 32 * side
		gem(u, y + 62, 13, 19, INK)
		gem(u, y + 62, 10, 15, GOLD)
		gem(u, y + 62, 7, 11, 0x54394d)
		gem(u, y + 62, 4, 8, MINT)
	end
end

local function tile(p)
	local x, y = p.x, p.y + (p.foundation or 0)
	wall(p, -1)
	wall(p, 1)
	gem(x, y, 64, 32, INK)
	Terrain.surface(p, y)
end

local function rune(x, y, t)
	gem(x, y, 49, 24, 0x39304e)
	edge(x, y, 46, 23, GOLD)
	oval(x, y, 31, 16, 0xb37948)
	oval(x, y, 28, 14, 0x183e54)
	oval(x, y, 26, 13, MINT)
	oval(x, y, 24, 12, 0x21445c)
	for i = 1, 4 do
		local a = t * 0.8 + i * math.pi / 2
		gem(x + 26 * cos(a), y + 13 * sin(a), 4, 3, LIGHT)
	end
	gem(x, y, 16, 10, MINT)
	gem(x, y, 10, 6, 0x183646)
	gem(x, y, 6, 4, 0xe8ffff)
	oval(x, y, 40, 20, MINT, 35 + 15 * sin(t * 3))
end

local function tower(x, y, t)
	oval(x + 3, y, 43, 19, INK, 110)
	oval(x, y, 31, 14, INK)
	rect(x - 31, y - 20, 62, 20, INK)
	oval(x, y - 4, 30, 13, GOLD)
	rect(x - 29, y - 23, 58, 20, 0x844444)
	oval(x, y - 7, 29, 12, 0x894844)
	for i = -2, 2 do
		rect(x + i * 11 - 2, y - 19, 5, 19 - math.abs(i) * 2, 0xd77e39)
		rect(x + i * 11 - 2, y - 15, 2, 15 - math.abs(i) * 2, 0xffca66)
	end
	oval(x, y - 20, 32, 15, INK)
	oval(x, y - 22, 30, 13, GOLD)
	oval(x, y - 23, 25, 11, 0x80423c)
	oval(x, y - 23, 21, 9, INK)
	oval(x, y - 23, 16, 6, MINT)
	for _, s in ipairs({ -1, 1 }) do
		rect(x + s * 22 - 4, y - 52, 8, 32, INK)
		rect(x + s * 22 - 2, y - 52, 4, 31, GOLD)
		gem(x + s * 22, y - 53, 6, 12, 0x944f3e)
		gem(x + s * 22, y - 54, 4, 10, LIGHT)
	end
	local v = y - 61 + sin(t * 2 + x) * 4
	P.glow(x, v, 48, 56, 0x36f3ff, 98 + 22 * sin(t * 3 + x))
	gem(x, v, 18, 33, INK)
	gem(x, v, 15, 30, 0x15acbb)
	tri(x, v - 30, x - 15, v, x, v + 6, 0x85fff3)
	tri(x, v - 30, x, v + 6, x + 15, v, 0x3de4d8)
	tri(x, v + 30, x, v + 6, x + 15, v, 0x1673ad)
	line(x - 15, v, x, v - 30, 0xffffff)
	P.star(x - 6, v - 6, 6, 0xffffff)
	for i = 1, 3 do
		local a = t + i * 2.1
		gem(x + 20 * cos(a), v + 22 * sin(a), 2, 4, MINT)
	end
end

function Field.position(game, u)
	local m = game.motion
	if m and m.unit == u then
		local d = math.min(#m.path - 1.0001, m.age / m.step)
		local n = math.floor(d) + 1
		local a, b = m.path[n], m.path[n + 1]
		local f = d % 1
		return a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f, d, b.x < a.x
	end
	return u.tile.x, u.tile.y
end

-- A two-tone pointer on the front edge of the unit's footprint.
local function pointer(x, y, dir, color)
	local sx, sy = Facing.screen(dir)
	local function arrow(r, w, c)
		local a, b = x + sx * r, y + sy * r / 2
		P.tri(a, b, a - sx * w * 2.1, b + sy * w * 0.32, a - sx * w * 0.45, b - sy * w * 1.54, c)
	end
	arrow(54, 14, INK)
	arrow(50, 10, color)
	arrow(45, 5, 0xfff6d8)
end

local function piece(game, u)
	local x, y, travel, left = Field.position(game, u)
	local t = game.time
	if u.air then
		P.ring(x, y, 22, GOLD, 220)
		P.text("Airborne", x, y - 36, 20, GOLD, "center")
		return
	end
	if u.disrupted or u.ward then
		P.text(u.ward and "Ward" or "Disrupted", x, y - 119, 19, MINT, "center")
	elseif u.rooted or u.haste then
		P.text(u.rooted and "Stasis" or "Haste", x, y - 119, 19, MINT, "center")
	end
	local active = u == game.battle.active and not game.battle.outcome
	local color = u.owner == 2 and 0xffcf75 or u.ally and MINT or 0xff625a
	P.glow(x + 16, y + 8, 49, 19, 0x120e28, 154)
	oval(x, y + 4, 32, 13, INK, 150)
	oval(x, y, 28, 11, INK)
	oval(x, y - 1, 26, 10, u.done and 0x83728a or color)
	oval(x, y - 1, 22, 8, 0x3a3049)
	if active and game.shot and game.shot.ability and u.kind == "dragoon" then
		local height = math.min(1, game.shot.age / 0.22)
		if game.shot.resolved then
			height = math.max(0, 1 - (game.shot.age - 0.22) / 0.17)
		end
		y = y - 185 * height * height
		if game.effects then
			P.glow(x, y, 28, 48, MINT, 190)
		end
	elseif active and game.shot and u.range == 1 then
		local target = game.shot.target.tile
		local lunge = 0.45 * sin(math.pi * math.min(1, game.shot.age / 0.44))
		x = x + (target.x - x) * lunge
		y = y + (target.y - y) * lunge
	end
	local flying = u.kind == "gun" or u.kind == "turret" or u.kind == "eye"
	local frame = Sprites.idle(t, u.id * 0.37)
	local lift = 0
	if travel then
		frame = 7 + math.floor(travel * 4) % 8
		local beat = travel % 1
		lift = 4 * sin(beat * math.pi)
	else
		left = Facing.left(u.facing)
		if active and game.shot and game.shot.age < 0.44 then
			left = Facing.left(Facing.toward(u.tile, game.shot.target.tile))
		end
	end
	if flying then
		lift = 10 + 4 * sin(t * 3.8 + u.id) + (travel and 5 or 0)
		if game.effects then
			P.glow(x, y - 5, 19, 13, color, 110 + 40 * sin(t * 20))
		end
	end
	if u.monster and game.effects then
		local tint = Elements.color[u.element]
		P.glow(x, y - 37 - lift, 60, 52, tint, 100 + 28 * sin(5 * t))
		for i = 1, 5 do
			local f = (t * 0.8 + i * 0.21) % 1
			P.star(x + 38 * sin(i * 4 + f), y - lift - 74 * f, 4, tint, 200 * sin(f * math.pi))
		end
	end
	local flash = 0
	if game.effects and game.shot and game.shot.target == u and game.shot.amount then
		flash = math.max(0, 1 - (game.shot.age - 0.22) / 0.14)
		local a = game.battle.active.tile
		local dx, dy = x - a.x, y - a.y
		local recoil = 14 * sin(flash * math.pi) / math.max(1, math.sqrt(dx * dx + dy * dy))
		x, y = x + dx * recoil, y + dy * recoil
	end
	Sprites.draw(u.kind, x, y + 3 - lift, 3, flash, frame, left)
	if not travel then
		pointer(u.tile.x, u.tile.y, u.facing, color)
	end
	local w = math.min(90, u.max_hp * 6)
	local v = y - (flying and 105 or 91)
	rect(x - w / 2 - 3, v - 3, w + 5, 11, INK)
	if u.max_hp > 15 then
		rect(x - w / 2, v, w, 5, 0x584458)
		rect(x - w / 2, v, w * u.hp / u.max_hp, 5, color)
	else
		for i = 1, u.max_hp do
			rect(x - w / 2 + (i - 1) * 6, v, 5, 5, i <= u.hp and color or 0x584458)
		end
	end
	if u.trait then
		local cx = x + w / 2 + 16
		P.dot(cx, v + 2, 15, INK)
		P.rect(cx - 9, v + 4, 18, 4, GOLD)
		for j = -1, 1 do
			tri(
				cx + j * 7 - 4,
				v + 3,
				cx + j * 7 + 4,
				v + 3,
				cx + j * 9,
				v - (j == 0 and 10 or 6),
				GOLD
			)
		end
	elseif u.priority then
		gem(x + u.max_hp * 3 + 13, v + 2, 10, 13, INK)
		P.star(x + u.max_hp * 3 + 13, v + 2, 9, GOLD)
	end
	if active then
		v = v - 17 + 3 * sin(t * 4)
		tri(x - 11, v - 6, x, v + 9, x + 11, v - 6, INK)
		tri(x - 8, v - 5, x, v + 6, x + 8, v - 5, LIGHT)
		gem(x, v - 9, 5, 5, LIGHT)
	end
end

function Field.terrain(game)
	local b = game.battle
	for _, p in ipairs(b.order) do
		tile(p)
		Terrain.light(b, p)
	end
	for _, p in ipairs(b.order) do
		Terrain.shadow(b, p)
	end
	for _, p in ipairs(b.forts) do
		Fort.foundation(p)
	end
end

local function highlights(game)
	local b = game.battle
	local enabled = game:ready()
	local goal = Campaign.lesson(b)
	for _, p in ipairs(b.cells) do
		local x, y = p.x, p.y
		if enabled and (not goal or goal == p) and game.moves[p] then
			gem(x, y, 60, 30, 0x089cdd, 156)
			edge(x, y, 59, 29, 0x93fff1)
			gem(x, y, 5, 3, 0xbefff4)
		end
		if enabled and game.ability then
			if Classes.valid(b, game.ability, p.unit) then
				gem(x, y, 60, 30, p.unit.ally and MINT or GOLD, 165)
				edge(x, y, 59, 29, LIGHT)
			end
		elseif enabled and (not goal or goal == p) and b:damage(b.active, p.unit) then
			gem(x, y, 60, 30, 0xe73259, 145)
			edge(x, y, 58, 29, 0xff9c80)
		end
		if p.unit == b.active and not b.outcome then
			gem(x, y, 61, 30, 0xfbbb59, 96)
			edge(x, y, 60, 30, LIGHT)
			edge(x, y, 56, 28, LIGHT)
		end
	end
end

-- Shared by fixed-tick trail sampling and the visible tip.
function Field.shot_position(game)
	local u = game.battle.active
	local a, v = u.tile, game.shot.target.tile
	local f = math.min(1, game.shot.age / 0.22)
	if u.range == 1 then
		return v.x - 32 + 64 * f, v.y - 72 + 62 * f
	end
	return a.x + (v.x - a.x) * f, a.y - 42 + (v.y - a.y) * f - 35 * sin(f * math.pi)
end

function Field.draw(game)
	local b, t = game.battle, game.time
	highlights(game)
	for _, p in ipairs(b.cells) do
		if p.rune then
			rune(p.x, p.y, t)
			if game.effects then
				P.glow(p.x, p.y, 78, 37, MINT, 45 + 24 * sin(t * 3 + p.c))
			end
		end
	end
	if game:ready() and game.hover then
		local p = game.hover
		edge(p.x, p.y, 62, 31, 0xffffff)
		edge(p.x, p.y, 60, 30, 0xffffff)
		-- Preview who would be in range after the proposed move.
		if game.moves[p] then
			for _, u in ipairs(b.units) do
				if b:damage(b.active, u, p) then
					edge(u.tile.x, u.tile.y, 60, 30, 0xff6d6b)
					edge(u.tile.x, u.tile.y, 56, 28, 0xff6d6b)
				end
			end
		end
		while game.moves[p] do
			local q = game.moves[p]
			line(p.x, p.y, q.x, q.y, LIGHT)
			if game.effects then
				local f = t * 2.4 % 1
				local x, y = q.x + (p.x - q.x) * f, q.y + (p.y - q.y) * f
				P.glow(x, y, 19, 10, LIGHT, 195)
				gem(x, y, 7, 4, 0xfff7d3)
			end
			gem(p.x, p.y, 6, 4, LIGHT)
			p = q
		end
	end
	if game.effects then
		Feedback.ground(game)
	end
	for _, p in ipairs(b.order) do
		local behind = b:cell(p.c - 1, p.r - 1)
		if p.kind == "fort" then
			local compact = p.unit
				or game.hover == p
				or game.moves[p]
				or (
					behind
					and (
						behind.unit
						or behind == game.hover
						or game.moves[behind]
						or behind == b.banner
						or behind.kind == "shop"
					)
				)
			local right = b:cell(p.c + 1, p.r)
			Fort.draw(p, compact, right and right.unit)
		elseif p.kind == "village" or p.kind == "forest" or p.kind == "shop" then
			Terrain.landmark(
				p,
				p.unit
					or p.inFrontOfFort
					or (p.kind ~= "shop" and (game.hover == p or game.moves[p]))
					or (
						behind
						and (
							behind.unit
							or behind.tower
							or behind.kind == "shop"
							or behind == game.hover
						)
					)
			)
		end
		if p.tower then
			local far = b:cell(p.c - 2, p.r - 2)
			local compact = behind
					and (behind.unit or behind == game.hover or game.moves[behind] or behind == b.banner)
				or far and far.unit
			if p.landmark and (not compact or p.inFrontOfFort) then
				Landmarks.draw(p, p.inFrontOfFort)
			elseif compact or p.inFrontOfFort then
				oval(p.x, p.y, 30, 14, INK)
				oval(p.x, p.y - 3, 27, 12, GOLD)
				oval(p.x, p.y - 4, 20, 8, INK)
				gem(p.x, p.y - 10, 10, 17, MINT)
			else
				tower(p.x, p.y, t)
			end
		end
		if p.unit and not (game.motion and game.motion.unit == p.unit) then
			piece(game, p.unit)
		end
	end
	-- The shop marker must sit above neighboring rooflines.
	for _, pos in ipairs(b.arena.shops) do
		local p = b:cell(pos[1], pos[2])
		local x, y = p.x + 40, p.y - 16
		dot(x, y, 15, INK)
		dot(x, y, 12, GOLD)
		P.text("G", x, y - 10, 20, INK, "center")
	end
	if game.forecast and game:ready() then
		local f = game.forecast
		local from, to = f.enemy.tile, f.goal
		if from ~= to then
			for i = 1, 9 do
				gem(
					from.x + (to.x - from.x) * i / 10,
					from.y + (to.y - from.y) * i / 10,
					4,
					3,
					GOLD
				)
			end
			edge(to.x, to.y, 60, 30, GOLD)
			P.star(to.x, to.y, 10, GOLD)
		end
		if f.target then
			local p = f.target.tile
			edge(p.x, p.y, 62, 31, 0xff625a)
			edge(p.x, p.y, 58, 29, 0xff625a)
		end
	end
	if game.motion then
		piece(game, game.motion.unit)
	end
	if game.effects then
		Feedback.draw(game)
	end
	-- Preview from the hovered move destination as well as the current tile.
	if not game.ability and game:ready() and game.hover and not Campaign.lesson(b) then
		local hover = game.hover
		for _, v in ipairs(b.units) do
			if game.moves[hover] or hover.unit == v then
				local amount, _, angle, affinity, critical, monsterBonus =
					b:damage(b.active, v, game.moves[hover] and hover or b.active.tile)
				if amount then
					local label = (monsterBonus < 0 and "Ice carapace" or Facing.label(angle))
						.. "  /  "
						.. amount
						.. " dmg"
					local x, y = v.tile.x, v.tile.y - 135
					local effect = Elements.label(affinity, critical, b.active.critPower)
					if effect ~= "" then
						rect(x - 85, y - 27, 170, 27, INK, 242)
						P.text(
							effect,
							x,
							y - 26,
							20,
							critical and GOLD or affinity > 0 and MINT or 0xff9572,
							"center",
							165
						)
					end
					rect(x - 85, y, 170, 29, INK, 242)
					P.text(label, x, y + 2, 21, angle > 0 and GOLD or LIGHT, "center", 163)
				end
			end
		end
	end
	if game.ability and game.hover then
		local v = game.hover.unit
		local label = Classes.preview(b, game.ability, v)
		if label then
			local p = v.tile
			rect(p.x - 90, p.y - 139, 180, 30, INK, 235)
			P.text(label, p.x, p.y - 137, 22, v.ally and MINT or GOLD, "center", 172)
		end
	end
	for i, n in ipairs(b.notes) do
		local p = n.tile
		if n.source and game.effects and n.age < 0.24 then
			local a = n.source
			local f = math.min(1, n.age / 0.14)
			local x, y = a.x + (p.x - a.x) * f, a.y + (p.y - a.y) * f - 40
			P.line(a.x, a.y - 40, x, y, GOLD)
			P.star(x, y, 10, LIGHT)
		end
		local row = 0
		for j = 1, i - 1 do
			if b.notes[j].tile == p then
				row = row + 1
			end
		end
		local y = p.y - 124 - 30 * n.age - row * 28
		P.rect(p.x - 85, y, 170, 27, INK, 218)
		P.text(n.label, p.x, y + 1, 21, GOLD, "center", 165)
	end
	if game.shot and game.shot.ability then
		local s = game.shot
		local x, y = Field.shot_position(game)
		if s.resolved then
			x, y = s.target.tile.x, s.target.tile.y - 38
		end
		local c = Elements.color[b.active.element]
		if not game.effects then
			return
		end
		local f = math.sin(math.pi * s.age / 0.72)
		P.glow(x, y, 88 * f, 88 * f, c, 180)
		P.star(x, y, 24 * f, LIGHT)
	elseif game.shot then
		local shot = game.shot
		local v = shot.target.tile
		local c = b.active.monster and Elements.color[b.active.element]
			or b.active.ally and MINT
			or 0xff665e
		if game.effects and game.trail then
			if b.active.ally then
				game.trail:draw(15, 46, 231, 255, 215)
			else
				game.trail:draw(15, 255, 96, 49, 215)
			end
			game.trail:draw(5, 255, 249, 204, 255)
		end
		if shot.age < 0.22 then
			local x, y = Field.shot_position(game)
			P.glow(x, y, 35, 35, c, 180)
			if b.active.range == 1 then
				tri(x, y, x - 13, y - 23, x - 45, y - 43, c, 190)
				line(x, y, x - 35, y - 38, 0xffffff)
			else
				dot(x, y, 8, c)
				dot(x, y, 5, 0xffffed)
			end
			P.star(x, y, 10, LIGHT)
		else
			local f = (shot.age - 0.22) / 0.42
			-- A knockout vacates its tile immediately. Keep the silhouette
			-- visible briefly without changing combat or target selection.
			if game.effects and shot.target.hp == 0 and f < 0.18 then
				Sprites.draw(shot.target.kind, v.x, v.y, 3, 1, nil, Facing.left(shot.target.facing))
			end
			P.glow(v.x, v.y - 32, 76, 66, c, 195 * math.max(0, 1 - 2 * f))
			local y = v.y - 108 - f * 28
			local monster = b.active.monster or shot.target.monster
			local skill = monster and shot.monsterBonus ~= 0 and monster.skill
			if skill and b.active.kind == "fiend" then
				local p = b.active.tile
				local x = p.x + (p.x > v.x and 62 or -62)
				local top = p.y - 121 - 32 * f
				rect(x - 39, top, 78, 29, INK, 226)
				P.text("-2 HP", x, top + 1, 23, 0xffaf79, "center")
			end
			if shot.angle > 0 then
				local top = y - ((shot.bonus ~= 0 or skill) and 65 or 32)
				rect(v.x - 73, top, 146, 31, INK, 235)
				P.text(Facing.label(shot.angle), v.x, top + 2, 23, GOLD, "center")
			end
			if skill or shot.bonus ~= 0 then
				local label = skill
					or shot.bonus > 0 and ("SKILLS +" .. shot.bonus)
					or ("BLOCK " .. -shot.bonus)
				P.rect(v.x - 82, y - 32, 164, 31, INK, 235)
				P.text(label, v.x, y - 30, 23, 0x71ffdd, "center")
			end

			local effect = Elements.label(shot.affinity, shot.critical, b.active.critPower)
			if effect ~= "" then
				rect(v.x - 88, y + 42, 176, 26, INK, 230)
				P.text(effect, v.x, y + 43, 20, shot.critical and GOLD or LIGHT, "center", 170)
			end
			P.text(
				"-" .. shot.amount,
				v.x,
				y,
				shot.critical and 47 or 40,
				shot.critical and GOLD or LIGHT,
				"center"
			)
		end
	end
end
return Field
