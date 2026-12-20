"""Linux CLI and offscreen integration tests. Run with python3 tests/test_cli.py build/game."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
GAME = Path(sys.argv[1]).resolve()


def run(*args, expected=0, **overrides):
    result = subprocess.run(
        [GAME, *args], cwd=work, env={**env, **overrides}, timeout=30, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    assert result.returncode == expected, (args, result.returncode, result.stdout)
    return result.stdout


def report():
    return json.loads((work / "artifacts/results.json").read_text())


with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    env = dict(os.environ, HOME=tmp, XDG_CACHE_HOME=tmp, XDG_DATA_HOME=tmp)
    for bad in (
        "run --set", "run --set =1", "run --set 2bad=1", "run --set bad-name=1",
        "run --set x", "run --set x=", "run --set x=1 --set=x=2",
        "run --set x=null", "run --set x={}", "run --set x=[]", "run --set x=1oops",
        "run --set x=1e999", "simulate --set x=1 --set x=2 --seeds 0 --frames 1",
        "simulate", "simulate --frames 1", "simulate --seeds 0",
        "simulate --frames 0 --seeds 1", "simulate --frames 2 --seeds 2-1",
        "simulate --frames 2 --seeds 1,2-3,3", "simulate --frames 2 --seeds 1,",
        "simulate --frames 1 --seeds 4294967296", "simulate --frames 1 --seeds 0-4294967295",
        "simulate --frames 1 --seeds 1--3", "simulate --frames 1 --seeds 0 --timeout 0",
        "check a b", "check --bad", "check --json=1",
        "run --scenario", "run --scenario=", "run --scenario --test",
        "run --scenario one --scenario two",
        "init bad --template mystery", "init --list-templates -t arena",
        "init --template", "api search", "api physics extra", "api --bad",
        "api search no_such_symbol", "api physics.no_such_symbol",
        "typo", "init --fennel", "clean a b", "version extra", "stubs unexpected",
        "stubs --output", "package --target --strip", "package -o a --output b",
        "atlas . --size 2x3junk", "atlas . --padding -1", "atlas . --extrude abc",
        "convert file --format=", "run --unknown", "run a b", "run --headless",
        "run --frames 0", "run --frames=1x", "run --seed 4294967296",
        "run --capture 2,1", "run --capture 1,", "run --capture 1,1",
        "run --frames 1 --capture 2", "run --test --test", "run --test=1",
    ):
        output = run(*bad.split(), expected=1)
        assert "no game project found" not in output, bad
    assert not (work / "conf.json").exists()
    assert not (work / "definitions").exists()
    assert "--capture" in run("run", "-h")
    assert "--scenario" in run("run", "-h")
    assert "--set" in run("run", "-h") and "--set" in run("simulate", "-h")
    assert "G.system.param" in run("api", "system.param")
    assert "--baseline" in run("simulate", "-h")
    assert "--sweep" in run("simulate", "-h") and "--target" in run("simulate", "-h")
    assert "--json" in run("check", "--help")
    assert "--target" in run("help", "package")
    assert not (work / "bad").exists()
    listing = run("init", "--list-templates")
    assert all(name in listing for name in ("blank", "arena", "arcade", "platformer"))
    assert "G.physics" in run("api")
    assert "G.effects.bloom" in run("api", "effects")
    assert "effect_trail:update" in run("api", "effect_trail")
    assert "G.input.bind" in run("api", "input")
    assert "body-local" in run("api", "G.physics.apply_force")
    assert "vec2:distance(" in run("api", "vec2:distance")
    assert "canvas:dimensions" in run("api", "canvas")
    assert "Screen up" in run("api", "math.UP")
    found = json.loads(run("api", "search", "MOVE TOWARD", "--json"))
    assert {"G.physics.move_toward", "collision_world:move_toward"} <= {
        row["name"] for row in found
    }
    colors = json.loads(run("api", "--json", "graphics.set_color"))
    assert [len(row["parameters"]) for row in colors] == [1, 4]
    assert colors[0]["parameters"][0]["type"] == "string"
    assert len(json.loads(run("api", "--json"))) > 300
    assert "--template" in run("completions", "bash")
    assert "--json" in run("completions", "zsh")

    for project in ("assets", "games/platformer", "games/flappybird", "games/space-garbage",
                    "games/aetherwatch"):
        assert json.loads(run("check", ROOT / project, "--json"))["ok"]
    for scenario in (
        "opening", "synergies", "classes", "draft", "windup", "centered", "menu", "arenas", "terrain", "market", "tutorial",
        "skills", "scenarios", "brass", "interludes", "bosses", "run", "dialogue", "transitions",
        "relief", "forts", "feedback", "company", "permadeath", "monsters",
    ):
        long_scenarios = {"classes", "centered", "market", "tutorial", "scenarios", "brass", "bosses", "run", "dialogue", "transitions",
                          "forts", "feedback", "company", "permadeath", "monsters"}
        log = run("run", ROOT / "games/aetherwatch", "--headless", "--scenario", scenario,
            "--frames", "250" if scenario in long_scenarios else "100", "--seed", "42", "-o", scenario)
        assert "GL ERROR" not in log, scenario
        result = json.loads((work / scenario / "results.json").read_text())
        assert result["status"] == "passed"
        cues = [e["data"]["sound"] for e in result.get("events", []) if e["name"] == "cue"]
        if scenario == "brass":
            # Hover, hold and drag off. Only the subsequent accepted click latches.
            assert cues[:2] == ["hover", "latch"], cues
        if scenario == "transitions":
            assert "confirm" in cues
            assert [c for c in cues if c in ("deploy", "victory")] == ["deploy", "victory"], cues

    run("init", "lint")
    lint = work / "lint"
    assert json.loads(run("check", lint, "--json"))["scripts"] == 2
    with zipfile.ZipFile(lint / "bundle.zip", "w") as archive:
        archive.writestr("lib/helper.lua", "return {}")
        archive.writestr("art/hero.png", b"")
        archive.writestr("art/hero.sprites.json", json.dumps({
            "atlas": "hero.png", "sprites": [{"name": "hero"}],
        }))
    extra = lint / "extra.lua"
    extra.write_text("""
error("never executed")
-- G.graphics.missing()
local text = [[G.invalid()]]
require("helper")
G.graphics.draw_sprite("hero", 1, 2)
G.graphics.draw_image("hero.png", 1, 2)
G.graphics.draw_text("debug_font.ttf", 12, text, 0, 0)
local function dynamic(name) G.sound.play(name) end
local G = {}
G.invalid()
""")
    assert json.loads(run("check", lint, "--json")) == dict(
        ok=True, scripts=4, errors=0, diagnostics=[])
    extra.write_text("""local gfx = G.graphics
return function()
  gfx.draw_sprit("hero", 1, 2)
  gfx.draw_sprite("unknown", 0, 0)
  gfx.draw_image("missing.png", 0, 0)
  gfx.draw_text("missing.ttf", 12, "hi", 0, 0)
  gfx.attach_shader("missing.frag")
  gfx.set_color()
  G.sound.play("missing.wav")
  G.tilemap.load_tmx("missing.tmx", 0)
  G.input.bind("jump", {"key:invalid"})
  require("absent")
end""")
    (lint / "broken.lua").write_text("-- line one\nlocal =")
    (lint / "binary.lua").write_bytes(b"\x1bLua")
    (lint / "game.lua").write_text("return {init = function() end}")
    (lint / "conf.json").write_text('{"width":-1}')
    result = json.loads(run("check", lint, "--json", expected=1))
    errors = result["diagnostics"]
    assert not result["ok"] and result["errors"] == len(errors)
    codes = [e["code"] for e in errors]
    assert codes.count("missing-asset") == 6 and codes.count("callback") == 2, errors
    assert {"binding", "argument-count", "missing-module", "config"} <= set(codes), errors
    assert codes.count("syntax") == 2 and any(
        e["file"] == "broken.lua" and e["line"] == 2 for e in errors)
    typo = next(e for e in errors if e["code"] == "unknown-api")
    assert typo["line"] == 3 and "G.graphics.draw_sprite" in typo["message"]
    assert "extra.lua:3:" in run("check", lint, expected=1)
    (lint / "game.lua").write_text("local game = {}")
    assert "return a game table" in run("check", lint, expected=1)
    (lint / "main.lua").unlink()
    (lint / "conf.json").write_text("{")
    errors = json.loads(run("check", lint, "--json", expected=1))["diagnostics"]
    assert {"json", "entry"} <= {e["code"] for e in errors}

    for name in ("arena", "platformer", "arcade"):
        run("init", name, "--template=" + name)
        assert json.loads(run("check", name, "--json"))["scripts"] == 3
        for script in ("kit", name):
            file = work / name / ("kit.lua" if script == "kit" else "game.lua")
            assert file.read_text() == (ROOT / f"templates/{script}.lua").read_text()
        run("run", name, "--test", "--headless", "--frames", "180",
            "--capture", "1,40,60", "--seed", "42")
        assert report()["status"] == "passed" and report()["captures"] == 3
        if name == "arena":
            assert report()["metrics"] == {"score": 100, "health": 3}
            run("run", name, "--headless", "--frames", "1")
            assert report()["metrics"] == {"score": 0, "health": 3}
            assert "scenario" not in report() and "events" not in report()
            quick = ("run", name, "--headless", "--frames", "1")
            run(*quick, "--set=start_hp=4", "--set", "enemy_speed=63.5")
            assert report()["overrides"] == {"start_hp": 4, "enemy_speed": 63.5}
            assert report()["metrics"]["health"] == 4
            assert "expects a number" in run(*quick, "--set", "start_hp=true", expected=1)
            assert "must be an integer" in run(*quick, "--set", "start_hp=1.5", expected=1)
            assert "Unused --set" in run(*quick, "--set", "start_hpp=2", expected=1)
            assert report()["status"] == "failed"
            run("run", name, "--headless", "--scenario=survival", "--frames", "240",
                "--seed", "42")
            result = report()
            assert result["scenario"] == "survival" and result["frames"] == 240
            assert "overrides" not in result
            assert result["metrics"]["health"] == 1 and result["metrics"]["score"] >= 100
            damage = [e for e in result["events"] if e["name"] == "damage"]
            assert [e["data"]["health"] for e in damage] == [2, 1]
            run("run", name, "--headless", "--scenario", "balance", "--frames", "360",
                "--seed", "1", "--set", "start_hp=1")
            assert report()["status"] == "passed" and report()["metrics"]["survived"] == 0
        # Exercise the generated draw loop and mouse conversion after live resizes.
        (work / name / "main.lua").write_text("""
local game = require("game")
local kit = require("kit")
function game:test_inputs()
    for _, size in ipairs({{600, 900}, {1200, 600}}) do
        G.window.set_dimensions(size[1], size[2])
        G.test.wait_frames(3)
        local x, y = kit.window_point(400, 300)
        assert(x == size[1] / 2 and y == size[2] / 2)
        local a, b = kit.world_point(kit.window_point(744, 300))
        assert(a == 744 and b == 300)
        G.test.mouse_move(x, y - 100)
        G.test.wait_frames(2)
        if self.drones then assert(self.ax == 0 and self.ay == -1) end
    end
end
return game
""")
        run("run", name, "--test", "--headless", "--frames", "20", "--seed", "42")
        assert report()["status"] == "passed"
        (work / name / "game.lua").write_text("-- local changes")
        run("init", name, "-t", name)
        assert (work / name / "game.lua").read_text() == "-- local changes"

    (work / "existing").mkdir()
    (work / "existing/kit.lua").write_text("-- preserve")
    run("init", "existing", "-t", "arena", expected=1)
    assert not (work / "existing/conf.json").exists()
    assert (work / "existing/kit.lua").read_text() == "-- preserve"
    run("init", "demo")
    failure = run("run", "demo", expected=1, SDL_VIDEO_DRIVER="missing-driver")
    assert "Could not initialize SDL" in failure and "Stack trace" not in failure, failure
    generated = work / "demo/definitions/game.lua"
    subprocess.run([shutil.which("luac5.1") or "luac", "-p", generated], check=True)
    for project in [ROOT, ROOT / "assets", *(ROOT / "games").glob("*/")]:
        stub = project / "definitions/game.lua"
        if stub.exists():
            assert generated.read_bytes() == stub.read_bytes(), stub

    test = ("run", "demo", "--headless", "--test", "--frames=2")
    run(*test, expected=2)
    assert report()["status"] == "missing_test"
    source = work / "demo/game.lua"
    # Neither a later tint nor a previously bound canvas should alter a solid
    # shape. The black canvas on frame three is fully covered by the rectangle.
    source.write_text("""
local M, gfx = {}, G.graphics
function M:init()
  self.n = 0
  self.layer = gfx.new_canvas(16, 16)
end
function M:update() self.n = self.n + 1 end
function M:draw()
  gfx.clear(0, 0, 0, 255)
  if self.n == 3 then
    gfx.set_canvas(self.layer)
    gfx.clear(0, 0, 0, 255)
    gfx.set_canvas()
    gfx.set_color("white")
    gfx.draw_canvas(self.layer, 5, 5)
  end
  gfx.set_color(64, 128, 200, 255)
  gfx.draw_rect(0, 0, 64, 64)
  gfx.set_color(self.n == 2 and "red" or "white")
end
return M
""")
    run("run", "demo", "--headless", "--capture", "1,2,3", "-o", "colors")
    assert len({(work / f"colors/frame-{n:04d}.png").read_bytes() for n in (1, 2, 3)}) == 1
    # Compare rendering paths on the same GL driver, without golden images.
    source.write_text(r"""
local M, g, font = {}, G.graphics, "debug_font.ttf"
function M:init()
  self.n = 0
  self.layer = g.new_canvas(32, 32, {filter="nearest"})
end
function M:update() self.n = self.n + 1 end
function M:draw()
  g.clear(0, 0, 0, 255)
  local function width(s) return (g.text_dimensions(font, 23, s)) end
  g.set_text_spacing(0)
  local w = width("Switch")
  g.set_text_spacing(2)
  assert(width("Switch") == w + 10)
  assert(width("A\tB") == width("A    B"))
  assert(width("A\195\169B") == width("A?B"))
  assert(width("A\255B") == width("A?B"))
  assert(width("A\027[0mV") == width("AV"))
  local function height(s, limit) return g.text_wrapped_height(font, 23, s, limit) end
  assert(height("x  y", width("x y")) > height("x y", width("x y")))
  assert(height("x\n", 200) > height("x", 200))
  local white = {255,255,255,255}
  g.set_color("white")
  if self.n == 2 then g.set_text_outline(255, 0, 0, 255, 1) else g.clear_text_outline() end
  if self.n < 3 then
    g.draw_text(font, 23, "Switch\t?\nAV", 10, 10)
  elseif self.n == 3 then
    g.draw_text_colored(font, 23, {white,"Sw",white,"itch    \195\169\nA",white,"V"}, 10, 10, 300)
  else
    g.draw_text_wrapped(font, 23, "Switch    ?\nAV", 10, 10, 300)
  end
  g.set_color(100, 200, 255, 255)
  g.draw_radial_gradient(80, 90, 30, 20, 100, 200, 255, 0)
  g.draw_gradient_rect(5, 115, 60, 140, 255, 255, 0, 255)
  if self.n > 2 then g.set_color(100, 200, 255, 255) end
  g.draw_line(5, 155, 30, 155)
  if self.n > 2 then g.set_blend_mode("replace") end
  g.draw_line(70, 155, 90, 155)
  g.set_blend_mode("alpha")
  -- Half-transparent black over white must match the same composition via a canvas.
  g.set_color("white")
  g.draw_rect(120, 100, 152, 132)
  if self.n > 2 then
    g.set_canvas(self.layer)
    g.clear(0,0,0,0)
    g.set_color(0,0,0,128)
    g.draw_rect(0,0,32,32)
    g.set_canvas()
    g.set_color("white")
    g.set_blend_mode("premultiplied")
    g.draw_canvas(self.layer,120,100)
    g.set_blend_mode("alpha")
  else
    g.set_color(0,0,0,128)
    g.draw_rect(120,100,152,132)
  end
end
return M
""")
    output = run("run", "demo", "--headless", "--capture", "1,2,3,4", "-o", "layout")
    assert "Renderer averages per frame" in output
    normal, outlined, colored, wrapped = [
        (work / f"layout/frame-{n:04d}.png").read_bytes() for n in range(1, 5)
    ]
    assert normal == colored == wrapped and normal != outlined
    # A style only changes the ink. All three text paths must still agree.
    source.write_text(r"""
local M, g, font = {}, G.graphics, "debug_font.ttf"
function M:init()
  self.n = 0
  assert(not pcall(g.set_text_weight, 0/0))
  assert(not pcall(g.set_text_weight, -2))
  assert(not pcall(g.set_text_bevel, 1.1))
  assert(not pcall(g.set_text_gradient, 255, 128, 4, 0/0))
  assert(not pcall(g.set_text_shadow, 0, 0, 0, 255, 1/0, 0))
end
function M:update() self.n = self.n + 1 end
function M:draw()
  local n = self.n
  local label = "Aether\nSwitch"
  local width, height = g.text_dimensions(font, 40, label)
  local wrap = g.text_wrapped_height(font, 40, label, 270)
  g.clear(56, 37, 64, 255)
  g.set_color(246, 202, 131, 255)
  local combined = n >= 6 and n <= 8
  if combined or n == 2 then g.set_text_weight(0.55) end
  if combined or n == 3 then g.set_text_shadow(9, 7, 18, 215, 2, 4) end
  if combined or n == 4 then g.set_text_bevel(0.8) end
  if combined or n == 5 then g.set_text_gradient(207, 59, 13, 255) end
  if combined then g.set_text_outline(21, 19, 29, 255, 1) end
  local w, h = g.text_dimensions(font, 40, label)
  assert(w == width and h == height and wrap == g.text_wrapped_height(font, 40, label, 270))
  if n == 7 then
    g.draw_text_wrapped(font, 40, label, 12, 12, 270)
  elseif n == 8 then
    local face = {246,202,131,255}
    g.draw_text_colored(font, 40, {face,"Aet",face,"her\nSwitch"}, 12, 12, 270)
  else
    g.draw_text(font, 40, label, 12, 12)
  end
  g.set_text_weight(0)
  g.set_text_bevel(0)
  g.clear_text_shadow()
  g.clear_text_gradient()
  g.clear_text_outline()
  g.draw_text(font, 20, "unchanged", 12, 112)
end
return M
""")
    log = run("run", "demo", "--headless", "--capture", "1,2,3,4,5,6,7,8,9", "-o", "lettering")
    assert "GL ERROR" not in log
    frames = [(work / f"lettering/frame-{n:04d}.png").read_bytes() for n in range(1, 10)]
    assert len(set(frames[:6])) == 6
    assert frames[5] == frames[6] == frames[7] and frames[0] == frames[8]
    # Check effect lifetimes independently of rendering frequency. Compare
    # equivalent draws and verify that subsequent shapes retain their state.
    source.write_text("""
local M, g, fx = {}, G.graphics, G.effects
function M:init()
  self.n = 0
  self.layer = g.new_canvas(16,16,{filter="nearest"})
  assert(not pcall(G.camera.shake,0/0,1))
  assert(not pcall(fx.new_trail,0))
  assert(not pcall(fx.transition,"fade",0/0))
  assert(not pcall(fx.transition,"unknown",1))
  local t = fx.new_trail(0.25)
  assert(not pcall(t.update,t,-1))
  assert(not pcall(t.update,t,0,1))
  for i = 1,80 do assert(t:update(0,i,40) == math.min(i,64)) end
  assert(t:update(0.125,80,40) == 64)
  assert(t:update(0.125) == 1)
  assert(t:update(0.125) == 0)
  t:update(0,10,10)
  t:clear()
  assert(t:update(0) == 0)
  t:update(0,20,60)
  t:update(0.05,40,75)
  t:update(0.05,75,65)
  self.trail = t
end
function M:update()
  self.n = self.n + 1
  if self.n == 1 then G.camera.shake(8,0.001)
  elseif self.n == 2 then G.camera.shake(1,0.2)
  elseif self.n == 3 then
    local x,y = G.camera.shake_offset()
    assert(x*x + y*y > 0)
    G.camera.shake(0,0)
    x,y = G.camera.shake_offset()
    assert(x==0 and y==0)
  end
end
function M:draw()
  local n = self.n
  g.clear(0,0,0,255)
  g.set_canvas(self.layer)
  g.clear(0,0,0,0)
  assert(not pcall(fx.bloom,self.layer,0,0,2))
  g.set_color(255,0,0,255)
  g.draw_rect(2,3,13,10)
  g.set_canvas()
  g.set_color(30,100,150,120)
  g.set_blend_mode("replace")
  if n == 1 then
    g.set_color(255,0,0,255)
    g.draw_rect(12,13,23,20)
    g.set_color("white")
    g.draw_rect(42,13,53,20)
    g.set_color(30,100,150,120)
  else
    fx.flash(self.layer,10,10,0)
    fx.flash(self.layer,40,10,1)
    fx.bloom(self.layer,10,10,2,1,n == 3 and 0 or 1)
    fx.transition("fade",0)
    if n == 4 then self.trail:draw(12,100,210,255,255) end
  end
  g.draw_rect(80,10,100,35)
  g.set_blend_mode("alpha")
  if n >= 5 then fx.transition(({"wipe","curtain","fade"})[n-4],1,34,45,56,255) end
end
return M
""")
    run("run", "demo", "--headless", "--capture", "1,2,3,4,5,6,7", "-o", "effects")
    reference, flash, bloom, trail, wipe, curtain, fade = [
        (work / f"effects/frame-{n:04d}.png").read_bytes() for n in range(1, 8)
    ]
    assert reference == flash
    assert wipe == curtain == fade
    assert len({reference, bloom, trail, fade}) == 4
    base = """
local M = {}
function M:init()
  assert(G.test.is_active())
  assert(type(G.data.hash("check")) == "number" and type(G.data.encode) == "function")
  assert(not G.save.get("test", "persist"))
  G.save.set("test", "persist", true)
  self.n = 0
end
function M:update(t, dt) self.n = self.n + 1 end
function M:draw() G.graphics.clear(20, 40, 60, 255) end
"""
    for body, code in [
        ('G.test.wait_frames(3)', 3),
        ('G.test.assert_true(false, "test failure")', 1),
        ('G.system.quit() G.test.wait_frames(1)', 1),
        ('G.test.wait_frames(2) assert(self.n == 2)', 0),
    ]:
        source.write_text(base + "function M:test_inputs() " + body + " end\nreturn M")
        run(*test, expected=code)
        assert report()["exit_code"] == code
    assert report()["frames"] == 2
    source.write_text(base + """
function M:test_inputs() error("wrong test") end
M.scenarios = {
  measure = function(self)
    local data = { path = {1, 2}, tag = string.rep("X", 2000) }
    G.test.event("start", data)
    data.path[1] = 10
    G.test.metric("score", -1)
    G.test.wait_frames(2)
    G.test.metric("score", self.n + 0.5)
    G.test.event("done")
  end,
  invalid = function(self)
    G.test.metric("retained", 7)
    G.test.metric("bad", 0/0)
  end,
  cycle = function(self)
    local t = {}
    t.self = t
    G.test.event("cycle", t)
  end,
}
return M
""")
    run(*test, "--scenario", "absent", expected=2)
    assert report()["status"] == "missing_test" and report()["scenario"] == "absent"
    run(*test, "--scenario", "measure")
    assert report()["metrics"] == {"score": 2.5}
    assert report()["events"] == [
        dict(frame=0, name="start", data=dict(path=[1, 2], tag="X" * 2000)),
        dict(frame=2, name="done"),
    ]
    run("run", "demo", "--headless", "--scenario", "measure", "--frames=1", expected=3)
    assert report()["metrics"] == {"score": -1} and len(report()["events"]) == 1
    run(*test, "--scenario", "invalid", expected=1)
    assert report()["metrics"] == {"retained": 7} and report()["status"] == "failed"
    assert "cyclic" in run(*test, "--scenario", "cycle", expected=1)
    assert "events" not in report()
    source.write_text(base + "function M:test_inputs() G.test.wait_frames(2) end\nreturn M")
    run(*test, "--capture", "1,2")
    assert report()["captures"] == 2
    source.write_text(base + "function M:test_inputs() end\nreturn M")
    run(*test, "--capture", "2", expected=1)
    assert report()["captures"] == 0
    source.write_text(base + "function M:init() error('broken init') end\nreturn M")
    assert "broken init" in run(*test, expected=1)
    source.write_text(base + """
function M:test_inputs()
  assert(G.system.cli_arguments()[1] == "--literal")
  print("samples=" .. math.random() .. "," .. G.random.sample(G.random.non_deterministic()))
  G.test.wait_frames(2)
end
return M
""")

    def sample(seed):
        out = run(*test, "--seed", str(seed), "--", "--literal")
        return next(line.split("samples=")[1] for line in out.splitlines() if "samples=" in line)

    samples = sample(0), sample(0), sample(42)
    assert samples[0] == samples[1], samples
    for first, second in zip(samples[0].split(","), samples[2].split(",")):
        assert first != second, samples

    # Run each seed in its own process and compare only matching successful runs.
    source.write_text(base + """
M.scenarios = {
  balance = function(self)
    local args = G.system.cli_arguments()
    assert(args[1] == "--literal argument")
    assert(args[2] == "--set" and args[3] == "debug=true")
    assert(G.system.param("debug", true) == false)
    assert(G.system.param("label", "") == "a b=c")
    assert(G.system.param("default", -1) == -1)
    local roll = math.random(1, 1000000)
    G.test.metric("roll", roll)
    G.test.metric("health", G.system.param("health", 1))
    G.test.event("rolled", {value = roll})
    assert(roll ~= tonumber(args[4]), "selected failure")
    G.test.wait_frames(1)
  end,
  stuck = function(self) while true do end end,
  tune = function(self)
    local x = G.system.param("x", 0)
    local boost = G.system.param("boost", false)
    assert(G.system.param("label", "") == "a b=c")
    assert(x ~= -2, "failed trial")
    if x ~= -1 then G.test.metric("points", x + (boost and 1 or 0)) end
    G.test.wait_frames(1)
  end,
}
function M:test_inputs() G.test.wait_frames(2) end
return M
""")
    simulate = ("simulate", "demo", "--scenario", "balance", "--frames=1", "--json",
                "--set=debug=false", "--set", 'label="a b=c"')
    forwarded = ("--", "--literal argument", "--set", "debug=true")
    seeds = ("--seeds", "4294967295,0-1")
    before = json.loads(run(*simulate, *seeds, "-o", "initial batch",
                            "--set", "health=5", *forwarded))
    assert before["overrides"] == {"debug": False, "label": "a b=c", "health": 5}
    previous = work / "initial batch/summary.json"
    assert before == json.loads(previous.read_text())
    assert before["pass_rate"] == 1 and before["total"] == 3
    assert [r["seed"] for r in before["runs"]] == [0, 1, 4294967295]
    rolls = [r["metrics"]["roll"] for r in before["runs"]]
    assert len(set(rolls)) > 1
    assert before["metrics"]["roll"]["min"] == min(rolls)
    assert before["metrics"]["roll"]["max"] == max(rolls)
    assert abs(before["metrics"]["roll"]["mean"] - sum(rolls) / 3) < 1e-8
    for row in before["runs"]:
        folder = previous.parent / row["directory"]
        assert (folder / "run.log").stat().st_size
        child = json.loads((folder / "results.json").read_text())
        assert child["events"][0]["frame"] == 0
        assert child["overrides"] == before["overrides"]
    run(*simulate, "--seeds=0", "--baseline", previous, "-o", "mismatch", expected=1)
    assert not (work / "mismatch").exists()
    run(*simulate, *seeds, "--baseline", previous, "-o", previous.parent, expected=1)
    after = json.loads(run(*simulate, "--seeds=1,0,4294967295", "--baseline", previous,
                           "-o", "changed", "--set=health=3", *forwarded, str(rolls[0]),
                           expected=1))
    failed = rolls.count(rolls[0])
    assert after["failed"] == failed and after["runs"][0]["status"] == "failed"
    assert after["metrics"]["roll"]["count"] == 3 - failed
    change = after["comparison"]
    assert after["overrides"]["health"] == 3 and change["baseline_overrides"] == before["overrides"]
    assert change["paired"] == 3 - failed and change["pass_rate_delta"] == -failed / 3
    assert change["metrics"]["health"]["mean"] == -2
    assert change["metrics"]["roll"]["mean"] == 0
    batch = ("simulate", "demo", "--frames", "1", "--seeds", "0", "--json")
    expired = json.loads(run(*batch, expected=1))
    assert expired["runs"][0]["status"] == "timeout" and expired["metrics"] == {}
    stuck = json.loads(run(*batch, "--scenario", "stuck", "--timeout", "1", expected=1))
    assert stuck["runs"][0]["status"] == "wall_timeout"
    assert stuck["runs"][0]["directory"] != expired["runs"][0]["directory"]

    sweep = ("simulate", "demo", "--frames", "1", "--scenario", "tune", "--json",
             "--set", 'label="a b=c"', "-o", "sweep")
    for bad in (
        "--target points=1", "--sweep x=[1]", "--sweep x=[] --target points=1",
        "--sweep x=[1,1.0] --target points=1", "--sweep x=[1,true] --target points=1",
        "--sweep x=[null] --target points=1", "--sweep x=[1] --target points=nan",
        "--sweep x=[1] --target points=2x", "--sweep x=[1] --target =1",
        "--sweep x=[1] --sweep x=[2] --target points=1",
        "--set x=1 --sweep x=[2] --target points=1",
    ):
        run(*sweep, "--seeds=1", *bad.split(), expected=1)
    run(*sweep, "--seeds=1-5001", "--sweep=x=[1,2]", "--target=points=1", expected=1)
    assert not (work / "sweep").exists()
    ranked = json.loads(run(*sweep, "--seeds=2,1", "--sweep", "x=[2,1]",
                            "--sweep=boost=[false,true]", "--target", "points=1.25"))
    assert ranked == json.loads((work / "sweep/sweep.json").read_text())
    assert ranked["combinations"] == 4 and ranked["seeds"] == [1, 2]
    assert ranked["excluded"] == [] and ranked["target"] == 1.25
    assert [row["mean"] for row in ranked["ranking"]] == [1, 2, 2, 3]
    assert [row["overrides"]["x"] for row in ranked["ranking"]] == [1, 2, 1, 2]
    for row in ranked["ranking"]:
        path = work / "sweep" / row["directory"] / "summary.json"
        trial = json.loads(path.read_text())
        assert row["overrides"] == trial["overrides"] and row["samples"] == 2
        assert row["error"] == abs(row["mean"] - 1.25)
    partial = json.loads(run(*sweep, "--seeds=1", "--sweep=x=[-1,-2,0]",
                             "--target=points=0", expected=1))
    assert [r["reason"] for r in partial["excluded"]] == ["missing_metric", "failed_run"]
    assert len(partial["ranking"]) == 1 and partial["ranking"][0]["error"] == 0
    assert (work / "sweep/trial-1/summary.json").exists()
    run("run", ROOT / "games/platformer", "--headless", "--test", "--seed", "42",
        "--frames", "120", "--capture", "1,45,60,120")
    assert report() == dict(status="passed", exit_code=0, frames=120, captures=4, seed=42)
    images = [(work / f"artifacts/frame-{i:04d}.png").read_bytes() for i in (1, 45, 60, 120)]
    assert all(data.startswith(b"\x89PNG\r\n\x1a\n") for data in images)
    assert len(set(images)) == 4
    run("run", ROOT / "games/platformer", "--headless", "--capture=1", "-o", "other")
    assert (work / "other/frame-0001.png").read_bytes() == images[0]
    run("run", ROOT / "games/aetherwatch", "--headless", "--scenario", "resize",
        "--frames", "90", "--capture", "14,18,24", "--seed", "42")
    assert report()["status"] == "passed"
    for frame, size in [(14, (640, 800)), (18, (1280, 720)), (24, (946, 1160))]:
        png = (work / f"artifacts/frame-{frame:04d}.png").read_bytes()
        assert (int.from_bytes(png[16:20], "big"), int.from_bytes(png[20:24], "big")) == size
    print("CLI, static checks, templates, stubs, scenarios, playback and simulation passed.")
