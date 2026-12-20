#pragma once
#ifndef _GAME_LUA_TEST_H
#define _GAME_LUA_TEST_H

#include "libraries/yyjson.h"
#include "lua.h"

namespace G {

// One document per automated run. Frame zero covers init and the first
// coroutine resume. Updates and draws use one-based capture numbers.
struct TestReport {
  yyjson_mut_doc* doc = nullptr;
  yyjson_mut_val* metrics = nullptr;
  yyjson_mut_val* events = nullptr;
  uint32_t frame = 0;
};

// Registers the `test` library exposing input injection and coroutine
// helpers (wait_frames, wait_seconds) usable from `_Game.test_inputs`.
void AddTestLibrary(Lua* lua);
LuaLibraryDef GetTestLibraryDef();

}  // namespace G

#endif
