-- Catch golden gems. Missing one or catching a mine costs a life.
local K = require("kit")
local Game = {}
local SPEED = K.positive("player_speed", 430)
local FALL = K.positive("fall_speed", 175)
local SPAWN = K.positive("spawn_interval", 0.86)
local BASKET_Y, HALF_WIDTH = 504, 48

function Game:reset()
	self.x, self.score, self.lives = 400, 0, 3
	self.last_x = 400
	self.items = { { x = 400, y = 100, mine = false } }
	self.delay, self.delay_between, self.ending = SPAWN, SPAWN, nil
	self.rng = G.random.non_deterministic()
end

function Game:init()
	K.bind()
	self:reset()
end

function Game:update(t, dt)
	if G.input.is_action_pressed("quit") then
		G.system.quit()
	end
	if G.input.is_action_pressed("restart") then
		self:reset()
	end
	if self.ending then
		return
	end
	self.x = K.clamp(self.x + K.axis("left", "right") * SPEED * dt, HALF_WIDTH, 800 - HALF_WIDTH)
	self.delay = self.delay - dt
	if self.delay <= 0 then
		-- Keep successive drops within reach as the spawn interval shrinks.
		local reach = SPEED * self.delay_between * 0.75
		local x = G.random.sample(
			self.rng,
			math.max(42, self.last_x - reach),
			math.min(758, self.last_x + reach)
		)
		self.last_x = x
		table.insert(self.items, {
			x = x,
			y = 74,
			mine = G.random.sample(self.rng) < 0.24,
		})
		self.delay_between = math.max(0.4, SPAWN - self.score * 0.018)
		self.delay = self.delay_between
	end
	for i = #self.items, 1, -1 do
		local item = self.items[i]
		item.y = item.y + (FALL + self.score * 9) * dt
		if item.y + 12 >= BASKET_Y then
			local caught = math.abs(item.x - self.x) <= HALF_WIDTH + 12
			if (caught and item.mine) or (not caught and not item.mine) then
				self.lives = self.lives - 1
			elseif caught then
				self.score = self.score + 1
			end
			table.remove(self.items, i)
			if self.lives == 0 then
				self.ending = "Out of lives"
				return
			end
		end
	end
end

function Game:draw()
	K.begin_world()
	for _, item in ipairs(self.items) do
		local x, y = item.x, item.y
		if item.mine then
			K.dot(x, y, 14, K.red)
			K.box(x - 8, y - 2, 16, 4, K.dark)
		else
			K.color(K.gold)
			G.graphics.draw_rect(x - 10, y - 10, x + 10, y + 10, math.pi / 4)
			K.dot(x, y, 4, K.white)
		end
	end
	K.box(self.x - HALF_WIDTH, BASKET_Y, HALF_WIDTH * 2, 20, K.mint)
	K.box(self.x - HALF_WIDTH + 6, BASKET_Y, HALF_WIDTH * 2 - 12, 11, K.dark)
	K.end_world()
	K.hud(
		"GEM RAIN",
		string.format("GEMS %03d    LIVES %d", self.score, self.lives),
		"A / D move   Catch gold   Avoid red",
		self.ending
	)
end

function Game:test_inputs()
	G.test.wait_frames(136)
	assert(self.score == 1 and self.lives == 3, "catch the opening gem")
	G.test.key_down("right")
	G.test.wait_frames(12)
	G.test.key_up("right")
	assert(self.x > 400, "move the basket right")
	G.test.key_down("r")
	G.test.wait_frames(1)
	G.test.key_up("r")
	assert(self.score == 0 and self.x == 400, "restart should reset the round")
end

return Game
