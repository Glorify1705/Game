#include <algorithm>
#include <cctype>
#include <cstdio>
#include <string_view>

#include "cli.h"
#include "cli_metadata.h"
#include "json_alc.h"
#include "lua_stubs.h"
#include "stringlib.h"
#include "units.h"

namespace G {
namespace {

char Fold(unsigned char c) {
  return c == '_' ? ' ' : static_cast<char>(std::tolower(c));
}

bool Contains(std::string_view text, std::string_view query) {
  return std::search(text.begin(), text.end(), query.begin(), query.end(),
                     [](char a, char b) { return Fold(a) == Fold(b); }) !=
         text.end();
}

struct Member {
  const char* kind;
  const char* name;
  const char* description;
  const LuaApiFunctionArgList* args = nullptr;
  const LuaApiFunctionArgList* returns = nullptr;
  const char* field_type = nullptr;
};

const char* TypeName(const char* type, const char* owner) {
  if (!type) return "any";
  return std::string_view(type) == "self" ? owner : type;
}

}  // namespace

int CmdApi(Slice<const char*> args, Allocator* allocator) {
  CliArgs cli;
  if (!cli.Parse(args)) return 1;
  if (cli.help) return CmdHelp("game", "api");
  std::string_view query = cli.positional ? cli.positional : "";
  if (cli.search &&
      query.find_first_not_of(" \t\r\n") == std::string_view::npos) {
    fprintf(stderr, "Usage: game api search <text> [--json]\n");
    return 1;
  }
  const bool qualified = !cli.search && query.substr(0, 2) == "G.";
  if (qualified) {
    query.remove_prefix(2);
    if (query.empty()) {
      fprintf(stderr, "Expected a library name after G.\n");
      return 1;
    }
  }
  const bool json = cli.Get("json") != nullptr;
  const bool index = !json && query.empty();
  ArenaAllocator arena(allocator, Megabytes(8));
  auto alc = MakeYyjsonAlc(&arena);
  auto* doc = json ? yyjson_mut_doc_new(&alc) : nullptr;
  auto* results = json ? yyjson_mut_arr(doc) : nullptr;
  size_t matches = 0;

  auto show = [&](const char* owner, bool library, const Member& entry) {
    const char* separator = !library && entry.args ? ":" : ".";
    CmdBuffer name(library ? "G." : "", owner, separator, entry.name);
    auto short_name = name.view().substr(library ? 2 : 0);
    const char* description = entry.description ? entry.description : "";
    const bool exact =
        query == short_name || (!qualified && query == entry.name);
    if (cli.search) {
      bool found = Contains(name.view(), query) || Contains(description, query);
      if (entry.args) {
        for (size_t i = 0; !found && i < entry.args->argc; ++i) {
          const auto& arg = (*entry.args)[i];
          found = (arg.docs && Contains(arg.docs, query)) ||
                  Contains(arg.name, query);
        }
      }
      if (!found) return;
    } else if (!query.empty() && !exact && query != owner) {
      return;
    }

    // Numbered prefixes group alternative signatures, e.g. set_color.
    size_t first = 0;
    do {
      CmdBuffer signature(name.str());
      size_t end = first;
      if (entry.args) {
        signature.Append("(");
        end = SignatureEnd(*entry.args, first);
        for (size_t i = first; i < end; ++i) {
          const auto& arg = (*entry.args)[i];
          std::string_view param = arg.name;
          const size_t prefix = param.find(':') + 1;
          if (i != first) signature.Append(", ");
          signature.Append(param.substr(prefix), ": ",
                           TypeName(arg.type, owner));
        }
        signature.Append(")");
      }
      if (entry.field_type)
        signature.Append(": ", TypeName(entry.field_type, owner));
      if (entry.returns) {
        for (size_t i = 0; i < entry.returns->argc; ++i) {
          const auto& ret = (*entry.returns)[i];
          signature.Append(i ? ", " : " -> ", TypeName(ret.type, owner));
        }
      }
      ++matches;
      yyjson_mut_val* item = nullptr;
      if (json) {
        item = yyjson_mut_arr_add_obj(doc, results);
        yyjson_mut_obj_add_strcpy(doc, item, "name", name.str());
        yyjson_mut_obj_add_str(doc, item, "kind", entry.kind);
        yyjson_mut_obj_add_strcpy(doc, item, "signature", signature.str());
        yyjson_mut_obj_add_str(doc, item, "description", description);
      } else {
        printf("%s\n", signature.str());
        if (*description) printf("  %s\n", description);
      }
      auto details = [&](const char* key, const LuaApiFunctionArgList* list,
                         size_t start, size_t stop) {
        if (!list || (!json && !exact)) return;
        auto* params = json ? yyjson_mut_obj_add_arr(doc, item, key) : nullptr;
        for (size_t i = start; i < stop; ++i) {
          const auto& arg = (*list)[i];
          std::string_view label = arg.name ? arg.name : "";
          label.remove_prefix(label.find(':') + 1);
          const char* docs = arg.docs ? arg.docs : "";
          if (json) {
            auto* param = yyjson_mut_arr_add_obj(doc, params);
            yyjson_mut_obj_add_str(doc, param, "name", label.data());
            yyjson_mut_obj_add_str(doc, param, "type",
                                   TypeName(arg.type, owner));
            yyjson_mut_obj_add_str(doc, param, "description", docs);
          } else if (*docs) {
            printf("    %-16s %s\n", label.data(), docs);
          }
        }
      };
      details("parameters", entry.args, first, end);
      details("returns", entry.returns, 0,
              entry.returns ? entry.returns->argc : 0);
      first = end;
    } while (entry.args && first < entry.args->argc);
  };

  if (index) printf("Use game api <name> or game api search <text>\n\n");
  for (const auto& def : LuaLibraries()) {
    for (size_t i = 0; i < def.library_count; ++i) {
      const auto& lib = def.libraries[i];
      if (index) {
        printf("G.%s\n", lib.name);
        continue;
      }
      if (std::string_view(lib.name) == "math") {
        for (const auto& field : kDirections)
          show(lib.name, true,
               {"constant", field.name, field.docs, nullptr, nullptr,
                field.type});
      }
      for (size_t j = 0; j < lib.count; ++j) {
        const auto& f = lib.funcs[j];
        if (f.name)
          show(lib.name, true,
               {"function", f.name, f.docstring, &f.args, &f.returns});
      }
    }
    if (qualified) continue;
    for (size_t i = 0; i < def.type_count; ++i) {
      const auto& type = def.types[i];
      const char* alias = type.luals_alias;
      const bool show_type =
          cli.search ? Contains(alias, query) ||
                           (type.docstring && Contains(type.docstring, query))
                     : query.empty() || query == alias;
      if (json && show_type) {
        auto* item = yyjson_mut_arr_add_obj(doc, results);
        yyjson_mut_obj_add_str(doc, item, "name", alias);
        yyjson_mut_obj_add_str(doc, item, "kind", "type");
        yyjson_mut_obj_add_str(doc, item, "description",
                               type.docstring ? type.docstring : "");
        ++matches;
      } else if (show_type) {
        printf("%s  %s\n", alias, type.docstring ? type.docstring : "");
        ++matches;
      }
      if (index) continue;
      for (size_t j = 0; j < type.field_count; ++j) {
        const auto& field = type.fields[j];
        show(alias, false,
             {"field", field.name, field.docs, nullptr, nullptr, field.type});
      }
      for (size_t j = 0; j < type.method_count; ++j) {
        const auto& m = type.methods[j];
        show(alias, false,
             {"method", m.name, m.docstring, &m.params, &m.returns});
      }
    }
  }
  if (json) {
    yyjson_mut_doc_set_root(doc, results);
    const char* output = yyjson_mut_write_opts(doc, 0, &alc, nullptr, nullptr);
    if (!output || puts(output) == EOF) return 1;
  }
  if (!matches && !index) {
    fprintf(stderr, "No API matches. Try game api search <text>.\n");
    return 1;
  }
  return 0;
}

}  // namespace G
