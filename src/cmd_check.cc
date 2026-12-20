#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <string_view>

#include "actions.h"
#include "cli.h"
#include "cli_metadata.h"
#include "defer.h"
#include "json_alc.h"
#include "lua_check.h"
#include "lua_stubs.h"
#include "physfs.h"
#include "platform.h"
#include "stringlib.h"
#include "version.h"
#include "xml.h"

namespace G {
namespace {
using Text = std::string_view;

struct File {
  Text path;
  Text name;
};

// One source of diagnostics for both terminal and machine-readable output.
struct Project final : LuaInspection {
  Allocator* memory;
  DynArray<File> files;
  DynArray<Text> sprites;
  DynArray<Text> shaders;
  struct Exported {
    Text file;
    Text module;
    int line;
    unsigned fields;
    bool no_return = false;
  };
  DynArray<Exported> exports;
  Keyboard keyboard;
  Controllers controllers;
  Actions actions;
  struct ShaderUse {
    Text file;
    int line;
    Text name;
  };
  DynArray<ShaderUse> references;
  yyjson_mut_doc* doc;
  yyjson_mut_val* diagnostics;
  Text current = "conf.json";
  int errors = 0;
  int scripts = 0;

  explicit Project(Allocator* allocator, bool json)
      : memory(allocator),
        files(allocator),
        sprites(allocator),
        shaders(allocator),
        exports(allocator),
        keyboard(allocator),
        controllers(allocator),
        actions(&keyboard, nullptr, &controllers, nullptr, allocator),
        references(allocator),
        doc(json ? yyjson_mut_doc_new(nullptr) : nullptr),
        diagnostics(doc ? yyjson_mut_arr(doc) : nullptr) {}
  ~Project() override {
    if (doc) yyjson_mut_doc_free(doc);
  }

  void Error(int line, const char* code, Text message) {
    ++errors;
    if (doc) {
      auto* item = yyjson_mut_arr_add_obj(doc, diagnostics);
      yyjson_mut_obj_add_strncpy(doc, item, "file", current.data(),
                                 current.size());
      yyjson_mut_obj_add_int(doc, item, "line", line);
      yyjson_mut_obj_add_str(doc, item, "code", code);
      yyjson_mut_obj_add_strncpy(doc, item, "message", message.data(),
                                 message.size());
    } else {
      fprintf(stderr, "%.*s:%d: %s: %.*s\n", int(current.size()),
              current.data(), line, code, int(message.size()), message.data());
    }
  }

  int Finish() {
    if (doc) {
      auto* root = yyjson_mut_obj(doc);
      yyjson_mut_doc_set_root(doc, root);
      yyjson_mut_obj_add_bool(doc, root, "ok", errors == 0);
      yyjson_mut_obj_add_int(doc, root, "scripts", scripts);
      yyjson_mut_obj_add_int(doc, root, "errors", errors);
      yyjson_mut_obj_add_val(doc, root, "diagnostics", diagnostics);
      char* report =
          yyjson_mut_write(doc, YYJSON_WRITE_ALLOW_INVALID_UNICODE, nullptr);
      if (!report) return 1;
      puts(report);
      std::free(report);
    } else {
      printf("Checked %d Lua scripts, %d errors.\n", scripts, errors);
    }
    return errors ? 1 : 0;
  }

  void Export(int line, Text module, unsigned fields) override {
    exports.Push({current, module.empty() ? Text{} : memory->StrDup(module),
                  line, fields});
  }
  void NoReturn(int line) override {
    exports.Push({current, {}, line, 0, true});
  }
  void Bind(int line, Slice<const Text> bindings) override {
    // Reuse the actual device-name parser. No SDL window or devices are opened.
    for (Text name : bindings) {
      if (name.size() > kMaxPathLength ||
          actions.Bind("check", {&name, 1}).is_error()) {
        CmdBuffer message(kTruncating);
        message.Append("Invalid input binding '", name, "'");
        Error(line, "binding", message.view());
      }
    }
    if (bindings.size() > Actions::kMaxBindingsPerAction)
      Error(line, "binding", "Too many input bindings");
  }
  void CheckCallbacks();
  void Syntax(int line, Text message) override {
    Error(line, "syntax", message);
  }
  void Call(int line, Text library, Text name, int count,
            Text literal) override;
  void Collect(Text base, bool archive);
  void Read(const File& file);
  void Json(Text source);
  void Check(Text directory);

  bool Has(Text name) {
    for (const auto& file : files)
      if (file.name == name) return true;
    return false;
  }

  void Missing(int line, Text kind, Text name) {
    CmdBuffer message(kTruncating);
    message.Append("Missing ", kind, " '", name, "'");
    Error(line, "missing-asset", message.view());
  }

  void Atlas(Text image) {
    if (image.empty() || !Has(image) ||
        !(HasSuffix(image, ".png") || HasSuffix(image, ".qoi")))
      Missing(1, "atlas image", image);
  }

  void Sprite(Text name) {
    if (name.empty())
      Error(1, "spritesheet", "Expected a nonempty sprite name");
    else
      sprites.Push(memory->StrDup(name));
  }
};

bool Accepts(const LuaApiFunctionArgList& args, size_t count) {
  if (!args.argc) return count == 0;
  for (size_t start = 0; start < args.argc;) {
    const auto end = SignatureEnd(args, start);
    size_t required = 0;
    for (size_t i = start; i < end; ++i) {
      const auto& arg = args[i];
      if (Text(arg.name) == "...") return count >= required;
      if (!HasSuffix(arg.name, "?") && (!arg.type || !HasSuffix(arg.type, "?")))
        required = i - start + 1;
    }
    if (required <= count && count <= end - start) return true;
    start = end;
  }
  return false;
}

// Limit typo suggestions to short names within the requested namespace.
size_t Distance(Text a, Text b) {
  size_t row[65];
  if (a.size() > 64 || b.size() > 64) return 65;
  for (size_t j = 0; j <= b.size(); ++j) row[j] = j;
  for (size_t i = 1; i <= a.size(); ++i) {
    size_t diagonal = row[0];
    row[0] = i;
    for (size_t j = 1; j <= b.size(); ++j) {
      const size_t above = row[j];
      row[j] = std::min(
          {row[j - 1] + 1, above + 1, diagonal + (a[i - 1] != b[j - 1])});
      diagonal = above;
    }
  }
  return row[b.size()];
}

void Project::Call(int line, Text library, Text name, int count, Text literal) {
  if (library.empty() && name == "require") {
    if (!literal.data()) return;
    // The bundled Fennel compiler preloads its internal modules.
    if (current == "fennel.lua" && literal.substr(0, 7) == "fennel.") return;
    for (Text builtin :
         {"math", "string", "table", "debug", "package", "coroutine", "_G"})
      if (literal == builtin) return;
    for (const auto& file : files) {
      if ((HasSuffix(file.name, ".lua") || HasSuffix(file.name, ".fnl")) &&
          file.name.substr(0, file.name.size() - 4) == literal)
        return;
    }
    CmdBuffer message(kTruncating);
    message.Append("Missing module '", literal, "' (expected .lua or .fnl)");
    Error(line, "missing-module", message.view());
    return;
  }
  if (library.empty() &&
      (name == "docs" || name == "hotload" || name == "crash" || name == "log"))
    return;

  const LuaApiFunction* fn = nullptr;
  const LuaLibraryDef::Library* scope = nullptr;
  for (const auto& def : LuaLibraries()) {
    for (size_t i = 0; i < def.library_count; ++i) {
      const auto& lib = def.libraries[i];
      if (library != lib.name) continue;
      scope = &lib;
      for (size_t j = 0; j < lib.count; ++j) {
        if (lib.funcs[j].name && name == lib.funcs[j].name) fn = &lib.funcs[j];
      }
    }
  }
  CmdBuffer message(kTruncating);
  if (!fn) {
    message.Append("Unknown API call G.", library, library.empty() ? "" : ".",
                   name);
    Text suggestion;
    size_t best = 3;
    if (scope) {
      for (size_t i = 0; i < scope->count; ++i) {
        const char* candidate = scope->funcs[i].name;
        if (!candidate) continue;
        const auto distance = Distance(name, candidate);
        if (distance < best) {
          suggestion = candidate;
          best = distance;
        }
      }
    }
    if (!suggestion.empty())
      message.Append(". Did you mean G.", library, ".", suggestion, "?");
    else
      message.Append(". Try game api search ", name);
    Error(line, "unknown-api", message.view());
    return;
  }
  if (count >= 0 && !Accepts(fn->args, count)) {
    message.Append("G.", library, ".", name, " received ", count,
                   " arguments. See game api ", library, ".", name);
    Error(line, "argument-count", message.view());
  }
  if (!literal.data()) return;
  if ((library == "graphics" && name == "draw_sprite") ||
      (library == "assets" && (name == "sprite" || name == "sprite_info"))) {
    for (Text sprite : sprites)
      if (sprite == literal) return;
    Missing(line, "sprite", literal);
  } else if (library == "graphics" && name == "new_shader") {
    shaders.Push(memory->StrDup(literal));
  } else if (library == "graphics" && name == "attach_shader") {
    references.Push({current, line, memory->StrDup(literal)});
  } else if (library == "graphics" && name == "draw_image") {
    if (!Has(literal) ||
        !(HasSuffix(literal, ".png") || HasSuffix(literal, ".qoi")))
      Missing(line, "image", literal);
  } else if (library == "graphics" && fn->args.argc &&
             Text(fn->args[0].name) == "font") {
    if (literal != "debug_font.ttf" &&
        (!Has(literal) || !HasSuffix(literal, ".ttf")))
      Missing(line, "font", literal);
  } else if (library == "sound" &&
             (name == "play" || name == "play_effect" || name == "add_source" ||
              name == "add_effect")) {
    if (!Has(literal) ||
        !(HasSuffix(literal, ".ogg") || HasSuffix(literal, ".wav") ||
          HasSuffix(literal, ".qoa")))
      Missing(line, "sound", literal);
  } else if (library == "tilemap" && name == "load_tmx") {
    CmdBuffer path(kTruncating);
    path.Append("assets/", literal);
    if (!PHYSFS_exists(path.str())) Missing(line, "tilemap", literal);
  }
}

// Like DbPacker, read loose files at the root and flatten ZIP entries by name.
void Project::Collect(Text base, bool archive) {
  CmdBuffer dir(base);
  char** names = PHYSFS_enumerateFiles(dir.str());
  if (!names) {
    Error(1, "io", "Cannot enumerate project files");
    return;
  }
  DEFER([names] { PHYSFS_freeList(names); });
  for (char** it = names; *it; ++it) {
    Text name = *it;
    if (name.empty() || name.front() == '.') continue;
    if (base.size() + name.size() + 1 >= kMaxPathLength) {
      Error(1, "path", "Asset path exceeds the engine path limit");
      continue;
    }
    CmdBuffer path(base, "/", name);
    PHYSFS_Stat stat;
    if (!PHYSFS_stat(path.str(), &stat)) {
      Error(1, "io", "Cannot stat asset");
      continue;
    }
    if (stat.filetype == PHYSFS_FILETYPE_DIRECTORY) {
      if (archive) Collect(path.view(), true);
    } else if (stat.filetype == PHYSFS_FILETYPE_REGULAR) {
      Text saved = memory->StrDup(path.view());
      files.Push({saved, saved.substr(base.size() + 1)});
    }
  }
}

void Project::Json(Text source) {
  yyjson_read_err err{};
  auto* json = yyjson_read_opts(const_cast<char*>(source.data()), source.size(),
                                0, nullptr, &err);
  if (!json) {
    auto prefix = source.substr(0, err.pos);
    Error(1 + std::count(prefix.begin(), prefix.end(), '\n'), "json", err.msg);
    return;
  }
  DEFER([json] { yyjson_doc_free(json); });
  auto* root = yyjson_doc_get_root(json);
  if (!yyjson_is_obj(root)) {
    Error(1, "json", "Expected a JSON object");
    return;
  }
  if (current != "conf.json") {
    Atlas(YyjsonStrView(yyjson_obj_get(root, "atlas")));
    auto* list = yyjson_obj_get(root, "sprites");
    if (!yyjson_is_arr(list)) {
      Error(1, "spritesheet", "Expected a sprites array");
      return;
    }
    size_t i, n;
    yyjson_val* sprite;
    yyjson_arr_foreach(list, i, n, sprite)
        Sprite(YyjsonStrView(yyjson_obj_get(sprite, "name")));
    return;
  }
  for (const char* key : {"width", "height", "msaa_samples"}) {
    auto* value = yyjson_obj_get(root, key);
    if (value &&
        (!yyjson_is_int(value) ||
         yyjson_get_sint(value) < (Text(key) == "msaa_samples" ? 0 : 1) ||
         yyjson_get_uint(value) > INT32_MAX))
      Error(1, "config", CmdBuffer("Invalid integer for ", key).view());
  }
  for (const char* key : {"app_name", "org_name", "title"}) {
    auto* value = yyjson_obj_get(root, key);
    if (value && !yyjson_is_str(value))
      Error(1, "config", CmdBuffer("Expected string for ", key).view());
  }
  for (const char* key :
       {"centered", "borderless", "fullscreen", "resizable", "enable_joystick",
        "enable_debug_rendering", "nearest_filter"}) {
    auto* value = yyjson_obj_get(root, key);
    if (value && !yyjson_is_bool(value))
      Error(1, "config", CmdBuffer("Expected boolean for ", key).view());
  }
  if (auto* value = yyjson_obj_get(root, "version")) {
    Text ver = YyjsonStrView(value);
    size_t dot = ver.find('.');
    unsigned major = 0, minor = 0;
    if (dot == Text::npos || !ParseUnsigned(ver.substr(0, dot), &major) ||
        !ParseUnsigned(ver.substr(dot + 1), &minor) ||
        major != GAME_VERSION_MAJOR || minor > GAME_VERSION_MINOR)
      Error(1, "config", "Expected a supported major.minor engine version");
  }
}

void Project::Read(const File& file) {
  current = file.name;
  CmdBuffer path(file.path);
  auto* stream = PHYSFS_openRead(path.str());
  if (!stream) {
    Error(1, "io", "Cannot read file");
    return;
  }
  DEFER([stream] { PHYSFS_close(stream); });
  auto size = PHYSFS_fileLength(stream);
  if (size < 0 || size > INT32_MAX) {
    Error(1, "io", "Invalid file length");
    return;
  }
  auto* allocator = SystemAllocator::Instance();
  auto* data = allocator->NewArray<char>(size + 1);
  if (!data) {
    Error(1, "io", "Cannot allocate file buffer");
    return;
  }
  DEFER([=] { allocator->DeallocArray(data, size + 1); });
  if (PHYSFS_readBytes(stream, data, size) != size) {
    Error(1, "io", "Incomplete read");
    return;
  }
  data[size] = 0;
  Text source(data, size);
  if (HasSuffix(current, ".lua")) {
    ++scripts;
    InspectLua(source, this);
  } else if (HasSuffix(current, ".xml")) {
    auto result = ParseXml(source, memory);
    if (result.is_error() || result.value()->tag != "TextureAtlas") {
      Error(1, "spritesheet", "Expected a valid TextureAtlas");
      return;
    }
    auto* atlas = result.value();
    Atlas(atlas->Attr("imagePath"));
    atlas->ForEachChild("SubTexture", [&](const XmlElement& child) {
      Sprite(child.Attr("name"));
    });
  } else {
    Json(source);
  }
}

// Follow simple module forwarding without evaluating factories or metatables.
void Project::CheckCallbacks() {
  Text module = "main";
  for (size_t step = 0; step <= exports.size(); ++step) {
    const Exported* result = nullptr;
    for (const auto& candidate : exports) {
      if (candidate.file.substr(0, candidate.file.size() - 4) != module)
        continue;
      if (result) return;  // Multiple possible return paths.
      result = &candidate;
    }
    if (!result) return;
    current = result->file;
    if (result->no_return) {
      Error(result->line, "entry",
            "Expected this module to return a game table");
      return;
    }
    if (result->module.empty()) {
      for (size_t i = 0; i < std::size(kGameCallbacks); ++i) {
        if (!(result->fields & (1u << i)))
          Error(result->line, "callback",
                CmdBuffer("Returned game table is missing ", kGameCallbacks[i],
                          "()")
                    .view());
      }
      return;
    }
    module = result->module;
  }
  Error(1, "entry", "Circular require chain in the entry module");
}

void Project::Check(Text directory) {
  Collect("assets", false);
  const size_t loose = files.size();
  for (size_t i = 0; i < loose; ++i) {
    Text name = files[i].name;
    if (!HasSuffix(name, ".zip")) continue;
    current = name;
    if (directory.size() + name.size() + 1 >= kMaxPathLength) {
      Error(1, "path", "Archive path exceeds the engine path limit");
      continue;
    }
    CmdBuffer path(directory, "/", name);
    CmdBuffer mount("zip", i);
    if (PHYSFS_mount(path.str(), mount.str(), 1))
      Collect(mount.view(), true);
    else
      Error(1, "archive", "Cannot open ZIP archive");
  }
  current = "conf.json";
  if (!PHYSFS_exists("assets/conf.json") || !Has(current))
    Error(1, "config", "Missing conf.json");
  current = "main.lua";
  if (!Has(current) && !Has("main.fnl"))
    Error(1, "entry", "Missing main.lua or main.fnl");
  for (const auto& file : files) {
    if (file.name == "conf.json" || HasSuffix(file.name, ".sprites.json") ||
        HasSuffix(file.name, ".sprites.xml"))
      Read(file);
  }
  for (const auto& file : files)
    if (HasSuffix(file.name, ".lua")) Read(file);
  CheckCallbacks();
  for (const auto& ref : references) {
    if (ref.name == "pre_pass.frag" || ref.name == "post_pass.frag" ||
        ref.name == "sdf.frag")
      continue;
    if (HasSuffix(ref.name, ".frag") &&
        (Has(ref.name) ||
         std::find(shaders.begin(), shaders.end(), ref.name) != shaders.end()))
      continue;
    current = ref.file;
    Missing(ref.line, "fragment shader", ref.name);
  }
}

}  // namespace

int CmdCheck(Slice<const char*> args, Allocator* allocator) {
  CliArgs cli;
  if (!cli.Parse(args)) return 1;
  if (cli.help) return CmdHelp("game", "check");
  const char* dir = cli.positional ? cli.positional : ".";
  Project project(allocator, cli.Get("json") != nullptr);
  if (!DirectoryExists(dir) || !PHYSFS_init("game")) {
    project.Error(1, "io", "Cannot open project directory");
    return project.Finish();
  }
  DEFER([] { PHYSFS_deinit(); });
  if (!PHYSFS_mount(dir, "assets", 1))
    project.Error(1, "io", "Cannot mount project");
  else
    project.Check(dir);
  return project.Finish();
}

}  // namespace G
