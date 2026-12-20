local Cues = require("cues")
-- Common clockwork surfaces. Hit testing always uses the resting rectangle.
local P = require("paint")
local gfx, input = G.graphics, G.input
local Brass = {}
local ink, bronze, gold, light, mint = 0x100e1d, 0x85492f, 0xecab53, 0xffe6a2, 0x71ffdc
local rect, gem, dot = P.rect, P.gem, P.dot
local sin, cos, floor = math.sin, math.cos, math.floor
local held, released, clock, dt, animate = nil, nil, 0, 0, true
local states = {}
local tick = 0
local lastHot, mouseX, mouseY, moved
local cooldown = 0
function Brass.update(delta, effects)
	tick = tick + 1
	dt = math.min(delta, 0.05)
	animate = effects
	cooldown = math.max(0, cooldown - delta)
	local x, y = input.mouse_position()
	moved = mouseX ~= nil and (x ~= mouseX or y ~= mouseY)
	mouseX, mouseY = x, y
	if animate then
		clock = clock + dt
	end
	released = nil
	if input.is_mouse_pressed("left") then
		held = nil
	end
	if input.is_mouse_released("left") then
		released = held
		held = nil
	end
	if not input.is_mouse_down("left") then
		held = nil
	end
end

function Brass.navigate()
	if animate and cooldown == 0 and not held and not released then
		Cues.play("hover")
		cooldown = 0.075
	end
end

-- Only the button that captured the press can accept the release.
function Brass.click(id, disabled)
	if id and id ~= lastHot and moved and not disabled and not input.is_mouse_down("left") then
		Brass.navigate()
	end
	lastHot = id
	if not id then
		return false
	end
	if input.is_mouse_pressed("left") then
		held = id
		if input.is_mouse_released("left") then
			released = id
			held = nil
		end
	end
	return released == id
end
function Brass.press(id, cue)
	states[id] = { heat = 1, pulse = 1, shine = 0, seen = tick }
	if animate then
		cooldown = 0.075
		Cues.play(cue or "latch")
	end
end

function Brass.gradient(x, y, w, h, top, bottom)
	P.color(top)
	gfx.draw_gradient_rect(
		x,
		y,
		x + w,
		y + h,
		floor(bottom / 65536),
		floor(bottom / 256) % 256,
		bottom % 256,
		255
	)
end
local grad = Brass.gradient
local function bolt(x, y, r)
	dot(x, y + 1, r + 1, ink)
	dot(x, y, r, bronze)
	dot(x, y - 1, r - 1, light)
	dot(x, y, r - 1, gold)
	P.line(x - r * 0.5, y + r * 0.5, x + r * 0.5, y - r * 0.5, 0x64353a)
end

function Brass.gear(x, y, r, phase, teeth)
	for i = 1, teeth do
		local a = phase + 2 * math.pi * i / teeth
		local c, s = cos(a), sin(a)
		local w = r * 1.46 / teeth
		local u, v = x + r * c, y + r * s
		local dx, dy = c * r * 0.22, s * r * 0.22
		P.quad(
			u - w * s,
			v + w * c,
			u + w * s,
			v - w * c,
			u + w * s - dx,
			v - w * c - dy,
			u - w * s - dx,
			v + w * c - dy,
			s < 0 and gold or bronze
		)
	end
	dot(x, y, r * 0.86, bronze)
	dot(x, y - 1, r * 0.8, light)
	dot(x, y, r * 0.72, ink)
	P.ring(x, y, r * 0.56, bronze)
	for i = 1, 6 do
		local a = phase + i * math.pi / 3
		local c, s = cos(a), sin(a)
		local w = r * 0.075
		local u, v = x + c * r * 0.77, y + s * r * 0.77
		P.quad(
			x - w * s,
			y + w * c,
			x + w * s,
			y - w * c,
			u + w * s,
			v - w * c,
			u - w * s,
			v + w * c,
			gold
		)
	end
	dot(x, y, r * 0.36, bronze)
	dot(x, y, r * 0.28, light)
	dot(x, y, r * 0.21, 0x205265)
	gem(x, y, r * 0.13, r * 0.20, mint)
end

function Brass.rule(x, y, w)
	rect(x, y, w, 5, ink)
	grad(x, y + 1, w, 3, light, bronze)
	for i = -1, 1 do
		local u = x + w / 2 + i * 16
		gem(u, y + 2, 9, 6, ink)
		gem(u, y + 2, 7, 4, i == 0 and mint or gold)
	end
end

function Brass.frame(x, y, w, h)
	rect(x - 5, y + 6, w + 10, h + 6, ink, 145)
	rect(x - 2, y - 2, w + 4, h + 6, ink)
	grad(x, y, w, h, 0xffcf76, 0x773940)
	grad(x + 3, y + 3, w - 6, h - 6, 0x753c30, 0xffbd63)
	rect(x + 6, y + 6, w - 12, h - 12, ink)
	grad(x + 9, y + 9, w - 18, h - 18, 0x302840, 0x13142b)
	for _, s in ipairs({ -1, 1 }) do
		local u = x + (s < 0 and w or 0)
		for _, t in ipairs({ -1, 1 }) do
			local v = y + (t < 0 and h or 0)
			P.tri(u, v, u + s * 44, v, u, v + t * 44, bronze)
			P.tri(u, v, u + s * 37, v, u, v + t * 37, gold)
			P.tri(u + s * 4, v + t * 4, u + s * 29, v + t * 4, u + s * 4, v + t * 29, ink)
			bolt(u + s * 10, v + t * 10, 5)
			P.line(u + s * 48, v + t * 13, u + s * (w / 2 - 20), v + t * 13, 0x976247)
			P.line(u + s * 13, v + t * 48, u + s * 13, v + t * (h / 2 - 8), 0x976247)
			gem(u + s * 44, v + t * 13, 6, 3, light)
		end
		gem(u + s * 5, y + h / 2, 7, 19, ink)
		gem(u + s * 5, y + h / 2, 5, 15, gold)
		gem(u + s * 5, y + h / 2, 3, 9, 0x58c5bd)
	end
	if h > 230 then
		Brass.gear(x + w / 2, y, 24, clock * 0.20, 14)
		gem(x + w / 2, y + h, 36, 9, ink)
		gem(x + w / 2, y + h, 30, 6, gold)
		gem(x + w / 2, y + h, 19, 4, bronze)
	end
end

-- Stepped corners match the pixel art. The bottom lip disappears under pressure.
local function plate(x, y, w, h, top, bottom)
	grad(x + 6, y, w - 12, h, top, bottom)
	grad(x + 3, y + 3, 3, h - 6, top, bottom)
	grad(x + w - 6, y + 3, 3, h - 6, top, bottom)
	grad(x, y + 6, 3, h - 12, top, bottom)
	grad(x + w - 3, y + 6, 3, h - 12, top, bottom)
end

-- Push a transform for both the face and its contents. Caller pops it.
function Brass.button(id, x, y, w, h, hot, style, disabled)
	local state = states[id]
	if not state or state.seen < tick - 1 then
		state = { heat = 0, pulse = 0, shine = 1 }
		states[id] = state
	end
	state.seen = tick
	hot = hot and not disabled
	local down = hot and held == id
	local target = hot and 1 or 0
	if hot and not state.hot then
		state.shine = 0
	end
	state.hot = hot
	state.heat = target + (state.heat - target) * math.exp(-dt * 22)
	state.shine = math.min(1, state.shine + dt * 2.7)
	state.pulse = math.max(0, state.pulse - dt * 4.8)
	local heat = animate and state.heat or target
	local rebound = state.pulse * math.cos((1 - state.pulse) * math.pi * 1.5)
	local push = down and 1 or animate and rebound or 0
	local zoom = animate and (1 + heat * math.min(0.067, 22 / w, 10 / h) - push * 0.058) or 1
	local cx, cy = x + w / 2, y + h / 2
	gfx.push()
	gfx.translate(cx, cy + (animate and (push * 4 - heat * 2) or 0))
	gfx.scale(zoom, zoom)
	gfx.translate(-cx, -cy)
	local lit = hot or style == "mint"
	local warm = style == "gold"
	local top, bottom = 0x53455f, 0x241f39
	if style == "card" then
		top, bottom = 0x39334e, 0x18152b
	end
	if lit then
		top, bottom = 0x277c83, 0x12304a
	end
	if warm then
		top, bottom = 0x995332, 0x482038
	end
	if disabled then
		top, bottom = 0x393447, 0x232133
	end
	if down then
		top, bottom = bottom, top
	end
	local rim = disabled and 0x70637a or hot and light or gold
	local depth = 5 * (1 - push)
	plate(x - 2, y - 1, w + 4, h + depth + 2, ink, 0x090815)
	plate(x, y + depth, w, h, bronze, disabled and 0x413649 or 0x75392d)
	plate(x, y, w, h, rim, disabled and 0x44354b or 0xbb703b)
	plate(x + 2, y + 2, w - 4, h - 4, ink, 0x432734)
	plate(x + 4, y + 4, w - 8, h - 8, top, bottom)
	if not disabled then
		rect(x + 10, y + 4, w - 20, 2, lit and mint or light, down and 40 or 170)
		rect(x + 8, y + 6, w - 16, math.min(17, h * 0.29), 0xffeed1, down and 5 or 15)
		rect(x + 10, y + h - 6, w - 20, 2, ink, 130)
		if hot and animate and state.shine < 1 then
			local u = x + 16 + (w - 32) * state.shine
			P.glow(u, y + 5, 24, 11, light, 130)
			P.star(u, y + 5, 4, 0xfff9d3)
		end
	end
end

function Brass.title(s, x, y, size, color, align, limit, shine)
	local display = size >= 38
	local font = display and "Rye-Regular.ttf" or "LiberationSerif-Bold.ttf"
	local w = gfx.text_dimensions(font, size, s)
	if limit and w > limit then
		local fit = math.max(1, floor(size * limit / w))
		y = y + (size - fit) * 0.5
		size = fit
		w = gfx.text_dimensions(font, size, s)
	end
	if align == "right" then
		x = x - w
	elseif align == "center" then
		x = x - w / 2
	end
	local large = size >= 50
	local brass = display and (color == 0xffdc91 or color == 0xffedcc or color == 0xffc16e)
	if brass then
		P.color(0xfff4b8)
		shine = shine or 0
		gfx.set_text_gradient(
			199 + floor(56 * shine),
			100 + floor(132 * shine),
			32 + floor(110 * shine),
			255
		)
	else
		P.color(color)
		gfx.set_text_gradient(147, 78, 42, 72)
	end
	gfx.set_text_weight(display and 0.15 or 0.10)
	gfx.set_text_shadow(7, 4, 17, 240, large and 2 or 1, large and 5 or 2.5)
	gfx.set_text_outline(32, 12, 27, 255, large and 1.6 or 0.75)
	gfx.set_text_bevel(display and 0.62 or 0.27)
	gfx.draw_text(font, size, s, x, y)
	gfx.clear_text_gradient()
	gfx.clear_text_outline()
	gfx.clear_text_shadow()
	gfx.set_text_bevel(0)
	gfx.set_text_weight(0)
end

-- Enamel key, with a raised brass lip. The optional legend travels with it.
function Brass.key(key, x, y, color, legend, align)
	local font = "LiberationSerif-Bold.ttf"
	local w = math.max(28, math.ceil(gfx.text_dimensions(font, 17, key)) + 16)
	local width = w + (legend and 10 + gfx.text_dimensions(font, 22, legend) or 0)
	if align == "center" then
		x = x - width / 2
	elseif align == "right" then
		x = x - width
	end
	rect(x, y + 2, w, 26, ink)
	rect(x, y, w, 25, bronze)
	grad(x + 1, y + 1, w - 2, 22, 0x4c4052, 0x191828)
	rect(x + 2, y, w - 4, 1, gold)
	Brass.title(key, x + w / 2, y + 2, 17, color, "center")
	if legend then
		Brass.title(legend, x + w + 10, y - 1, 22, color)
	end
end

-- Two hands wind into the crystal as the title clock starts.
local function windup(x, y, turn)
	local a = (turn - 1) * math.pi * 2
	Brass.gear(x, y, 70, a, 24)
	for side = -1, 1, 2 do
		Brass.gear(x + 94 * side, y, 35, -2 * a + math.pi / 12, 12)
	end
	for _, angle in ipairs({ a * 0.68, -a * 0.38 }) do
		gfx.push()
		gfx.translate(x, y)
		gfx.rotate(angle)
		P.quad(0, 38, -9, -72, 0, -147, 9, -72, ink)
		P.tri(-6, -72, 0, -142, 6, -72, light)
		P.tri(-6, -72, 0, 34, 6, -72, gold)
		gem(0, -77, 4, 11, mint)
		gfx.pop()
	end
	bolt(x, y, 16)
	gem(x, y, 7, 11, mint)
end

function Brass.dial(x, y, turn, mechanism)
	turn = turn or 1
	local spin = (turn - 1) * math.pi
	P.glow(x, y, 272, 251, 0xffae57, 65)
	dot(x, y, 190, ink, 115)
	for _, r in ipairs({ 196, 190, 165, 159, 125 }) do
		P.ring(x, y, r, r == 190 and light or gold, 175)
	end
	for i = 1, 60 do
		local a = i * math.pi / 30 + clock * 0.048 + spin * 0.4
		local c, s = cos(a), sin(a)
		local major = i % 5 == 0
		local r = major and 167 or 178
		P.line(x + c * r, y + s * r, x + c * 186, y + s * 186, major and light or gold)
		if major then
			gem(x + c * 174, y + s * 174, 4, 5, light)
		end
	end
	for i = -1, 1, 2 do
		Brass.gear(x + i * 168, y + 46, 48, (clock * 0.32 + spin) * i, 16)
		Brass.gear(x + i * 120, y + 4, 25, -(clock * 0.64 + spin * 1.6) * i, 10)
	end
	P.glow(x, y, 120, 120, 0x42f4da, 95)
	if mechanism and mechanism > 0 then
		gfx.push()
		gfx.translate(x, y)
		gfx.scale(mechanism, mechanism)
		windup(0, 0, turn)
		gfx.pop()
	end
	gem(x, y - 135, 19, 36, ink)
	gem(x, y - 135, 15, 32, gold)
	gem(x, y - 135, 11, 25, 0x258298)
	P.tri(x, y - 160, x - 11, y - 135, x, y - 110, mint)
	P.star(x - 4, y - 144, 6, light)
end
return Brass
