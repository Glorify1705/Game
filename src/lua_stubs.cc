#include "lua_stubs.h"

#include <cstdio>
#include <cstring>
#include <string_view>

#include "lua_assets.h"
#include "lua_bytebuffer.h"
#include "lua_camera.h"
#include "lua_collision.h"
#include "lua_data.h"
#include "lua_effects.h"
#include "lua_filesystem.h"
#include "lua_graphics.h"
#include "lua_input.h"
#include "lua_json.h"
#include "lua_log.h"
#include "lua_math.h"
#include "lua_network.h"
#include "lua_particles.h"
#include "lua_physics.h"
#include "lua_random.h"
#include "lua_save.h"
#include "lua_scene.h"
#include "lua_sound.h"
#include "lua_system.h"
#include "lua_test.h"
#include "lua_tilemap.h"
#include "lua_timer.h"

namespace G {

Slice<const LuaLibraryDef> LuaLibraries() {
  static const LuaLibraryDef defs[] = {
      GetDataLibraryDef(),      GetByteBufferLibraryDef(),
      GetCameraLibraryDef(),    GetFilesystemLibraryDef(),
      GetEffectsLibraryDef(),   GetGraphicsLibraryDef(),
      GetInputLibraryDef(),     GetLogLibraryDef(),
      GetMathLibraryDef(),      GetPhysicsLibraryDef(),
      GetRandomLibraryDef(),    GetSoundLibraryDef(),
      GetSystemLibraryDef(),    GetAssetsLibraryDef(),
      GetCollisionLibraryDef(), GetJsonLibraryDef(),
      GetTestLibraryDef(),      GetTimerLibraryDef(),
      GetSceneLibraryDef(),     GetParticlesLibraryDef(),
      GetSaveLibraryDef(),      GetTilemapLibraryDef(),
      GetNetworkLibraryDef(),
  };

  return {defs, std::size(defs)};
}

size_t SignatureEnd(const LuaApiFunctionArgList& args, size_t first) {
  auto group = [](std::string_view name) {
    return name.substr(0, name.find(':') + 1);
  };
  size_t end = first;
  while (end < args.argc && group(args[end].name) == group(args[first].name))
    ++end;
  return end;
}

namespace {

const char* StripArgPrefix(const char* name) {
  if (name == nullptr) return nullptr;
  for (const char* p = name; *p; ++p) {
    if (*p == ':') return p + 1;
  }
  return name;
}

// Optional markers belong in LuaLS annotations only.
void WriteParameter(FILE* f, const char* name) {
  std::string_view id(StripArgPrefix(name));
  if (!id.empty() && id.back() == '?') id.remove_suffix(1);
  fprintf(f, "%.*s", static_cast<int>(id.size()), id.data());
}

const char* ResolveType(const char* t, const char* self_alias) {
  if (t == nullptr) return "any";
  if (strcmp(t, "self") == 0) return self_alias;
  return t;
}

// Write library function stubs (G.graphics.draw, etc.).
void WriteFunctionStubs(FILE* f, const LuaLibraryDef* defs, size_t def_count) {
  fprintf(f, "---@class G\n");
  for (size_t d = 0; d < def_count; ++d) {
    for (size_t i = 0; i < defs[d].library_count; ++i) {
      fprintf(f, "---@field %s G.%s\n", defs[d].libraries[i].name,
              defs[d].libraries[i].name);
    }
  }
  fprintf(f, "G = {}\n\n");

  for (size_t d = 0; d < def_count; ++d) {
    for (size_t i = 0; i < defs[d].library_count; ++i) {
      const auto& lib = defs[d].libraries[i];
      fprintf(f, "---@class G.%s\n", lib.name);
      if (strcmp(lib.name, "math") == 0) {
        for (const auto& field : kDirections)
          fprintf(f, "---@field %s %s %s\n", field.name, field.type,
                  field.docs);
      }
      fprintf(f, "G.%s = {}\n\n", lib.name);

      for (size_t j = 0; j < lib.count; ++j) {
        const auto& func = lib.funcs[j];
        if (func.name == nullptr) continue;

        if (func.docstring != nullptr) {
          fprintf(f, "---%s\n", func.docstring);
        }

        const auto primary = SignatureEnd(func.args, 0);
        for (size_t start = primary; start < func.args.argc;) {
          const auto end = SignatureEnd(func.args, start);
          fprintf(f, "---@overload fun(");
          for (size_t k = start; k < end; ++k) {
            const auto& arg = func.args[k];
            fprintf(f, "%s%s: %s", k == start ? "" : ", ",
                    StripArgPrefix(arg.name), arg.type ? arg.type : "any");
          }
          fprintf(f, ")\n");
          start = end;
        }

        for (size_t k = 0; k < primary; ++k) {
          const auto& arg = func.args[k];
          const char* name = StripArgPrefix(arg.name);
          if (arg.type != nullptr) {
            fprintf(f, "---@param %s %s %s\n", name, arg.type,
                    arg.docs ? arg.docs : "");
          } else if (name != nullptr) {
            fprintf(f, "---@param %s any %s\n", name, arg.docs ? arg.docs : "");
          }
        }

        for (size_t k = 0; k < func.returns.argc; ++k) {
          const auto& ret = func.returns[k];
          if (ret.type != nullptr) {
            fprintf(f, "---@return %s %s %s\n", ret.type,
                    ret.name ? ret.name : "", ret.docs ? ret.docs : "");
          } else if (ret.name != nullptr) {
            fprintf(f, "---@return any %s %s\n", ret.name,
                    ret.docs ? ret.docs : "");
          }
        }

        fprintf(f, "function G.%s.%s(", lib.name, func.name);
        for (size_t k = 0; k < primary; ++k) {
          if (k > 0) fprintf(f, ", ");
          WriteParameter(f, func.args[k].name);
        }
        fprintf(f, ") end\n\n");
      }
    }
  }
}

// Write userdata type class stubs (Vec2, Body, etc.).
void WriteUserdataStubs(FILE* f, const LuaLibraryDef* defs, size_t def_count) {
  for (size_t d = 0; d < def_count; ++d) {
    for (size_t i = 0; i < defs[d].type_count; ++i) {
      const auto& type = defs[d].types[i];
      const char* alias = type.luals_alias;
      if (type.docstring != nullptr) {
        fprintf(f, "---%s\n", type.docstring);
      }
      fprintf(f, "---@class %s\n", alias);

      for (size_t j = 0; j < type.field_count; ++j) {
        const auto& field = type.fields[j];
        fprintf(f, "---@field %s %s %s\n", field.name,
                ResolveType(field.type, alias), field.docs ? field.docs : "");
      }

      for (size_t j = 0; j < type.operator_count; ++j) {
        const auto& op = type.operators[j];
        if (op.operand_type != nullptr) {
          fprintf(f, "---@operator %s(%s): %s\n", op.op,
                  ResolveType(op.operand_type, alias),
                  ResolveType(op.return_type, alias));
        } else {
          fprintf(f, "---@operator %s: %s\n", op.op,
                  ResolveType(op.return_type, alias));
        }
      }

      fprintf(f, "local %s = {}\n\n", alias);

      for (size_t j = 0; j < type.method_count; ++j) {
        const auto& method = type.methods[j];
        if (method.docstring != nullptr) {
          fprintf(f, "---%s\n", method.docstring);
        }

        for (size_t k = 0; k < method.params.argc; ++k) {
          const auto& param = method.params[k];
          fprintf(f, "---@param %s %s %s\n", param.name,
                  ResolveType(param.type, alias), param.docs ? param.docs : "");
        }

        for (size_t k = 0; k < method.returns.argc; ++k) {
          const auto& ret = method.returns[k];
          fprintf(f, "---@return %s %s %s\n", ResolveType(ret.type, alias),
                  ret.name ? ret.name : "", ret.docs ? ret.docs : "");
        }

        fprintf(f, "function %s:%s(", alias, method.name);
        for (size_t k = 0; k < method.params.argc; ++k) {
          if (k > 0) fprintf(f, ", ");
          WriteParameter(f, method.params[k].name);
        }
        fprintf(f, ") end\n\n");
      }
    }
  }
}

}  // namespace

bool WriteLuaLSStubs(const char* output_path, const LuaLibraryDef* defs,
                     size_t def_count) {
  FILE* f = fopen(output_path, "w");
  if (!f) return false;

  fprintf(f, "---@meta\n");
  fprintf(f, "-- Auto-generated LuaLS stubs from LuaApiFunction metadata.\n");
  fprintf(f, "-- Do not edit manually.\n\n");

  WriteFunctionStubs(f, defs, def_count);
  WriteUserdataStubs(f, defs, def_count);

  const bool ok = !ferror(f);
  return fclose(f) == 0 && ok;
}

}  // namespace G
