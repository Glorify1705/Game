-- One-way platforms. Collect every star before falling off the skyline.
local K = require("kit")
local Game = {}
local SPEED = K.positive("player_speed", 240)
local JUMP = K.positive("jump_speed", 570)
local GRAVITY = K.positive("gravity", 1200)
local platforms = {
	{ x = 0, y = 500, w = 200 },
	{ x = 214, y = 402, w = 156 },
	{ x = 394, y = 304, w = 156 },
	{ x = 574, y = 206, w = 174 },
}

function Game:reset()
	self.x, self.y, self.vy = 64, platforms[1].y, 0
	self.grounded = true
	self.stars, self.score, self.ending = {}, 0, nil
	for i = 2, #platforms do
		local p = platforms[i]
		table.insert(self.stars, { x = p.x + p.w / 2, y = p.y - 32 })
	end
end

function Game:init()
	K.bind()
	G.input.bind("jump", { "key:space", "key:w", "key:up", "gamepad:a" })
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
	self.x = K.clamp(self.x + K.axis("left", "right") * SPEED * dt, 12, 788)
	if self.grounded and G.input.is_action_pressed("jump") then
		self.vy = -JUMP
	end
	self.vy = self.vy + GRAVITY * dt
	-- The player's position is the midpoint of the feet.
	local next_y = self.y + self.vy * dt
	self.grounded = false
	for _, p in ipairs(platforms) do
		if self.x + 12 > p.x and self.x - 12 < p.x + p.w and self.y <= p.y and next_y >= p.y then
			next_y, self.vy, self.grounded = p.y, 0, true
			break
		end
	end
	self.y = next_y
	if self.y > 580 then
		self.ending = "Lost footing"
	end
	for i = #self.stars, 1, -1 do
		local s = self.stars[i]
		if math.abs(s.x - self.x) < 22 and math.abs(s.y - self.y + 16) < 30 then
			table.remove(self.stars, i)
			self.score = self.score + 1
			if #self.stars == 0 then
				self.ending = "All stars!"
			end
		end
	end
end

function Game:draw()
	K.begin_world()
	for _, p in ipairs(platforms) do
		K.box(p.x, p.y, p.w, 30, K.panel)
		K.box(p.x, p.y, p.w, 5, K.mint)
		for x = p.x + 8, p.x + p.w - 10, 16 do
			K.box(x, p.y + 12, 5, 5, K.muted)
		end
	end
	for _, s in ipairs(self.stars) do
		K.box(s.x - 3, s.y - 14, 6, 28, K.gold)
		K.box(s.x - 12, s.y - 3, 24, 6, K.gold)
		K.dot(s.x, s.y, 7, K.gold)
		K.dot(s.x, s.y, 3, K.white)
	end
	K.box(self.x - 12, self.y - 32, 24, 32, K.mint)
	K.box(self.x - 5, self.y - 26, 17, 9, K.dark)
	K.box(self.x + 4, self.y - 24, 5, 5, K.white)
	K.end_world()
	K.hud(
		"STAR STEPS",
		string.format("STARS  %d / %d", self.score, #platforms - 1),
		"A / D move   Space jump   Gather all stars",
		self.ending
	)
end

function Game:test_inputs()
	G.test.key_down("right")
	G.test.wait_frames(12)
	for i = 1, 3 do
		G.test.key_down("space")
		G.test.wait_frames(1)
		G.test.key_up("space")
		G.test.wait_frames(44)
		assert(self.score == i, "expected star " .. i)
	end
	G.test.key_up("right")
	assert(self.ending == "All stars!", "finish the climb")
end

return Game
