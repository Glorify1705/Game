-- Survive each wave. Move with WASD, aim with the mouse, hold fire to shoot.
local K = require("kit")
local Game = {}
local SPEED = K.positive("player_speed", 220)
local BULLET_SPEED = K.positive("bullet_speed", 520)
local COOLDOWN = K.positive("cooldown", 0.18)
local DRONE_SPEED = K.positive("enemy_speed", 58)
local START_HP = K.positive("start_hp", 3)
assert(START_HP % 1 == 0, "start_hp must be an integer")

function Game:wave_start()
	self.wave = self.wave + 1
	local count = self.wave + 2
	for i = 1, count do
		local angle = (i - 1) * 2 * math.pi / count
		table.insert(
			self.drones,
			{ x = 400 + 344 * math.cos(angle), y = 300 + 202 * math.sin(angle) }
		)
	end
end

function Game:reset()
	self.x, self.y, self.hp = 400, 300, START_HP
	self.wave, self.score, self.cooldown = 0, 0, 0
	self.bullets, self.drones = {}, {}
	self.ending = nil
	G.test.metric("score", self.score)
	G.test.metric("health", self.hp)
	self:wave_start()
end

function Game:init()
	K.bind()
	G.input.bind("up", { "key:w", "key:up" })
	G.input.bind("down", { "key:s", "key:down" })
	G.input.bind("fire", { "mouse:left", "key:space" })
	self:reset()
end

local function direction(dx, dy)
	local distance = math.sqrt(dx * dx + dy * dy)
	if distance == 0 then
		return 0, 0, 0
	end
	return dx / distance, dy / distance, distance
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

	local dx, dy = direction(K.axis("left", "right"), K.axis("up", "down"))
	self.x = K.clamp(self.x + dx * SPEED * dt, 18, 782)
	self.y = K.clamp(self.y + dy * SPEED * dt, 78, 532)
	local mx, my = K.world_point(G.input.mouse_position())
	self.ax, self.ay = direction(mx - self.x, my - self.y)
	if self.ax == 0 and self.ay == 0 then
		self.ax = 1
	end
	self.cooldown = self.cooldown - dt
	if G.input.is_action_down("fire") and self.cooldown <= 0 then
		table.insert(self.bullets, { x = self.x, y = self.y, dx = self.ax, dy = self.ay })
		self.cooldown = COOLDOWN
	end
	for i = #self.bullets, 1, -1 do
		local b = self.bullets[i]
		b.x, b.y = b.x + b.dx * BULLET_SPEED * dt, b.y + b.dy * BULLET_SPEED * dt
		if b.x < 0 or b.x > 800 or b.y < 58 or b.y > 552 then
			table.remove(self.bullets, i)
		else
			for j, d in ipairs(self.drones) do
				if (b.x - d.x) ^ 2 + (b.y - d.y) ^ 2 < 19 ^ 2 then
					table.remove(self.bullets, i)
					table.remove(self.drones, j)
					self.score = self.score + 100
					G.test.metric("score", self.score)
					G.test.event("drone_destroyed", { wave = self.wave })
					break
				end
			end
		end
	end
	for i = #self.drones, 1, -1 do
		local d = self.drones[i]
		local vx, vy, distance = direction(self.x - d.x, self.y - d.y)
		local step = (DRONE_SPEED + 8 * self.wave) * dt
		d.x, d.y = d.x + vx * step, d.y + vy * step
		if distance < 29 then
			table.remove(self.drones, i)
			self.hp = self.hp - 1
			G.test.metric("health", self.hp)
			G.test.event("damage", { health = self.hp })
			if self.hp == 0 then
				self.ending = "Signal lost"
				return
			end
		end
	end
	if #self.drones == 0 then
		self:wave_start()
	end
end

function Game:draw()
	K.begin_world()
	for _, d in ipairs(self.drones) do
		K.dot(d.x, d.y, 15, K.red)
		K.dot(d.x, d.y, 9, K.dark)
		K.box(d.x - 5, d.y - 2, 10, 4, K.red)
	end
	for _, b in ipairs(self.bullets) do
		K.dot(b.x, b.y, 4, K.gold)
	end
	K.dot(self.x, self.y, 15, K.mint)
	K.dot(self.x, self.y, 9, K.panel)
	K.dot(self.x + 20 * self.ax, self.y + 20 * self.ay, 5, K.white)
	local mx, my = K.world_point(G.input.mouse_position())
	K.color(K.white)
	G.graphics.draw_circle_outline(mx, my, 10)
	K.dot(mx, my, 2, K.white)
	K.end_world()
	K.hud(
		"ORBIT WATCH",
		string.format("WAVE %02d   HP %d   %05d", self.wave, self.hp, self.score),
		"WASD move   Mouse aim   Click / Space fire",
		self.ending
	)
end

function Game:test_inputs()
	G.test.mouse_move(K.window_point(744, 300))
	G.test.key_down("space")
	G.test.wait_frames(1)
	G.test.key_up("space")
	G.test.wait_frames(40)
	assert(self.score == 100 and #self.drones == 2, "shot should destroy the eastern drone")
	G.test.key_down("w")
	G.test.wait_frames(19)
	G.test.key_up("w")
	assert(self.y < 300, "up should decrease screen Y")
end

Game.scenarios = {
	combat = Game.test_inputs,
	-- Vary reaction time by seed. Both survival and defeat are valid outcomes.
	balance = function(self)
		local delay = math.random(1, 300)
		G.test.metric("reaction_frames", delay)
		G.test.mouse_move(K.window_point(744, 300))
		G.test.wait_frames(delay)
		G.test.key_down("space")
		G.test.wait_frames(360 - delay)
		G.test.key_up("space")
		G.test.metric("survived", self.hp > 0 and 1 or 0)
	end,
	-- Hold position and fire east. Two flanking drones should get through.
	survival = function(self)
		G.test.mouse_move(K.window_point(744, 300))
		G.test.key_down("space")
		G.test.wait_frames(240)
		G.test.key_up("space")
		assert(self.score >= 100, "expected a drone kill")
		assert(self.hp > 0 and self.hp < START_HP, "expected to survive with damage")
	end,
}

return Game
