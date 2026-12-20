#include "lua_check.h"

#include <algorithm>
#include <charconv>

#include "array.h"
#include "defer.h"

// Only this translation unit depends on the vendored Lua 5.1 VM layout.
// Inspect compiler output directly, never a user-supplied binary chunk.
extern "C" {
#include "lauxlib.h"
#include "lopcodes.h"
#include "lstate.h"
}

namespace G {
namespace {

using Text = std::string_view;
enum class Kind {
  kUnknown,
  kString,
  kRequire,
  kGlobal,
  kLibrary,
  kMember,
  kTable,
  kModule
};
struct Value {
  Kind kind = Kind::kUnknown;
  Text name;
  Text owner;
  unsigned fields = 0;
};

Value Constant(const Proto& p, int index) {
  const TValue* v = &p.k[index];
  if (!ttisstring(v)) return {};
  return {Kind::kString, Text(svalue(v), tsvalue(v)->len), {}};
}

Value Field(Value table, Value key) {
  if (key.kind != Kind::kString) return {};
  if (table.kind == Kind::kGlobal) return {Kind::kLibrary, key.name, {}};
  if (table.kind == Kind::kLibrary)
    return {Kind::kMember, key.name, table.name};
  return {};
}

// Closure bindings and large table sizes are inline data, not instructions.
int Payload(const Proto& p, Instruction word) {
  if (GET_OPCODE(word) == OP_CLOSURE) return p.p[GETARG_Bx(word)]->nups;
  return GET_OPCODE(word) == OP_SETLIST && GETARG_C(word) == 0 ? 1 : 0;
}

void InspectFunction(const Proto& p, const Value* captures, LuaInspection* sink,
                     bool top = false) {
  auto* allocator = SystemAllocator::Instance();
  FixedArray<Value> slots(p.maxstacksize, allocator);
  for (int i = 0; i < p.maxstacksize; ++i) slots.Push(Value{});
  FixedArray<bool> join(p.sizecode + 1, allocator);
  for (int i = 0; i <= p.sizecode; ++i) join.Push(false);
  for (int pc = 0; pc < p.sizecode; ++pc) {
    const auto word = p.code[pc];
    const auto op = GET_OPCODE(word);
    if (op == OP_JMP || op == OP_FORLOOP || op == OP_FORPREP)
      join[pc + 1 + GETARG_sBx(word)] = true;
    if (op == OP_LOADBOOL && GETARG_C(word)) join[pc + 2] = true;
    pc += Payload(p, word);
  }

  // Keep only proven values inside a basic block. At a branch destination
  // the preceding instruction may never have run.
  bool returns_value = false;
  for (int pc = 0; pc < p.sizecode; ++pc) {
    if (join[pc]) std::fill(slots.begin(), slots.end(), Value{});
    const auto word = p.code[pc];
    const auto op = GET_OPCODE(word);
    const int a = GETARG_A(word);
    const int b = GETARG_B(word);
    const int c = GETARG_C(word);
    switch (op) {
      case OP_GETGLOBAL: {
        const Text name = Constant(p, GETARG_Bx(word)).name;
        slots[a] = {};
        if (name == "G") slots[a].kind = Kind::kGlobal;
        if (name == "require") slots[a].kind = Kind::kRequire;
        break;
      }
      case OP_NEWTABLE:
        slots[a] = {Kind::kTable, {}, {}};
        break;
      case OP_SETTABLE:
        if (top && slots[a].kind == Kind::kTable) {
          const Value key = ISK(b) ? Constant(p, INDEXK(b)) : slots[b];
          if (key.kind != Kind::kString) slots[a] = {};
          for (size_t i = 0; i < std::size(kGameCallbacks); ++i) {
            if (key.name == kGameCallbacks[i]) slots[a].fields |= 1u << i;
          }
        }
        break;
      case OP_RETURN:
        if (b != 1) returns_value = true;
        if (top && b >= 2) {
          if (slots[a].kind == Kind::kTable)
            sink->Export(p.lineinfo[pc], {}, slots[a].fields);
          if (slots[a].kind == Kind::kModule)
            sink->Export(p.lineinfo[pc], slots[a].name, 0);
        }
        break;
      case OP_SETLIST:
        // In bind(action, {...}), Lua builds the array in the second
        // argument register immediately before CALL. Ignore computed lists.
        if (a >= 2 && b && c == 1 && slots[a - 2].kind == Kind::kMember &&
            slots[a - 2].owner == "input" && slots[a - 2].name == "bind") {
          FixedArray<Text> bindings(b, allocator);
          for (int i = 1; i <= b; ++i) {
            if (slots[a + i].kind != Kind::kString) break;
            bindings.Push(slots[a + i].name);
          }
          if (bindings.size() == static_cast<size_t>(b))
            sink->Bind(p.lineinfo[pc], {bindings.data(), bindings.size()});
        }
        break;
      case OP_LOADK:
        slots[a] = Constant(p, GETARG_Bx(word));
        break;
      case OP_MOVE:
        slots[a] = slots[b];
        // A second reference can change the table through either register.
        if (slots[b].kind == Kind::kTable) slots[a] = slots[b] = {};
        break;
      case OP_GETUPVAL:
        slots[a] = captures[b];
        break;
      case OP_SELF:
      case OP_GETTABLE: {
        const Value key = ISK(c) ? Constant(p, INDEXK(c)) : slots[c];
        const Value table = slots[b];
        if (op == OP_SELF) slots[a + 1] = table;
        slots[a] = Field(table, key);
        break;
      }
      case OP_CLOSURE: {
        const Proto& child = *p.p[GETARG_Bx(word)];
        FixedArray<Value> bindings(child.nups, allocator);
        for (int i = 0; i < child.nups; ++i) {
          const auto bind = p.code[pc + 1 + i];
          int index = GETARG_B(bind);
          bindings.Push(GET_OPCODE(bind) == OP_MOVE ? slots[index]
                                                    : captures[index]);
        }
        InspectFunction(child, bindings.data(), sink);
        slots[a] = {};
        break;
      }
      case OP_TAILCALL:
      case OP_CALL: {
        const Value fn = slots[a];
        const Text arg = b > 1 && slots[a + 1].kind == Kind::kString
                             ? slots[a + 1].name
                             : Text{};
        int line = p.lineinfo[pc];
        if (fn.kind == Kind::kRequire) {
          sink->Call(line, {}, "require", b - 1, arg);
        } else if (fn.kind == Kind::kMember || fn.kind == Kind::kLibrary) {
          sink->Call(line, fn.owner, fn.name, b - 1, arg);
        }
        std::fill(slots.begin() + a, slots.end(), Value{});
        if (fn.kind == Kind::kRequire && arg.data()) {
          slots[a] = {Kind::kModule, arg, {}};
          if (top && op == OP_TAILCALL) sink->Export(line, arg, 0);
        }
        break;
      }
      case OP_LOADNIL:
        std::fill(slots.begin() + a, slots.begin() + b + 1, Value{});
        break;
      case OP_VARARG:
      case OP_TFORLOOP:
        std::fill(slots.begin() + a, slots.end(), Value{});
        break;
      default:
        if (testAMode(op)) slots[a] = {};
    }
    pc += Payload(p, word);
  }
  if (top && !returns_value) sink->NoReturn(p.lineinfo[p.sizecode - 1]);
}

}  // namespace

void InspectLua(std::string_view source, LuaInspection* sink) {
  if (!source.empty() && source.front() == LUA_SIGNATURE[0]) {
    sink->Syntax(1, "Expected Lua source, found a binary chunk");
    return;
  }
  lua_State* state = luaL_newstate();
  if (!state) {
    sink->Syntax(1, "Cannot initialize Lua compiler");
    return;
  }
  DEFER([state] { lua_close(state); });
  if (luaL_loadbuffer(state, source.data(), source.size(), "=check") != 0) {
    Text message = lua_tostring(state, -1);
    int line = 1;
    if (message.substr(0, 6) == "check:") {
      auto result = std::from_chars(message.data() + 6,
                                    message.data() + message.size(), line);
      if (result.ec == std::errc{} &&
          result.ptr < message.data() + message.size())
        message.remove_prefix(result.ptr - message.data() + 1);
    }
    if (!message.empty() && message.front() == ' ') message.remove_prefix(1);
    sink->Syntax(line, message);
    return;
  }
  const auto* closure = static_cast<const Closure*>(lua_topointer(state, -1));
  InspectFunction(*closure->l.p, nullptr, sink, /*top=*/true);
}

}  // namespace G
