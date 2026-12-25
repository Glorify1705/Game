local Facing = require("facing")
-- Exercise the same mouse and key bindings that a player uses.
local Layout = require("layout")
local Test = {}
local function board_point(x, y)
	local l = Layout.current()
	return l.left + x * l.board, l.top + y * l.board
end
local function press_mouse()
	G.test.mouse_down(0)
	G.test.wait_frames(1)
	G.test.mouse_up(0)
	G.test.wait_frames(1)
end

local function click(x, y)
	G.test.mouse_move(x, y)
	G.test.wait_frames(2)
	press_mouse()
end

-- Track a moving tile until the press.
local function click_board(x, y)
	G.test.mouse_move(board_point(x, y))
	G.test.wait_frames(2)
	for _ = 1, 60 do
		local l = Layout.current()
		local sx, sy = board_point(x, y)
		if sx >= 0 and sx < l.width and sy > 100 * l.ui and sy < l.height - 104 * l.ui then
			G.test.mouse_move(sx, sy)
			press_mouse()
			return
		end
		G.test.wait_frames(1)
	end
	error("Board target never entered the viewport")
end

local function tap(key)
	G.test.key_down(key)
	G.test.wait_frames(1)
	G.test.key_up(key)
	G.test.wait_frames(1)
end

local function await_input(game)
	-- Six enemies can each move, attack and pause before the next action.
	for _ = 1, 720 do
		if game:ready() or game.battle.outcome then
			return
		end
		G.test.wait_frames(1)
	end
	error("enemy phase stalled")
end

local function settle(g)
	for _ = 1, 75 do
		if not g.transition then
			return
		end
		G.test.wait_frames(1)
	end
	error("transition stalled")
end
local function skip_intro(g)
	tap("space")
	settle(g)
	assert(g.dialogue and g.dialogue.line == 1)
	tap("space")
	settle(g)
	assert(not g.dialogue)
end
local function deploy(a, b)
	tap("return")
	tap(tostring(a))
	tap(tostring(b))
	tap("return")
end
local function solo(self)
	if self.menu then
		local effects = self.effects
		self.effects = false
		self:begin_stage(2)
		skip_intro(self)
		self.crew[1] = require("skills").offers[1][2]
		deploy(1, 2)
		self.effects = effects
		assert(self.battle)
	end
end

function Test.combat_audio(self)
	local audio = require("combat_audio")
	local expected = {
		"lance",
		"burst",
		"heavy",
		"burst",
		"blade",
		"burst",
		"heavy",
		"burst",
		"lance",
		"burst",
		"burst",
	}
	for i, hero in ipairs(require("loadout").heroes) do
		assert(audio.impact(hero) == expected[i])
	end
	assert(audio.impact({ kind = "guard", range = 1 }) == "heavy")
	assert(audio.impact({ kind = "guard", range = 3 }) == "burst")
	for _ = 1, 2 do
		for _, name in ipairs({ "step", "lance", "blade", "heavy", "cast", "burst" }) do
			self.play_combat(name)
			G.test.wait_frames(4)
		end
	end
end

function Test.music(self)
	solo(self)
	local source = assert(self.music)
	assert(G.sound.is_playing(source))
	local gain = self.music_gain
	tap("m")
	assert(self.music_gain == 0)
	tap("r")
	settle(self)
	assert(self.music == source and self.music_gain == 0)
	tap("m")
	assert(self.music_gain == gain and gain > 0)
end

-- Let the idle cycle play, then walk in both directions for frame captures.
function Test.animation(self)
	solo(self)
	local b = self.battle
	local hero = b.active
	local x, y = board_point(hero.tile.x, hero.tile.y)
	G.test.mouse_move(x, y)
	G.test.mouse_wheel(0, 3)
	G.test.wait_frames(92)
	for _, r in ipairs({ 9, 15 }) do
		local goal = b:cell(4, r)
		click_board(goal.x, goal.y)
		assert(self.motion and self.motion.unit == hero)
		await_input(self)
		assert(hero.tile == goal and Facing.left(hero.facing) == (r > 12))
		G.test.wait_frames(24)
		tap("z")
		assert(not Facing.left(hero.facing) and hero.tile == b:cell(4, 12))
	end
end

function Test.opening(self)
	solo(self)
	local b = self.battle
	G.test.wait_frames(3)
	tap("tab")
	assert(b.active == b.units[2], "Tab should select Orin")
	local l = Layout.current()
	click(l.margin + 912 * l.ui, l.footer + 742 * l.ui)
	assert(b.active == b.units[1], "Switch should select Vela")
	local home = b.active.tile
	local goal = b:cell(6, 12)
	click_board(goal.x, goal.y)
	await_input(self)
	assert(b.active.tile == goal and b.active.origin == home)
	tap("z")
	assert(b.active.tile == home and not goal.unit, "undo should restore occupancy")
end

-- Use independent screen positions for Switch, then exercise the board
-- after changing the aspect ratio again in the same session.
function Test.resize(self)
	solo(self)
	local b = self.battle
	G.window.set_dimensions(640, 800)
	click(456, 771)
	assert(b.active == b.units[2], "Switch missed in a tall window")
	G.window.set_dimensions(1280, 720)
	click(885, 668)
	assert(b.active == b.units[1], "Switch missed in a wide window")
	G.window.set_dimensions(946, 1160)
	Test.opening(self)
end

local function play_to_victory(self)
	local b = self.battle
	for _ = 1, 48 do
		await_input(self)
		if b.outcome then
			break
		end
		local u = b.active
		local goal, v = b:plan()
		if goal ~= u.tile then
			click_board(goal.x, goal.y)
			await_input(self)
			assert(u.tile == goal, u.name .. " failed to reach " .. goal.c .. "," .. goal.r)
		end
		if b:damage(u, v) then
			G.test.mouse_move(board_point(v.tile.x, v.tile.y - 30))
			G.test.wait_frames(9)
			click_board(v.tile.x, v.tile.y - 30)
			assert(self.shot, "attack click missed")
		else
			tap("space")
		end
	end
	assert(b.outcome == "Victory", "expected to defeat the guardians")
	G.test.wait_frames(12)
end

function Test.victory(self)
	Test.opening(self)
	play_to_victory(self)
end

local function check_market()
	local run = require("run").new()
	assert(run:reward() == 6)
	run.cash = 100
	assert(run:reward() == 7)
	for i = 1, 3 do
		run:deal()
		if i <= 2 then
			assert(run:buy(1) and run:buy(2))
		end
		assert(run:buy(3))
		for _, c in ipairs(run.pack) do
			assert(not run.hired[c.name])
		end
		assert(run:buy(1))
	end
	assert(#run.crew == 3)
	while run:survivors() < #require("loadout").heroes do
		run:deal()
		for i = 1, 2 do
			if run.stock[i].hero then
				assert(run:buy(i))
			end
		end
	end
	run.final = true
	run.mods.range, run.mods.atk, run.mods.steps = 1, 2, 2
	run:deal()
	for i = 1, 4 do
		assert(run:buy(i))
		local seen = {}
		for _, c in ipairs(run.pack) do
			assert(c.stat and not seen[c.stat] and c.stat ~= "income" and not c.limit)
			seen[c.stat] = true
		end
		assert(run:buy(2))
	end
end

-- Paired skirmishes on the same maps, with and without the party link.
function Test.synergies()
	local Battle = require("battle")
	local Classes = require("classes")
	local maps = require("scenarios")
	local function fight(pair, arena, linked)
		local b = Battle.new(5, { { pair[3], pair[2] } }, arena)
		if not linked then
			for i = 1, 2 do
				b.units[i][pair[1]] = nil
			end
		end
		for turn = 1, 160 do
			local u = b.active
			local p, v = b:plan()
			b:move(p)
			if not u.ally then
				Classes.react(b, u)
			end
			if u.hp > 0 then
				local cast = false
				if u.kit then
					for i, a in ipairs(u.kit) do
						local target = a.friendly and u.partner or v
						if Classes.cast(b, i, target) then
							cast = true
							break
						end
					end
				end
				if not cast then
					b:strike(v)
				end
			end
			b:finish()
			for _, unit in ipairs(b.units) do
				assert((unit.hp > 0) == (unit.tile.unit == unit))
			end
			if b.outcome then
				return b.outcome == "Victory" and 1 or 0, b.round
			end
		end
		error("Stalled skirmish: " .. pair[4] .. " / " .. arena.name)
	end
	for _, pair in ipairs(Classes.pairs) do
		local wins, base, rounds = 0, 0, 0
		for _, arena in ipairs(maps) do
			local won, n = fight(pair, arena, true)
			wins = wins + won
			rounds = rounds + n
			base = base + fight(pair, arena, false)
		end
		G.test.metric(pair[1] .. "_wins", wins)
		G.test.metric(pair[1] .. "_baseline", base)
		G.test.metric(pair[1] .. "_rounds", rounds / #maps)
	end
	G.test.metric("maps", #maps)
	G.test.wait_frames(2)
end

function Test.classes(self)
	local Classes = require("classes")
	local Battle = require("battle")
	local arena = require("arenas")[3]
	local function match(ids)
		local b = Battle.new(5, { ids }, arena)
		local u, v = b.active, b.units[b.allies + 1]
		for _, q in ipairs(u.tile.neighbors) do
			if not q.unit then
				b:relocate(v, q)
				break
			end
		end
		v.hp, v.max_hp = 50, 50
		return b, u, v
	end
	local b, u, v = match({ 7, 5, 1 })
	assert(#b.links == 2 and u.trigrams and u.shock)
	local damage = b:damage(u, v)
	assert(Classes.cast(b, 1, v) and v.hp == 50 - damage - u.atk)
	assert(not Classes.cast(b, 1, v))
	local home = v.tile
	assert(Classes.cast(b, 2, v) and (home ~= v.tile or v.hp < 50 - damage - u.atk - 1))
	b, u, v = match({ 10, 4 })
	v.origin = b.units[#b.units].tile
	assert(Classes.react(b, v) and v.hp == 46 and not Classes.react(b, v))
	assert(Classes.cast(b, 1, v))
	local hp = v.hp
	assert(Classes.cast(b, 2, v) and v.hp <= hp - u.critPower - 1)
	b, u, v = match({ 9, 1 })
	assert(Classes.cast(b, 1, v) and u.air and not b:damage(v, u))
	b:finish()
	b:finish()
	while not b.active.ally do
		b:finish()
	end
	assert(not u.air and v.hp == 44)
	b, u, v = match({ 9, 11 })
	assert(Classes.cast(b, 1, v) and not u.air and v.hp == 44)
	b, u, v = match({ 11, 7 })
	local friend = b.units[2]
	assert(Classes.cast(b, 2, v))
	local _, tiles = b:reachable(v)
	assert(#tiles == 1)
	assert(Classes.cast(b, 1, friend) and friend.haste)
	friend.hp = 1
	assert(Classes.cast(b, 3, friend) and friend.hp == 5)
	b, u, v = match({ 8, 6 })
	friend = b.units[2]
	b:inflict(v, friend, 100)
	assert(friend.hp == 1 and u.spent)
	assert(Classes.cast(b, 1, friend) and friend.hp == 5)
	assert(Classes.cast(b, 2, v))
	b:inflict(v, friend, 100)
	assert(friend.hp == 0 and not friend.tile.unit)
	self.effects = false
	self:begin_stage(arena)
	for id = 3, 11 do
		self.run.owned[id] = true
	end
	tap("return")
	click(407, 650)
	assert(self.draft.page == 2)
	G.test.wait_frames(6)
	tap("8")
	tap("9")
	tap("x")
	tap("0")
	G.test.key_down("k")
	G.test.wait_frames(6)
	G.test.key_up("k")
	tap("return")
	b = self.battle
	assert(b.active.hero == 8 and b.units[4].hero == 10 and #b.links == 1)
	friend = b.units[2]
	friend.hp = 2
	tap("1")
	assert(self.ability == 1)
	G.test.wait_frames(6)
	click_board(friend.tile.x, friend.tile.y - 30)
	G.test.wait_frames(48)
	assert(friend.hp == 6 and b.active == friend)
	tap("tab")
	G.test.wait_frames(6)
	assert(b.active.hero == 11)
	click(91, 665)
	assert(self.ability == 1)
	tap("escape")
	assert(not self.menu and not self.ability)
	self.effects = true
	tap("tab")
	tap("tab")
	assert(b.active.hero == 9)
	v = b.units[5]
	for _, q in ipairs(friend.tile.neighbors) do
		if not q.unit then
			b:relocate(v, q)
			break
		end
	end
	tap("1")
	assert(self.ability == 1)
	G.test.mouse_move(board_point(v.tile.x, v.tile.y - 30))
	G.test.wait_frames(6)
	local before = v.hp
	click_board(v.tile.x, v.tile.y - 30)
	G.test.wait_frames(49)
	assert(v.hp == math.max(0, before - 6) and not friend.air)
end

function Test.orders(self)
	local Battle, Classes = require("battle"), require("classes")
	self.effects = false
	self:begin_stage(require("arenas")[3])
	deploy(1, 2)
	local b = self.battle
	local vela, orin, foe, rear = b.units[1], b.units[2], b.units[3], b.units[4]
	b:relocate(foe, b:cell(5, 12))
	b:relocate(rear, b:cell(6, 12))
	foe.hp, foe.max_hp = 20, 20
	G.test.mouse_move(board_point(foe.tile.x, foe.tile.y - 30))
	G.test.wait_frames(5)
	assert(
		self.forecast and self.forecast.enemy == foe and self.forecast.target and b.active == vela
	)
	local hp = rear.hp
	tap("1")
	assert(self.ability == 1 and Classes.preview(b, 1, foe):find("behind"))
	G.test.wait_frames(5)
	click_board(foe.tile.x, foe.tile.y - 30)
	G.test.wait_frames(48)
	assert(rear.hp == hp - 3 and foe.hp < 20 and b.active == orin)
	click(91, 665)
	assert(self.ability == 1)
	click_board(foe.tile.x, foe.tile.y - 30)
	G.test.wait_frames(24)
	assert(foe.disrupted and not b:damage(foe, vela))
	G.test.wait_frames(25)
	assert(b.active == foe and #select(2, b:reachable(foe)) > 1)
	b:finish()
	assert(not foe.disrupted)
	local trial = Battle.new(5, { { 1, 2 } }, 3)
	vela, orin, foe = trial.units[1], trial.units[2], trial.units[3]
	local a = vela.tile
	local c = trial:cell(4, 13)
	trial:relocate(orin, c)
	assert(Classes.cast(trial, 2, orin))
	assert(vela.tile == c and c.unit == vela and orin.tile == a and a.unit == orin)
	trial:finish()
	trial:relocate(foe, trial:cell(5, 13))
	local raw = trial:damage(foe, vela)
	assert(Classes.cast(trial, 2, vela) and not Classes.available(trial, 2))
	trial:finish()
	assert(trial:damage(foe, vela) == math.max(0, raw - 3))
	assert(trial:strike(vela) == math.max(0, raw - 3) and not vela.ward)
end

function Test.recruitment(self)
	self.effects = false
	self:begin_stage(require("scenarios")[1])
	local run = self.run
	local first, second = run.stock[1], run.stock[2]
	local function selectHero(id)
		local page = id > 6 and 2 or 1
		if self.draft.page ~= page then
			tap("tab")
		end
		local slot = (id - 1) % 6
		click(240 + 374 * (slot % 3), 280 + 172 * math.floor(slot / 3))
	end
	G.test.wait_frames(4)
	tap("return")
	tap("1")
	selectHero(first.hero)
	assert(self.draft.recruit == first.hero and run.cash == 8)
	G.test.wait_frames(6)
	tap("escape")
	assert(not self.draft.recruit and not first.sold and run.cash == 8)
	tap(require("loadout").key(first.hero))
	click(760, 480)
	assert(
		run.owned[first.hero] and first.sold and run.cash == 4 and self.draft:slot(first.hero) == 2
	)
	selectHero(first.hero)
	assert(not self.draft:slot(first.hero) and run.cash == 4)
	tap("z")
	assert(self.workshop and first.sold and not second.sold)
	tap("3")
	assert(run.pack and run.cash == 0)
	G.test.wait_frames(6)
	tap("2")
	tap("return")
	selectHero(second.hero)
	assert(not self.draft.recruit and not run.owned[second.hero] and #run.crew == 1)
	tap("2")
	tap("return")
	assert(self.battle and self.battle.allies == 2)
end

function Test.draft(self)
	self.effects = false
	tap("2")
	tap("return")
	local run = self.run
	assert(self.workshop and not self.reel and run.cash == 8)
	G.test.wait_frames(5)
	local hero = run.stock[1].hero
	local other = run.stock[2].hero
	assert(hero ~= other)
	click(190, 330)
	tap("1")
	assert(run.cash == 4 and run.owned[hero])
	tap("4")
	assert(not run.pack)
	tap("3")
	local pack = run.pack
	assert(pack and pack[1] ~= pack[2] and pack[2] ~= pack[3])
	G.test.wait_frames(6)
	tap("escape")
	tap("return")
	tap("r")
	tap("return")
	assert(pack == run.pack and run.cash == 0)
	tap("2")
	assert(self.crew[1] == pack[2])
	tap("return")
	tap(require("loadout").key(other))
	assert(#self.draft.picks == 0)
	tap(require("loadout").key(hero))
	tap("return")
	assert(self.draft)
	tap("z")
	assert(self.workshop and run.stock[1].sold)
	tap("return")
	tap("2")
	G.test.wait_frames(5)
	tap("return")
	assert(self.battle and self.squads[1][1] == hero)
	tap("l")
	tap("z")
	assert(run.stock[1].sold and run.cash == 0)
	self:begin_stage(2)
	skip_intro(self)
	local stock = self.run.stock
	tap("r")
	assert(self.run.cash == 6 and self.run.stock ~= stock)
	tap("4")
	local choices = self.run.pack
	G.test.wait_frames(5)
	for i, c in ipairs(choices) do
		if c.stat ~= "income" and c.stat ~= "gold" then
			tap(tostring(i))
			deploy(1, 2)
			if c.stat == "rear" then
				assert(self.battle.rear == c.amount)
				break
			end
			for j = 1, 2 do
				assert(
					self.battle.units[j][c.stat] == require("loadout").heroes[j][c.stat] + c.amount
				)
			end
			break
		end
	end
	assert(self.run.cash == 1 and self.battle)
	check_market()
end

function Test.defeat(self)
	solo(self)
	for _ = 1, 24 do
		await_input(self)
		if self.battle.outcome then
			break
		end
		tap("space")
	end
	assert(self.battle.outcome == "Defeat", "unopposed guardians should win")
	G.test.wait_frames(55)
	assert(not self.music or not G.sound.is_playing(self.music))
	assert(self.run:survivors() == 0)
	tap("r")
	settle(self)
	assert(self.menu == "main" and not self.run and not self.battle)
	assert(not self.music or G.sound.is_playing(self.music))
end
function Test.menu(self)
	assert(self.menu == "main")
	tap("down")
	tap("down")
	tap("return")
	assert(self.menu == "options")
	local vol = self.volume
	tap("return")
	assert(self.volume ~= vol)
	tap("down")
	local effects = self.effects
	tap("return")
	assert(self.effects ~= effects)
	tap("down")
	local cues = require("cues")
	local before, music = cues.level, self.volume
	for i = 1, 5 do
		tap("return")
		assert(cues.level == (before + i) % 5 and self.volume == music)
		assert(G.save.get("options", "sound") == cues.level)
	end
	tap("down")
	local pixels = self.pixelArt
	tap("return")
	assert(self.pixelArt ~= pixels and G.save.get("options", "pixelArt") == self.pixelArt)
	tap("return")
	assert(self.pixelArt == pixels and G.save.get("options", "pixelArt") == pixels)
	tap("escape")
	for _ = 1, 3 do
		tap("down")
	end
	tap("return")
	assert(self.menu == "credits")
	tap("escape")
	tap("return")
	assert(self.reel)
	tap("escape")
	local paused = self.reel
	local cue = self.music
	assert(not cue or not G.sound.is_playing(cue))
	G.test.wait_frames(3)
	assert(self.menu == "main" and self.reel == paused)
	tap("return")
	assert(not self.menu and self.reel > paused)
	assert(not cue or G.sound.is_playing(cue))
	skip_intro(self)
	assert(self.track_title == "Glass Meridian" and (not cue or not G.sound.is_playing(cue)))
	local b = self.battle
	tap("escape")
	assert(self.menu == "main")
	tap("return")
	assert(not self.menu and self.battle == b)
end

local function drill(self)
	tap("s")
	assert(self.stage == 1 and self.reel)
	skip_intro(self)
	local b = self.battle
	for i = 1, 2 do
		await_input(self)
		assert(b.active.id == i)
		tap("space")
		assert(b.active.id == i and not b.active.done)
		if b.active.range == 1 then
			local goal = b:cell(10, b.active.tile.r)
			click_board(goal.x, goal.y)
			await_input(self)
			assert(b.active.tile == goal)
		end
		local target = b.units[2 + i]
		click_board(target.tile.x, target.tile.y - 30)
		await_input(self)
		assert(target.hp == 0)
	end
	assert(b.outcome == "Victory" and b.gold == 0)
	G.test.wait_frames(23)
	tap("return")
	settle(self)
	assert(self.stage == 1 and self.encounter == 2 and not self.reel and self.workshop)
end

function Test.tutorial(self)
	self.effects = false
	drill(self)
	deploy(2, 1)
	local b = self.battle
	assert(b.banner and b.arena.academy)
	-- Start one move away to test taking the flag with the rivals still up.
	b:relocate(b.active, b:cell(12, 10))
	self:refresh()
	click_board(b.banner.x, b.banner.y)
	await_input(self)
	assert(not b.outcome and b.active.tile == b.banner)
	tap("space")
	assert(b.outcome == "Victory")
	G.test.wait_frames(18)
	tap("return")
	assert(not self.reel and self.stage == 1 and self.encounter == 3 and self.workshop)
	assert(require("campaign").unlocked() == 1)
	deploy(2, 1)
	assert(self.battle.captain and not self.battle.banner)
end

local function provision(run)
	local weights = {
		atk = 10,
		range = 9,
		hp = 11,
		steps = 5,
		rear = 4,
		income = 2,
		gold = 1,
		Tavi = 10,
		Kit = 9,
		Sol = 8,
		Pax = 7,
		Mira = 6,
		Nell = 5,
	}
	local function buy(id)
		if not run:buy(id) then
			return
		end
		local best, value = 1, -1
		for j, c in ipairs(run.pack) do
			local score = weights[c.stat or c.name] or 0
			if score > value then
				best, value = j, score
			end
		end
		assert(run:buy(best))
	end
	buy(4)
	if #run.crew < 3 then
		buy(3)
	end
	if #run.crew == 3 and not run.stock[3].sold then
		buy(3)
	end
end

local function campaign(self, fast)
	local chapters = require("campaign").chapters
	if fast then
		self:begin_stage(1)
	else
		drill(self)
	end
	local previous = 0
	local run = self.run
	for n = fast and 1 or 2, 24 do
		local i, j = math.ceil(n / 3), (n - 1) % 3 + 1
		assert(self.stage == i and self.encounter == j and self.run == run)
		assert((self.reel ~= nil) == (j == 1))
		if self.reel then
			skip_intro(self)
		else
			assert(not self.dialogue)
		end
		if n > 1 then
			assert(self.workshop)
			if run:survivors() == 1 and run.stock[1].hero then
				run:buy(1)
			end
			-- There is no later market to save for. Bring every available reserve.
			if run.final then
				for offer = 1, 2 do
					if run.stock[offer].hero and not run.stock[offer].sold then
						run:buy(offer)
					end
				end
			end
			provision(run)
			local party = {}
			for _, id in ipairs({ 2, 4, 6, 1, 3, 5, 10, 9, 7, 8, 11 }) do
				if run.owned[id] and #party < (run.final and 4 or 2) then
					table.insert(party, id)
				end
			end
			if fast then
				self.workshop = false
				self.squads = { party }
				self:reset()
			else
				tap("return")
				settle(self)
				for _, id in ipairs(party) do
					tap(require("loadout").key(id))
				end
				tap("return")
				settle(self)
			end
		end
		local b = self.battle
		assert((b.captain ~= nil) == (j == 3))
		if j == 3 then
			assert(not b.banner and not b.arena.targets and b.arena.boss == chapters[i])
			local total = 0
			for _, u in ipairs(b.units) do
				if not u.ally then
					total = total + u.hp
				end
			end
			assert(total > previous)
			previous = total
			G.test.event("boss", { chapter = i, name = b.captain.name, hp = total })
		end
		if fast then
			for turn = 1, 200 do
				local goal, v = b:plan()
				b:move(goal)
				b:strike(v)
				self:finish()
				if b.outcome then
					break
				end
			end
			assert(b.outcome == "Victory", n .. " " .. b.arena.name .. " " .. run:summary())
		else
			play_to_victory(self)
			G.test.wait_frames(11)
		end
		assert(require("campaign").unlocked() == math.min(8, i + (j == 3 and 1 or 0)))
		tap("return")
		settle(self)
	end
	assert(self.reel and not self.run)
	tap("space")
	settle(self)
	assert(self.menu == "credits")
	tap("escape")
	tap("s")
	assert(self.menu == "chapters" and self.unlocked == #chapters)
	tap("down")
	tap("return")
	assert(self.stage == 2 and self.draft and self.reel and self.run.cash == 8)
end

function Test.campaign(self)
	campaign(self, false)
end
function Test.run(self)
	self.effects = false
	campaign(self, true)
end

function Test.arenas(self)
	self.effects = false
	for i, arena in ipairs(require("arenas")) do
		self:begin_stage(arena)
		if self.draft then
			deploy(1, 2)
		end
		local b = self.battle
		assert(b.arena == arena and arena.size >= 20 and #b.cells == arena.size ^ 2)
		local visited = { [b.active.tile] = true }
		local queue = { b.active.tile }
		local j = 1
		while j <= #queue do
			for _, q in ipairs(queue[j].neighbors) do
				if not visited[q] and not q.blocked then
					visited[q] = true
					table.insert(queue, q)
				end
			end
			j = j + 1
		end
		for _, p in ipairs(b.cells) do
			assert(p.blocked or visited[p], arena.name .. " has an isolated tile")
		end
		G.test.wait_frames(4)
		tap("f")
		G.test.wait_frames(4)
	end
end

function Test.market(self)
	solo(self)
	local b = self.battle
	local u = b.active
	local l = Layout.current()
	click(l.margin + 945 * l.ui, 50 * l.ui)
	assert(self.shopping)
	tap("1")
	assert(b.gold == 60, "Full HP cannot be healed")
	tap("2")
	assert(u.atk == 4 and b.gold == 20)
	tap("2")
	tap("3")
	assert(u.atk == 4 and u.steps == 3 and b.gold == 20)
	tap("escape")
	assert(not self.shopping and not self.menu)
	tap("r")
	settle(self)
	b = self.battle
	local shop = b:cell(5, 12)
	click_board(shop.x, shop.y)
	await_input(self)
	assert(b.active.tile == shop)
	tap("b")
	tap("3")
	tap("b")
	tap("z")
	assert(b.gold == 30 and b.active.steps == 4 and b.active.tile == shop)
	local old = Layout.current().board
	tap("f")
	assert(Layout.current().board < old)
	G.test.mouse_wheel(0, 1)
	G.test.wait_frames(2)
	assert(Layout.current().zoom > 1)
	tap("c")
	local x, y = Layout.board_point(board_point(shop.x, shop.y))
	assert(math.abs(x - shop.x) < 0.01 and math.abs(y - shop.y) < 0.01)
end

local function burst(self, kind)
	for _, event in ipairs(self.bursts) do
		if event.kind == kind then
			return event
		end
	end
end

function Test.permadeath(self)
	self.effects = false
	-- A training defeat never costs a hero.
	self:begin_stage(1)
	skip_intro(self)
	local b = self.battle
	for i = 1, 2 do
		b.units[i].hp = 0
		b.units[i].tile.unit = nil
	end
	b.active = b.units[3]
	self:finish()
	assert(b.outcome == "Defeat" and self.run:survivors() == 2)
	tap("return")
	assert(self.battle.active.hp > 0)
	self:begin_stage(2)
	skip_intro(self)
	deploy(2, 1)
	local run = self.run
	b = self.battle
	local guard, target = b.units[3], b.units[1]
	b:relocate(guard, b:cell(5, 12))
	b.active = guard
	target.hp = 1
	self:attack(target)
	G.test.wait_frames(17)
	assert(run.fallen[2] and not run.owned[2] and run.owned[1])
	tap("r")
	assert(self.battle == b)
	G.test.wait_frames(34)
	assert(self.farewell)
	tap("space")
	tap("r")
	assert(self.workshop and run:survivors() == 1)
	G.test.wait_frames(6)
	tap("return")
	tap("2")
	assert(#self.draft.picks == 0)
	tap("1")
	G.test.wait_frames(6)
	tap("return")
	assert(self.battle.allies == 1 and self.battle.active.name == "Vela")
	b = self.battle
	for _, enemy in ipairs(b.units) do
		if not enemy.ally then
			enemy.hp = 0
			enemy.tile.unit = nil
		end
	end
	tap("space")
	tap("return")
	assert(self.workshop and self.encounter == 2 and not run.owned[2])
	for _ = 1, 8 do
		for _, card in ipairs(run.stock) do
			assert(card.hero ~= 2)
		end
		run:deal()
	end
	self:enter_stage(3, 1)
	tap("space")
	assert(
		self.dialogue
			and self.dialogue.speakers[1] ~= "Orin"
			and self.dialogue.speakers[2] ~= "Orin"
	)
	G.test.wait_frames(5)
	tap("space")
	tap("return")
	tap("1")
	tap("return")
	b = self.battle
	b.active.hp = 0
	b.active.tile.unit = nil
	b.active = b.units[2]
	self:finish()
	assert(b.outcome == "Defeat" and run:survivors() == 0)
	G.test.wait_frames(5)
	tap("return")
	assert(self.menu == "main" and not self.run)
	self:begin_stage(2)
	assert(self.run.owned[1] and self.run.owned[2] and not next(self.run.fallen))
end

function Test.company(self)
	local Battle, Campaign = require("battle"), require("campaign")
	local trio = Battle.new(5, { { 1, 2, 3 } }, 3, { require("skills").offers[1][3] })
	assert(trio.perks.Nell == 2 and trio.units[3].steps == 3)
	assert(trio.units[4].max_hp == 6 and not trio.units[3].partner)
	for id = 1, 3 do
		assert(trio.active == trio.units[id])
		trio:finish()
	end
	assert(not trio.active.ally)
	for chapter = 1, 8 do
		for encounter = 1, 3 do
			local arena = Campaign.arena(chapter, encounter)
			if not arena.tutorial then
				local full = Battle.new(5, { { 1, 2, 3, 4 } }, arena)
				assert(full.allies == 4 and #full.units == 4 + full.enemies)
			end
		end
	end
	self.effects = false
	self:begin_stage(require("arenas")[3])
	local hire1, hire2 = self.run.stock[1].hero, self.run.stock[2].hero
	tap("1")
	tap("2")
	tap("return")
	tap("2")
	tap("1")
	tap(require("loadout").key(hire1))
	G.test.wait_frames(5)
	assert(#self.draft.picks == 3 and self.run:reward(1) == 4)
	tap(require("loadout").key(hire2))
	G.test.wait_frames(6)
	tap("return")
	local b = self.battle
	assert(b.allies == 4 and b.extra == 2 and self.run:reward(b.extra) == 3)
	local u, v = b.active, b.units[5]
	assert(v.hp == 8 and u.partner == b.units[2] and not b.units[3].partner)
	for i = 2, 4 do
		tap("tab")
		assert(b.active == b.units[i])
	end
	tap("tab")
	assert(b.active == u)
	self:choose(b.units[4].tile)
	assert(b.active == b.units[4])
	tap("tab")
	b:relocate(v, b:cell(5, 12))
	v.hp, v.max_hp = 50, 50
	for i = 1, 2 do
		local preview, _, _, affinity, critical = b:damage(u, v)
		assert(not critical and affinity == 1 and b:strike(v) == preview)
	end
	v.displayHP = v.hp
	assert(u.hits == 2)
	self:refresh(true)
	self.effects = true
	G.test.mouse_move(board_point(v.tile.x, v.tile.y - 30))
	G.test.wait_frames(9)
	local forecast, _, _, _, crit = b:damage(u, v)
	assert(crit and u.hits == 2)
	click_board(v.tile.x, v.tile.y - 30)
	G.test.wait_frames(20)
	assert(self.shot.critical and self.shot.amount == forecast and u.hits == 0)
	await_input(self)
	b.active = v
	u.hp = 1
	assert(select(4, b:damage(v, u)) == -1)
	self:attack(u)
	G.test.wait_frames(67)
	assert(self.farewell and self.farewell.unit == u and not b.outcome)
	self.farewell.age = require("farewell").duration - 0.02
	G.test.wait_frames(2)
	assert(not self.farewell and not b.outcome)
	for i = 2, 3 do
		local ally = b.units[i]
		ally.hp = 0
		ally.tile.unit = nil
	end
	local last = b.units[4]
	b:relocate(last, b:cell(4, 12))
	last.hp = 1
	b.active = v
	self:attack(last)
	G.test.wait_frames(55)
	assert(self.farewell and not b.outcome)
	tap("return")
	assert(not self.farewell and b.outcome == "Defeat")
	G.test.wait_frames(6)
end

function Test.feedback(self)
	solo(self)
	self.effects = true
	local b = self.battle
	local goal = b:cell(6, 12)
	local v, w = b.units[3], b.units[4]
	b:relocate(v, b:cell(7, 12))
	b:relocate(w, b:cell(5, 13))
	v.facing = Facing.toward(goal, v.tile)
	v.hp = 2
	self:refresh(true)
	G.test.mouse_move(board_point(goal.x, goal.y))
	G.test.wait_frames(10)
	click_board(goal.x, goal.y)
	assert(self.motion and burst(self, "dust"))
	await_input(self)
	assert(b.active.tile == goal and burst(self, "ring"))
	G.test.wait_frames(10)
	click_board(v.tile.x, v.tile.y - 30)
	G.test.wait_frames(17)
	assert(v.hp == 0 and burst(self, "spark") and burst(self, "break"))
	await_input(self)
	G.test.wait_frames(15)
	click_board(w.tile.x, w.tile.y - 30)
	assert(burst(self, "cast"))
	G.test.wait_frames(19)
	assert(burst(self, "spark"))
	G.test.wait_frames(12)
	self.effects = false
	G.test.wait_frames(2)
	assert(#self.bursts == 0)
end

function Test.relief(self)
	self.effects = false
	local arenas, maps = require("arenas"), require("scenarios")
	for _, a in ipairs({ arenas[3], arenas[5], maps[4], maps[5], maps[3], maps[6] }) do
		self:begin_stage(a)
		deploy(1, 2)
		G.test.mouse_move(50, 105)
		local index = ({ [arenas[3]] = 2, [arenas[5]] = 3, [maps[4]] = 2, [maps[3]] = 2 })[a] or 1
		local fort = self.battle:cell(unpack(a.forts[index]))
		for _, q in ipairs(fort.neighbors) do
			if q.c > fort.c or q.r > fort.r then
				assert(fort.y + 32 <= q.y, "uphill terrain hides the fort deck")
			end
		end
		Layout.focus(fort, true)
		G.test.wait_frames(5)
	end
end

function Test.forts(self)
	solo(self)
	local b = self.battle
	local fort = b:cell(7, 11)
	assert(fort.kind == "fort" and not fort.blocked)
	G.test.mouse_move(640, 400)
	G.test.mouse_wheel(0, 5)
	G.test.wait_frames(50)
	Layout.focus(fort, true)
	G.test.mouse_move(50, 105)
	G.test.wait_frames(4)
	local hero = b.active
	b:relocate(hero, fort.neighbors[1])
	self:refresh(true)
	G.test.wait_frames(4)
	assert(self.moves[fort])
	click_board(fort.x, fort.y)
	await_input(self)
	assert(hero.tile == fort)
	G.test.wait_frames(8)
	hero.hp = hero.max_hp - 3
	G.test.wait_frames(1)
	tap("space")
	if self.effects then
		assert(burst(self, "heal").amount == 2)
	end
	G.test.wait_frames(12)
	assert(hero.hp == hero.max_hp - 1)
	self.effects = false
	for i = 4, 5 do
		self:begin_stage(require("scenarios")[i])
		deploy(1, 2)
		local pos = self.battle.arena.forts[1]
		local tile = self.battle:cell(pos[1], pos[2])
		assert(tile.kind == "fort")
		G.test.mouse_move(50, 105)
		Layout.focus(tile, true)
		G.test.wait_frames(5)
	end
end

function Test.facing(self)
	solo(self)
	local b = self.battle
	local u, v = b.active, b.units[3]
	local goal = b:cell(6, 12)
	b:relocate(v, b:cell(7, 12))
	v.facing = Facing.toward(v.tile, goal)
	local front = b:damage(u, v, goal)
	for i = 1, 4 do
		local predicted, _, angle = b:damage(u, v, goal)
		local expected = ({ 0, 1, 2, 1 })[i]
		assert(angle == expected and predicted == front + expected)
		v.facing = Facing.turn(v.facing, 1)
	end
	-- A ranged diagonal is a flank. Elevation affects damage, never facing.
	local mage = b.units[2]
	local _, _, diagonal = b:damage(mage, v, b:cell(6, 13))
	assert(diagonal == 1)
	local _, _, rear = b:damage(mage, v, b:cell(9, 13))
	assert(rear == 2)
	local from = b:cell(9, 13)
	local amount = b:damage(mage, v, from)
	b.rear = 2
	assert(b:damage(mage, v, from) == amount + 2 and b:damage(u, v, goal) == front)
	b.rear = 0
	local start = u.facing
	tap("q")
	assert(u.facing == Facing.turn(start, -1) and u.manual)
	local l = Layout.current()
	click(l.margin + 807 * l.ui, l.footer + 759 * l.ui)
	assert(u.facing == start and self:ready())
	v.facing = Facing.turn(v.facing, 2)
	local predicted = b:damage(u, v, goal)
	G.test.mouse_move(board_point(goal.x, goal.y))
	G.test.wait_frames(8)
	click_board(goal.x, goal.y)
	await_input(self)
	tap("e")
	assert(u.facing ~= start)
	tap("z")
	assert(u.facing == start and u.tile == b:cell(4, 12))
	click_board(goal.x, goal.y)
	await_input(self)
	tap("q")
	local chosen = u.facing
	assert(b:damage(u, v) == predicted)
	G.test.mouse_move(board_point(v.tile.x, v.tile.y - 30))
	G.test.wait_frames(12)
	press_mouse()
	G.test.wait_frames(16)
	assert(self.shot and self.shot.angle == 2 and self.shot.amount == predicted)
	await_input(self)
	assert(u.done and u.facing == chosen and not u.manual)
	local partner = b.active
	tap("e")
	local guard = partner.facing
	tap("space")
	assert(not b.active.ally and partner.facing == guard and not partner.manual)
	local enemy = b.active
	local original = enemy.facing
	tap("q")
	assert(enemy.facing == original and not enemy.manual)
	G.test.metric("rear_bonus", predicted - front)
end

function Test.terrain(self)
	solo(self)
	local b = self.battle
	local hero, enemy = b.active, b.units[3]
	local woods
	for _, tile in ipairs(b.cells) do
		if
			tile.kind == "forest"
			and #tile.neighbors > 0
			and not tile.unit
			and not tile.neighbors[1].unit
		then
			woods = tile
			break
		end
	end
	b:relocate(hero, woods.neighbors[1])
	local _, _, cost = b:reachable(hero)
	assert(cost[woods] == 2)
	b:relocate(enemy, woods)
	enemy.facing = Facing.toward(woods, hero.tile)
	local power = hero.atk + (hero.tile.rune and 2 or 0)
	assert(b.perks.Tavi == 2 and b:damage(hero, enemy) == power)
	local unlinked = require("battle").new(5, { { 1, 2 } }, 3)
	assert(unlinked:damage(unlinked.active, enemy, hero.tile) == power - 1)
	enemy.hp = 1
	b:strike(enemy)
	assert(b.gold == 80 and not woods.unit)
	b:relocate(hero, b:cell(7, 11))
	hero.hp = hero.max_hp - 3
	G.test.wait_frames(1)
	tap("space")
	if self.effects then
		assert(burst(self, "heal").amount == 2)
	end
	G.test.wait_frames(12)
	assert(hero.hp == hero.max_hp - 1)
	local ranged = b.active
	local target = b.units[4]
	b:relocate(ranged, b:cell(4, 11))
	b:relocate(target, b:cell(6, 11))
	assert(
		ranged.tile.z > target.tile.z and b:damage(ranged, target) == ranged.atk + 2 -- downhill and Frost against Fire
	)
	self:refresh()
	G.test.wait_frames(1)
end

function Test.skills(self)
	self.effects = false
	local Skills = require("skills")
	local Battle = require("battle")
	for i = 1, 5 do
		for j = i + 1, 6 do
			local desc, key = Skills.bond(i, j)
			assert(desc and desc == Skills.bond(j, i) and key == i * 10 + j)
		end
	end
	self:begin_stage(require("arenas")[5])
	self.run.owned[5] = true
	self.crew[1], self.crew[2], self.crew[3] =
		Skills.offers[1][1], Skills.offers[2][2], Skills.offers[3][3]
	deploy(1, 5)
	local b = self.battle
	local u, v = b.active, b.units[3]
	assert(u.bond == 15 and b.perks.Mira == 2 and b.perks.Sol == 2 and b.perks.Kit == 2)
	assert(u.steps == 4)
	G.test.key_down("k")
	G.test.wait_frames(8)
	G.test.key_up("k")
	G.test.wait_frames(2)
	b:relocate(v, b:cell(9, 21))
	self:refresh()
	click_board(v.tile.x, v.tile.y - 30)
	G.test.wait_frames(22)
	assert(self.shot and self.shot.bonus == 1)
	await_input(self)
	tap("r")
	assert(#self.crew == 3 and self.battle.active.steps == 4)
	tap("l")
	assert(self.draft and #self.crew == 3)

	-- Check stacking on a flat lane, including preview, undo and healing on KO.
	b = Battle.new(
		5,
		{ { 1, 5 } },
		3,
		{ Skills.offers[1][1], Skills.offers[2][2], Skills.offers[3][3] }
	)
	u, v = b.active, b.units[3]
	local to = b:cell(7, 12)
	b:relocate(v, b:cell(8, 12))
	local preview = b:damage(u, v, to)
	assert(preview == u.atk + 4 + (to.rune and 2 or 0))
	assert(b:move(to) and b:damage(u, v) == preview)
	b:undo()
	assert(not b:damage(u, v))
	assert(b:move(to))
	u.hp = 1
	u.partner.hp = 1
	assert(b:strike(v) == preview and v.hp == 0 and u.hp == 4 and u.partner.hp == 3)
	b = Battle.new(
		5,
		{ { 2, 3 } },
		3,
		{ Skills.offers[1][3], Skills.offers[2][3], Skills.offers[3][1] }
	)
	assert(b.gold == 100 and b.units[1].range == 4 and b.units[2].max_hp == 14)
	u, v = b.active, b.units[3]
	b:relocate(v, b:cell(5, 12))
	b.active = v
	v.atk = 4
	local first = b:damage(v, u)
	assert(b:strike(u) == first and b:damage(v, u) == first + 2)
	G.test.metric("bonds", 15)
end
-- Simulate each mission on the real board with a fixed support build.
local function verify_scenario(map, crew)
	local Battle = require("battle")
	local b = Battle.new(5, { { 1, 2 } }, map, crew)
	local seen = { [b.active.tile] = true }
	local queue = { b.active.tile }
	local i = 1
	while queue[i] do
		for _, q in ipairs(queue[i].neighbors) do
			if not seen[q] then
				seen[q] = true
				table.insert(queue, q)
			end
		end
		i = i + 1
	end
	for _, p in ipairs(b.cells) do
		assert(p.blocked or seen[p], map.name .. " has isolated tiles")
	end
	for _ = 1, 200 do
		local goal, v = b:plan()
		local preview = b:damage(b.active, v, goal)
		b:move(goal)
		assert(b:strike(v) == preview)
		b:finish()
		if b.outcome then
			break
		end
	end
	assert(b.outcome == "Victory", map.name .. " stalled or lost")
end

function Test.sanctuaries(self)
	self.effects = false
	local maps = require("scenarios")
	tap("2")
	assert(self.menu == "scenarios")
	for i = 2, 7 do
		tap("down")
	end
	assert(self.selected == 7)
	G.test.wait_frames(4)
	tap("down")
	assert(self.selected == 8)
	G.test.wait_frames(4)
	for i = 8, 7, -1 do
		if i == 8 then
			tap("return")
		else
			self:begin_stage(maps[i])
		end
		deploy(1, 2)
		local b = self.battle
		assert(b.arena == maps[i] and require("campaign").chapters[i - 1].maps[2] == b.arena)
		Layout.focus(b:cell(13, i == 8 and 6 or 5), true)
		G.test.wait_frames(6)
		tap("f")
		G.test.wait_frames(6)
	end
end

function Test.objectives(self)
	self.effects = false
	local maps = require("scenarios")
	local Campaign = require("campaign")
	local Battle = require("battle")
	assert(Campaign.arena(3, 2).flag and Campaign.arena(6, 2).home)
	assert(Campaign.arena(5, 1).defense.rounds == 4 and not Campaign.arena(3, 3).defense)

	self:begin_stage(maps[7])
	deploy(1, 2)
	local b = self.battle
	local hero, friend, foe = b.units[1], b.units[2], b.units[3]
	local flag, home = b.flag, b.home
	b:relocate(hero, b:cell(12, 4))
	Layout.focus(flag, true)
	G.test.wait_frames(5)
	assert(b:move(flag))
	b:undo()
	assert(b.flag == flag and not b.carrier)
	assert(b:move(flag))
	tap("space")
	assert(not b.outcome and b.carrier == hero and not b.flag)
	Layout.focus(hero.tile, true)
	G.test.wait_frames(6)
	b:relocate(hero, b:cell(13, 20))
	b:inflict(foe, hero, hero.hp)
	assert(b.flag == hero.tile and not b.carrier)
	Layout.focus(b.flag, true)
	G.test.wait_frames(6)
	assert(b:move(b.flag))
	tap("space")
	assert(b.carrier == friend and not b.flag)
	-- Let the enemy phase play out before the survivor runs home.
	await_input(self)
	assert(b.active == friend and b:move(home))
	assert(not b.outcome)
	tap("space")
	assert(b.outcome == "Victory" and b.reason == "Flag returned")
	G.test.wait_frames(6)

	self:begin_stage(maps[2])
	deploy(1, 2)
	b = self.battle
	local fort = b.stronghold
	Layout.focus(fort, true)
	G.test.wait_frames(8)
	-- With no defenders, the enemy must ignore a tempting adjacent attack.
	local attacker = b.units[3]
	b:relocate(attacker, b:cell(12, 16))
	b:relocate(b.active, b:cell(13, 16))
	b.round = b.arena.defense.rounds
	tap("space")
	tap("space")
	assert(b:plan() == fort)
	await_input(self)
	assert(b.outcome == "Defeat" and b.reason == "The fort was breached")
	G.test.wait_frames(6)

	-- No early award, even during the last enemy phase.
	b = Battle.new(5, { { 1, 2 } }, maps[2])
	for round = 1, b.arena.defense.rounds do
		for i = 1, #b.units do
			assert(not b.outcome and b.round == round)
			b:finish()
		end
	end
	assert(b.outcome == "Victory" and b.reason == "Fort held" and b.round == 5)
end

function Test.scenarios(self)
	self.effects = false
	local maps = require("scenarios")
	local campaign = require("campaign")
	local unlocked = campaign.unlocked()
	tap("down")
	tap("return")
	assert(self.menu == "scenarios")
	tap("return")
	local offers = require("skills").offers
	local crew = { offers[1][2], offers[2][2], offers[3][2] }
	local run = self.run
	local expected = 8
	for i, map in ipairs(maps) do
		assert(
			not self.reel
				and not self.dialogue
				and self.scenario == map
				and self.workshop
				and self.run == run
				and run.cash == expected
		)
		if i == 1 then
			tap("3")
			tap("1")
		end
		expected = run.cash + run:reward()
		deploy(1, 2)
		local b = self.battle
		assert(b.arena == map and #self.crew == 1)
		verify_scenario(map, crew)
		G.test.wait_frames(3)
		tap("f")
		G.test.wait_frames(5)
		if b.flag or b.stronghold then
			-- The full objective paths are exercised in Test.objectives.
			for _, v in ipairs(b.units) do
				if not v.ally then
					b:inflict(b.active, v, v.hp)
				end
			end
		elseif b.banner then
			assert(not b.banner.blocked and not b.banner.unit)
			b:relocate(b.active, b.banner)
		else
			for _, v in ipairs(b.units) do
				if v.priority then
					v.hp = 0
					v.tile.unit = nil
				end
			end
		end
		tap("space")
		assert(b.outcome == "Victory" and campaign.unlocked() == unlocked)
		tap("r")
		tap("l")
		assert(self.battle == b)
		tap("return")
	end
	assert(self.menu == "scenarios" and not self.run)
end
function Test.windup(self)
	assert(self.menu == "main" and (self.windup ~= nil) == self.effects)
	G.test.wait_frames(86)
	assert(not self.windup)
	local Menu = require("menu")
	Menu.open(self, "main", true)
	click(640, 400)
	if self.effects then
		assert(not self.windup and self.menu == "main")
		click(640, 400)
	end
	assert(self.menu == "options")
	tap("escape")
	assert(self.menu == "main" and not self.windup)
	Menu.open(self, "main", true)
	tap("space")
	assert(not self.windup and self.menu == "main")
end

function Test.centered(self)
	G.test.wait_frames(110)
	tap("down")
	G.test.wait_frames(35)
	assert(self.selected == 2)
	click(280, 400)
	assert(self.menu == "main", "Old left-side hit area is still active")
	for _, size in ipairs({ { 640, 800 }, { 1280, 720 } }) do
		G.window.set_dimensions(size[1], size[2])
		G.test.wait_frames(5)
		click(size[1] / 2, size[2] / 2)
		assert(self.menu == "options", "Centered click missed Options")
		tap("escape")
	end
	tap("return")
	tap("escape")
	assert(self.menu == "main" and (self.run or self.reel))
	tap("down")
	G.test.wait_frames(18)
end

function Test.brass(self)
	tap("space")
	G.test.mouse_move(900, 370)
	G.test.wait_frames(3)
	G.test.mouse_move(640, 340)
	G.test.wait_frames(14)
	assert(self.selected == 2)
	G.test.mouse_down(0)
	G.test.wait_frames(8)
	assert(self.menu == "main")
	G.test.mouse_move(640, 400)
	G.test.mouse_up(0)
	G.test.wait_frames(3)
	assert(self.menu == "main", "Dragging off should cancel")
	click(640, 400)
	assert(self.menu == "options")
	tap("escape")
	self:begin_stage(2)
	skip_intro(self)
	tap("return")
	settle(self)
	G.test.mouse_move(240, 272)
	G.test.wait_frames(10)
	click(240, 272)
	tap("2")
	G.test.wait_frames(12)
	tap("return")
	settle(self)
	assert(self.battle)
	G.test.mouse_move(912, 745)
	G.test.wait_frames(12)
	G.test.mouse_down(0)
	G.test.wait_frames(6)
	assert(self.battle.active.name == "Vela")
	G.test.mouse_up(0)
	G.test.wait_frames(3)
	assert(self.battle.active.name == "Orin")
	tap("tab")
	click(940, 52)
	assert(self.shopping)
	G.test.mouse_move(580, 390)
	G.test.wait_frames(12)
	click(580, 390)
	assert(self.battle.gold == 20)
	click(620, 558)
	assert(not self.shopping)
end
function Test.camera(self)
	solo(self)
	local function center()
		local l = Layout.current()
		return Layout.board_point(l.width / 2, l.height / 2)
	end
	local function near(a, b)
		return math.abs(a - b) < 0.01
	end
	local x0 = center()
	G.test.key_down("right")
	G.test.wait_frames(1)
	local first = center()
	G.test.wait_frames(16)
	local moving = center()
	G.test.wait_frames(1)
	local last = center()
	assert(first > x0 and last - moving > first - x0, "pan should accelerate")
	G.test.key_up("right")
	G.test.wait_frames(3)
	local glide = center()
	G.test.wait_frames(3)
	local coast = center()
	assert(coast > glide and glide > last and coast - glide < glide - last, "pan should coast")
	G.test.wait_frames(36)
	local l = Layout.current()
	local px, py = math.floor(l.width * 0.61), math.floor(l.height * 0.45)
	G.test.mouse_move(px, py)
	local ax, ay = Layout.board_point(px, py)
	G.test.mouse_wheel(0, 2)
	G.test.wait_frames(2)
	local early = Layout.current().zoom
	assert(early > 2 and early < 2.88)
	G.test.mouse_move(120, 140)
	G.test.wait_frames(9)
	local mid = Layout.current().zoom
	local bx, by = Layout.board_point(px, py)
	assert(early < mid and mid < 2.88 and near(ax, bx) and near(ay, by), "cursor anchor drifted")
	G.test.wait_frames(42)
	assert(near(Layout.current().zoom, 2.88))
	tap("f")
	assert(Layout.current().zoom > 1 and Layout.current().zoom < 2.88)
	G.test.wait_frames(50)
	assert(near(Layout.current().zoom, 1))
	tap("f")
	G.test.wait_frames(53)
	assert(near(Layout.current().zoom, 2.88))
	local home = center()
	tap("tab")
	local step = center()
	local target = self.battle.active.tile.x
	assert(step < home and step > target, "switch should glide")
	G.test.wait_frames(65)
	assert(near(center(), target))
	tap("tab")
	G.test.wait_frames(4)
	local goal = self.battle:cell(6, 12)
	click_board(goal.x, goal.y)
	assert(self.motion and self.battle.active.tile == goal, "click missed during focus")
	await_input(self)
	G.test.wait_frames(55)
	assert(near(center(), goal.x))
end
-- Compare identical attack previews with and without each captain ability.
local function check_captain(b)
	local captain, hero = b.captain, b.units[1]
	local trait = captain.trait
	local attacker, target = captain, hero
	if trait == "armor" or trait == "guard" then
		attacker, target = hero, captain
	end
	if trait == "aura" then
		attacker = b.units[4]
	end
	local from
	for _, p in ipairs(b.cells) do
		if
			not p.blocked
			and not p.unit
			and math.abs(p.c - target.tile.c) + math.abs(p.r - target.tile.r) == attacker.range
		then
			from = p
			break
		end
	end
	assert(from)
	attacker.atk = 8
	target.facing = Facing.toward(target.tile, from)
	target.hp = target.hp - 1
	attacker.hp = math.floor(attacker.max_hp / 2)
	local preview = b:damage(attacker, target, from)
	captain.trait = nil
	local normal = b:damage(attacker, target, from)
	captain.trait = trait
	local effects =
		{ guard = -1, sniper = 1, charge = 1, drain = 0, armor = -2, hunt = 2, aura = 1, fury = 2 }
	assert(preview - normal == effects[trait], trait)
	local hp = attacker.hp
	b.active = attacker
	b:move(from)
	if attacker.tile ~= from then
		attacker.origin = attacker.tile
		b:relocate(attacker, from)
	end
	assert(b:strike(target) == preview)
	if trait == "drain" then
		assert(attacker.hp == hp + 2)
	end
end

function Test.monsters(self)
	local monsters = require("monsters")
	for _, hero in ipairs(require("loadout").heroes) do
		assert(not monsters.get(hero.kind))
	end
	self.effects = false
	self:begin_stage(8)
	self:enter_stage(8, 3)
	G.test.wait_frames(4)
	G.test.key_down("i")
	G.test.wait_frames(6)
	assert(self:scouting())
	tap("1")
	assert(not self.run.stock[1].sold)
	G.test.key_up("i")
	G.test.wait_frames(2)
	tap("return")
	tap("1")
	tap("2")
	G.test.wait_frames(7)
	tap("return")
	local b = self.battle
	local hero, partner = b.units[1], b.units[2]
	local demon, eye, beast = b.units[4], b.units[5], b.units[6]
	assert(demon.kind == "fiend" and eye.kind == "eye" and beast.kind == "maw")
	for _, u in ipairs({ demon, eye, beast }) do
		assert(u.monster and not u.ally and not u.hero)
	end
	b:relocate(hero, b:cell(13, 12))
	b:relocate(partner, b:cell(13, 11))
	b:relocate(demon, b:cell(14, 12))
	b:relocate(eye, b:cell(13, 9))
	b:relocate(beast, b:cell(12, 12))
	local together = b:damage(eye, hero)
	b:relocate(partner, b:cell(15, 10))
	assert(b:damage(eye, hero) == together + 2)
	beast.facing = Facing.toward(beast.tile, hero.tile)
	local front = b:damage(hero, beast)
	beast.facing = Facing.turn(beast.facing, 1)
	assert(b:damage(hero, beast) == front + 3)
	beast.facing = Facing.turn(beast.facing, -1)
	local hp = beast.hp
	beast.hp = math.floor(hp / 2)
	assert(b:damage(hero, beast) == front + 3) -- armor breaks and Crossfire activates
	beast.hp = hp
	self.effects = true
	self:refresh(true)
	G.test.mouse_move(640, 400)
	G.test.mouse_wheel(0, 5)
	G.test.wait_frames(38)
	Layout.focus(hero.tile, true)
	G.test.mouse_move(board_point(beast.tile.x, beast.tile.y - 30))
	G.test.wait_frames(8)
	G.test.key_down("i")
	G.test.wait_frames(7)
	assert(self:scouting())
	G.test.key_up("i")
	G.test.wait_frames(2)
	b.active = demon
	local before = demon.hp
	local damage = b:damage(demon, hero)
	assert(demon.hp == before)
	self:attack(hero)
	G.test.wait_frames(20)
	assert(self.shot.amount == damage and demon.hp == before - 2 and self.shot.monsterBonus == 1)
	demon.hp = math.floor(before / 2)
	assert(b:damage(demon, hero) == damage - 1)
	G.test.wait_frames(6)
	self.effects = false
	self:begin_stage(require("scenarios")[2])
	G.test.key_down("i")
	G.test.wait_frames(6)
	assert(self:scouting())
	G.test.key_up("i")
	G.test.wait_frames(2)
end

function Test.bosses(self)
	self.effects = false
	for i = 1, 8 do
		self:begin_stage(i)
		self:enter_stage(i, 3)
		G.test.wait_frames(3)
		deploy(1, 2)
		local b = self.battle
		assert(b.captain and not b.banner)
		local creatures = 0
		for _, unit in ipairs(b.units) do
			if unit.monster then
				creatures = creatures + 1
				assert(not unit.ally and not unit.hero and unit.hp > 0)
			end
		end
		assert(creatures == ({ 0, 1, 1, 2, 2, 2, 3, 3 })[i])
		check_captain(require("battle").new(5, { { 1, 2 } }, b.arena))
		Layout.focus(b.captain.tile, true)
		G.test.wait_frames(4)
		b.captain.hp = 0
		b.captain.tile.unit = nil
		b:finish()
		assert(not b.outcome)
		tap("r")
		assert(self.battle.captain.hp > 0 and self.encounter == 3 and not self.reel)
	end
	self.unlocked = 8
	require("menu").open(self, "chapters")
	tap("up")
	tap("up")
	G.test.wait_frames(4)
	assert(self.selected == 8)
end
function Test.interludes(self)
	self.effects = false
	for i = 2, 9 do
		self:begin_stage(math.min(8, i))
		if i == 9 then
			self:enter_stage(8, 3)
			self.workshop = false
			self:advance()
		end
		self.reel = 3
		G.test.wait_frames(3)
		self.reel = 5.99
		G.test.wait_frames(2)
		assert(not self.reel)
		if i < 9 then
			for line = 1, 3 do
				assert(self.dialogue.line == line)
				tap("return")
			end
			assert(not self.dialogue and self.workshop)
		end
	end
	assert(self.menu == "credits" and not self.dialogue)
end

function Test.dialogue(self)
	self:begin_stage(1)
	tap("space")
	settle(self)
	assert(self.dialogue.line == 1)
	G.test.wait_frames(12)
	tap("return")
	tap("escape")
	assert(self.menu == "main")
	tap("return")
	assert(self.dialogue.line == 2)
	G.test.wait_frames(8)
	click(560, 570)
	assert(self.dialogue.line == 3)
	G.test.wait_frames(12)
	tap("return")
	settle(self)
	assert(not self.dialogue and self.battle and self:ready())
	G.test.wait_frames(4)
end

-- Compare the result overlay in window coordinates and on the fixed pixel canvas.
function Test.result_fade(self)
	self.effects = false
	self:begin_stage(require("scenarios")[1])
	deploy(1, 2)
	self.effects, self.pixelArt = true, true
	G.window.set_dimensions(1920, 1080)
	local b = self.battle
	b:relocate(b.active, b.banner)
	G.test.wait_frames(4)
	tap("space")
	assert(b.outcome == "Victory")
	G.test.wait_frames(26)
	self.pixelArt = false
	G.test.wait_frames(5)
	self.pixelArt = true
	G.window.set_dimensions(900, 1200)
	G.test.wait_frames(5)
	self.pixelArt = false
	G.test.wait_frames(5)

	self:reset()
	b = self.battle
	for i = 1, b.allies do
		local hero = b.units[i]
		b:inflict(b.units[b.allies + 1], hero, hero.hp)
	end
	b.active = b.units[b.allies + 1]
	self:finish()
	assert(b.outcome == "Defeat")
	G.test.wait_frames(26)
	self.pixelArt = true
	G.test.wait_frames(5)
end

function Test.transitions(self)
	self:begin_stage(require("scenarios")[1])
	local run = self.run
	tap("3")
	tap("1")
	settle(self)
	assert(run.cash == 4 and run.pack)
	local c = run.pack[2]
	G.test.wait_frames(4)
	tap("2")
	tap("3")
	settle(self)
	assert(not run.pack and run.cash == 4 and #run.crew == 1 and run.crew[1] == c)
	tap("return")
	settle(self)
	tap("1")
	tap("2")
	tap("return")
	settle(self)
	local b = self.battle
	b:relocate(b.active, b.banner)
	tap("space")
	assert(b.outcome == "Victory")
	tap("return")
	assert(self.battle == b and not self.transition)
	G.test.wait_frames(26)
	tap("return")
	tap("return")
	settle(self)
	assert(
		self.leg == 2 and self.workshop and not self.reel and not self.dialogue and run.cash == 9
	)
	G.test.wait_frames(4)
end

-- Exercise the mouse path, then retry a lost battle without replaying its briefing.
function Test.retry_transition(self)
	self:begin_stage(2)
	skip_intro(self)
	local run = self.run
	local old = run.stock
	tap("r")
	tap("r")
	settle(self)
	assert(run.cash == 6 and old ~= run.stock)
	local id = run.stock[1].hero
	click(205, 340)
	click(205, 340)
	settle(self)
	assert(run.cash == 2 and run.owned[id])
	tap("return")
	settle(self)
	tap("1")
	tap("2")
	tap("return")
	settle(self)
	local b = self.battle
	for _, u in ipairs(b.units) do
		if u.ally then
			u.hp = 0
			u.tile.unit = nil
		end
	end
	b.active = b.units[3]
	self:finish()
	assert(b.outcome == "Defeat")
	G.test.wait_frames(28)
	tap("return")
	settle(self)
	assert(self.workshop and not self.battle and not self.dialogue and not self.reel)
	assert(self.run == run and run.cash == 2 and run.owned[id])
	assert(run.fallen[1] and run.fallen[2] and run:survivors() == 1)
	tap("return")
	settle(self)
	tap("1")
	tap("2")
	assert(#self.draft.picks == 0)
	tap(require("loadout").key(id))
	tap("return")
	settle(self)
	assert(self:ready() and self.battle.allies == 1 and self.battle.active.hero == id)
	G.test.key_down("k")
	G.test.wait_frames(6)
	G.test.key_up("k")
	G.test.wait_frames(2)
end

function Test.prologue(self)
	self:begin_stage(1)
	local cue = self.music
	assert(self.track_title == "The Iron Procession")
	assert(not cue or G.sound.is_playing(cue))
	for i = 0, 4 do
		self.reel = i * 6 + 3
		G.test.wait_frames(2)
	end
	self.reel = 29.99
	G.test.wait_frames(3)
	assert(not self.reel and self.battle and self.dialogue)
	assert(self.track_title == "Glass Meridian")
	assert(not cue or (not G.sound.is_playing(cue) and G.sound.is_playing(self.music)))
end
-- Fixed sampling for exporting the entire opening at 24 frames per second.
function Test.film(self)
	self:begin_stage(1)
	for frame = 0, 719 do
		self.reel = frame / 24
		G.test.wait_frames(1)
	end
end
return Test
