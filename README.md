# Game Engine

A 2D game engine written in C++17. Games are scripted in Lua 5.1 (or
[Fennel](https://fennel-lang.org/)) with built-in physics, audio, collision
detection, input handling, asset management, and hot-reloading. A CLI tool
(`game`) drives the workflow: create a project, run it with live reload,
and package it for distribution.

## Features

- **Graphics** --- Batch renderer with sprites, primitives (rect, circle,
  triangle, ellipse, rounded rect, lines), SDF text with word-wrap and
  outlines, transform stack, custom GLSL shaders, off-screen canvases,
  blend modes, stencil/scissor clipping, screenshots
- **Physics** --- Box2D rigid-body dynamics with collision categories,
  contact callbacks, forces/impulses, damping, gravity scaling, CCD,
  joints (revolute, distance, weld, prismatic, mouse, wheel)
- **Collision** --- Lightweight spatial-hash broad-phase (separate from
  Box2D) with circle/AABB shapes, move-and-slide, raycasting, overlap
  queries
- **Tilemap** --- Multi-layer tile rendering with Tiled TMX import, AABB
  sweep collision, parallax scrolling, object layers, viewport culling
- **Audio** --- QOA streaming for music, decoded PCM for effects, volume,
  pitch, panning, looping, global volume control
- **Input** --- Keyboard (pressed/down/released), mouse (buttons, position,
  wheel), gamepad (buttons, axes), synthetic input injection for testing
- **Camera** --- Follow with lerp, deadzone, bounds clamping, screen shake,
  zoom, rotation, parallax, world/screen coordinate conversion
- **Timers** --- `after`, `every`, `during`, `tween` (20+ easing curves),
  `cooldown`, tag-based cancellation, time scaling
- **Scenes** --- `G.scene` API with register/switch/push/pop, deferred
  transitions, lifecycle hooks (init/enter/leave/resume), automatic
  callback routing, overlay support via `draw_below`
- **Particles** --- `G.particles` API with SoA pool, PropertyRamp/ColorRamp
  over-lifetime modulation, instanced GPU rendering, emission shapes
- **Networking** --- ENet reliable UDP with client/server architecture,
  send/broadcast/receive, peer management
- **Assets** --- SQLite-backed asset database, automatic packing, hot-reload
  via inotify, spritesheet support (JSON and XML), single-file packaging
- **Scripting** --- Lua 5.1 with optional Fennel, LuaLS type stubs for IDE
  autocomplete, debug UI with ImGui overlay (Tab key)
- **Tooling** --- CLI workflow (`game init/check/run/simulate/api/package/stubs`),
  clang-tidy/clang-format, AddressSanitizer + UBSanitizer, Chrome Tracing
  profiler, CPU sampling via samply

## Platform support

| Platform | Toolchain | CI | Status |
|---|---|---|---|
| Linux x86_64 | GCC | Yes | Primary target |
| Windows x86_64 | clang-cl | Yes | Supported |
| macOS arm64 | Apple Clang | Yes | Supported |
| Linux-to-Windows | MinGW (cross-compile) | No | Supported (SFX packaging) |

## Quick start

The project uses a [devenv](https://devenv.sh/) development environment that
provides all build tooling. After entering the dev shell:

```bash
# Build the engine
game-build

# Create a new project
game init my-game
cd my-game

# Run in development mode (with hot-reload)
game run

# Run the test suite
game-test
```

Without devenv, build manually with CMake:

```bash
cmake -G Ninja -B build
cmake --build build
./build/game init my-game
```

This creates the following project structure:

```
my-game/
  conf.json              # Window and project configuration
  main.lua               # Entry point (must return a game module)
  game.lua               # Game module with init/update/draw
  .luarc.json            # LuaLS editor configuration
  definitions/
    game.lua             # Auto-generated type stubs for IDE support
```

### Game lifecycle

`main.lua` must return a table with these methods:

```lua
local Game = {}

function Game:init()
  -- Called once at startup
end

function Game:update(t, dt)
  -- Called every frame. t = elapsed time, dt = delta time
end

function Game:draw()
  -- Called every frame after update
end

return Game
```

### Optional callbacks

The game table may also define these methods. All are optional.

```lua
function Game:keypressed(scancode)  end
function Game:keyreleased(scancode) end
function Game:mousepressed(button)  end
function Game:mousereleased(button) end
function Game:mousemoved(x, y, dx, dy) end
function Game:textinput(text)       end
function Game:quit()                end

-- Networking (requires G.network)
function Game:on_connect(peer_id)                   end
function Game:on_disconnect(peer_id)                end
function Game:on_receive(peer_id, data, channel)    end
```

## CLI reference

### `game init [directory] [--template name]`

Create a Lua project in the given directory or the current directory.
Existing source and configuration files are preserved. Running `game init`
again refreshes `definitions/game.lua`.

Run `game init --list-templates` to see the embedded starters. Use a fresh
directory to select a game. Repeating `init` preserves an existing `game.lua`.

| Template | Game | Controls |
|---|---|---|
| `blank` (default) | Hello World | Q or Escape to exit |
| `arena` | Orbit Watch, survive waves of drones | WASD to move, mouse to aim, click or Space to fire |
| `platformer` | Star Steps, climb four platforms and collect three stars | A/D to move, Space to jump |
| `arcade` | Gem Rain, catch gems and avoid mines | A/D to move |

The three playable starters use built-in graphics and the debug font.
Press R to restart or Escape to quit. Tune the constants at the top of
`game.lua`, edit the shared drawing and input helpers in `kit.lua`, and
keep the included `test_inputs` scenario in sync with your mechanics.
New games open at 800×600 and resize by default. The playable starters
center and scale an 800×600 playfield, extend the background to fill the
window and anchor the HUD to its edges. Draw gameplay between
`K.begin_world()` and `K.end_world()`. Use `K.world_point(G.input.mouse_position())`
for aiming and `K.window_point(x, y)` for synthetic mouse input.
Set `"resizable": false` in `conf.json` for a fixed window.

```sh
game init my-arena --template arena
game check my-arena
game run my-arena
game run my-arena --headless --test --frames 180 --seed 42 --capture 1,40,60
```

### `game check [directory] [--json]`

Run this after editing a project and before launching it. The checker
compiles Lua source without executing it or opening a window. It reads
loose scripts at the project root and scripts inside ZIP archives. Editor
definitions under `definitions/` stay out of the scan.

```sh
game check my-arena
game check my-arena --json
```

The checker reports configuration and Lua syntax errors, missing entry
files, and missing callbacks on simple returned game tables. It checks
recognizable engine calls against the API catalog, including argument
counts and literal input bindings. It also looks up literal module names,
sprites, images, fonts, sounds, tilemaps and fragment shaders.

Exit status is 0 on success and 1 on errors. With `--json`, stdout contains
`ok`, `scripts` (Lua files checked), `errors` (count) and a `diagnostics`
array. Each diagnostic includes `file`, `line`, `code` and `message`.
Use `game api` to look up a flagged call.

Static checks can miss dynamic calls, computed paths and callbacks installed
at runtime. Fennel source, argument types and asset contents still need
runtime testing. Follow up with `game run --headless --test` to verify behavior.

### `game run [directory] [flags] [-- game-args...]`

Run a project in development mode.

| Flag | Description |
|------|-------------|
| `--no-hotreload` | Disable file watching and hot-reload |
| `--clean` | Delete cached database and repack all assets |
| `--test` | Run the game's `test_inputs` coroutine |
| `--scenario NAME` | Run `Game.scenarios[NAME]` with synthetic input and write a report. Implies `--test` |
| `--set NAME=VALUE` | Override a parameter read by `G.system.param`. Repeat for distinct names |
| `--frames N` | Run exactly N ticks, or set a deadline for a test |
| `--seed N` | Seed Lua `math.random` and each implicit `G.random.non_deterministic()` stream |
| `--capture 1,60,120` | Write PNGs after the specified frames in increasing order |
| `-o DIR`, `--output DIR` | Write captures and `results.json` in DIR (default `artifacts/`) |
| `--no-vsync` | Disable vsync and skip wall-clock pacing in automated runs |
| `--headless` | Use SDL offscreen OpenGL and dummy audio, implies `--no-vsync` |
| `--` | Everything after this is forwarded to `G.system.cli_arguments()` |

Asset metadata is cached in `~/.cache/game/<project-hash>/assets.sqlite3`;
asset contents live next to it in `blobs/`, as content-addressed files named
by hash. `game package` bundles the same blobs into an `assets.zip` next to
the binary.

#### Automated playback

From the repo root, exercise the platformer's jump and landing, then inspect
the four PNGs and the JSON summary in `artifacts/`.

```sh
build/game run games/platformer --headless --test --seed 42 \
  --frames 120 --capture 1,45,60,120
```

The SDL offscreen driver needs a working OpenGL context. On Linux, Mesa
software rendering works without a display server. Omit `--headless` to
watch the same test in a window. To preview a project without writing a test,
use `game run . --headless --capture 1,60`. The final capture sets the
frame count in this case. Frame 1 follows the first update and draw.

Automated runs use one 1/60-second simulation tick per frame, skip live input
and file watching, and use a fresh in-memory `G.save` database. The seed
accepts 0 through 4294967295. Explicit RNG seeds remain under game control.
External data, real clocks and networking can still affect a replay.

A test may finish early. It fails if a requested capture is missing. After
the final tick the coroutine can assert the resulting state before returning.
The frame limit cannot interrupt a blocking Lua callback. Use a process
timeout in CI. Plain `--test` writes no report unless you request output,
headless execution, a frame limit or captures.

| Exit | Meaning |
|---|---|
| 0 | All requested work completed |
| 1 | Invalid arguments, script or assertion failure, early quit, or output error |
| 2 | Missing `test_inputs` or requested scenario |
| 3 | Test exceeded its frame budget |
| 4 | Fatal engine check during automated execution |

Read the exit status first. Startup failures may occur before the report
is written. Use a fresh output directory for each run to avoid stale files.
Long value flags accept both `--seed 42` and `--seed=42`. Unknown flags are
errors. You can repeat `--set` and, in simulations, `--sweep`. Everything after `game run ... --`
reaches Lua unchanged.

#### Tuning gameplay without editing files

Read a parameter where the game normally defines a constant. Its fallback
sets both the default and the expected Lua type.

```lua
local speed = G.system.param("enemy_speed", 58)
local friendly_fire = G.system.param("friendly_fire", false)
local mode = G.system.param("mode", "normal")
assert(speed > 0, "enemy_speed must be positive")
```

```sh
game run my-game --set enemy_speed=72.5 --set friendly_fire=true --set 'mode="hard"'
```

Both `run` and `simulate` accept finite JSON numbers, booleans and strings.
Keep the JSON double quotes around string values. Names are case-sensitive
ASCII identifiers beginning with a letter or underscore. Duplicate names
and invalid values are rejected before launch. Lua checks the type on read.
An override the game never reads makes an otherwise successful run fail
at shutdown. Read parameters at module load or in `init` so every scenario
uses them.

The playable templates expose these positive numeric parameters.

| Template | Parameters |
|---|---|
| All three | `player_speed` |
| Arena | `enemy_speed`, `bullet_speed`, `cooldown`, `start_hp` (integer) |
| Arcade | `fall_speed`, `spawn_interval` (seconds) |
| Platformer | `jump_speed`, `gravity` |

Overrides last for one command. When supplied, they appear in the
`overrides` object in `results.json` and `summary.json`. The game files and
packaged defaults stay unchanged.

#### Named scenarios and gameplay feedback

The arena starter includes `combat`, `survival` and `balance`. Try the survival scenario
to measure the damage taken while holding position and firing east.

```sh
game init my-arena --template arena
game run my-arena --scenario survival --headless --seed 42 \
  --frames 240 --capture 34,198,240 -o artifacts/survival
```

Open `artifacts/survival/results.json`. The `scenario` field identifies the
run, `metrics` contains the latest score and health, and `events` lists
drone kills and damage in recording order. Match each event's `frame` to
the corresponding capture. A failed assertion or timeout preserves
observations recorded up to that point.

To add scenarios, put a table on the game module before returning it.
Each function receives the initialized game as `self` and can use the
same input helpers and assertions as `test_inputs`.

```lua
Game.scenarios = {
    combat = Game.test_inputs,
    move_up = function(self)
        local start = self.y
        G.test.key_down("w")
        G.test.wait_frames(15)
        G.test.key_up("w")
        G.test.metric("distance_up", start - self.y)
        G.test.event("released", { key = "w", y = self.y })
        assert(self.y < start, "expected upward movement")
    end,
}
```

Scenario names are case-sensitive. A missing name stops the run with exit
code 2. Using `--test` alone still selects `test_inputs`.

### `game simulate [directory] --seeds LIST --frames N [options] [-- game-args...]`

Run the same test across multiple seeds. Each seed starts a fresh headless
process with its own Lua state and in-memory saves. Runs execute sequentially
in ascending seed order and require the same offscreen GL support as
`game run --headless`.

```sh
game simulate my-arena --scenario survival --seeds 1-20 --frames 240 \
  --set start_hp=3 --timeout 30 -o artifacts/before

# Repeat the same seeds with one extra health point.
game simulate my-arena --scenario survival --seeds 1-20 --frames 240 \
  --set start_hp=4 --timeout 30 --baseline artifacts/before/summary.json \
  -o artifacts/after --json
```

- `--seeds` accepts comma-separated integers and inclusive ranges such as
  `0,3-5,42`. Supply 1 to 10,000 distinct seeds from 0 through 4294967295.
  Games with no randomness can produce identical results across seeds.
- `--scenario NAME` selects a named scenario. Omitting it runs `test_inputs`.
  Each child receives the arguments following `--`.
- `--set NAME=VALUE` applies the same override to every seed. Comparisons
  include `comparison.baseline_overrides` when the earlier batch used overrides.
- `--frames N` sets the test deadline per seed. Optional `--timeout SECONDS`
  sets a separate positive integer wall-clock limit including startup.
  A stuck Lua callback can exceed the frame deadline indefinitely, so use
  the wall-clock limit for unattended runs.
- `-o DIR` or `--output DIR` selects the output directory, which defaults
  to `artifacts/simulation`. Each batch writes `summary.json`. Each seed
  has a fresh directory with `run.log` and, when available, `results.json`.
  Use the `directory` field in each run to locate it.
- `--json` also prints the summary to stdout. The command continues after
  individual failures and exits 1 if any run failed or setup failed.

The summary includes per-seed outcomes, counts, and a `pass_rate` from 0 to 1.
Each metric has a count, minimum, mean and maximum over successful runs that
recorded it. Failed runs retain their observations for diagnosis. A test's
pass rate measures its assertions. To measure survival directly, record
`G.test.metric("survived", self.hp > 0 and 1 or 0)` and let both outcomes
finish normally.

`--baseline FILE` requires a previous summary with matching scenario, seeds
and frame limit. Write the new summary to a separate directory. The
`comparison` object gives the change in pass rate across all seeds and the
number of pairs that passed both times. Its metric statistics summarize
current minus previous values for each successful pair that recorded the
metric in both runs. Review the pair counts alongside the changes.

#### Rank parameter combinations against a target

Use `--sweep` for each parameter you want to vary and `--set` for values
that should stay fixed. Choose one numeric metric with `--target`. For
example, to aim for 70% survival in a fresh arena project, run

```sh
game simulate my-arena --scenario balance --frames 360 --seeds 1-10 \
  --sweep 'start_hp=[2,3,4]' --sweep 'enemy_speed=[50,58]' \
  --set cooldown=0.18 --target survived=0.7 --timeout 30 \
  -o artifacts/balance --json
```

This runs six combinations across ten seeds for 60 playtests. The arena
`balance` scenario varies the delay before firing by seed. It records
`survived` as 1 or 0 after 360 frames, so a defeat contributes to the
survival rate. The test can pass in either case.

Each sweep list must be a nonempty JSON array of distinct numbers, booleans
or strings of one type. Each parameter name may appear only once across
`--set` and `--sweep`. The total number of seed runs is limited to 10,000.

Read `sweep.json` or the JSON printed by `--json`. The first entry in
`ranking` has the smallest absolute difference between the metric mean
and the target. Ties follow input order, with the last list varying fastest.
The `directory` field points to each trial's `summary.json` and per-seed
reports. A failed seed or missing metric puts the combination in `excluded`
and makes the command exit 1 after finishing the other trials. Missing the
target alone is a valid result.

Check promising combinations against fresh seeds before changing the
game's defaults. For example, replay a winning combination with `--set`
and `--seeds 11-30`.

### `game package [directory] [options]`

Bundle a project for distribution.

| Option | Description |
|--------|-------------|
| `-o, --output <dir>` | Output directory (default: `dist`) |
| `--name <name>` | Override binary name (default: `app_name` from conf.json) |
| `--strip` | Strip debug symbols from the binary |
| `--engine-binary <path>` | Use a pre-built binary (for cross-platform packaging) |
| `--sfx` | Produce a self-extracting .7z.exe archive (Windows) |
| `--target <native\|web>` | Package for desktop (default) or the browser |

#### Web packaging

Build the web engine once with `game-build-web` (requires the devenv
shell, which provides Emscripten), then:

```sh
game package mygame --target web -o dist-web
python3 -m http.server -d dist-web   # test locally (must be HTTP, not file://)
```

`dist-web/` contains `index.html`, `game.js`, `game.wasm`,
`assets.sqlite3`, and `assets.zip`. For itch.io, zip the directory
contents (index.html at the zip root), upload, and mark the file as
playable in the browser — or `butler push dist-web user/game:html5`.
For a personal site, copy the directory anywhere served over HTTP
(`.wasm` should be served as `application/wasm`).

Web limitations (v1): no networking (`G.network` raises an error),
single-threaded, 512 MB fixed memory, lines render 1px wide, and only
`G.save` data persists (to IndexedDB); `G.filesystem` writes are lost on
reload.

### `game api [library | member | search <text>] [--json]`

Explore the Lua bindings directly from the engine binary. The command uses
the same metadata as `game stubs` and runs outside a project without SDL.

```sh
game api                            # List libraries and userdata types
game api physics                    # Browse a library
game api G.physics.apply_force      # Inspect arguments and return values
game api vec2:distance              # Inspect a userdata method
game api search "move toward"       # Search names and documentation
game api graphics.set_color --json  # Inspect both overloads
game api --json                     # Export the entire catalog
```

Exact lookup accepts the optional `G.` prefix for libraries. Use it to
distinguish a library like `G.tilemap` from the userdata type `tilemap`.
Text search ignores case and treats underscores as spaces. JSON output
is an array with one object per matching type, member or overload. Missing
matches return status 1 and an empty array in JSON mode.

### `game stubs [--output <path>]`

Regenerate LuaLS type stubs. Default output: `definitions/game.lua`.

### `game convert`, `game atlas`

Asset conversion tools. `convert` transcodes images (PNG to QOI) and audio
(WAV/OGG resampling). `atlas` packs individual sprites into a spritesheet
with a JSON metadata file.

### `game version`

Print engine version and build date.

### `game completions {bash|zsh|man}`

Generate shell completions or a man page. Output is printed to stdout.

```bash
# Bash
game completions bash > ~/.local/share/bash-completion/completions/game

# Zsh
game completions zsh > ~/.local/share/zsh/site-functions/_game

# Man page
game completions man | sudo tee /usr/local/share/man/man1/game.1
```

### `game help [command]`

Show usage information for a command.

### Comparing render performance

Run the same scenario and seed several times without captures. The log
reports per-frame averages for Lua drawing, CPU time submitting the frame
(including driver waits), draw calls, vertices and commands. Frame time also
includes updates and buffer swaps. Timing varies with the display backend,
VSync and machine load. Percentiles use half-millisecond buckets through
128 ms and logarithmic buckets for longer stalls.

```sh
game run games/aetherwatch --headless --scenario victory --seed 42 --frames 1600
```

## Configuration

`conf.json` fields and defaults:

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `width` | integer | `1440` | Window width in pixels |
| `height` | integer | `1024` | Window height in pixels |
| `title` | string | `""` | Window title |
| `msaa_samples` | integer | `16` | MSAA anti-aliasing samples |
| `borderless` | boolean | `false` | Borderless window mode |
| `fullscreen` | boolean | `false` | Fullscreen mode |
| `centered` | boolean | `true` | Center window on screen |
| `resizable` | boolean | `true` | Allow window resizing |
| `enable_joystick` | boolean | `false` | Enable gamepad/controller input |
| `org_name` | string | `""` | Organization name (used by `package`) |
| `app_name` | string | `""` | Application name (used by `package`) |
| `version` | string | `"0.1"` | Version string (`"major.minor"`) |

## Lua API reference

All functions are accessed through the global `G` object. The canonical
source of truth is `definitions/game.lua` (regenerate with `game stubs`),
which contains LuaLS-typed signatures for every binding. The summary below
is curated for browsing.

### G.graphics

Text drawing, alignment, wrapping and measurement use the same kerning and
letter spacing. Set spacing before measuring and reset it after drawing.
The atlas covers printable ASCII. Other UTF-8 characters display as `?`.
Dimensions round up to whole pixels. Tabs take four spaces.

Both gradients preserve the drawing color. For a soft light, set the center
color and draw a radial gradient with the same RGB and zero alpha at the rim.

```lua
-- Clear / color
G.graphics.clear([r, g, b, a])
G.graphics.set_color(name)              -- Named color, or:
G.graphics.set_color(r, g, b, a)        -- 0-255 range

-- Sprites and primitives
G.graphics.draw_sprite(name, x, y [, angle])
G.graphics.draw_image(name, x, y [, angle])
G.graphics.draw_rect(x1, y1, x2, y2 [, angle])
G.graphics.draw_rect_outline(x1, y1, x2, y2 [, angle])
G.graphics.draw_gradient_rect(x1, y1, x2, y2, r, g, b, a) -- Current color to bottom RGBA
G.graphics.draw_radial_gradient(x, y, rx, ry, r, g, b, a) -- Current color to rim RGBA
G.graphics.draw_circle(x, y, r)
G.graphics.draw_circle_outline(x, y, r)
G.graphics.draw_ellipse(x, y, rx, ry)
G.graphics.draw_ellipse_outline(x, y, rx, ry)
G.graphics.draw_rounded_rect(x1, y1, x2, y2, radius)
G.graphics.draw_rounded_rect_outline(x1, y1, x2, y2, radius)
G.graphics.draw_triangle(p1x, p1y, p2x, p2y, p3x, p3y)
G.graphics.draw_triangle_outline(p1x, p1y, p2x, p2y, p3x, p3y)
G.graphics.draw_line(p1x, p1y, p2x, p2y)
G.graphics.draw_lines(points)

-- Text
G.graphics.print(text, x, y)                                            -- Debug font
G.graphics.set_text_spacing(pixels) -- Extra space between glyphs. Reset with 0.
G.graphics.draw_text(font, size, text, x, y)
G.graphics.text_dimensions(font, size, text) -> width, height
G.graphics.draw_text_wrapped(font, size, text, x, y, max_width [, align])
G.graphics.text_wrapped_height(font, size, text, max_width) -> height
G.graphics.draw_text_colored(font, size, segments, x, y [, max_width, align])
G.graphics.set_text_outline(r, g, b, a, thickness)
G.graphics.clear_text_outline()
G.graphics.set_text_weight(pixels)          -- -1 to 2 screen pixels, 0 resets
G.graphics.set_text_bevel(strength)         -- upper-left light, 0 to 1, 0 resets
G.graphics.set_text_gradient(r, g, b, strength) -- bottom tint, all values 0 to 255
G.graphics.clear_text_gradient()
G.graphics.set_text_shadow(r, g, b, a, dx, dy) -- RGBA 0 to 255, logical pixel offsets
G.graphics.clear_text_shadow()

-- Styles persist across plain, wrapped, and colored text draws. They leave
-- measurements and wrapping unchanged. Allow extra room for outlines and
-- shadows. A shadow adds a draw pass. Gradient tint preserves segment opacity.

-- Transform stack
G.graphics.push()
G.graphics.pop()
G.graphics.translate(x, y)
G.graphics.rotate(angle)        -- Radians, clockwise
G.graphics.scale(xf, yf)

-- Shaders
G.graphics.new_shader([source])
G.graphics.attach_shader([name])           -- nil resets to default
G.graphics.send_uniform(name, value)       -- Accepts number / vec / mat
G.graphics.has_uniform(name) -> boolean

-- Canvases (off-screen render targets)
G.graphics.new_canvas(width, height [, options]) -> canvas
G.graphics.set_canvas([canvas])            -- nil restores main framebuffer
G.graphics.draw_canvas(canvas, x, y [, angle, w, h])

-- Scissor and stencil
G.graphics.set_scissor(x, y, w, h)
G.graphics.clear_scissor()
G.graphics.stencil_begin(action [, value])
G.graphics.stencil_end()
G.graphics.set_stencil_test(compare [, ref])
G.graphics.clear_stencil_test()

-- Blend mode and screenshots
G.graphics.set_blend_mode(mode)            -- "alpha"/"add"/"multiply"/"replace"/"premultiplied"
G.graphics.take_screenshot([file]) -> byte_buffer | nil
```

### G.effects

Effects use the current transform and drawing target. They restore the tint,
shader and blend mode after drawing. Run `game api effects` and
`game api effect_trail` for the call signatures.

```lua
-- In init, allocate a reusable trail and a small transparent layer.
self.trail = G.effects.new_trail(0.14)
self.layer = G.graphics.new_canvas(32, 32)

-- In update, sample the moving tip once per simulation tick.
if firing then
    self.trail:update(dt, x, y)
else
    self.trail:update(dt)  -- Keep fading after emission stops
end
-- Call self.trail:clear() when teleporting or restarting.

-- In draw, paint the source at local coordinates.
local g, fx = G.graphics, G.effects
g.set_canvas(self.layer)
g.clear(0, 0, 0, 0)
g.set_color(60, 240, 255, 255)
g.draw_circle(16, 16, 5)
g.set_canvas()

self.trail:draw(8, 60, 240, 255, 210)
fx.flash(self.layer, x - 16, y - 16, hitAmount) -- 0 for normal, 1 for white
fx.bloom(self.layer, x - 16, y - 16, 2, 1, 0.5)
```

Use a transparent canvas drawn with alpha blending. Switch away from the
source canvas before sampling it. Bloom adds light from pixels above the
brightness threshold. Its 5×5 kernel extends two source pixels past the
canvas edge. Keep the source small for inexpensive local highlights.
Both canvas effects accept a positive scale after the effect strength.

A trail keeps up to 64 distinct points. Its width and opacity diminish as
samples age. Drawing never advances the simulation.

After detaching the camera, call `G.effects.transition("curtain", coverage)`
to close from both sides. Use `"wipe"` for a left-to-right reveal of the
overlay or `"fade"` for opacity. Animate coverage from 0 to 1, switch scenes
under the cover, then animate back to 0. Append four RGBA components for
a custom color. Aetherwatch uses this to dim the field behind the result.

### G.window

```lua
G.window.dimensions() -> width, height
G.window.set_dimensions(width, height)
G.window.set_fullscreen()
G.window.set_borderless()
G.window.set_windowed()
G.window.set_title(title)
G.window.get_title() -> string
G.window.has_input_focus() -> boolean
G.window.has_mouse_focus() -> boolean
```

The engine pauses fixed-step `update()` automatically while the window
lacks keyboard focus, so games rarely need to check `has_input_focus()`
themselves.

### G.input

```lua
-- Keyboard
G.input.is_key_pressed(key) -> boolean     -- Pressed this frame
G.input.is_key_down(key) -> boolean        -- Currently held
G.input.is_key_released(key) -> boolean    -- Released this frame

-- Mouse
G.input.mouse_position() -> x, y
G.input.mouse_wheel() -> x, y
G.input.is_mouse_pressed(button) -> boolean
G.input.is_mouse_down(button) -> boolean
G.input.is_mouse_released(button) -> boolean

-- Controller (requires enable_joystick in conf.json)
G.input.is_controller_button_pressed(button) -> boolean
G.input.is_controller_button_down(button) -> boolean
G.input.is_controller_button_released(button) -> boolean
G.input.get_controller_axis(axis) -> number

-- Touch (multi-finger; positions in viewport coordinates)
G.input.touch_count() -> number
G.input.touches() -> {{id, x, y, pressure}, ...}
G.input.is_touch_pressed() -> boolean      -- Any finger began this frame
G.input.is_touch_down() -> boolean
G.input.is_touch_released() -> boolean

-- Actions: named inputs bound to any combination of sources. Binding
-- sources: "key:<name>", "mouse:<left|middle|right|0|1|2>",
-- "gamepad:<button>", "touch" (any finger).
G.input.bind(action, bindings)             -- e.g. bind("jump", {"key:space", "touch"})
G.input.is_action_pressed(action) -> boolean
G.input.is_action_down(action) -> boolean
G.input.is_action_released(action) -> boolean
G.input.action_time(action) -> number      -- Seconds held, 0 if up
G.input.get_bindings(action) -> {string}   -- For settings menus / G.save
```

Text input is delivered to the game module through the
`Game:textinput(input)` callback rather than a polling API.

### G.scene

Scene/state management with a stack-based model. Scenes are plain Lua
tables with optional lifecycle methods. Transitions are deferred to the
start of the next frame.

```lua
G.scene.register(name, table)              -- Register a scene by name
G.scene.switch(name, ...)                  -- Replace current scene
G.scene.push(name, ...)                    -- Push overlay scene
G.scene.pop(...)                           -- Pop top scene
G.scene.current() -> string | nil          -- Active scene name
G.scene.depth() -> integer                 -- Stack depth
G.scene.draw_below()                       -- Draw the scene below current
```

Scene lifecycle callbacks (all optional):

```lua
function Scene:init()                      -- Once, before first enter
function Scene:enter(prev_name, ...)       -- Each time scene becomes active
function Scene:leave()                     -- When transitioning away
function Scene:resume(...)                 -- When a pushed scene above is popped
function Scene:update(t, dt)               -- Per-frame update
function Scene:draw()                      -- Per-frame draw
```

Example with scenes:

```lua
-- main.lua
local Menu = require("menu")
local Game = require("game")

G.scene.register("menu", Menu)
G.scene.register("game", Game)
G.scene.switch("menu")

local Stub = {}
function Stub:init() end
function Stub:update() end
function Stub:draw() end
return Stub
```

### G.particles

CPU particle system with instanced GPU rendering. Emitters are configured
with a declarative table and support property ramps (constant, random range,
or N-stop interpolation) for size, speed, spin, and color over lifetime.

```lua
local emitter = G.particles.new_emitter({
    max_particles = 3000,
    emission_rate = 200,                -- particles/sec (0 = burst only)
    lifetime = {0.3, 0.8},             -- {min, max} seconds
    speed = {50, 150},                 -- {min, max} pixels/sec
    direction = -math.pi / 2,          -- upward
    spread = math.pi / 6,              -- 30-degree cone
    size = {4, 8},                     -- {min, max} half-extent
    size_over_life = {1.0, 0.5, 0.0},  -- ramp: full -> half -> zero
    color_over_life = {                 -- RGBA stops (0-1 floats)
        {1, 1, 0.6, 1},               -- bright yellow
        {1, 0.5, 0, 0.8},             -- orange
        {0.6, 0.1, 0, 0},             -- dark red, transparent
    },
    gravity = {0, -50},                -- {x, y} pixels/sec^2
    damping = 0.95,                    -- velocity retention per second
    blend_mode = "add",                -- "add", "alpha", "multiply", "replace"
    shape = "point",                   -- "point", "circle", "rect"
})
```

Emitter methods:

```lua
emitter:set_position(x, y)            -- Set emitter world position
emitter:start()                       -- Begin continuous emission
emitter:stop()                        -- Stop emission (particles finish)
emitter:burst(count [, x, y])         -- Spawn count particles immediately
emitter:update(dt)                    -- Advance simulation
emitter:draw()                        -- Render all live particles
emitter:particle_count() -> integer   -- Number of live particles
emitter:is_active() -> boolean        -- Whether emitting
emitter:set_emission_rate(rate)       -- Change particles/sec
emitter:set_direction(angle)          -- Change emission angle
emitter:set_spread(spread)            -- Change cone half-angle
emitter:set_gravity(gx, gy)           -- Change gravity force
```

### G.physics

Box2D-backed 2D physics. Top-down friction is simulated with a friction
joint to a static ground body, so `create_ground()` must be called before
adding any dynamic bodies.

```lua
-- Setup
G.physics.create_ground([walls])           -- walls=true adds screen-edge fixtures
G.physics.set_collision_categories({ "player", "enemy", ... })
G.physics.on_begin_contact(function(a, b) ... end)
G.physics.on_end_contact(function(a, b) ... end)

-- Bodies (options: density, friction, restitution, sensor, category, mask,
-- body_type = "dynamic"/"kinematic"/"static")
G.physics.add_box(tx, ty, bx, by, angle, userdata [, options]) -> physics_handle
G.physics.add_circle(cx, cy, radius, userdata [, options]) -> physics_handle
G.physics.destroy_handle(handle)

-- Position and rotation
G.physics.position(handle) -> x, y
G.physics.set_position(handle, x, y)
G.physics.angle(handle) -> radians
G.physics.rotate(handle, angle)
G.physics.set_fixed_rotation(handle, fixed)

-- Velocity
G.physics.linear_velocity(handle) -> vx, vy
G.physics.set_linear_velocity(handle, vx, vy)
G.physics.angular_velocity(handle) -> omega
G.physics.set_angular_velocity(handle, omega)

-- Forces and impulses
G.physics.apply_force(handle, x, y)              -- BODY-LOCAL coordinates
G.physics.apply_force_world(handle, x, y)        -- WORLD coordinates
G.physics.apply_linear_impulse(handle, x, y)     -- WORLD coordinates
G.physics.apply_torque(handle, torque)

-- Semantic helpers
G.physics.set_angle(handle, angle)               -- Set absolute rotation
G.physics.move_toward(handle, tx, ty, speed)     -- Chase a point at speed px/s
G.physics.look_at(handle, tx, ty)                -- Face toward a point

-- Body tuning
G.physics.set_linear_damping(handle, damping)
G.physics.set_angular_damping(handle, damping)
G.physics.set_gravity_scale(handle, scale)
G.physics.set_bullet(handle, bullet)              -- Continuous collision detection

-- Joints (all coordinates in pixels, angles in radians)
-- All create functions return a joint_handle. Joints are automatically
-- destroyed when either connected body is destroyed.
G.physics.create_revolute_joint(a, b, ax, ay [, opts])              -> joint_handle
G.physics.create_distance_joint(a, b, ax1, ay1, ax2, ay2 [, opts]) -> joint_handle
G.physics.create_weld_joint(a, b, ax, ay [, opts])                 -> joint_handle
G.physics.create_prismatic_joint(a, b, ax, ay, dx, dy [, opts])    -> joint_handle
G.physics.create_mouse_joint(body, tx, ty [, opts])                 -> joint_handle
G.physics.create_wheel_joint(a, b, ax, ay, dx, dy [, opts])        -> joint_handle

-- Revolute joint opts (hinge/pin — bodies rotate around anchor):
--   enable_limit       boolean (false)  constrain to [lower_angle, upper_angle]
--   lower_angle        number  (0)      min angle in radians
--   upper_angle        number  (0)      max angle in radians
--   enable_motor       boolean (false)  apply torque to reach motor_speed
--   motor_speed        number  (0)      target angular velocity, rad/s
--   max_motor_torque   number  (0)      max torque the motor can apply
--   collide_connected  boolean (false)  let the two bodies collide

-- Distance joint opts (spring/rod — maintains distance between anchors):
--   length             number  (auto)   rest length in px; omit to use initial anchor distance
--   frequency          number  (0)      spring Hz; 0=rigid rod, 1-5=soft spring
--   damping_ratio      number  (0)      0=oscillates forever, 1=critically damped
--   collide_connected  boolean (false)  let the two bodies collide

-- Weld joint opts (rigid lock — holds bodies at fixed relative transform):
--   frequency          number  (0)      softness Hz; 0=perfectly rigid
--   damping_ratio      number  (0)      0=no damping, 1=critically damped
--   collide_connected  boolean (false)  let the two bodies collide

-- Prismatic joint opts (slider/piston — body_b slides along axis):
--   enable_limit         boolean (false)  constrain to [lower, upper]
--   lower_translation    number  (0)      min slide distance in px
--   upper_translation    number  (0)      max slide distance in px
--   enable_motor         boolean (false)  apply force to reach motor_speed
--   motor_speed          number  (0)      target speed, px/s along axis
--   max_motor_force      number  (0)      max force the motor can apply
--   collide_connected    boolean (false)  let the two bodies collide

-- Mouse joint opts (drag — pulls body toward target; anchored to ground):
--   max_force          number  (1000)   max force; higher=snappier
--   frequency          number  (5.0)    spring Hz for tracking
--   damping_ratio      number  (0.7)    0.7=good default, 1=no overshoot

-- Wheel joint opts (vehicle suspension — revolute + prismatic along axis):
--   enable_motor       boolean (false)  spin the wheel
--   motor_speed        number  (0)      target angular velocity, rad/s
--   max_motor_torque   number  (0)      max torque the motor can apply
--   frequency          number  (2.0)    suspension spring Hz
--   damping_ratio      number  (0.7)    suspension damping; 1=critically damped
--   collide_connected  boolean (false)  let chassis and wheel collide

-- Joint handle methods
joint:is_valid() -> bool
joint:get_type() -> string                -- "revolute", "distance", etc.
joint:destroy()
joint:get_joint_angle() -> radians        -- revolute only
joint:get_joint_speed() -> number         -- revolute (rad/s) or prismatic (px/s)
joint:get_joint_translation() -> pixels   -- prismatic only
joint:get_current_length() -> pixels      -- distance only
joint:set_motor_speed(speed)              -- revolute, prismatic, wheel
joint:enable_motor(bool)                  -- revolute, prismatic, wheel
joint:enable_limit(bool)                  -- revolute, prismatic
joint:set_limits(lower, upper)            -- revolute (rad) or prismatic (px)
joint:set_max_motor_torque(torque)        -- revolute, wheel
joint:set_max_motor_force(force)          -- prismatic
joint:set_length(pixels)                  -- distance
joint:set_target(x, y)                    -- mouse
joint:set_max_force(force)                -- mouse
joint:set_frequency(hz)                   -- distance, weld, wheel
joint:set_damping_ratio(ratio)            -- distance, weld, wheel
```

### G.collision

Lightweight broad-phase collision world (separate from Box2D --- use this
for kinematic / character controllers and queries).

```lua
-- Shapes
G.collision.circle(radius) -> collision_shape
G.collision.aabb(w, h) -> collision_shape

-- One-shot test
G.collision.test(shape_a, ax, ay, shape_b, bx, by) -> hit, nx, ny, depth

-- World
local world = G.collision.new_world([cell_size])
world:add(shape, x, y [, options]) -> handle
world:remove(handle)
world:set_position(handle, x, y)
world:get_position(handle) -> x, y
world:set_shape(handle, shape)
world:set_filter(handle, category, mask)
world:get_userdata(handle) -> any
world:move_and_slide(handle, vx, vy)   -> nx, ny, hits
world:move_and_collide(handle, vx, vy) -> nx, ny, first_hit?
world:move_toward(handle, tx, ty, speed, dt) -> nx, ny, first_hit?
world:get_overlaps(handle) -> hits
world:raycast(ox, oy, dx, dy, max_dist [, mask]) -> hit?
```

### G.tilemap

2D tilemap with multi-layer rendering, AABB sweep collision, and Tiled
(TMX) import. Tiles are rendered with viewport culling and optional
per-layer parallax.

```lua
-- Create from code
local map = G.tilemap.new({
    tile_width = 16,
    tile_height = 16,
    tileset = "tilemap_packed",       -- spritesheet name
})
map:add_layer("ground", 40, 23)       -- name, width_in_tiles, height_in_tiles
map:set_tile("ground", 3, 5, 12)      -- layer, tile_x, tile_y, tile_id

-- Or load from Tiled TMX
local map = G.tilemap.load_tmx("level.tmx", gid_offset)

-- Rendering
map:draw()                             -- Draw all visible layers
map:draw_layer("ground")               -- Draw a single layer
map:draw_tile(tile_id, x, y)           -- Draw one tile at pixel position

-- Collision (AABB sweep, resolves X then Y)
local result = map:move(x, y, w, h, vx, vy)
-- result.x, result.y = resolved position
-- result.collisions = list of {nx, ny, tile_x, tile_y}

-- Queries
map:tile_at(px, py) -> tile_id         -- World coords to tile ID
map:is_solid(px, py) -> boolean        -- Any collision layer has a tile here
map:world_to_tile(px, py) -> tx, ty
map:tile_to_world(tx, ty) -> px, py

-- Layer control
map:set_parallax("bg", 0.5, 0.5)      -- Scroll factor per layer
map:set_visible("fg", false)
map:set_collision("ground", true)      -- Mark layer as collidable
map:set_tileset("other_sheet")

-- Object layers (from TMX)
local objects = map:get_objects("spawns")
-- Each object: {name, type, x, y, width, height, properties}

-- Info
map:dimensions() -> width, height      -- In tiles
map:layer_count() -> integer
```

### G.camera

Camera shake decays with simulation time. Draw the world between
`G.camera.attach()` and `G.camera.detach()`, then draw the HUD. For a board
already in screen coordinates, translate by the negative shake offset
between `G.graphics.push()` and `G.graphics.pop()` instead.

```lua
G.camera.set(x, y)            G.camera.get() -> x, y
G.camera.move(dx, dy)
G.camera.set_zoom(z)          G.camera.get_zoom() -> z
G.camera.set_rotation(a)      G.camera.get_rotation() -> a

-- Following
G.camera.follow(x, y)         G.camera.unfollow()
G.camera.set_lerp(lx, ly)
G.camera.set_deadzone(half_w, half_h)
G.camera.clear_deadzone()
G.camera.set_bounds(x, y, w, h)
G.camera.clear_bounds()

-- Effects and coordinate conversion
G.camera.shake(intensity, duration [, frequency]) -- Zero intensity cancels
G.camera.shake_offset() -> dx, dy
G.camera.to_world(sx, sy)  -> wx, wy
G.camera.to_screen(wx, wy) -> sx, sy
G.camera.mouse_world() -> wx, wy

-- Manual transform integration
G.camera.attach([parallax_x, parallax_y])
G.camera.detach()
```

### G.sound

```lua
-- Streaming sources (music, long clips)
G.sound.add_source(name) -> source_id
G.sound.play_source(source_id)
G.sound.stop_source(source_id)
G.sound.pause(source_id)
G.sound.resume(source_id)
G.sound.is_playing(source_id) -> boolean
G.sound.set_loop(source_id, loop)
G.sound.set_volume(source_id, gain)        -- 0.0 to 1.0
G.sound.set_pitch(source_id, pitch)        -- 0.25 to 4.0
G.sound.set_pan(source_id, pan)            -- -1 left, 1 right

-- Decoded effects (short, fire-and-forget)
G.sound.add_effect(name) -> effect_id
G.sound.play_effect(name)

-- Convenience and master
G.sound.play(name)                         -- Load + play immediately
G.sound.set_global_volume(gain)
```

A stereo limiter follows the master volume control in every game. Peaks above
0.5 (about −6 dBFS) reduce both channels together immediately. The limiter
holds for 10 ms and releases with a 120 ms time constant, without boosting
quiet sounds or buffering additional audio.

### G.timer

Tag-based timer/tween system.

```lua
G.timer.after(delay, action [, tag]) -> id
G.timer.every(delay, action [, times, tag]) -> id
G.timer.during(duration, action [, after, tag]) -> id
G.timer.tween(duration, subject, target [, easing, after, tag]) -> id
G.timer.cooldown(delay, condition, action [, times, tag]) -> id
G.timer.cancel(tag)
G.timer.cancel_all()
G.timer.exists(tag) -> boolean
G.timer.set_real_time(tag, real_time)      -- Ignore time scale
```

Easing functions: `linear`, `quad`, `cubic`, `quart`, `quint`, `sine`,
`expo`, `circ`, `back`, `bounce`, `elastic`. Each supports `in-`, `out-`,
`in-out-`, `out-in-` prefixes (e.g. `"out-quad"`).

### G.network

ENet-based reliable UDP networking.

```lua
G.network.create_server(port, max_clients [, channels])
G.network.create_client([channels])
G.network.connect(host, port)
G.network.disconnect()
G.network.send(peer_id, data [, {channel=0, reliable=true}])
G.network.broadcast(data [, {channel=0, reliable=true}])
G.network.is_active() -> boolean
G.network.peer_count() -> integer
G.network.connected_peers() -> { peer_id, ... }
```

Incoming events are delivered via callbacks on the game module:
`on_connect(peer_id)`, `on_disconnect(peer_id)`,
`on_receive(peer_id, data, channel)`.

### G.json

```lua
G.json.encode(value) -> string
G.json.decode(string) -> value
```

### G.math

```lua
-- Direction constants (Y-down screen space)
G.math.UP                                      -- v2(0, -1)
G.math.DOWN                                    -- v2(0, 1)
G.math.LEFT                                    -- v2(-1, 0)
G.math.RIGHT                                   -- v2(1, 0)

-- Scalar utilities
G.math.clamp(x, low, high) -> number
G.math.lerp(a, b, t) -> number
G.math.inverse_lerp(a, b, x) -> number
G.math.remap(x, a1, b1, a2, b2) -> number
G.math.smoothstep(edge0, edge1, x) -> number
G.math.sign(x) -> number                      -- -1, 0, or 1
G.math.round(x) -> number

-- 2D point utilities
G.math.distance(x1, y1, x2, y2) -> number
G.math.distance2(x1, y1, x2, y2) -> number    -- Squared (no sqrt)
G.math.angle(x1, y1, x2, y2) -> number        -- Radians (atan2)
G.math.direction(angle [, magnitude]) -> x, y  -- Angle to components

-- Angle conversion
G.math.radians(degrees) -> number
G.math.degrees(radians) -> number

-- Constructors
G.math.v2(x, y) -> vec2
G.math.v3(x, y, z) -> vec3
G.math.v4(x, y, z, w) -> vec4
G.math.m2x2(v1..v4)  -> mat2x2                -- Row-major order
G.math.m3x3(v1..v9)  -> mat3x3
G.math.m4x4(v1..v16) -> mat4x4
```

Vector methods (shared by `vec2`, `vec3`, `vec4`):

```lua
v:dot(other) -> number
v:len2() -> number                             -- Squared length
v:length() -> number
v:normalized() -> vec
v:lerp(other, t) -> vec
v:unpack() -> x, y [, z [, w]]
v:send_as_uniform(name)
```

Additional `vec2`-only methods:

```lua
v:distance(other) -> number
v:distance2(other) -> number
v:angle() -> number                            -- atan2(y, x)
v:angle_between(other) -> number
v:rotate(angle) -> vec2
v:perpendicular() -> vec2                      -- (-y, x)
v:reflect(normal) -> vec2
v:project(onto) -> vec2
```

Operators (all vectors): `+`, `-`, `* (scalar)`, unary `-`, `tostring`.

Matrix methods (`mat2x2`, `mat3x3`, `mat4x4`): `send_as_uniform(name)`.

### G.system

```lua
G.system.quit()
G.system.operating_system() -> string
G.system.cpu_count() -> integer
G.system.set_clipboard(text)
G.system.get_clipboard() -> string
G.system.open_url(url) -> error
G.system.cli_arguments() -> table
G.system.param(name, fallback) -> number|boolean|string

-- Time scaling
G.system.set_time_scale(scale)
G.system.get_time_scale() -> number
G.system.get_real_dt() -> seconds          -- Unscaled
G.system.get_real_time() -> seconds        -- Unscaled
```

### G.clock

```lua
G.clock.walltime() -> seconds
G.clock.gametime() -> seconds              -- Time-scaled
G.clock.gamedelta() -> seconds             -- Time-scaled
G.clock.sleep_ms(ms)
```

### G.filesystem

```lua
G.filesystem.slurp(name) -> error, byte_buffer
G.filesystem.spit(name, str) -> error
G.filesystem.load_json(name) -> error, table
G.filesystem.save_json(name, table) -> error
G.filesystem.list_directory(name) -> files
G.filesystem.exists(name) -> boolean
```

### G.assets

```lua
G.assets.sprite(name) -> sprite_asset
G.assets.sprite_info(name) -> { width, height }
G.assets.list_images() -> table
G.assets.list_sprites() -> table
```

### G.random

```lua
G.random.from_seed(seed) -> rng
G.random.non_deterministic() -> rng
G.random.sample(rng [, start, end]) -> number
G.random.pick(rng, list) -> element
```

### G.data

```lua
G.data.hash(data) -> number       -- Hash a string or byte_buffer

-- Protobuf serialization (requires .proto schema loaded as asset)
G.data.load_schema(name)                       -- Load a .proto schema
G.data.encode(typename, table) -> string       -- Encode table to binary
G.data.decode(typename, bytes) -> table        -- Decode binary to table
G.data.types() -> iterator                     -- Iterate registered message types
G.data.fields(typename) -> iterator            -- Iterate fields of a message type
```

### G.save

Persistent key-value store backed by a separate SQLite database in the
platform save directory. Values are organized by namespace and serialized as
JSON, so any Lua value that `G.json.encode` can handle (nil, boolean, number,
string, table) is supported.

```lua
G.save.set(namespace, key, value)
G.save.get(namespace, key) -> value | nil
G.save.has(namespace, key) -> boolean
G.save.delete(namespace, key)
G.save.list(namespace) -> { key = value, ... }
G.save.keys(namespace) -> { key1, key2, ... }
G.save.clear(namespace)
G.save.namespaces() -> { ns1, ns2, ... }
G.save.flush()                                 -- Checkpoint WAL to disk
```

Example:

```lua
-- Save player progress
G.save.set("save", "high_score", 42000)
G.save.set("settings", "volume", 0.8)

-- Load it back
local score = G.save.get("save", "high_score")  -- 42000
local vol   = G.save.get("settings", "volume")  -- 0.8
```

### G.log

Log level controls are available in debug builds.

```lua
G.log.set_level(channel, level)
G.log.get_level(channel) -> string
print(message)  -- Log a message in all builds
```

Channels: `general`, `graphics`, `physics`, `audio`, `input`, `assets`,
`lua`. Levels: `fatal`, `error`, `warn`, `info`, `debug`, `trace`.

### G.test

Define `function Game:test_inputs()` on the returned game table. Under
`--test`, `G.test.is_active()` is true during initialization. The coroutine
resumes before action polling and update. Yield after injecting input before
checking its effects. See [the platformer](games/platformer/game.lua).

```lua
G.test.key_down(key)              G.test.key_up(key)
G.test.mouse_down(button)         G.test.mouse_up(button)
G.test.mouse_move(x, y)           G.test.mouse_wheel(dx, dy)
G.test.controller_down(button)    G.test.controller_up(button)
G.test.controller_axis(axis, value)
G.test.wait_frames(n)
G.test.wait_seconds(seconds)
G.test.metric(name, value)
G.test.event(name [, data])
G.test.is_active() -> boolean
G.test.assert_true(cond [, msg])
```

In any run writing `results.json`, including a plain `--frames` run,
`metric` stores a finite number under a nonempty string name. Repeated
writes replace the value. Use `event` for a history of discrete changes.
It snapshots the optional JSON-compatible table at the call site, up to
4096 values and 64 levels of nesting. Frame 0 covers initialization and
the first test resume. Updates and draws use one-based frame numbers.
After a wait, the coroutine sees the frame that just finished.

Both calls do nothing when reporting is off. Unused `metrics` and `events`
fields are omitted. Events stay in memory until shutdown, so use metrics
for values updated every tick.

### Userdata types

| Type | Description |
|------|-------------|
| `vec2` | 2D vector with `dot`, `length`, `lerp`, `distance`, `angle`, `rotate`, `reflect`, `project`, etc. |
| `vec3`, `vec4` | 3D/4D vectors with `dot`, `length`, `lerp`, `normalized`, `unpack`, `send_as_uniform` |
| `mat2x2`, `mat3x3`, `mat4x4` | Floating-point matrices with `send_as_uniform` |
| `byte_buffer` | Binary data buffer (supports `#` length and `..` concat) |
| `physics_handle` | Opaque handle to a Box2D body |
| `collision_shape` | Reusable shape (circle / aabb) for `G.collision` |
| `collision_world` | Spatial-hash collision world |
| `collision_handle` | Handle to a collider inside a `collision_world` |
| `canvas` | Off-screen render target with `dimensions`, `width`, `height` |
| `tilemap` | Multi-layer tilemap with rendering, collision, and TMX loading |
| `rng` | Random number generator state |
| `sprite_asset` | Reference to a loaded sprite |

## Asset pipeline

Place assets in your project directory. They are packed into an SQLite
database automatically when running or packaging.

### Supported formats

| Extension | Type |
|-----------|------|
| `.lua`, `.fnl` | Scripts |
| `.png`, `.qoi` | Images (PNG is converted to QOI) |
| `.sprites.json`, `.sprites.xml` | Spritesheet definitions |
| `.ogg`, `.wav` | Audio |
| `.ttf` | Fonts |
| `.vert`, `.frag` | Shaders (GLSL) |
| `.tmx` | Tiled tilemaps (XML) |
| `.tsx` | Tiled tilesets (XML) |
| `.json`, `.txt` | Text files |

### Spritesheet format

```json
{
  "atlas": "image.png",
  "width": 256,
  "height": 256,
  "sprites": [
    { "name": "player", "x": 0, "y": 0, "width": 64, "height": 64 }
  ]
}
```

XML spritesheets using the TextureAtlas format are also supported.

### Hot-reload

In development mode (`game run`), the engine watches the project directory
for changes using inotify. When a file changes, assets are repacked and
script changes restart Lua gameplay. Art and audio edits preserve physics bodies
and timers. Disable with `--no-hotreload`.

## Example games

The `games/` directory contains example projects:

- **[aetherwatch/](games/aetherwatch/README.md)** is an isometric tactics
  game with a story campaign and eight-battle solo runs. Hire heroes and open
  upgrade packs between battles in the Great Arcane Wars.
  Run `build/game run games/aetherwatch`.
- **space-garbage/** --- Asteroids-style shooter with menus, waves of
  splitting meteors, three enemy types (chaser, turret, bomber), powerups,
  high scores, CRT shader, parallax starfield. Demonstrates the scene
  system, FSM-based AI, and steering behaviors.
- **platformer/** --- Tile-based platformer loaded from a Tiled TMX map.
  Demonstrates the tilemap system with AABB collision, animated player,
  gravity, and camera following.
- **flappybird/** --- Side-scrolling arcade game written in Lua.

The `assets/` directory contains additional test programs (testdrawing,
pong, etc.) used during engine development.

## Building from source

Requires CMake 3.21+, a C++17 compiler, and SDL3 (vendored). OpenGL
headers are required from the system.

```bash
cmake -G Ninja -B build
cmake --build build
```

### devenv (recommended)

The [devenv](https://devenv.sh/) development environment provides wrapped
build commands and all required tooling. After entering the dev shell, the
`game` binary is on `$PATH` from `build/`.

| Command | Description |
|---------|-------------|
| `game-build` | CMake configure + Ninja build (incremental) |
| `game-test` | Build and run tests (GoogleTest, always with sanitizers) |
| `game-run` | Build and run the engine against `assets/` |
| `game-clean` | Wipe `build/` directory |
| `game-format` | clang-format all source files |
| `game-tidy` | Run clang-tidy (findings are errors) |
| `game-include-cleaner` | Detect unused `#include` directives |
| `game-debug` | Launch binary under gf2 graphical debugger |
| `game-sanitize` | Build with AddressSanitizer + UBSan |
| `game-profile` | Build with Chrome Tracing profiler instrumentation |
| `game-samply` | CPU sampling profiler (opens Firefox Profiler) |
| `game-build-win64` | MinGW cross-compilation to Windows |

### Bundled libraries

All dependencies are vendored --- no system packages required beyond a C++17
compiler, OpenGL headers, and standard platform libraries.

Box2D, Lua 5.1, SDL3, PhysFS, ENet, mimalloc, glad, GoogleTest,
stb_truetype, stb_rect_pack, stb_image, stb_image_write, stb_vorbis,
dr_wav, pugixml, sqlite3, double-conversion, yyjson, backward-cpp,
pcg-random, Dear ImGui.

## Project structure

```
src/                 C++ engine source
libraries/           Vendored third-party libraries
games/               Example game projects
assets/              Test programs, sprites, shaders, audio
tests/               GoogleTest and CLI integration tests
design/              Design documents and architecture notes
scripts/             Build and development helper scripts
cmake/               CMake toolchain files (MinGW, osxcross)
.github/workflows/   CI configuration (Linux, Windows, macOS)
```

### Source organization

All engine code lives in `src/` under namespace `G`. Major subsystems:

| Subsystem | Files | Description |
|-----------|-------|-------------|
| Core | `game.cc`, `engine.cc`, `config.cc`, `clock.cc`, `platform.cc` | Main loop, SDL init, hot-reload |
| Graphics | `renderer.cc`, `shaders.cc`, `image.cc`, `color.cc` | Batch renderer, textures, shaders |
| Audio | `sound.cc`, `qoa.cc` | SDL audio callback, QOA codec |
| Physics | `physics.cc`, `collision.cc`, `collision_world.cc` | Box2D wrapper, spatial hash |
| Input | `input.cc` | Keyboard, mouse, gamepad |
| Tilemap | `tilemap.cc` | Multi-layer tilemap with TMX loading, collision |
| Assets | `assets.cc`, `packer.cc`, `filesystem.cc` | SQLite asset DB, packing pipeline |
| Lua bindings | `lua_*.cc` (23 files) | `G.*` API exposed to scripts |
| CLI | `cmd_*.cc` (10 files) | Subcommand implementations |
| Data structures | `vec.h`, `mat.h`, `array.h`, `dictionary.h`, `allocators.h` | Header-only containers |
| Threading | `executor.cc` | Thread pool with work stealing |
| Debug | `debug_ui.cc`, `logging.cc`, `stats.cc`, `profiler.cc` | ImGui overlay, tracing |

## Static analysis

These tools require the [devenv](https://devenv.sh/) development
environment, which provides wrapped versions of clang-tidy and
clang-include-cleaner with the correct Nix include paths.

### clang-tidy

```bash
game-tidy
```

Builds the project with clang-tidy enabled. Findings are treated as errors.
Configuration lives in `.clang-tidy`.

### Unused include detection

```bash
game-include-cleaner
```

Runs `clang-include-cleaner` on all engine sources, reporting only unused
`#include` directives (insertions are disabled).

### Sanitizers (ASan + UBSan)

```bash
game-sanitize
```

Builds a Debug binary with AddressSanitizer and UndefinedBehaviorSanitizer
enabled. The test binary always has sanitizers on.

## Asset credits

- `music.ogg` - "Cyber City Detectives" by Eric Matyas ([soundimage.org](https://www.soundimage.org))
- `sheet.xml` / `sheet.qoi` - [Space Shooter Redux](https://www.kenney.nl/assets/space-shooter-redux) by Kenney
- `game-over.ogg` - [Game Over Arcade](https://pixabay.com/sound-effects/game-over-arcade-6435) from Pixabay
- `pong-blip1.wav` / `pong-blip2.wav` - [NoiseCollector](https://freesound.org/people/NoiseCollector/packs/254/) on Freesound
- `pong-score.wav` - [KSAplay](https://freesound.org/people/KSAplay/sounds/758958/) on Freesound
