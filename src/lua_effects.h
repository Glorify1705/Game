#pragma once
#ifndef _GAME_LUA_EFFECTS_H
#define _GAME_LUA_EFFECTS_H

#include "lua.h"

namespace G {

void AddEffectsLibrary(Lua* lua);
LuaLibraryDef GetEffectsLibraryDef();

}  // namespace G

#endif  // _GAME_LUA_EFFECTS_H
