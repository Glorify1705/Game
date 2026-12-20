local Cues = require("cues")
-- The same pitch sequence on every replay, independent of the battle RNG.
local CombatAudio = {}
local pitches = { 1, 0.956, 1.032, 0.985, 1.049 }
local melee = {
	monk = "heavy",
	chemist = "burst",
	dragoon = "lance",
	slinger = "burst",
	chrono = "burst",
	lance = "lance",
	ward = "heavy",
	guard = "heavy",
	maw = "heavy",
}

function CombatAudio.impact(unit)
	if unit.range > 1 then
		return "burst"
	end
	return melee[unit.kind] or "blade"
end

local tuning = { monk = 0.82, chemist = 1.24, dragoon = 0.89, slinger = 1.15, chrono = 0.73 }
function CombatAudio.new()
	-- A single reusable channel per sound. Launch and impact tails can overlap.
	local sources = {
		lance = G.sound.add_effect("lance.wav"),
		blade = G.sound.add_effect("strike.wav"),
		heavy = G.sound.add_effect("heavy.wav"),
		burst = G.sound.add_effect("burst.wav"),
		cast = G.sound.add_effect("cast.wav"),
		step = G.sound.add_effect("step.wav"),
	}
	local next_pitch = {}
	return function(name, kind)
		local source = sources[name]
		local i = next_pitch[name] or 1
		G.sound.stop_source(source)
		G.sound.set_volume(source, Cues.level / 4)
		G.sound.set_pitch(source, pitches[i] * (tuning[kind] or 1))
		G.sound.play_source(source)
		next_pitch[name] = i % #pitches + 1
	end
end

return CombatAudio
