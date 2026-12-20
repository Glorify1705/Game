#pragma once
#ifndef _GAME_LUA_STUBS_H
#define _GAME_LUA_STUBS_H

#include "lua.h"

namespace G {

// Shared by editor completion and offline CLI discovery.
Slice<const LuaLibraryDef> LuaLibraries();

// Numbered parameter prefixes group alternative signatures, e.g. set_color.
size_t SignatureEnd(const LuaApiFunctionArgList& args, size_t first);

// Screen-space directions registered by AddMathLibrary.
inline constexpr LuaUserdataField kDirections[] = {
    {"UP", "vec2", "Screen up (0, -1)"},
    {"DOWN", "vec2", "Screen down (0, 1)"},
    {"LEFT", "vec2", "Screen left (-1, 0)"},
    {"RIGHT", "vec2", "Screen right (1, 0)"},
};

// Writes LuaLS stub definitions to |output_path| from the given library defs.
bool WriteLuaLSStubs(const char* output_path, const LuaLibraryDef* defs,
                     size_t def_count);

}  // namespace G

#endif  // _GAME_LUA_STUBS_H
