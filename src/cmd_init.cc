#include <cstdio>
#include <string_view>

#include "cli.h"
#include "cli_metadata.h"
#include "error.h"
#include "logging.h"
#include "platform.h"
#include "starter_arcade.h"
#include "starter_arena.h"
#include "starter_kit.h"
#include "starter_platformer.h"
#include "stringlib.h"
#include "templates.h"

namespace G {
namespace {

struct Starter {
  const char* name;
  const char* description;
  const char* script;
};

constexpr Starter kStarters[] = {
    {"blank", "Minimal Hello World project (default)", templates::kGameLua},
    {"arena", "Move with WASD, aim with the mouse and shoot waves of drones",
     starter_arena},
    {"platformer", "Run and jump between platforms to collect three stars",
     starter_platformer},
    {"arcade", "Catch the falling gems and avoid the red mines",
     starter_arcade},
};

// Write a file only if it doesn't already exist. Existing files count as
// success.
bool WriteIfMissing(const char* path, const char* contents) {
  if (FileExists(path)) {
    LOG("Skipping ", path, " (already exists)");
    return true;
  }
  LOG("Writing ", path);
  if (WriteFile(path, contents).is_error()) {
    fprintf(stderr, "Error: could not write %s\n", path);
    return false;
  }
  return true;
}

bool WriteIfMissingF(const char* path, const char* fmt, const char* a1,
                     const char* a2) {
  if (FileExists(path)) {
    LOG("Skipping ", path, " (already exists)");
    return true;
  }
  LOG("Writing ", path);
  if (WriteFileF(path, fmt, a1, a2).is_error()) {
    fprintf(stderr, "Error: could not write %s\n", path);
    return false;
  }
  return true;
}

}  // namespace

// Scaffolds a new game project by creating the directory structure and writing
// starter files (conf.json, main.lua, game.lua, .luarc.json), then generates
// LuaLS type stubs into definitions/.
int CmdInit(Slice<const char*> args, Allocator* allocator) {
  CliArgs cli;
  if (!cli.Parse(args)) return 1;
  if (cli.help) return CmdHelp("game", args[0]);
  if (cli.Get("list-templates")) {
    if (cli.positional || cli.Get("template")) {
      fprintf(stderr,
              "Use --list-templates without a directory or template.\n");
      return 1;
    }
    for (const auto& starter : kStarters)
      printf("%-12s %s\n", starter.name, starter.description);
    return 0;
  }
  const std::string_view selected = cli.Get("template", "blank");
  const Starter* starter = nullptr;
  for (const auto& entry : kStarters) {
    if (selected == entry.name) starter = &entry;
  }
  if (!starter) {
    fprintf(stderr, "Unknown template '%s'. Run game init --list-templates.\n",
            selected.data());
    return 1;
  }
  const char* dir = cli.positional ? cli.positional : ".";

  CmdBuffer game_path(dir, "/game.lua");
  CmdBuffer kit_path(dir, "/kit.lua");
  const bool install_kit = selected != "blank" && !FileExists(game_path.str());
  if (install_kit && FileExists(kit_path.str())) {
    fprintf(stderr,
            "Existing kit.lua conflicts with the requested template.\n");
    return 1;
  }

  // Extract project name from directory.
  std::string_view dir_sv(dir);
  std::string_view project_name = Basename(dir_sv);
  if (project_name.empty() || project_name == "." || project_name == "/") {
    // Use current working directory name.
    char cwd[1024];
    if (!GetCwd(cwd, sizeof(cwd)).is_error()) {
      project_name = Basename(std::string_view(cwd));
    }
    if (project_name.empty()) project_name = "my-game";
  }

  // Create directory if needed.
  if (project_name.size() >= 256 ||
      project_name.find_first_of("\"\\\n\r\t") != std::string_view::npos) {
    fprintf(stderr, "Error: invalid project name.\n");
    return 1;
  }
  if (!DirectoryExists(dir) && MakeDir(dir).is_error()) {
    fprintf(stderr, "Error: cannot create directory '%s'.\n", dir);
    return 1;
  }

  // Write scaffold files, skipping any that already exist.
  FixedStringBuffer<256> name_buf(project_name);

  CmdBuffer conf_path(dir, "/conf.json");
  if (!WriteIfMissingF(conf_path.str(), templates::kConfJson, name_buf.str(),
                       name_buf.str()))
    return 1;

  CmdBuffer main_path(dir, "/main.lua");
  if (!WriteIfMissing(main_path.str(), templates::kMainLua)) return 1;

  if (install_kit && !WriteIfMissing(kit_path.str(), starter_kit)) return 1;
  if (!WriteIfMissing(game_path.str(), starter->script)) return 1;

  CmdBuffer luarc_path(dir, "/.luarc.json");
  if (!WriteIfMissing(luarc_path.str(), templates::kLuarcJson)) return 1;

  // Create definitions directory and generate stubs (always regenerated).
  CmdBuffer defs_dir(dir, "/definitions");
  if (!DirectoryExists(defs_dir.str()) && MakeDir(defs_dir.str()).is_error())
    return 1;

  CmdBuffer stubs_output(defs_dir.str(), "/game.lua");
  const char* stubs_argv[] = {"stubs", "--output", stubs_output.str()};
  if (CmdStubs({stubs_argv, 3}, allocator)) return 1;

  printf("Created new game project in '%s'.\n", dir);
  if (install_kit) printf("%s\n", starter->description);
  printf("\n  cd %s && game run\n", dir);
  if (install_kit) {
    printf(
        "  game run --headless --test --frames 180 --seed 42 --capture "
        "1,40,60\n");
  }
  printf("\n");
  return 0;
}

}  // namespace G
