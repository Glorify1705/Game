# Game development

Use the Nix dev shell. Run `game-build` after C++ edits. Lua gameplay edits
can be tested directly with `build/game run games/<project>`. Follow
[LUACODESTYLE.md](LUACODESTYLE.md) for scripts and
[CPPCODESTYLE.md](CPPCODESTYLE.md) for engine changes.

## Gameplay iteration

- Start a new prototype with `build/game init <dir> --template arena`,
  `platformer` or `arcade`. Keep `blank` for a minimal scaffold.
- Use `build/game api search "move toward"` to find candidates and
  `build/game api physics.move_toward --json` for exact parameters.
- Read the game's `main.lua`, `game.lua` and `conf.json`. Search
  [definitions/game.lua](definitions/game.lua) for exact signatures.
- Screen Y increases downward. Angles use radians. Physics forces default
  to body-local coordinates. Use `apply_force_world` for world-space forces.
  Graphics colors use 0–255. Particle ramps use 0–1.
- Bind gameplay actions in `init`. Keep tuning constants easy to find.
  Use the smallest playable change that tests the design idea.
- Run `build/game check <dir> --json` after edits. Fix diagnostics before
  playtesting. Dynamic calls and computed asset names need runtime coverage.
- Exercise movement, collisions or scoring in `Game:test_inputs()`.
  Inject an input, wait at least one frame, then assert the resulting game
  state. Use the platformer as a working example.

```sh
build/game check games/platformer --json
build/game run games/platformer --headless --test --seed 42 \
  --frames 120 --capture 1,45,60,120 -o artifacts/platformer
```

Check the exit status, read `results.json` and inspect the PNGs. For
projects without a test coroutine, omit `--test` and use `--frames` for a
visual smoke test. Headless execution needs offscreen OpenGL. The README
describes frame timing and failure codes.

For separate playtests, define `Game.scenarios[name] = function(self) ... end`
and run with `--scenario name` in place of `--test`. Record final values with
`G.test.metric("score", self.score)` and discrete changes with
`G.test.event("damage", { health = self.hp })`. Use event frames in
`results.json` to choose captures for a repeat run with the same seed.

For balance changes, expose constants with `G.system.param("start_hp", 3)`.
Use `--set` to vary one value across matching seeds. Keep separate output
directories and compare pass rates and paired metric changes.

```sh
build/game simulate my-arena --scenario survival --seeds 1-5 --frames 240 \
  --set start_hp=3 --timeout 30 -o artifacts/before
build/game simulate my-arena --scenario survival --seeds 1-5 --frames 240 \
  --set start_hp=4 --timeout 30 --baseline artifacts/before/summary.json \
  -o artifacts/after --json
```

Failed seeds are excluded from metric averages. Inspect their individual
`run.log` and `results.json`, then replay one seed with `game run --capture`.

To search for a balance target, record outcomes as numeric metrics and let
both wins and losses complete. The arena starter provides a `balance` scenario.

```sh
build/game simulate my-arena --scenario balance --frames 360 --seeds 1-10 \
  --sweep 'start_hp=[2,3,4]' --sweep 'enemy_speed=[50,58]' \
  --target survived=0.7 --timeout 30 -o artifacts/balance --json
```

Check `excluded` and `ranking` in `sweep.json`. Verify promising overrides
on fresh seeds before editing the game's defaults.

## Engine verification

Run `game-test` for C++ tests and `python3 tests/test_cli.py build/game`
for Linux CLI and gameplay coverage. After binding changes, regenerate
the checked-in Lua definitions from the rebuilt engine.

```sh
for file in definitions/game.lua assets/definitions/game.lua games/*/definitions/game.lua; do
  build/game stubs --output "$file"
done
```
