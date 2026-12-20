#pragma once
#ifndef _GAME_CLI_H
#define _GAME_CLI_H

#include "allocators.h"
#include "array.h"

namespace G {

// Check a project without executing its scripts or initializing SDL.
int CmdCheck(Slice<const char*> args, Allocator* allocator);

// Browse and search Lua bindings without initializing SDL or Lua.
int CmdApi(Slice<const char*> args, Allocator* allocator);

// Scaffold a new game project: game init [dir]
int CmdInit(Slice<const char*> args, Allocator* allocator);

// Run a game interactively or with automated playback and frame capture.
int CmdRun(Slice<const char*> args, Allocator* allocator);

// Run isolated, seeded playtests and aggregate their reports.
int CmdSimulate(Slice<const char*> args, Allocator* allocator);

// Run a packaged game from assets.sqlite3 adjacent to the binary.
int CmdRunPackaged(Slice<const char*> args, Allocator* allocator);

// Bundle binary + assets for distribution: game package [dir] [-o dir]
// [--strip]
int CmdPackage(Slice<const char*> args, Allocator* allocator);

// Delete the cached asset database for a project: game clean [dir]
int CmdClean(Slice<const char*> args, Allocator* allocator);

// Generate LuaLS type stubs without starting the engine: game stubs [--output
// path]
int CmdStubs(Slice<const char*> args, Allocator* allocator);

// Convert assets between formats: game convert <input> [-o output] [-f format]
int CmdConvert(Slice<const char*> args, Allocator* allocator);

// Pack images into a texture atlas: game atlas <dir> [options]
int CmdAtlas(Slice<const char*> args, Allocator* allocator);

// Print engine version.
int CmdVersion(const char* argv0);

// Generate shell completions or a man page: game completions {bash|zsh|man}
int CmdCompletions(Slice<const char*> args, Allocator* allocator);

// Print usage information, optionally for a specific subcommand.
int CmdHelp(const char* argv0, const char* subcommand);

// Check if assets.sqlite3 exists adjacent to the running binary.
bool PackagedGameExists(const char* argv0);

}  // namespace G

#endif  // _GAME_CLI_H
