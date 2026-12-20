#include "game.h"

#include <SDL3/SDL.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <string_view>

#include "allocators.h"
#include "assets.h"
#include "blob_store.h"
#include "cli.h"
#include "cli_metadata.h"
#include "clock.h"
#include "config.h"
#include "debug_ui.h"
#include "engine.h"
#include "executor.h"
#include "game_parameters.h"
#include "libraries/sqlite3.h"
#include "libraries/stb_image_write.h"
#include "logging.h"
#include "lua_test.h"
#include "memory_budgets.h"
#include "packer.h"
#include "platform.h"
#include "profiler.h"
#include "sdl_init.h"
#include "sqlite_helpers.h"
#include "stats.h"
#include "stringlib.h"
#include "third_party_heap.h"
#include "thread.h"
#include "units.h"
#include "vec.h"
#include "version.h"
#include "web_platform.h"
#include "zone_stats.h"

namespace G {

constexpr size_t kEngineMemory = kEngineArenaSize;

namespace {

// Holds state needed by the SDL audio callback thread.
struct AudioCallbackContext {
  Sound* sound;
  float buf[kAudioBufFloats];
};

void SDLCALL StaticAudioCallback(void* userdata, SDL_AudioStream* stream,
                                 int additional_amount, int /*total_amount*/) {
  static bool named = false;
  if (!named) {
    SetCurrentThreadName("audio");
    named = true;
  }
  auto* ctx = static_cast<AudioCallbackContext*>(userdata);
  const int total_floats = additional_amount / (int)sizeof(float);
  const int clamped =
      total_floats < kAudioBufFloats ? total_floats : kAudioBufFloats;
  const int samples_per_channel = clamped / kAudioChannels;
  ctx->sound->SoundCallback(ctx->buf, samples_per_channel, kAudioChannels);
  SDL_PutAudioStreamData(stream, ctx->buf,
                         static_cast<size_t>(samples_per_channel) *
                             kAudioChannels * sizeof(float));
}

bool WriteScreenshot(BatchRenderer* renderer, Allocator* allocator,
                     const char* path) {
  const auto size = renderer->GetViewport();
  ArenaAllocator scratch(
      allocator, static_cast<size_t>(size.x) * size.y * 4 + Megabytes(2));
  auto image = renderer->TakeScreenshot(&scratch);
  return stbi_write_png(path, image.width, image.height, 4, image.buffer,
                        image.width * 4) != 0;
}

void TakeScreenshotToClipboard(BatchRenderer* batch_renderer,
                               Allocator* allocator) {
  const char* write_dir = PHYSFS_getWriteDir();
  if (write_dir == nullptr) {
    LOG("Cannot take screenshot: no PhysFS write directory set");
    return;
  }
  CmdBuffer dir(write_dir, "screenshots");
  if (MakeDirs(dir.str()).is_error()) {
    LOG("Failed to create screenshot directory: ", dir.str());
    return;
  }
  CmdBuffer path(dir.str(), "/screenshot_",
                 static_cast<uint64_t>(SDL_GetTicks()), ".png");
  if (!WriteScreenshot(batch_renderer, allocator, path.str())) {
    LOG("Failed to write screenshot to ", path.str());
    return;
  }
  SDL_SetClipboardText(path.str());
  LOG("Screenshot saved to ", path.str());
}

// Owns the main loop state and orchestrates per-frame work.
struct Game {
  Engine* engine;
  const GameConfig* config;
  const GameOptions* opts;
  SdlContext* sdl;
  HotReloadManager* hot_reload;
  Allocator* allocator;
  DebugUI* debug_ui;

  Stats stats = {};
  double total_draw_ms = 0, total_render_ms = 0;
  double total_draw_calls = 0, total_vertices = 0, total_commands = 0;
  Time last_frame = {};
  DebugUI::FrameBreakdown last_breakdown_ = {};
  double t = 0;
  double real_t = 0;
  double accum = 0;
  bool screenshot_requested = false;
  bool first_update_done = false;
  bool running = true;
  uint32_t frames = 0;
  size_t captured = 0;
  int failure = 0;

  // Check requested work and report results before engine shutdown.
  int Finish();

  Game(Engine* engine_, const GameConfig* config_, const GameOptions* opts_,
       SdlContext* sdl_, HotReloadManager* hot_reload_, Allocator* allocator_,
       DebugUI* debug_ui_)
      : engine(engine_),
        config(config_),
        opts(opts_),
        sdl(sdl_),
        hot_reload(hot_reload_),
        allocator(allocator_),
        debug_ui(debug_ui_) {}

  // Outcome of a single RunFrame call.
  enum class FrameResult {
    kContinue,  // A frame was simulated and rendered.
    kIdle,      // Not enough time accumulated; nothing was done.
    kExit,      // The game requested shutdown.
  };

  // One-time preparation before the first RunFrame.
  void BeginRun();

  // Runs at most one frame. The caller owns pacing: on desktop Run() sleeps
  // on kIdle; on web the browser invokes this once per animation frame.
  FrameResult RunFrame();

  // Runs the game loop until quit or Lua stop.
  void Run();

  // Applies any pending hot-reload changes to the engine.
  void HandleHotReload();

  // Polls SDL events, dispatches to engine, handles debug keys.
  void PollEvents();

  // Runs one fixed-timestep tick.
  void UpdateTick(double scaled_dt);

  // Runs fixed-timestep updates, consuming the accumulated frame time.
  void RunUpdates();

  // Renders a frame, including debug overlay and screenshots.
  void Render();

  // Renders the debug UI overlay and processes its action requests.
  void RenderDebugUI();

  // Renders the error screen when Lua has a fatal error.
  void RenderCrashScreen(std::string_view error);

  // Dispatches queued network events to Lua callbacks.
  void DispatchNetworkEvents();
};

void Game::BeginRun() {
  SDL_ResumeAudioDevice(sdl->audio_device);
  last_frame = Now();
}

Game::FrameResult Game::RunFrame() {
  constexpr double kStep = TimeStepInSeconds();
  if (failure || !running || engine->lua.Stopped()) return FrameResult::kExit;
  if (opts->Automated() && engine->lua.HasError()) return FrameResult::kExit;
  if (!opts->test_mode && opts->frames && frames == opts->frames)
    return FrameResult::kExit;
  if (engine->lua.HasError() && engine->keyboard.IsDown(SDL_SCANCODE_Q)) {
    engine->lua.Stop();
    return FrameResult::kExit;
  }
  {
    HandleHotReload();
    const Time now = Now();
    const double frame_time = ToSeconds(now - last_frame);
    last_frame = now;
    if (opts->Automated() && opts->no_vsync) {
      accum = kStep;
    } else {
      accum += frame_time;
    }
    if (accum < kStep) {
      return FrameResult::kIdle;
    }
    PROFILE_FRAME;
    const Time frame_start = Now();
    {
      ZONE("StartFrame");
      engine->StartFrame();
      SDL_StartTextInput(sdl->window);
    }
    {
      ZONE("PollEvents");
      PollEvents();
      engine->RefreshWindowSize();
    }
    if (opts->test_mode) {
      engine->lua.ResumeTestCoroutine();
      if (engine->lua.Stopped()) return FrameResult::kExit;
    }
    // Allow a final test resume to assert the results of tick N, without
    // updating or drawing tick N+1.
    if (opts->frames && frames == opts->frames) {
      failure = 3;
      fprintf(stderr, "Test exceeded %u frames.\n", frames);
      return FrameResult::kExit;
    }
    // After event polling and test injection so action edges agree with
    // raw device queries made in the same frame.
    if (auto* report = engine->lua.Report()) report->frame = frames + 1;
    engine->actions.Update();
    // Pause simulation while the window lacks keyboard focus. Rendering and
    // event polling continue so the window redraws and focus events are
    // still picked up. Test mode drives its own update cadence and is
    // excluded. The first update is never paused: games may legitimately
    // start unfocused (launched from a terminal) and `draw` commonly
    // depends on state that `update` must set at least once.
    const bool paused =
        !opts->Automated() && first_update_done &&
        (SDL_GetWindowFlags(sdl->window) & SDL_WINDOW_INPUT_FOCUS) == 0;
    if (paused) accum = 0;
    // Poll network events and dispatch to Lua callbacks before game update.
    if (engine->network.IsActive()) {
      engine->network.Poll();
      DispatchNetworkEvents();
    }
    const Time update_start = Now();
    {
      ZONE("RunUpdates");
      RunUpdates();
    }
    last_breakdown_.update_ms = ElapsedMs(update_start);
    first_update_done = true;
    if (opts->Automated()) ++frames;
    engine->batch_renderer.SetFrameTime(static_cast<float>(t));
    {
      Render();
    }
    double frame_ms = ToSeconds(Now() - frame_start) * 1000.0;
    PROFILE_COUNTER("Frame Time (ms)", frame_ms);
    PROFILE_COUNTER("Lua Memory (KB)", engine->lua.MemoryUsage() / 1024.0);
    stats.AddSample(frame_ms);
    const auto& frame = engine->batch_renderer.GetFrameStats();
    total_draw_ms += last_breakdown_.draw_ms;
    total_render_ms += last_breakdown_.render_ms;
    total_draw_calls += frame.draw_calls;
    total_vertices += frame.vertices;
    total_commands += frame.commands;
    debug_ui->AddFrameTimeSample(static_cast<float>(frame_ms));
    debug_ui->AddLuaMemorySample(static_cast<float>(engine->lua.MemoryUsage()) /
                                 1024.0f);
    debug_ui->AddBreakdownSample(last_breakdown_);
  }
  // Persist dirty save data to IndexedDB (no-op off web).
  MaybeSyncIdb();
  return FrameResult::kContinue;
}

int Game::Finish() {
  const double n = stats.samples();
  if (n > 0) {
    LOG("Renderer averages per frame: draw ms = ", total_draw_ms / n,
        " render ms = ", total_render_ms / n, " draws = ", total_draw_calls / n,
        " vertices = ", total_vertices / n, " commands = ", total_commands / n);
  }
  const bool used = !opts->parameters || opts->parameters->CheckUsage();
  if (!opts->Automated()) return used ? 0 : 1;
  CmdBuffer error(kTruncating);
  if (engine->lua.Error(&error)) {
    fprintf(stderr, "%s\n", error.str());
    failure = 1;
  }
  int code =
      failure ? failure : (opts->test_mode ? engine->lua.TestExitCode() : 0);
  if (!code && (captured != opts->captures.size() ||
                (!opts->test_mode && frames < opts->frames))) {
    fprintf(stderr,
            "Game stopped before all requested frames were produced.\n");
    code = 1;
  }
  if (!used && !code) code = 1;
  if (opts->output) {
    CmdBuffer path(opts->output, "/results.json");
    auto* doc = engine->lua.Report()->doc;
    auto* root = yyjson_mut_doc_get_root(doc);
    yyjson_mut_obj_add_str(doc, root, "status",
                           code == 0   ? "passed"
                           : code == 2 ? "missing_test"
                           : code == 3 ? "timeout"
                                       : "failed");
    yyjson_mut_obj_add_int(doc, root, "exit_code", code);
    yyjson_mut_obj_add_uint(doc, root, "frames", frames);
    yyjson_mut_obj_add_uint(doc, root, "captures", captured);
    if (opts->seeded)
      yyjson_mut_obj_add_uint(doc, root, "seed", opts->seed);
    else
      yyjson_mut_obj_add_null(doc, root, "seed");
    if (opts->parameters) opts->parameters->Write(doc, root);
    if (opts->scenario)
      yyjson_mut_obj_add_str(doc, root, "scenario", opts->scenario);
    char* json =
        yyjson_mut_write(doc, YYJSON_WRITE_ALLOW_INVALID_UNICODE, nullptr);
    bool written = json && !WriteFile(path.str(), json).is_error();
    std::free(json);
    if (!written) {
      fprintf(stderr, "Could not write '%s'.\n", path.str());
      return 1;
    }
  }
  return code;
}

void Game::Run() {
  while (true) {
    switch (RunFrame()) {
      case FrameResult::kContinue:
        break;
      case FrameResult::kIdle:
        SleepMs(1);
        break;
      case FrameResult::kExit:
        return;
    }
  }
}

void Game::HandleHotReload() {
  if (hot_reload == nullptr || !hot_reload->PendingChanges()) return;
  ZONE("HotReload");
  TIMER("Hotload requested");
  auto changes = hot_reload->ConsumePendingChanges();
  engine->lua.ClearError();
  engine->Reload(changes);
  if (changes.has_script_changes) {
    engine->lua.LoadMain();
    engine->lua.Init();
  }
  LOG("Hot-reload complete: ", changes.file_count, " file(s) changed",
      changes.has_script_changes ? " (scripts)" : "",
      changes.has_audio_changes ? " (audio)" : "");
}

void Game::PollEvents() {
  for (SDL_Event event; SDL_PollEvent(&event);) {
    if (event.type == SDL_EVENT_QUIT) {
      engine->lua.HandleQuit();
      running = false;
      return;
    }
    // Keep the window responsive, but ignore live inputs during replays.
    if (opts->Automated()) continue;
    // Toggle drop-down REPL with backtick BEFORE forwarding to ImGui
    // so the ` character never appears in any input field.
    if (event.type == SDL_EVENT_KEY_DOWN &&
        event.key.scancode == SDL_SCANCODE_GRAVE) {
      if (config->enable_debug_rendering) {
        debug_ui->ToggleDropDownRepl();
      }
      continue;
    }
    if (event.type == SDL_EVENT_TEXT_INPUT && event.text.text[0] == '`' &&
        event.text.text[1] == '\0') {
      continue;
    }
    // Forward every event to ImGui before the engine processes it.
    debug_ui->ProcessEvent(&event);
    // Toggle the debug UI with Tab, mini HUD with F3 (processed before
    // capture check so they always work regardless of ImGui focus state).
    if (event.type == SDL_EVENT_KEY_DOWN &&
        event.key.scancode == SDL_SCANCODE_TAB) {
      if (config->enable_debug_rendering) {
        debug_ui->Toggle();
      }
    }
    if (event.type == SDL_EVENT_KEY_DOWN &&
        event.key.scancode == SDL_SCANCODE_F3) {
      if (config->enable_debug_rendering) {
        debug_ui->ToggleMiniHud();
      }
    }
    // Debug UI shortcuts (F5/F6/F7).
    if (event.type == SDL_EVENT_KEY_DOWN) {
      debug_ui->HandleKeyShortcut(event.key.scancode);
    }
    // Skip game input when ImGui wants to capture it.
    if (debug_ui->WantCaptureKeyboard() &&
        (event.type == SDL_EVENT_KEY_DOWN || event.type == SDL_EVENT_KEY_UP ||
         event.type == SDL_EVENT_TEXT_INPUT)) {
      continue;
    }
    if (debug_ui->WantCaptureMouse() &&
        (event.type == SDL_EVENT_MOUSE_MOTION ||
         event.type == SDL_EVENT_MOUSE_BUTTON_DOWN ||
         event.type == SDL_EVENT_MOUSE_BUTTON_UP ||
         event.type == SDL_EVENT_MOUSE_WHEEL ||
         event.type == SDL_EVENT_FINGER_DOWN ||
         event.type == SDL_EVENT_FINGER_MOTION ||
         event.type == SDL_EVENT_FINGER_UP ||
         event.type == SDL_EVENT_FINGER_CANCELED)) {
      continue;
    }
    // Skip viewport resize when the debug UI resized the window without
    // wanting to change the game viewport.
    if (event.type == SDL_EVENT_WINDOW_RESIZED &&
        debug_ui->ConsumeSuppressViewportResize()) {
      continue;
    }
    engine->HandleEvent(event);
    if (event.type == SDL_EVENT_KEY_DOWN &&
        engine->keyboard.IsDown(SDL_SCANCODE_F12)) {
      screenshot_requested = true;
    }
    if (event.type == SDL_EVENT_KEY_DOWN &&
        engine->keyboard.IsDown(SDL_SCANCODE_F11)) {
#ifdef GAME_WITH_PROFILING
      GetProfiler()->ToggleRecording();
#else
      LOG("Profiling is disabled (build with -DENABLE_PROFILING=ON)");
#endif
    }
  }
}

void Game::UpdateTick(double scaled_dt) {
  if (engine->lua.HasError()) {
    engine->sound.StopAll();
    return;
  }
  constexpr double kStep = TimeStepInSeconds();
  engine->lua.SetRealTime(real_t, kStep);
  {
    ZONE("Timers");
    engine->timers.Update(static_cast<float>(scaled_dt),
                          static_cast<float>(kStep));
  }
  {
    ZONE("Physics");
    engine->physics.Update(scaled_dt);
  }
  {
    ZONE("Lua::Update");
    engine->lua.Update(t, scaled_dt);
  }
  {
    ZONE("Camera");
    IVec2 vp = engine->batch_renderer.GetViewport();
    engine->camera.Update(scaled_dt, FVec2(vp.x, vp.y));
  }
}

void Game::RunUpdates() {
  constexpr double kStep = TimeStepInSeconds();
  if (opts->Automated()) {
    // In automated mode, run exactly one update per frame for determinism.
    const double scaled_dt = kStep * engine->lua.TimeScale();
    UpdateTick(scaled_dt);
    t += scaled_dt;
    real_t += kStep;
    accum = 0;
  } else {
    while (accum >= kStep) {
      const double scaled_dt = kStep * engine->lua.TimeScale();
      UpdateTick(scaled_dt);
      t += scaled_dt;
      real_t += kStep;
      accum -= kStep;
    }
  }
}

void Game::RenderCrashScreen(std::string_view error) {
  const IVec2 viewport = engine->batch_renderer.GetViewport();
  engine->renderer.ClearForFrame();
  engine->renderer.SetColor(Color::Black());
  engine->renderer.DrawRect(/*top_left=*/FVec(0, 0),
                            FVec(viewport.x, viewport.y), /*angle=*/0);
  engine->renderer.SetColor(Color::White());
  engine->renderer.DrawString("debug_font.ttf", 24, error, FVec(50, 50));
}

void Game::DispatchNetworkEvents() {
  const Network::Event* events = engine->network.events();
  const size_t count = engine->network.event_count();
  for (size_t i = 0; i < count; ++i) {
    const Network::Event& e = events[i];
    switch (e.type) {
      case Network::Event::kConnect:
        engine->lua.HandleNetworkConnect(e.peer_id);
        break;
      case Network::Event::kDisconnect:
        engine->lua.HandleNetworkDisconnect(e.peer_id);
        break;
      case Network::Event::kReceive:
        engine->lua.HandleNetworkReceive(e.peer_id, e.data, e.channel);
        break;
    }
  }
  engine->network.FreeReceivedPackets();
}

void Game::Render() {
  // Draw phase: Lua draw callback (or crash screen).
  engine->renderer.ClearForFrame();
  {
    const Time draw_start = Now();
    CmdBuffer buf(kTruncating);
    if (engine->lua.Error(&buf)) {
      RenderCrashScreen(buf.str());
    } else {
      ZONE("Lua::Draw");
      engine->lua.Draw();
    }
    last_breakdown_.draw_ms = ElapsedMs(draw_start);
  }
  // Physics debug drawing is handled in RenderDebugUI via ImGui draw list
  // so it renders on top of canvases and post-processing.
  if (screenshot_requested) {
    screenshot_requested = false;
    TakeScreenshotToClipboard(&engine->batch_renderer, allocator);
  }
  // Render phase: flush commands and submit to GPU.
  {
    const Time render_start = Now();
    {
      ZONE("FlushFrame");
      engine->renderer.FlushFrame();
    }
    {
      ZONE("Render");
      engine->batch_renderer.Render();
    }
    last_breakdown_.render_ms = ElapsedMs(render_start);
  }
  if (captured < opts->captures.size() && opts->captures[captured] == frames) {
    CmdBuffer path(opts->output);
    path.AppendF("/frame-%04u.png", frames);
    if (!WriteScreenshot(&engine->batch_renderer, allocator, path.str())) {
      fprintf(stderr, "Could not write '%s'.\n", path.str());
      failure = 1;
    } else {
      ++captured;
    }
  }
  if (!opts->headless) RenderDebugUI();
  {
    ZONE("SwapWindow");
    SDL_GL_SwapWindow(sdl->window);
  }
}

void Game::RenderDebugUI() {
  const Time dbgui_start = Now();
  ZONE("DebugUI");
  debug_ui->BeginFrame();
  DebugUI::FrameContext ctx;
  ctx.frame_stats = engine->batch_renderer.GetFrameStats();
  ctx.lua_memory_kb = static_cast<float>(engine->lua.MemoryUsage()) / 1024.0f;
  ctx.lua_memory_bytes = engine->lua.MemoryUsage();
  ctx.cmd_buf_used = engine->batch_renderer.GetCommandBufferUsed();
  ctx.cmd_buf_capacity = engine->batch_renderer.GetCommandBufferCapacity();
  ctx.breakdown = last_breakdown_;
  debug_ui->DrawAll(ctx);
  debug_ui->EndFrame();
  last_breakdown_.debug_ui_ms = ElapsedMs(dbgui_start);
  if (debug_ui->ConsumeScreenshotRequest()) {
    screenshot_requested = true;
  }
  if (debug_ui->ConsumeHotReloadRequest()) {
    engine->lua.RequestHotload();
  }
  if (debug_ui->ConsumeQuitRequest()) {
    engine->lua.HandleQuit();
    running = false;
  }
  if (debug_ui->ConsumeStepRequest()) {
    float saved_ts = engine->lua.TimeScale();
    engine->lua.SetTimeScale(1.0f);
    constexpr double kStepDt = TimeStepInSeconds();
    UpdateTick(kStepDt);
    engine->lua.SetTimeScale(saved_ts);
  }
}

// Deletes dev-cache blobs no longer referenced by any asset_metadata row.
// Runs once at startup, before the hot-reload watcher starts, so a sweep can
// never delete a blob out from under an in-flight assets Load().
void SweepUnreferencedBlobs(sqlite3* db, BlobStore* blobs, Allocator* scratch) {
  DynArray<uint64_t> referenced(scratch);
  SqlStmt stmt(
      db, "SELECT DISTINCT blob_hash FROM asset_metadata WHERE blob_hash != 0");
  CHECK(stmt.ok(), "Failed to prepare blob sweep query");
  while (MUST(stmt.Step())) {
    referenced.Push(static_cast<uint64_t>(stmt.ColumnInt64(0)));
  }
  // Sort in unsigned order; SQL ORDER BY would compare as signed int64.
  std::sort(referenced.begin(), referenced.end());
  const size_t removed = blobs->SweepUnreferenced(
      Slice<const uint64_t>(referenced.cdata(), referenced.size()));
  if (removed > 0) LOG("Swept ", removed, " unreferenced blob(s)");
}

// Adapters routing PhysFS allocations (file handles, mount metadata, zip
// directories) into the fixed third-party heap. PhysFS is used from both
// the main thread and the hot-reload watcher thread; the heap is
// thread-safe.
void* PhysfsMalloc(PHYSFS_uint64 size) {
  return ThirdPartyMalloc(static_cast<size_t>(size));
}

void* PhysfsRealloc(void* ptr, PHYSFS_uint64 size) {
  return ThirdPartyRealloc(ptr, static_cast<size_t>(size));
}

void InstallPhysfsAllocator() {
  static PHYSFS_Allocator physfs_allocator = {
      /*Init=*/nullptr, /*Deinit=*/nullptr, PhysfsMalloc,
      PhysfsRealloc,    ThirdPartyFree,
  };
  PHYSFS_CHECK(PHYSFS_setAllocator(&physfs_allocator),
               "Could not install PhysFS allocator");
}

}  // namespace

// Everything the running game owns. Heap-allocated from the engine arena:
// on the web the browser drives frames via emscripten_set_main_loop, which
// unwinds RunGame's stack without running destructors, so nothing the loop
// touches may live on it.
struct GameContext {
  TestReport report;
  GameOptions opts;
  // Owned copies of the path strings GameOptions points at (the caller's
  // buffers die with its stack frame).
  char blob_source[kMaxPathLength + 1] = {};
  char source_directory[kMaxPathLength + 1] = {};
  sqlite3* db = nullptr;
  DebugUI debug_ui;
  BlobStore* blob_store = nullptr;
  GameConfig config;
  AudioCallbackContext* audio_ctx = nullptr;
  SdlContext sdl;
  Engine* engine = nullptr;
  HotReloadManager* hot_reload = nullptr;
  Game* loop = nullptr;
};

// Initializes every subsystem up to (but not including) the main loop.
GameContext* SetupGame(const GameOptions& opts, sqlite3* db,
                       ArenaAllocator* allocator) {
  TIMER("Setup");
  InitializeLogging();
  if (opts.Automated()) {
    // Never wait for a modal crash dialog during automation.
    SetCrashHandler([](const char* message) {
      fprintf(stderr, "%s\n", message);
      std::_Exit(4);
    });
  }
#ifdef GAME_MESA_ICD
  if (!std::getenv("__EGL_VENDOR_LIBRARY_DIRS") &&
      !std::getenv("__EGL_VENDOR_LIBRARY_FILENAMES") &&
      FileExists(GAME_MESA_ICD)) {
    if (opts.headless) {
      setenv("__EGL_VENDOR_LIBRARY_FILENAMES", GAME_MESA_ICD, 0);
    } else if (DirectoryExists("/run/opengl-driver/share/glvnd/egl_vendor.d")) {
      // NixOS host Mesa can require a newer glibc than the dev shell.
      // Keep host vendors available and add the shell's compatible Mesa.
      setenv("__EGL_VENDOR_LIBRARY_DIRS",
             "/run/opengl-driver/share/glvnd/egl_vendor.d:" GAME_MESA_DIR, 0);
    }
  }
#endif
  if (opts.headless) {
    SDL_SetHintWithPriority(SDL_HINT_VIDEO_DRIVER, "offscreen",
                            SDL_HINT_OVERRIDE);
    SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "dummy", SDL_HINT_OVERRIDE);
  }

  auto* ctx = allocator->New<GameContext>();
  ctx->opts = opts;
  ctx->db = db;
  if (opts.blob_source != nullptr) {
    snprintf(ctx->blob_source, sizeof(ctx->blob_source), "%s",
             opts.blob_source);
    ctx->opts.blob_source = ctx->blob_source;
  }
  if (opts.source_directory != nullptr) {
    snprintf(ctx->source_directory, sizeof(ctx->source_directory), "%s",
             opts.source_directory);
    ctx->opts.source_directory = ctx->source_directory;
  }

  // Start capturing log messages into the debug UI ring buffer before any
  // LOG calls so that no startup messages are lost.
  if (!opts.headless) ctx->debug_ui.StartLogCapture(allocator);

  for (size_t i = 0; i < opts.all_args.size(); ++i) {
    LOG("args[", i, "]: ", opts.all_args[i]);
  }
  LOG("Program name = game, source = ",
      opts.source_directory ? opts.source_directory : "(packaged)");
  InstallPhysfsAllocator();
  PHYSFS_CHECK(PHYSFS_init("game"), "Could not initialize PhysFS");
  CHECK(ctx->opts.blob_source != nullptr, "No blob source configured");
  // In dev mode the blob store writes into the same directory that is
  // mounted below, so it must be created before the mount.
  if (ctx->opts.source_directory != nullptr) {
    ctx->blob_store = allocator->New<BlobStore>(
        MUST(BlobStore::Create(ctx->opts.blob_source)));
  }
  PHYSFS_CHECK(
      PHYSFS_mount(ctx->opts.blob_source, kBlobMountPoint, /*append=*/0),
      "Could not mount blob source ", ctx->opts.blob_source);
  DbAssets* db_assets;
  {
    TIMER("Getting assets");
    if (ctx->opts.source_directory != nullptr) {
      InlineExecutor inline_executor;
      MUST(WriteAssetsToDb(ctx->opts.source_directory, db, ctx->blob_store,
                           allocator, &inline_executor));
      SweepUnreferencedBlobs(db, ctx->blob_store, allocator);
    }
    db_assets = allocator->New<DbAssets>(db, allocator);
  }
  {
    TIMER("Loading config");
    LoadConfigFromDatabase(db, &ctx->config, allocator);
    if (opts.no_vsync) ctx->config.vsync_mode = 0;
    if (opts.headless) {
      ctx->config.fullscreen = false;
      ctx->config.enable_joystick = false;
    }
  }
  LOG("Using engine version ", GAME_VERSION_STR);
  LOG("Game requested engine version ", ctx->config.version.major, ".",
      ctx->config.version.minor);
  CHECK(ctx->config.version.major == GAME_VERSION_MAJOR,
        "Unsupported major version requested");
  CHECK(ctx->config.version.minor <= GAME_VERSION_MINOR,
        "Unsupported minor engine version requested");

  // Audio callback context must be allocated before SDL init (which
  // starts the audio thread) and must outlive the audio stream.
  ctx->audio_ctx = allocator->New<AudioCallbackContext>();
  {
    TIMER("SDL3 initialization");
    if (!InitializeSdl(ctx->config, StaticAudioCallback, ctx->audio_ctx,
                       &ctx->sdl)) {
      fprintf(stderr, "Could not initialize SDL: %s\n", SDL_GetError());
      if (!opts.headless) ctx->debug_ui.Shutdown();
      ShutdownSdl(&ctx->sdl);
      PHYSFS_deinit();
      sqlite3_close(db);
      return nullptr;
    }
  }
  PrintSystemInformation();

  // Engine initialization.
  {
    TIMER("Game Initialization");
    ctx->engine = allocator->New<Engine>(
        ctx->opts.args, db, db_assets, ctx->config,
        /*audio_channels=*/2,
        /*audio_buffer_samples=*/8192, ctx->sdl.window, allocator);
    ctx->audio_ctx->sound = &ctx->engine->sound;
    ctx->engine->lua.SetParameters(opts.parameters);
    if (opts.output) {
      auto* doc = yyjson_mut_doc_new(nullptr);
      CHECK(doc, "Cannot allocate run report");
      yyjson_mut_doc_set_root(doc, yyjson_mut_obj(doc));
      ctx->report.doc = doc;
      ctx->engine->lua.SetTestReport(&ctx->report);
    }
    if (opts.test_mode) ctx->engine->lua.EnableTestMode();
    if (opts.seeded) {
      std::srand(opts.seed);
      ctx->engine->lua.SetRandomSeed(opts.seed);
    }
    if (opts.Automated()) {
      ctx->engine->keyboard.SetTestMode(true);
      ctx->engine->mouse.SetTestMode(true);
      ctx->engine->controllers.SetTestMode(true);
      ctx->engine->touch.SetTestMode(true);
    }
    ctx->engine->Initialize(opts.Automated());
    ctx->engine->lua.Init();
    if (ctx->opts.test_mode) {
      ctx->engine->lua.StartTestCoroutine(opts.scenario);
    }
  }

  // Start the thread pool and, in dev mode only, the hot-reload watcher.
  // Packaged games never watch files, and the manager reserves a 128 MB
  // repacking arena that packaged builds should not pay for.
  ctx->engine->pool.Start();
  if (ctx->opts.hotreload && ctx->opts.source_directory != nullptr) {
    ctx->hot_reload = allocator->New<HotReloadManager>(
        ctx->opts.source_directory, db, ctx->blob_store, &ctx->engine->pool,
        allocator);
    ctx->hot_reload->Start();
  }

  // Main loop.
  if (!opts.headless) ctx->debug_ui.Init(ctx->sdl.window, ctx->sdl.gl_context);
  ctx->debug_ui.SetEngine(ctx->engine);
  ctx->debug_ui.SetEngineArena(allocator);
  ctx->debug_ui.SetBlobStore(ctx->blob_store);
  ctx->debug_ui.SetWindowCentered(ctx->config.centered);
  ctx->loop =
      allocator->New<Game>(ctx->engine, &ctx->config, &ctx->opts, &ctx->sdl,
                           ctx->hot_reload, allocator, &ctx->debug_ui);
  return ctx;
}

// Shuts every subsystem down and returns the process exit code. Never runs
// on web: the browser tab closing is the teardown.
int TeardownGame(GameContext* ctx, ArenaAllocator* allocator) {
  if (!ctx->opts.headless) ctx->debug_ui.Shutdown();
  // Tear down in reverse order: hot-reload watcher, thread pool, audio
  // stream (before Engine, which owns the Sound mutex), then Engine.
  int exit_code = ctx->loop->Finish();
  if (ctx->hot_reload != nullptr) ctx->hot_reload->Stop();
  ctx->engine->pool.Shutdown();
  SDL_DestroyAudioStream(ctx->sdl.audio_stream);
  ctx->sdl.audio_stream = nullptr;
  allocator->Destroy(ctx->engine);
  if (ctx->report.doc) yyjson_mut_doc_free(ctx->report.doc);
  PHYSFS_CHECK(PHYSFS_deinit(), "Could not close PhysFS");
  ShutdownSdl(&ctx->sdl);
  LOG("Statistics (in ms): ", ctx->loop->stats);
  sqlite3_close(ctx->db);
  LOG("SQLite heap high-water: ",
      sqlite3_memory_highwater(/*resetFlag=*/0) / 1024, " KB");
  return exit_code;
}

#ifdef GAME_WEB
// Per-animation-frame callback driven by the browser.
void WebFrame(void* arg) {
  auto* ctx = static_cast<GameContext*>(arg);
  if (ctx->loop->RunFrame() == Game::FrameResult::kExit) {
    SyncIdbNow();
    CancelBrowserMainLoop();
  }
}
#endif

int RunGame(const GameOptions& opts, sqlite3* db) {
  // Heap-allocated and never freed: the MimallocAllocator inside Engine
  // registers an arena via mi_manage_os_memory_ex with no unregister API,
  // so the backing memory must outlive mimalloc's mi_process_done arena
  // purge at process exit. Freeing it causes use-after-free; this is a
  // one-shot allocation reclaimed by the OS on exit.
  static ArenaAllocator* allocator = [] {
    auto* buf = static_cast<uint8_t*>(malloc(kEngineMemory));
    return new ArenaAllocator(buf, kEngineMemory);
  }();

  GameContext* ctx = SetupGame(opts, db, allocator);
  if (!ctx) return opts.Automated() ? 4 : 1;
  ctx->loop->BeginRun();
#ifdef GAME_WEB
  // Never returns: the browser paces frames via requestAnimationFrame and
  // this call unwinds the current stack (skipping destructors, which is why
  // everything lives in the heap-allocated GameContext).
  RunBrowserMainLoop(WebFrame, ctx);
#else
  ctx->loop->Run();
  return TeardownGame(ctx, allocator);
#endif
}

int Main(int argc, const char* argv[]) {
  InstallSignalHandlers();
  // Route all SDL allocations into a fixed heap before any SDL call so the
  // process never grows the system heap through SDL at runtime.
  InitThirdPartyHeap(kThirdPartyHeapSize);
  CHECK(SDL_SetMemoryFunctions(ThirdPartyMalloc, ThirdPartyCalloc,
                               ThirdPartyRealloc, ThirdPartyFree),
        "Failed to install SDL memory functions: ", SDL_GetError());
  // Top-level arena for CLI subcommand memory.
  // Sized to comfortably hold the packer's 512MB sub-arena plus the
  // config arena and other CLI scratch state.
  auto* cli_buf = static_cast<uint8_t*>(malloc(kCliArenaSize));
  ArenaAllocator cli_arena(cli_buf, kCliArenaSize);
  DEFER([cli_buf] { free(cli_buf); });

#ifdef GAME_WEB
  // The web binary IS the packaged game; there is no CLI. Note the DEFER
  // above never runs: emscripten_set_main_loop unwinds without destructors,
  // which is required anyway since the SQLite heap lives in the CLI arena.
  return CmdRunPackaged({argv, (size_t)argc}, &cli_arena);
#else
  if (argc >= 2) {
    std::string_view cmd = argv[1];
    if (cmd == "--help" || cmd == "-h") cmd = "help";
    if (cmd == "--version") cmd = "version";
    if (!FindCommand(cmd)) return CmdHelp(argv[0], argv[1]);
    if ((cmd == "version" || cmd == "completions" || cmd == "help") &&
        argc == 3 &&
        (std::string_view(argv[2]) == "--help" ||
         std::string_view(argv[2]) == "-h"))
      return CmdHelp(argv[0], cmd.data());
    if ((cmd == "version" && argc > 2) ||
        ((cmd == "help" || cmd == "completions") && argc > 3)) {
      fprintf(stderr, "Error: too many arguments.\n");
      return 1;
    }
    Slice<const char*> sub(argv + 1, (size_t)(argc - 1));
    if (cmd == "check") return CmdCheck(sub, &cli_arena);
    if (cmd == "api") return CmdApi(sub, &cli_arena);
    if (cmd == "init") return CmdInit(sub, &cli_arena);
    if (cmd == "simulate") return CmdSimulate(sub, &cli_arena);
    if (cmd == "run") return CmdRun(sub, &cli_arena);
    if (cmd == "clean") return CmdClean(sub, &cli_arena);
    if (cmd == "package") return CmdPackage(sub, &cli_arena);
    if (cmd == "stubs") return CmdStubs(sub, &cli_arena);
    if (cmd == "convert") return CmdConvert(sub, &cli_arena);
    if (cmd == "atlas") return CmdAtlas(sub, &cli_arena);
    if (cmd == "completions") return CmdCompletions(sub, &cli_arena);
    if (cmd == "version") return CmdVersion(argv[0]);
    if (cmd == "help") return CmdHelp(argv[0], argc > 2 ? argv[2] : nullptr);
  }
  // No subcommand: packaged game mode or help.
  if (PackagedGameExists(argv[0])) {
    return CmdRunPackaged({argv, (size_t)argc}, &cli_arena);
  }
  return CmdHelp(argv[0], /*subcommand=*/nullptr);
#endif  // GAME_WEB
}

}  // namespace G

int main(int argc, const char* argv[]) { return G::Main(argc, argv); }
