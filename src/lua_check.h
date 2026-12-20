#pragma once
#ifndef GAME_LUA_CHECK_H
#define GAME_LUA_CHECK_H

#include <string_view>

#include "array.h"

namespace G {

// Callback fields on a statically constructed module table.
inline constexpr std::string_view kGameCallbacks[] = {"init", "update", "draw"};

// Receives references discovered in one compiled script. Strings are borrowed
// from the compiler and must be copied if retained beyond the callback.
struct LuaInspection {
  virtual ~LuaInspection() = default;
  // Report a compilation error without executing the chunk.
  virtual void Syntax(int line, std::string_view message) = 0;
  // A known table returned by the outer chunk or a forwarded require.
  virtual void Export(int line, std::string_view module, unsigned fields) = 0;
  virtual void NoReturn(int line) = 0;
  // A literal binding list supplied to G.input.bind.
  virtual void Bind(int line, Slice<const std::string_view> bindings) = 0;
  // Empty library denotes a direct G function or require. A negative count
  // means that the final argument expands to an unknown number of values.
  virtual void Call(int line, std::string_view library, std::string_view name,
                    int count, std::string_view literal) = 0;
};

// Compile Lua 5.1 source and inspect statically resolvable calls.
void InspectLua(std::string_view source, LuaInspection* sink);

}  // namespace G
#endif
