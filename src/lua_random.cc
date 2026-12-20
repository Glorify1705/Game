#include "lua_random.h"

#include <random>

#include "libraries/pcg_random.h"

namespace G {
namespace {

constexpr double kRandomRange = 1LL << 32;

const struct LuaApiFunction kRandomLib[] = {
    {"from_seed",
     "Deterministically creates a random number generator from a seed",
     {{"seed", "integer with seed number for the rng", "integer"}},
     {{"rng", "random number generator", "rng"}},
     [](lua_State* state) {
       auto* handle =
           static_cast<pcg32*>(lua_newuserdata(state, sizeof(pcg64)));
       handle->seed(luaL_checkinteger(state, 1));
       luaL_getmetatable(state, "random_number_generator");
       lua_setmetatable(state, -2);
       return 1;
     }},
    {"non_deterministic",
     "Creates a fresh random stream, reproducible with --seed",
     {},
     {{"rng", "random number generator", "rng"}},
     [](lua_State* state) {
       auto* handle =
           static_cast<pcg32*>(lua_newuserdata(state, sizeof(pcg64)));
       auto* lua = Registry<Lua>::Retrieve(state);
       if (lua->HasRandomSeed()) {
         handle->seed(lua->NextRandomSeed());
       } else {
         pcg_extras::seed_seq_from<std::random_device> seed_source;
         handle->seed(seed_source);
       }
       luaL_getmetatable(state, "random_number_generator");
       lua_setmetatable(state, -2);
       return 1;
     }},
    {"sample",
     "Samples a random number generator in a range. "
     "Without bounds, returns a fraction in [0, 1).",
     {{"rng", "rng from `from_seed` or `non_deterministic`", "rng"},
      {"start?", "start of the range to sample.", "number"},
      {"upper?",
       "end of the range to sample. Must be provided if start is provided.",
       "number"}},
     {{"result", "a number in the given range", "number"}},
     [](lua_State* state) {
       auto* handle = static_cast<pcg32*>(
           luaL_checkudata(state, 1, "random_number_generator"));
       lua_Number randnum = (*handle)();
       switch (lua_gettop(state)) {
         case 1:
           lua_pushnumber(state, randnum / kRandomRange);
           break;
         case 3: {
           const double start = luaL_checknumber(state, 2);
           const double end = luaL_checknumber(state, 3);
           lua_pushnumber(state,
                          start + (randnum / kRandomRange) * (end - start));
           break;
         }
         default:
           break;
       }
       return 1;
     }},
    {"pick",
     "Picks an element from a list using a random number generator",
     {{"rng", "rng from `from_seed` or `non_deterministic`", "rng"},
      {"list", "list to pick elements from. Must be non empty.", "table"}},
     {{"result", "an element from the list"}},
     [](lua_State* state) {
       if (lua_gettop(state) != 2) {
         LUA_ERROR(state, "Insufficient arguments");
       }
       auto* handle = static_cast<pcg32*>(
           luaL_checkudata(state, 1, "random_number_generator"));
       if (!lua_istable(state, 2)) {
         LUA_ERROR(state, "Did not pass a sequential table");
       }
       if (lua_objlen(state, 2) == 0) {
         LUA_ERROR(state, "Table cannot be empty");
       }
       const double val = (*handle)();
       const double size = lua_objlen(state, 2);
       const double pos = 1 + std::floor((val / kRandomRange) * size);
       lua_rawgeti(state, 2, static_cast<int>(pos));
       return 1;
     }}};

}  // namespace

void AddRandomLibrary(Lua* lua) {
  lua->LoadMetatable("random_number_generator", /*registers=*/nullptr,
                     /*register_count=*/0);
  lua->AddLibrary("random", kRandomLib);
}

LuaLibraryDef GetRandomLibraryDef() {
  static const LuaLibraryDef::Library kLibs[] = {
      {"random", kRandomLib, std::size(kRandomLib)},
  };
  static const LuaUserdataType kTypes[] = {
      {"random_number_generator", "rng", "A random number generator"},
  };
  return {kLibs, std::size(kLibs), kTypes, std::size(kTypes)};
}

}  // namespace G
