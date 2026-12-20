#include "lua_system.h"

#include <SDL3/SDL.h>

#include "game_parameters.h"
#include "lua_json.h"
#include "thread.h"
#include "zone_stats.h"

namespace G {
namespace {

const struct LuaApiFunction kSystemLib[] = {
    {"quit",
     "Quits the game",
     {},
     {},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua->HandleQuit();
       lua->Stop();
       return 0;
     }},
    {"operating_system",
     "Returns the name of the operating system",
     {},
     {{"os", "the operating system name", "string"}},
     [](lua_State* state) {
       lua_pushstring(state, SDL_GetPlatform());
       return 1;
     }},
    {"cpu_count",
     "Returns the number of logical CPU cores",
     {},
     {{"count", "the number of CPUs", "integer"}},
     [](lua_State* state) {
       lua_pushinteger(state, SDL_GetNumLogicalCPUCores());
       return 1;
     }},
    {"set_clipboard",
     "Sets the system clipboard text",
     {{"text", "the text to copy to the clipboard", "string"}},
     {},
     [](lua_State* state) {
       const char* str = luaL_checkstring(state, 1);
       SDL_SetClipboardText(str);
       return 0;
     }},
    {"open_url",
     "Opens a URL in the default browser",
     {{"url", "the URL to open", "string"}},
     {{"error", "nil on success, error message on failure", "string"}},
     [](lua_State* state) {
       const char* url = luaL_checkstring(state, 1);
       const bool result = SDL_OpenURL(url);
       if (result) {
         lua_pushnil(state);
       } else {
         FixedStringBuffer<kMaxLogLineLength> buf(kTruncating);
         buf.Append("Could not open ", url, ": ", SDL_GetError());
         lua_pushstring(state, SDL_GetError());
       }
       return 1;
     }},
    {"param",
     "Read a --set override or return the default. Types must match.",
     {{"name", "parameter identifier", "string"},
      {"fallback", "default value", "number|boolean|string"}},
     {{"value", "effective value", "number|boolean|string"}},
     [](lua_State* state) {
       luaL_checktype(state, 1, LUA_TSTRING);
       const auto name = GetLuaString(state, 1);
       const int type = lua_type(state, 2);
       if (type != LUA_TNUMBER && type != LUA_TBOOLEAN && type != LUA_TSTRING)
         return luaL_argerror(state, 2, "expected a number, boolean or string");
       auto* params = Registry<Lua>::Retrieve(state)->Parameters();
       auto* entry = params ? params->Find(name) : nullptr;
       if (!entry) {
         lua_pushvalue(state, 2);
         return 1;
       }
       entry->used = true;
       LuaPushJsonValue(state, yyjson_doc_get_root(entry->value));
       if (lua_type(state, -1) != type)
         return luaL_error(state, "--set %s expects a %s", name.data(),
                           lua_typename(state, type));
       return 1;
     }},
    {"cli_arguments",
     "Returns the command-line arguments as a table",
     {},
     {{"args", "table of argument strings", "table"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_createtable(state, lua->argc(), 0);
       for (size_t i = 0; i < lua->argc(); ++i) {
         std::string_view arg = lua->argv(i);
         lua_pushlstring(state, arg.data(), arg.size());
         lua_rawseti(state, -2, i + 1);
       }
       return 1;
     }},
    {"get_clipboard",
     "Returns the current system clipboard text",
     {},
     {{"text", "the clipboard contents", "string"}},
     [](lua_State* state) {
       const char* result = SDL_GetClipboardText();
       const size_t length = strlen(result);
       if (length == 0) {
         LUA_ERROR(state, "Failed to get the clipboard: ", SDL_GetError());
         return 0;
       }
       lua_pushlstring(state, result, length);
       return 1;
     }},
    {"set_time_scale",
     "Sets the time scale multiplier (0 = paused, 0.5 = half, 1 = normal, 2 = "
     "double)",
     {{"scale", "the time scale multiplier", "number"}},
     {},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       float scale = static_cast<float>(luaL_checknumber(state, 1));
       lua->SetTimeScale(scale);
       return 0;
     }},
    {"get_time_scale",
     "Returns the current time scale multiplier",
     {},
     {{"scale", "the time scale multiplier", "number"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_pushnumber(state, lua->TimeScale());
       return 1;
     }},
    {"get_real_dt",
     "Returns the unscaled delta time (useful for UI unaffected by time scale)",
     {},
     {{"dt", "unscaled delta time in seconds", "number"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_pushnumber(state, lua->RealDt());
       return 1;
     }},
    {"get_real_time",
     "Returns the unscaled elapsed time in seconds",
     {},
     {{"time", "unscaled elapsed time in seconds", "number"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_pushnumber(state, lua->RealTime());
       return 1;
     }}};

const struct LuaApiFunction kClockLib[] = {
    {"walltime",
     "Returns the wall clock time in seconds",
     {},
     {{"time", "time in seconds", "number"}},
     [](lua_State* state) {
       lua_pushnumber(state, NowInSeconds());
       return 1;
     }},
    {"gametime",
     "Returns the elapsed game time in seconds",
     {},
     {{"time", "game time in seconds", "number"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_pushnumber(state, lua->time());
       return 1;
     }},
    {"sleep_ms",
     "Sleeps for the given number of milliseconds",
     {{"ms", "the number of milliseconds to sleep", "number"}},
     {},
     [](lua_State* state) {
#ifdef GAME_WEB
       // Blocking the browser main thread would freeze the page.
       WLOG("G.system.sleep_ms is a no-op on web");
       luaL_checknumber(state, 1);
#else
       SleepMs(luaL_checknumber(state, 1));
#endif
       return 0;
     }},
    {"gamedelta",
     "Returns the time elapsed since the last frame in seconds",
     {},
     {{"dt", "delta time in seconds", "number"}},
     [](lua_State* state) {
       auto* lua = Registry<Lua>::Retrieve(state);
       lua_pushnumber(state, lua->dt());
       return 1;
     }},
    {"zone",
     "Calls a function and records its execution time under a named zone",
     {{"name", "zone name for profiling", "string"},
      {"fn", "function to execute", "function"}},
     {},
     [](lua_State* state) {
       const char* name = luaL_checkstring(state, 1);
       luaL_checktype(state, 2, LUA_TFUNCTION);
       Time start = Now();
       lua_pushvalue(state, 2);
       if (lua_pcall(state, 0, 0, 0) != 0) {
         lua_error(state);
         return 0;
       }
       GetZoneStats()->Record(name, ElapsedMs(start));
       return 0;
     }}};

}  // namespace

void AddSystemLibrary(Lua* lua) {
  lua->AddLibrary("system", kSystemLib);
  lua->AddLibrary("clock", kClockLib);
}

LuaLibraryDef GetSystemLibraryDef() {
  static const LuaLibraryDef::Library kLibs[] = {
      {"system", kSystemLib, std::size(kSystemLib)},
      {"clock", kClockLib, std::size(kClockLib)},
  };
  return {kLibs, std::size(kLibs), nullptr, 0};
}

}  // namespace G
