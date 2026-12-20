#pragma once
#ifndef _GAME_GAME_H
#define _GAME_GAME_H

#include <cstdint>

#include "array.h"
#include "libraries/sqlite3.h"

namespace G {

struct GameParameters;

struct GameOptions {
  GameParameters* parameters = nullptr;
  // Path to the game project directory, or nullptr for packaged mode.
  const char* source_directory = nullptr;
  // Native path of the blob source mounted read-only for asset loading: the
  // loose blob directory in dev mode, assets.zip in packaged mode.
  const char* blob_source = nullptr;
  // Whether to watch source files and hot-reload on changes.
  bool hotreload = true;
  // Run the game's _Game:test_inputs() coroutine instead of taking real input.
  // Success requires normal coroutine completion and all requested captures.
  bool test_mode = false;
  const char* scenario = nullptr;
  // Finite runs advance one fixed tick per frame and isolate save data.
  uint32_t frames = 0;
  bool headless = false;
  bool no_vsync = false;
  bool seeded = false;
  uint32_t seed = 0;
  // Capture numbers are one-based and strictly increasing.
  Slice<uint32_t> captures;
  const char* output = nullptr;

  // Run independently of real input, focus and the file watcher.
  bool Automated() const { return test_mode || frames != 0; }
  // Arguments forwarded to the game scripts (everything after '--').
  Slice<const char*> args;
  // All command-line arguments (for logging after SDL logger is set up).
  Slice<const char*> all_args;
};

// Runs the full engine with SDL, OpenGL, audio, etc.
// Takes ownership of the db handle and closes it on exit. Returns the test
// exit code in test mode, otherwise 0.
int RunGame(const GameOptions& opts, sqlite3* db);

}  // namespace G

#endif  // _GAME_GAME_H
