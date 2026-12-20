#include "lua_test.h"

#include <cmath>

#include "clock.h"
#include "input.h"
#include "lua.h"
#include "lua_json.h"

namespace G {
namespace {

std::string_view ObservationName(lua_State* state) {
  luaL_checktype(state, 1, LUA_TSTRING);
  auto name = GetLuaString(state, 1);
  if (name.empty()) luaL_argerror(state, 1, "expected a nonempty name");
  return name;
}

int Metric(lua_State* state) {
  auto* report = Registry<Lua>::Retrieve(state)->Report();
  if (!report) return 0;
  auto name = ObservationName(state);
  luaL_checktype(state, 2, LUA_TNUMBER);
  double value = lua_tonumber(state, 2);
  if (!std::isfinite(value))
    return luaL_argerror(state, 2, "expected a finite number");
  auto* doc = report->doc;
  if (!report->metrics)
    report->metrics =
        yyjson_mut_obj_add_obj(doc, yyjson_mut_doc_get_root(doc), "metrics");
  auto* existing =
      yyjson_mut_obj_getn(report->metrics, name.data(), name.size());
  if (existing) {
    yyjson_mut_set_real(existing, value);
  } else {
    auto* key = yyjson_mut_strncpy(doc, name.data(), name.size());
    yyjson_mut_obj_add(report->metrics, key, yyjson_mut_real(doc, value));
  }
  return 0;
}

int Event(lua_State* state) {
  auto* report = Registry<Lua>::Retrieve(state)->Report();
  if (!report) return 0;
  auto name = ObservationName(state);
  auto* doc = report->doc;
  yyjson_mut_val* data = nullptr;
  if (!lua_isnoneornil(state, 2)) {
    luaL_checktype(state, 2, LUA_TTABLE);
    size_t remaining = 4096;
    {
      auto result = LuaToJsonValue(state, 2, doc, 0, &remaining);
      if (result.is_error()) {
        auto message = result.error().message();
        lua_pushlstring(state, message.data(), message.size());
      } else {
        data = result.release_value();
      }
    }
    if (!data) return lua_error(state);
  }
  if (!report->events)
    report->events =
        yyjson_mut_obj_add_arr(doc, yyjson_mut_doc_get_root(doc), "events");
  auto* event = yyjson_mut_arr_add_obj(doc, report->events);
  yyjson_mut_obj_add_uint(doc, event, "frame", report->frame);
  yyjson_mut_obj_add_strncpy(doc, event, "name", name.data(), name.size());
  if (data) yyjson_mut_obj_add_val(doc, event, "data", data);
  return 0;
}

const struct LuaApiFunction kTestLib[] = {
    {"metric",
     "Store the latest finite number for this name in results.json.",
     {{"name", "metric name", "string"}, {"value", "latest value", "number"}},
     {},
     Metric},
    {"event",
     "Record a frame-stamped event and snapshot optional JSON data in "
     "results.json.",
     {{"name", "event name", "string"}, {"data?", "event payload", "table"}},
     {},
     Event},
    {"key_down",
     "Injects a key-down event for the named key.",
     {{"key", "the key name", "string"}},
     {},
     [](lua_State* state) {
       std::string_view name = GetLuaString(state, 1);
       auto* keyboard = Registry<Keyboard>::Retrieve(state);
       Keyboard::PressConditions pc = keyboard->MapKey(name);
       keyboard->InjectKeyDown(pc.code);
       return 0;
     }},
    {"key_up",
     "Injects a key-up event for the named key.",
     {{"key", "the key name", "string"}},
     {},
     [](lua_State* state) {
       std::string_view name = GetLuaString(state, 1);
       auto* keyboard = Registry<Keyboard>::Retrieve(state);
       Keyboard::PressConditions pc = keyboard->MapKey(name);
       keyboard->InjectKeyUp(pc.code);
       return 0;
     }},
    {"mouse_down",
     "Injects a mouse-button-down event. Buttons: 0=left, 1=middle, 2=right.",
     {{"button", "mouse button index", "number"}},
     {},
     [](lua_State* state) {
       int button = luaL_checknumber(state, 1);
       auto* mouse = Registry<Mouse>::Retrieve(state);
       mouse->InjectButtonDown(button);
       return 0;
     }},
    {"mouse_up",
     "Injects a mouse-button-up event.",
     {{"button", "mouse button index", "number"}},
     {},
     [](lua_State* state) {
       int button = luaL_checknumber(state, 1);
       auto* mouse = Registry<Mouse>::Retrieve(state);
       mouse->InjectButtonUp(button);
       return 0;
     }},
    {"mouse_move",
     "Sets the synthetic mouse position.",
     {{"x", "x coordinate", "number"}, {"y", "y coordinate", "number"}},
     {},
     [](lua_State* state) {
       float x = luaL_checknumber(state, 1);
       float y = luaL_checknumber(state, 2);
       auto* mouse = Registry<Mouse>::Retrieve(state);
       mouse->SetTestPosition(x, y);
       return 0;
     }},
    {"mouse_wheel",
     "Adds to the synthetic mouse wheel delta for this frame.",
     {{"dx", "horizontal scroll", "number"},
      {"dy", "vertical scroll", "number"}},
     {},
     [](lua_State* state) {
       float dx = luaL_checknumber(state, 1);
       float dy = luaL_checknumber(state, 2);
       auto* mouse = Registry<Mouse>::Retrieve(state);
       mouse->InjectWheel(dx, dy);
       return 0;
     }},
    {"touch_down",
     "Synthetically starts a finger contact at viewport coordinates.",
     {{"id", "finger identifier", "number"},
      {"x", "x position in viewport coordinates", "number"},
      {"y", "y position in viewport coordinates", "number"},
      {"pressure", "normalized pressure (default 1)", "number?"}},
     {},
     [](lua_State* state) {
       const int64_t id = static_cast<int64_t>(luaL_checknumber(state, 1));
       const float x = luaL_checknumber(state, 2);
       const float y = luaL_checknumber(state, 3);
       const float pressure = luaL_optnumber(state, 4, 1.0);
       Registry<Touch>::Retrieve(state)->InjectFingerDown(id, x, y, pressure);
       return 0;
     }},
    {"touch_move",
     "Moves a synthetic finger contact to viewport coordinates.",
     {{"id", "finger identifier", "number"},
      {"x", "x position in viewport coordinates", "number"},
      {"y", "y position in viewport coordinates", "number"}},
     {},
     [](lua_State* state) {
       const int64_t id = static_cast<int64_t>(luaL_checknumber(state, 1));
       Registry<Touch>::Retrieve(state)->InjectFingerMove(
           id, luaL_checknumber(state, 2), luaL_checknumber(state, 3));
       return 0;
     }},
    {"touch_up",
     "Ends a synthetic finger contact.",
     {{"id", "finger identifier", "number"}},
     {},
     [](lua_State* state) {
       Registry<Touch>::Retrieve(state)->InjectFingerUp(
           static_cast<int64_t>(luaL_checknumber(state, 1)));
       return 0;
     }},
    {"controller_down",
     "Injects a controller button-down event by name.",
     {{"button", "the controller button name", "string"}},
     {},
     [](lua_State* state) {
       std::string_view name = GetLuaString(state, 1);
       auto* controllers = Registry<Controllers>::Retrieve(state);
       controllers->InjectButtonDown(controllers->StrToButton(name));
       return 0;
     }},
    {"controller_up",
     "Injects a controller button-up event by name.",
     {{"button", "the controller button name", "string"}},
     {},
     [](lua_State* state) {
       std::string_view name = GetLuaString(state, 1);
       auto* controllers = Registry<Controllers>::Retrieve(state);
       controllers->InjectButtonUp(controllers->StrToButton(name));
       return 0;
     }},
    {"controller_axis",
     "Sets a synthetic controller axis or trigger value.",
     {{"axis", "the axis or trigger name", "string"},
      {"value", "the axis position", "number"}},
     {},
     [](lua_State* state) {
       std::string_view name = GetLuaString(state, 1);
       int value = luaL_checknumber(state, 2);
       auto* controllers = Registry<Controllers>::Retrieve(state);
       controllers->InjectAxis(controllers->StrToAxisOrTrigger(name), value);
       return 0;
     }},
    {"wait_frames",
     "Yields the test coroutine for the given number of frames.",
     {{"n", "number of frames to wait", "number"}},
     {},
     [](lua_State* state) {
       int n = luaL_optnumber(state, 1, 1);
       if (n < 1) n = 1;
       lua_pushnumber(state, n);
       return lua_yield(state, 1);
     }},
    {"wait_seconds",
     "Yields the test coroutine until the given number of seconds has "
     "elapsed (rounded up to whole frames).",
     {{"seconds", "duration to wait", "number"}},
     {},
     [](lua_State* state) {
       double seconds = luaL_checknumber(state, 1);
       int n = static_cast<int>(std::ceil(seconds / TimeStepInSeconds()));
       if (n < 1) n = 1;
       lua_pushnumber(state, n);
       return lua_yield(state, 1);
     }},
    {"is_active",
     "Returns true throughout --test, including during init.",
     {},
     {{"active", "whether test mode is active", "boolean"}},
     [](lua_State* state) {
       lua_pushboolean(state, Registry<Lua>::Retrieve(state)->InTestMode());
       return 1;
     }},
    {"assert_true",
     "Errors out the test coroutine if the condition is false.",
     {{"cond", "condition", "boolean"},
      {"msg?", "optional failure message", "string"}},
     {},
     [](lua_State* state) {
       if (lua_toboolean(state, 1)) return 0;
       const char* msg = luaL_optstring(state, 2, "test assertion failed");
       return luaL_error(state, "%s", msg);
     }},
};

}  // namespace

void AddTestLibrary(Lua* lua) { lua->AddLibrary("test", kTestLib); }

LuaLibraryDef GetTestLibraryDef() {
  static const LuaLibraryDef::Library kLibs[] = {
      {"test", kTestLib, std::size(kTestLib)},
  };
  return {kLibs, std::size(kLibs), nullptr, 0};
}

}  // namespace G
