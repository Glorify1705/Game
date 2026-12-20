#include "lua_bytebuffer.h"

#include <iterator>

namespace G {
namespace {

constexpr luaL_Reg kByteBufferMethods[] = {
    {"__index",
     [](lua_State* state) {
       auto* buffer = AsUserdata<ByteBuffer>(state, 1);
       size_t index = luaL_checkinteger(state, 2);
       if (index <= 0 || index > buffer->size) {
         LUA_ERROR(state, "Index out of bounds ", index, " not in range [1, ",
                   buffer->size, "]");
       }
       lua_pushinteger(state, buffer->contents[index]);
       return 1;
     }},
    {"__len",
     [](lua_State* state) {
       auto* buffer = AsUserdata<ByteBuffer>(state, 1);
       lua_pushinteger(state, buffer->size);
       return 1;
     }},
    {"__tostring",
     [](lua_State* state) {
       auto* buffer = AsUserdata<ByteBuffer>(state, 1);
       lua_pushlstring(state, reinterpret_cast<const char*>(buffer->contents),
                       buffer->size);
       return 1;
     }},
    {"__concat", [](lua_State* state) {
       lua_getglobal(state, "tostring");
       lua_pushvalue(state, 1);
       lua_call(state, 1, 1);
       lua_getglobal(state, "tostring");
       lua_pushvalue(state, 2);
       lua_call(state, 1, 1);
       std::string_view a = GetLuaString(state, -2);
       std::string_view b = GetLuaString(state, -1);
       luaL_Buffer buffer;
       luaL_buffinit(state, &buffer);
       luaL_addlstring(&buffer, a.data(), a.size());
       luaL_addlstring(&buffer, b.data(), b.size());
       lua_pop(state, 2);
       luaL_pushresult(&buffer);
       return 1;
     }}};

}  // namespace

uint8_t* PushBufferIntoLua(lua_State* state, size_t size) {
  auto* buf = static_cast<ByteBuffer*>(
      lua_newuserdata(state, sizeof(ByteBuffer) + size));
  buf->size = size;
  luaL_getmetatable(state, "byte_buffer");
  lua_setmetatable(state, -2);
  return buf->contents;
}

void AddByteBufferLibrary(Lua* lua) {
  LOAD_METATABLE(lua, "byte_buffer", kByteBufferMethods);
}

LuaLibraryDef GetByteBufferLibraryDef() {
  static const LuaUserdataOperator kOps[] = {
      {"len", nullptr, "integer"},
      {"concat", "any", "string"},
  };
  static const LuaUserdataType kTypes[] = {
      {"byte_buffer", "byte_buffer", "A binary data buffer", nullptr, 0,
       nullptr, 0, kOps, std::size(kOps)},
  };
  return {nullptr, 0, kTypes, std::size(kTypes)};
}

}  // namespace G
