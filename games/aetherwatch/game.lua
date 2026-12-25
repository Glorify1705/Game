local Classes = require("classes")
local Monsters = require("monsters")
local Farewell = require("farewell")
local Cues = require("cues")
local CombatAudio = require("combat_audio")
local Dialogue = require("dialogue")
local Transition = require("transition")
local Prologue = require("prologue")
local Brass = require("brass")
local Landmarks = require("landmarks")
local Campaign = require("campaign")
local Terrain = require("terrain")
local Shop = require("shop")
local Menu = require("menu")
local Chapters = Campaign.chapters
local Loadout = require("loadout")
local Battle = require("battle")
local Sprites = require("sprites")
local Sky = require("skyline")
local Layout = require("layout")
local Field = require("field")
local Feedback = require("feedback")
local Run = require("run")
local Workshop = require("workshop")
local Maps = require("scenarios")
local Hud = require("hud")
local Game = {}
local input = G.input
local MUSIC_VOLUME = G.system.param("music_volume", 0.28)
assert(
	type(MUSIC_VOLUME) == "number" and MUSIC_VOLUME >= 0 and MUSIC_VOLUME <= 1,
	"music_volume must be between 0 and 1"
)
local EFFECTS = G.system.param("effects", true)
assert(type(EFFECTS) == "boolean", "effects must be true or false")
local GUARD_HP = G.system.param("guard_hp", 5)
assert(
	GUARD_HP >= 1 and GUARD_HP <= 12 and GUARD_HP % 1 == 0,
	"guard_hp must be an integer from 1 to 12"
)

function Game:refresh(immediate)
	self.forecast = nil
	local b = self.battle
	Layout.focus(b.active.tile, immediate)
	self.moves = {}
	self.ability, self.hotAbility = nil, nil
	if self:ready() and not b.active.origin then
		self.moves = b:reachable(b.active)
	end
end

function Game:update_music()
	if not self.music then
		return
	end
	local gain = self.muted and 0 or MUSIC_VOLUME * self.volume / 4
	if self.farewell then
		gain = gain * 0.4
	end
	if self.battle and self.battle.outcome then
		-- Leave space for the result fanfare, then fade to silence.
		gain = gain * 0.4 * math.max(0, 1 - self.outcome_time / 0.8)
	end
	if gain ~= self.music_gain then
		G.sound.set_volume(self.music, gain)
		self.music_gain = gain
	end
end

function Game:begin_stage(stage)
	self.run = Run.new()
	self.crew = self.run.crew
	self.leg = 1
	self.menu = nil
	if type(stage) == "number" and stage > 2 then
		-- Give chapter-select runs a fighting chance without prior purchases.
		self.run.cash = 8 + 2 * (stage - 2)
		self.run.mods.hp = 4 * (stage - 2)
		self.run.mods.atk = math.floor((stage - 2) / 3)
	end
	self:enter_stage(stage)
end

function Game:enter_stage(stage, index)
	self.scenario = type(stage) == "table" and stage or nil
	self.stage = type(stage) == "number" and stage or nil
	self.encounter = index or 1
	self.dialogue = nil
	self.arena = self.scenario or Campaign.arena(stage, self.encounter)
	self.reel = self.stage and self.encounter == 1 and 0 or nil
	self.run.final = self.scenario and self.leg == #Maps
		or self.stage == #Chapters and self.encounter == 3
	self.squads = self.arena.tutorial and { { 1, 2 } } or nil
	self.workshop = not self.squads
	if self.workshop then
		self.run:deal()
	end
	self:reset()
end

function Game:advance()
	if self.run.final then
		self.battle, self.squads, self.run = nil, nil, nil
		self:play_track("prism.ogg", "The Prism Foundry")
		if self.scenario then
			self.scenario = nil
			Menu.open(self, "scenarios")
		else
			self.stage = #Chapters + 1
			self.reel = 0
		end
		return
	end
	self.run.cash = self.run.cash + self.run:reward(self.battle.extra)
	self.leg = self.leg + 1
	if self.scenario then
		for i, map in ipairs(Maps) do
			if map == self.scenario then
				return self:enter_stage(Maps[i % #Maps + 1])
			end
		end
	elseif self.encounter < 3 then
		self:enter_stage(self.stage, self.encounter + 1)
	else
		self:enter_stage(self.stage + 1)
	end
end

function Game:play_track(track, title, once)
	self.track_title = title
	if MUSIC_VOLUME == 0 then
		return
	end
	if not self.sources[track] then
		local source = G.sound.add_source(track)
		G.sound.set_loop(source, not once)
		self.sources[track] = source
	end
	local source = self.sources[track]
	-- Starting a new campaign from a paused film must rewind the cue.
	if self.music and (self.music ~= source or once) then
		G.sound.stop_source(self.music)
	end
	self.music = source
	self.music_gain = nil
	self:update_music()
	if not G.sound.is_playing(source) then
		G.sound.play_source(source)
	end
end

function Game:reset()
	local arena = self.arena
	Layout.set_arena(arena)
	if self.squads then
		for _, id in ipairs(self.squads[1]) do
			assert(self.run.owned[id], "Cannot deploy an unavailable hero")
		end
	end
	self.battle = self.squads and Battle.new(GUARD_HP, self.squads, arena, self.crew, self.run.mods)
		or nil
	self.draft = not self.squads and Loadout.new(self.run) or nil
	self.shopping = false
	self.outcome_time = 0
	self.farewell = nil
	self.bursts = {}
	if self.battle then
		for _, u in ipairs(self.battle.units) do
			u.displayHP = u.hp
		end
	end
	if self.draft then
		self.draft.arena = arena
	end
	if self.reel and self.stage == 1 then
		self:play_track("vigil.ogg", "The Iron Procession", true)
	else
		self:play_track(arena.track, arena.title)
	end
	G.camera.shake(0, 0)
	if self.trail then
		self.trail:clear()
	end
	self.time, self.pause = 0, 0
	self.motion, self.shot, self.hover, self.hot = nil, nil, nil, nil
	if self.battle then
		self:refresh(true)
	end
end

function Game:draft_input()
	local l = Layout.current()
	local x, y = input.mouse_position()
	local d = self.draft
	self.hot = Hud.draft_button(d, (x - l.margin) / l.ui, (y - l.footer / 2) / l.ui)
	local action = Brass.click(self.hot and "draft/" .. self.hot, d:disabled(self.hot)) and self.hot
	if input.is_action_pressed("confirm") then
		action = "confirm"
	elseif input.is_action_pressed("quit") then
		action = "menu"
	elseif input.is_action_pressed("undo") then
		action = "back"
	end
	if d.recruit then
		if action == "confirm" or action == "hire" then
			local id = d.recruit
			local _, index = d:offer(id)
			if index and d.run:buy(index) then
				d:toggle(id)
				Brass.press("draft/" .. id, "confirm")
			end
		elseif action ~= "menu" and action ~= "back" and action ~= "cancel" then
			return
		end
		d.recruit, self.hot = nil, nil
		return
	end
	for i in ipairs(d.heroes) do
		if input.is_action_pressed("pick" .. i) then
			action = i
		end
	end
	if action == "page" or input.is_action_pressed("switch") then
		d.page = 3 - d.page
		Brass.press("draft/page")
	elseif action == "menu" then
		Brass.press("draft/menu")
		Menu.open(self, "main")
	elseif action == "back" then
		Brass.press("draft/back")
		Transition.start(self, "fade", function()
			self.workshop = true
		end)
	elseif action == "confirm" and not d:disabled("confirm") then
		Transition.start(self, "deploy", function()
			self.squads = { d.picks }
			self:reset()
		end)
	elseif type(action) == "number" and not d:disabled(action) then
		if d.run.owned[action] then
			d:toggle(action)
		else
			d.recruit = action
		end
		d.page = action > 6 and 2 or 1
		Brass.press("draft/" .. action)
	end
end

function Game:init()
	self.time = 0
	self.sources = {}
	Cues.init()
	self.play_combat = CombatAudio.new()
	self.volume = G.save.get("options", "volume") or 4
	self.effects = EFFECTS and G.save.get("options", "effects") ~= false
	self.trail = G.effects.new_trail(0.135)
	input.bind("intel", { "key:i" })
	input.bind("skills", { "key:k" })
	input.bind("music", { "key:m" })
	input.bind("up", { "key:up" })
	input.bind("down", { "key:down" })
	self.pixelArt = G.save.get("options", "pixelArt") ~= false
	self.sky = G.graphics.new_canvas(1280, 700)
	self.terrain = G.graphics.new_canvas(Layout.width, Layout.height, { filter = "nearest" })
	input.bind("mode", { "key:s" })
	input.bind("loadout", { "key:l" })
	input.bind("confirm", { "key:return" })
	for i in ipairs(Loadout.heroes) do
		input.bind("pick" .. i, { "key:" .. Loadout.key(i) })
	end
	input.bind("shop", { "key:b" })
	input.bind("turn_left", { "key:q" })
	input.bind("turn_right", { "key:e" })
	input.bind("wait", { "key:space" })
	input.bind("undo", { "key:z" })
	input.bind("switch", { "key:tab" })
	input.bind("restart", { "key:r" })
	input.bind("quit", { "key:escape" })
	Menu.open(self, "main", true)
	self:play_track("prism.ogg", "The Prism Foundry")
end

function Game:ready()
	local b = self.battle
	return b and b.active.ally and not (b.outcome or self.motion or self.shot)
end

function Game:allowed(action)
	if not self:ready() then
		return false
	end
	if action == "turn_left" or action == "turn_right" then
		return true
	end
	if self.battle.arena.tutorial and action ~= "undo" then
		return false
	end
	if action == "undo" then
		return self.battle.active.origin ~= nil and not self.battle.active.traded
	end
	if action == "switch" then
		return self.battle:partner() ~= nil
	end
	return action == "wait"
end

function Game:finish()
	local b = self.battle

	self.run:record_losses(b)
	local carrier = b.carrier
	b:finish()
	if b.carrier and not carrier then
		Cues.play("confirm")
		Feedback.cast(self, b.carrier)
		G.test.event("flag_taken", { hero = b.carrier.name })
	end
	if not b.outcome then
		Feedback.focus(self, b.active)
	end
	self.pause = 0.48
	self:refresh()
	G.test.metric("round", b.round)
	if b.outcome then
		self:update_music()
		if b.outcome == "Victory" then
			if b.arena.boss then
				Campaign.win(self.stage)
			end
			Cues.play("victory")
		else
			Cues.play("defeat")
		end
		G.test.metric("victory", b.outcome == "Victory" and 1 or 0)
		G.test.event("battle_end", { outcome = b.outcome, reason = b.reason })
	end
end

function Game:command(action, chosen)
	if not self:allowed(action) then
		return
	end
	Brass.press(action)
	if action == "turn_left" or action == "turn_right" then
		self.forecast = nil
		self.battle:turn(action == "turn_left" and -1 or 1)
		return
	elseif action == "wait" then
		self:finish()
	elseif action == "undo" then
		self.battle:undo()
		self.bursts = {}
		Feedback.focus(self, self.battle.active)
	elseif action == "switch" then
		self.battle.active = self.battle:partner(chosen)
		Feedback.focus(self, self.battle.active)
	end
	self:refresh()
end

function Game:move(p, target)
	local b = self.battle
	local path = b:move(p)
	if path then
		Layout.focus(b.active.tile)
		self.play_combat("step")
		self.motion = { unit = b.active, path = path, age = 0, step = 0.20, target = target }
		Feedback.step(self, self.motion, 1)
		G.test.event("move", { name = b.active.name, c = p.c, r = p.r })
	elseif target then
		self:attack(target)
	end
end

function Game:attack(target)
	local b = self.battle
	if not b.active.ally and Classes.react(b, b.active) then
		self.play_combat("burst", "slinger")
		if b.active.hp == 0 then
			self:finish()
			return
		end
	end
	if not b.active.ally and b.active.tile == b.stronghold then
		self:finish()
		return
	end
	if b:damage(b.active, target) then
		if b.active.range > 1 then
			self.play_combat("cast", b.active.kind)
			Feedback.cast(self, b.active)
		end
		self.shot = { target = target, age = 0 }
		if self.trail then
			self.trail:clear()
			self.trail:update(0, Field.shot_position(self))
		end
	elseif not b.active.ally then
		self:finish()
	end
end

function Game:pick(x, y)
	local b = self.battle
	-- When a unit overlaps a reachable tile, choose the closest of the
	-- unit's torso and the tile's center. Both must remain selectable.
	local closest, best = nil, 33
	for _, p in ipairs(b.order) do
		if p.unit or self.moves[p] then
			local cy = p.unit and p.y - 30 or p.y
			local distance = math.abs(x - p.x) + 2 * math.abs(y - cy)
			if distance < best then
				closest, best = p, distance
			end
		end
	end
	if closest then
		return closest
	end
	for i = #b.order, 1, -1 do
		local p = b.order[i]
		if p.unit and math.abs(x - p.x) <= 30 and y >= p.y - 76 and y <= p.y + 5 then
			return p
		end
	end
	for i = #b.order, 1, -1 do
		local p = b.order[i]
		if math.abs(x - p.x) + 2 * math.abs(y - p.y) <= 64 then
			return p
		end
	end
end

function Game:choose(p)
	local goal = Campaign.lesson(self.battle)
	if goal and p ~= goal then
		return
	end
	if not p then
		return
	end
	if self.ability then
		local b = self.battle
		if Classes.valid(b, self.ability, p.unit) then
			self.shot = { target = p.unit, age = 0, ability = self.ability }
			self.ability = nil
			self.play_combat("cast", b.active.kind)
			Feedback.cast(self, b.active)
			if self.trail then
				self.trail:clear()
			end
		end
	elseif self.moves[p] then
		self:move(p)
	elseif p.unit and self.battle:partner(p.unit) then
		self:command("switch", p.unit)
	elseif p.unit then
		self:attack(p.unit)
	end
end

local function end_film(g)
	g.reel = nil
	if not g.run then
		Menu.open(g, "credits")
	else
		if g.stage == 1 then
			g:play_track(g.arena.track, g.arena.title)
		end
		Dialogue.start(g)
	end
end

function Game:end_run()
	self.run, self.battle, self.squads, self.scenario = nil, nil, nil, nil
	self.crew = nil
	self:play_track("prism.ogg", "The Prism Foundry")
	Menu.open(self, "main")
end

function Game:scouting()
	return input.is_action_down("intel")
		and not (self.menu or self.reel or self.dialogue or self.transition or self.shopping)
		and (self.draft or self:ready())
		and Monsters.formation(self.arena)
end

function Game:update(_, dt)
	self.time = self.time + dt
	Brass.update(dt, self.effects)
	if input.is_action_pressed("music") then
		self.muted = not self.muted
		self:update_music()
	end
	if self.transition then
		return Transition.update(self, dt)
	end
	-- Use press edges so even a single-frame click is enough.
	local click = input.is_mouse_pressed("left")
	if self.menu then
		Menu.update(self, click, dt)
		return
	end
	if self.reel then
		if input.is_action_pressed("quit") then
			if self.music then
				G.sound.pause(self.music)
			end
			Menu.open(self, "main")
		else
			local skip = click
				or input.is_action_pressed("wait")
				or input.is_action_pressed("confirm")
			if skip or Prologue.finished(self, dt) then
				Transition.start(self, skip and "fade" or "reveal", function()
					end_film(self)
				end)
			end
		end
		return
	end
	if self.dialogue then
		if input.is_action_pressed("quit") then
			Menu.open(self, "main")
		elseif
			Dialogue.advance(
				self,
				dt,
				click or input.is_action_pressed("confirm"),
				input.is_action_pressed("wait")
			)
		then
			Transition.start(self, self.battle and "deploy" or "fade", function()
				self.dialogue = nil
			end)
		end
		return
	end
	if self:scouting() then
		return
	end
	if self.workshop then
		return Workshop.update(self)
	end
	if self.shopping then
		Shop.update(self)
		return
	end
	if self.draft then
		if input.is_action_down("skills") then
			return
		end
		self:draft_input()
		return
	end
	if self.farewell then
		local scene = self.farewell
		scene.age = scene.age + dt
		local skip = click
			or input.is_action_pressed("wait")
			or input.is_action_pressed("confirm")
			or input.is_action_pressed("quit")
		if scene.age >= Farewell.duration or skip and scene.age > 0.15 then
			self.farewell = nil
			self:finish()
			self:update_music()
		end
		return
	end
	if self:ready() and input.is_action_down("skills") and not self.battle.arena.tutorial then
		return
	end
	local b = self.battle
	for i = #b.notes, 1, -1 do
		local n = b.notes[i]
		n.age = n.age + dt
		if n.age > 1.2 then
			table.remove(b.notes, i)
		end
	end
	local wiped = b.outcome == "Defeat" and self.run:survivors() == 0
	if input.is_action_pressed("quit") then
		if self.ability then
			self:refresh()
			return
		end
		if wiped then
			self:end_run()
		else
			Menu.open(self, "main")
		end
		return
	end
	Feedback.update(self, dt)
	local accept = b.outcome
		and (click or input.is_action_pressed("confirm"))
		and (not self.effects or self.outcome_time >= 0.3)
	if accept and b.outcome == "Victory" then
		Transition.start(self, "leave", function()
			self:advance()
		end)
		return
	end
	-- A lethal strike must reach the farewell and outcome before a restart.
	local dying = self.shot and self.shot.target.ally and self.shot.target.hp == 0
	if b.outcome ~= "Victory" and not dying then
		local draft = input.is_action_pressed("loadout") and not b.arena.tutorial
		if accept or draft or input.is_action_pressed("restart") then
			local regroup = draft or b.losses
			Transition.start(self, regroup and "leave" or "deploy", function()
				if wiped then
					return self:end_run()
				end
				if regroup then
					self.squads = nil
					self.workshop = b.losses or false
				end
				self:reset()
			end)
			return
		end
	end
	if b.outcome then
		local previous = self.outcome_time
		self.outcome_time = previous + dt
		if self.music and previous < 0.8 then
			self:update_music()
			if self.outcome_time >= 0.8 then
				G.sound.stop_source(self.music)
			end
		end
		return
	end
	-- Resolve clicks against the frame the player actually saw.
	local before = Layout.current()
	Layout.update(dt, Field.position(self, b.active))
	if self.motion then
		local m = self.motion
		local previous_tile = math.floor(m.age / m.step)
		m.age = m.age + dt
		for i = previous_tile + 2, math.min(#m.path, math.floor(m.age / m.step) + 1) do
			Feedback.step(self, m, i)
		end
		if m.age >= m.step * (#m.path - 1) then
			self.motion = nil
			if m.target or not m.unit.ally then
				self:attack(m.target)
			else
				self:refresh()
			end
		elseif math.floor(m.age / m.step) > previous_tile then
			self.play_combat("step")
		end
		return
	end
	if self.shot then
		local s = self.shot
		s.age = s.age + dt
		if s.ability then
			if s.age >= 0.22 and not s.resolved then
				s.resolved = Classes.cast(b, s.ability, s.target)
				if not s.resolved then
					self.shot = nil
					self:refresh()
					return
				end
				self.play_combat(CombatAudio.impact(b.active), b.active.kind)
				Feedback.impact(self, { target = s.target, angle = 0 })
				G.test.event("ability", {
					name = b.active.kit[s.ability].name,
					unit = b.active.name,
					target = s.target.name,
				})
			end
			if s.age >= 0.72 then
				self.shot = nil
				self:finish()
			end
			return
		end
		if self.trail then
			if s.amount then
				self.trail:update(dt)
			else
				self.trail:update(dt, Field.shot_position(self))
			end
		end
		if s.age >= 0.22 and not s.amount then
			s.amount, s.bonus, s.angle, s.affinity, s.critical, s.monsterBonus = b:strike(s.target)
			self.run:record_losses(b)
			Feedback.impact(self, s)
			if self.effects then
				G.camera.shake(s.target.hp == 0 and 4 or 2, 0.16, 15)
			end
			local impact = CombatAudio.impact(b.active)
			self.play_combat(impact)
			G.test.event("hit", {
				impact = impact,
				angle_bonus = s.angle,
				critical = s.critical,
				affinity = s.affinity,
				monster_bonus = s.monsterBonus,
				unit = b.active.name,
				target = s.target.name,
				damage = s.amount,
				hp = s.target.hp,
			})
		end
		if s.age >= 0.64 then
			self.shot = nil
			if s.target.ally and s.target.hp == 0 then
				self.farewell = { unit = s.target, age = 0 }
				self:update_music()
				G.test.event("fallen", { name = s.target.name })
			else
				self:finish()
			end
		end
		return
	end
	self.hot, self.hover = nil, nil
	if not b.active.ally then
		self.pause = self.pause - dt
		if self.pause <= 0 then
			local goal, victim = b:plan()
			if victim or goal ~= b.active.tile then
				self:move(goal, victim)
			else
				self:finish()
			end
		end
		return
	end
	local x, y = input.mouse_position()
	self.hot = Hud.button(Layout.footer_point(x, y))
	local kit = b.active.kit
	self.hotAbility = kit and Hud.ability_button(kit, Layout.footer_point(x, y))
	if kit then
		for i in ipairs(kit) do
			if input.is_action_pressed("pick" .. i) or click and self.hotAbility == i then
				if Classes.available(b, i) then
					self.ability = self.ability ~= i and i or nil
					Brass.press("ability/" .. i)
					self.moves = not self.ability and not b.active.origin and b:reachable(b.active)
						or {}
				end
				return
			end
		end

		if
			self.ability and (input.is_mouse_pressed("right") or input.is_action_pressed("undo"))
		then
			self:refresh()
			return
		end
	end
	local l = Layout.current()
	if not self.hotAbility and y > 100 * l.ui and y < l.height - 104 * l.ui then
		if click then
			self.hover =
				self:pick((x - before.left) / before.board, (y - before.top) / before.board)
		else
			self.hover = self:pick(Layout.board_point(x, y))
		end
	end
	-- Forecast one unit against the current board. Later enemy moves can change it.
	local enemy = self.hover and self.hover.unit
	if not enemy or enemy.ally or b.arena.tutorial then
		self.forecast = nil
	elseif not self.forecast or self.forecast.enemy ~= enemy then
		local goal, target = b:plan(enemy)
		local breach = goal == b.stronghold
		local damage = not breach and b:damage(enemy, target, goal)
		self.forecast = {
			enemy = enemy,
			goal = goal,
			target = damage and target,
			damage = damage,
			breach = breach,
		}
	end
	local market = Shop.near(b.active) and Hud.market_button(l, x, y)
	local activated =
		Brass.click(market and "market" or self.hot, not market and not self:allowed(self.hot))
	local shop_click = activated and market
		or not self.ability
			and click
			and self.hover == b.active.tile
			and self.hover.kind == "shop"
	if Shop.near(b.active) and (input.is_action_pressed("shop") or shop_click) then
		Brass.press("market")
		self.shopping = true
		return
	end
	if input.is_mouse_pressed("right") then
		self:command("undo")
	elseif activated and self.hot then
		self:command(self.hot)
	elseif click and not self.hot then
		self:choose(self.hover)
	else
		for _, action in ipairs({ "turn_left", "turn_right", "undo", "switch", "wait" }) do
			if input.is_action_pressed(action) then
				self:command(action)
				break
			end
		end
	end
end

-- Finish all offscreen work before binding the frame canvas. Canvas changes
-- reset the render target and do not form a stack.
function Game:prepare_scene()
	if self.stage == 1 and self.reel and not self.menu then
		return Prologue.prepare(self)
	end
	Sprites.prepare()
	Terrain.prepare()
	Landmarks.prepare(self.battle)
	local gfx = G.graphics
	if not self.sky_ready then
		gfx.set_canvas(self.sky)
		gfx.clear(22, 18, 44, 255)
		Sky.draw()
		gfx.set_canvas()
		self.sky_ready = true
	end
	if self.reel and not self.menu then
		return Prologue.prepare(self)
	end
	if self.battle and self.cached_arena ~= self.battle.arena then
		gfx.set_canvas(self.terrain)
		gfx.clear(0, 0, 0, 0)
		Field.terrain(self)
		gfx.set_canvas()
		self.cached_arena = self.battle.arena
	end
end

local function drawSky(self, l)
	local gfx = G.graphics
	-- Fill the background independently. On tall windows favor the moon
	-- on the right of the skyline when cropping the scenery.
	gfx.set_color("white")
	gfx.set_blend_mode("replace")
	local sky = (self.menu or self.dialogue or self.draft) and math.max(l.sky, l.height / 696)
		or l.sky
	gfx.draw_canvas(self.sky, (l.width - 1280 * sky) * 0.74, 0, 0, 1280 * sky, 700 * sky)
	gfx.set_blend_mode("alpha")
end

local function drawField(self, l, sx, sy)
	local gfx = G.graphics
	local tint = self.battle.arena.tint
	if tint then
		require("paint").rect(0, 0, l.width, l.height, tint, 96)
	end
	gfx.set_scissor(
		0,
		math.floor(96 * l.ui * sy),
		math.floor(l.width * sx + 0.5),
		math.floor((l.height - 200 * l.ui) * sy)
	)
	local dx, dy = G.camera.shake_offset()
	gfx.push()
	gfx.translate(l.left - math.floor(dx + 0.5), l.top - math.floor(dy + 0.5))
	gfx.scale(l.board, l.board)
	gfx.set_color("white")
	gfx.set_blend_mode("premultiplied")
	gfx.draw_canvas(self.terrain, 0, 0)
	gfx.set_blend_mode("alpha")
	Field.draw(self)
	Campaign.marker(self, Field.position)
	gfx.pop()
	gfx.clear_scissor()
end

local function drawScene(self, l, sx, sy)
	if self.reel and not self.menu then
		return Prologue.draw(self, l)
	end
	if self.menu then
		Menu.draw(self, l)
		return
	end
	if self.dialogue then
		return Dialogue.draw(self, l)
	end
	if self.workshop then
		return Workshop.draw(self, l)
	end
	if self.draft then
		Hud.draft(self.draft, l, self.hot, self.time)
		if input.is_action_down("skills") then
			Hud.links(self.draft, l)
		end
		return
	end

	drawField(self, l, sx, sy)
	Hud.draw(self, l)
	if self.farewell then
		Farewell.draw(self, l)
	elseif self.shopping then
		Shop.draw(self, l)
	elseif self:ready() and input.is_action_down("skills") and not self.battle.arena.tutorial then
		Hud.skills(self, l)
	end
end

-- Keep the coarse grid on the skyline. Units and tile borders share the HUD grid.
local function beginLayer(canvas, width, height, l)
	local gfx = G.graphics
	canvas = canvas or gfx.new_canvas(width, height, { filter = "nearest" })
	gfx.set_canvas(canvas)
	gfx.clear(18, 16, 36, 255)
	gfx.push()
	gfx.scale(width / l.width, height / l.height)
	return canvas
end

local function blit(canvas, l)
	local gfx = G.graphics
	gfx.set_color("white")
	gfx.set_blend_mode("replace")
	gfx.draw_canvas(canvas, 0, 0, 0, l.width, l.height)
	gfx.set_blend_mode("alpha")
end

function Game:draw()
	local gfx = G.graphics
	local l = Layout.current()
	self:prepare_scene()
	local showSky = not self.reel or self.menu
	local sx, sy = 1, 1
	if self.pixelArt then
		if showSky then
			self.skyCanvas = beginLayer(self.skyCanvas, 640, 400, l)
			drawSky(self, l)
			gfx.pop()
		end
		local w, h = 1280, 800
		self.frameCanvas = beginLayer(self.frameCanvas, w, h, l)
		sx, sy = w / l.width, h / l.height
		if showSky then
			blit(self.skyCanvas, l)
		end
	elseif showSky then
		drawSky(self, l)
	end
	drawScene(self, l, sx, sy)
	if self:scouting() then
		Hud.intel(self, l)
	elseif self.transition then
		Transition.draw(self, l)
	end
	if self.pixelArt then
		gfx.pop()
		gfx.set_canvas()
		blit(self.frameCanvas, l)
	end
end

Game.scenarios = require("playtest")
Game.test_inputs = Game.scenarios.victory
return Game
