-- Reuse decoded sources so sweeping a menu cannot stack voices.
local Cues = {}
local sources, fanfare
local gains =
	{ hover = 0.66, latch = 0.7, deploy = 0.52, victory = 0.58, defeat = 0.54, pack = 0.6 }

function Cues.volume(level)
	Cues.level = level
	for name, source in pairs(sources) do
		G.sound.set_volume(source, level / 4 * (gains[name] or 0.78))
	end
end
function Cues.init()
	sources = {
		pack = G.sound.add_effect("arc.wav"),
		hover = G.sound.add_effect("hover.wav"),
		latch = G.sound.add_effect("latch.wav"),
		confirm = G.sound.add_effect("confirm.wav"),
		deploy = G.sound.add_effect("deploy.wav"),
		victory = G.sound.add_effect("victory.wav"),
		defeat = G.sound.add_effect("defeat.wav"),
	}
	fanfare = nil
	Cues.volume(G.save.get("options", "sound") or 2)
end

function Cues.play(name)
	local source = sources[name]
	if name == "deploy" or name == "victory" or name == "defeat" then
		if fanfare and fanfare ~= source then
			G.sound.stop_source(fanfare)
		end
		fanfare = source
	end
	G.sound.stop_source(source)
	G.sound.play_source(source)
	G.test.event("cue", { sound = name })
end
return Cues
