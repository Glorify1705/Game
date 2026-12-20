#include "cli_metadata.h"

#include <cstdio>

#include "constants.h"
#include "game_parameters.h"

namespace G {

namespace {

template <typename T, size_t N>
constexpr Slice<const T> Flags(const T (&arr)[N]) {
  return Slice<const T>(arr, N);
}

constexpr CliFlag kInitFlags[] = {
    {"template", 't', "name",
     "Starter game: blank (default), arena, platformer, arcade"},
    {"list-templates", '\0', "", "List the available starter games and exit"},
};

constexpr CliFlag kCheckFlags[] = {
    {"json", '\0', "", "Print a machine-readable diagnostic report"},
};

constexpr CliFlag kApiFlags[] = {
    {"json", '\0', "", "Print matching signatures and documentation as JSON"},
};

constexpr CliFlag kSetFlag = {
    "set", '\0', "name=value",
    "Override a number, boolean or JSON string (repeat for distinct names)"};

constexpr CliFlag kRunFlags[] = {
    kSetFlag,
    {"clean", '\0', "", "Delete cached database and repack from scratch"},
    {"no-hotreload", '\0', "", "Disable the file watcher"},
    {"test", '\0', "", "Run Game:test_inputs() with synthetic input"},
    {"scenario", '\0', "name", "Run Game.scenarios[name] (implies --test)"},
    {"frames", '\0', "N", "Run N fixed ticks (test deadline with --test)"},
    {"seed", '\0', "N", "Seed Lua math.random and default G.random streams"},
    {"capture", '\0', "list",
     "Capture PNGs at increasing frame numbers, e.g. 1,60"},
    {"output", 'o', "dir",
     "Write captures and results.json here (default: artifacts)"},
    {"no-vsync", '\0', "", "Disable vsync and automated frame delays"},
    {"headless", '\0', "",
     "Use offscreen GL and dummy audio (requires finite run)"},
};

constexpr CliFlag kSimulateFlags[] = {
    kSetFlag,
    {"sweep", '\0', "name=[values]",
     "Try each JSON array value (repeat to combine parameters)"},
    {"target", '\0', "metric=value",
     "Rank sweeps by distance from this metric mean"},
    {"scenario", '\0', "name", "Run a named scenario (default: test_inputs)"},
    {"seeds", '\0', "list",
     "Required unique seeds or inclusive ranges, e.g. 0,4-10"},
    {"frames", '\0', "N", "Required positive frame deadline for each test"},
    {"output", 'o', "dir", "Report directory (default: artifacts/simulation)"},
    {"timeout", '\0', "seconds",
     "Wall-clock limit per seed, including startup"},
    {"baseline", '\0', "file", "Compare against a previous summary.json"},
    {"json", '\0', "", "Print the summary as JSON"},
};

constexpr CliFlag kPackageFlags[] = {
    {"output", 'o', "dir", "Output directory (default: ./dist)"},
    {"name", '\0', "name", "Override binary name (default: from conf.json)"},
    {"engine-binary", '\0', "path",
     "Use a pre-built engine binary instead of self"},
    {"strip", '\0', "", "Strip debug symbols from the binary"},
    {"sfx", '\0', "", "Produce a self-extracting Windows .exe"},
    {"target", '\0', "target", "Package for native (default) or web"},
};

constexpr CliFlag kStubsFlags[] = {
    {"output", '\0', "path",
     "Output file path (default: definitions/game.lua)"},
};

constexpr CliFlag kConvertFlags[] = {
    {"output", 'o', "path", "Output file path (default: input with new ext)"},
    {"format", 'f', "fmt", "Output format (inferred from extension)"},
};

constexpr CliFlag kAtlasFlags[] = {
    {"output", 'o', "dir", "Output directory (default: current directory)"},
    {"name", '\0', "name", "Base name for output files (default: atlas)"},
    {"size", '\0', "WxH", "Atlas size (default 2048x2048, max 16 Mi pixels)"},
    {"padding", '\0', "px", "Pixels between sprites (default: 1)"},
    {"extrude", '\0', "px", "Extrude sprite edges by N pixels"},
    {"recursive", '\0', "", "Include images from subdirectories"},
};

constexpr Slice<const CliFlag> kNoFlags;

// clang-format off
constexpr CliCommand kCommands[] = {
    {"check",
     "Validate a project without running it",
     "Check configuration, Lua syntax, engine calls and literal asset references.",
     "[dir] [--json]",
     Flags(kCheckFlags),
     "Defaults to the current directory. Dynamic references require a playtest."},

    {"api",
     "Explore Lua libraries, types and signatures",
     "Browse a library or type, look up a member, or search names and documentation.",
     "[library | member | search <text>] [--json]",
     Flags(kApiFlags),
     "Examples:\n  game api physics\n  game api G.physics.apply_force\n"
     "  game api vec2:distance\n  game api search \"move toward\" --json"},

    {"init",
     "Create a new game project",
     "Creates a new game project with scaffold files.\n"
     "If no directory is given, uses the current directory.",
     "[dir] [--template <name>]",
     Flags(kInitFlags),
     "Creates:\n"
     "  conf.json            Window and project configuration\n"
     "  main.lua             Entry point\n"
     "  game.lua             Starter game module with init/update/draw\n"
     "  .luarc.json          LuaLS workspace config\n"
     "  definitions/game.lua LuaLS type stubs"},

    {"run",
     "Run a game with hot-reloading",
     "Runs the game in the given directory (default: current directory)\n"
     "with hot-reloading enabled.\n"
     "\n"
     "The asset database is cached in ~/.cache/game/ and managed\n"
     "automatically. Arguments after '--' are forwarded to the game.",
     "[dir] [options] [-- args]",
     Flags(kRunFlags),
     ""},

    {"simulate",
     "Playtest a scenario across multiple seeds",
     "Run headless tests sequentially and write per-seed reports and summary.json.",
     "[dir] --seeds <list> --frames <N> [options] [-- args]",
     Flags(kSimulateFlags),
     "Examples:\n  game simulate my-arena --scenario survival --seeds 1-20 --frames 240\n"
     "  game simulate my-arena --scenario balance --seeds 1-5 --frames 360 "
     "--sweep 'start_hp=[2,3,4]' --target survived=0.7"},

    {"clean",
     "Delete cached asset database",
     "Deletes the cached asset database for the given project directory\n"
     "(default: current directory). The cache is rebuilt automatically\n"
     "on the next 'game run'.",
     "[dir]",
     kNoFlags,
     ""},

    {"package",
     "Package a game for distribution",
     "Packages the game into a self-contained distributable.",
     "[directory] [options]",
     Flags(kPackageFlags),
     ""},

    {"stubs",
     "Generate LuaLS type stubs",
     "Generates LuaLS type stubs for IDE autocomplete.\n"
     "Does not require a running game window.",
     "[--output <path>]",
     Flags(kStubsFlags),
     ""},

    {"convert",
     "Convert assets between formats",
     "Converts assets to/from the engine's native formats.",
     "<input> [options]",
     Flags(kConvertFlags),
     "Supported conversions:\n"
     "  PNG, JPEG, BMP, GIF, TGA -> QOI  (image to engine format)\n"
     "  QOI -> PNG                       (engine format to portable)\n"
     "  WAV, OGG -> QOA                  (audio to engine format)\n"
     "  QOA -> WAV                       (engine format to portable)"},

    {"atlas",
     "Pack images into a texture atlas",
     "Packs loose images into a texture atlas with sprite metadata.\n"
     "Outputs a .qoi atlas image and a .sprites.json metadata file.\n"
     "\n"
     "Input formats: PNG, JPEG, BMP, GIF, TGA, QOI.",
     "<input-dir> [options]",
     Flags(kAtlasFlags),
     ""},

    {"version",
     "Print engine version",
     "Prints the engine version and exits.",
     "",
     kNoFlags,
     ""},

    {"help",
     "Show help for a command",
     "Shows help for a command.",
     "[command]",
     kNoFlags,
     ""},

    {"completions",
     "Generate shell completions or man page",
     "Outputs shell completions or a man page to stdout.\n"
     "Redirect the output to install it.",
     "{bash|zsh|man}",
     kNoFlags,
     ""},
};
// clang-format on

}  // namespace

Slice<const CliCommand> GetCommands() {
  return Slice<const CliCommand>(kCommands,
                                 sizeof(kCommands) / sizeof(kCommands[0]));
}

const CliCommand* FindCommand(std::string_view name) {
  auto commands = GetCommands();
  for (size_t i = 0; i < commands.size(); ++i) {
    if (commands[i].name == name) return &commands[i];
  }
  return nullptr;
}

const char* CliArgs::Get(std::string_view name, const char* fallback) const {
  for (size_t i = 0; i < command_->flags.size(); ++i) {
    if (command_->flags[i].long_name == name && values_[i]) return values_[i];
  }
  return fallback;
}

bool CliArgs::Parse(Slice<const char*> args, GameParameters* parameters) {
  *this = {};
  if (args.empty()) return false;
  command_ = FindCommand(args[0]);
  if (!command_ || command_->flags.size() > std::size(values_)) return false;
  auto fail = [&](const char* reason, const char* value) {
    fprintf(stderr, "game %s: %s '%s'. See 'game help %s'.\n", args[0], reason,
            value, args[0]);
    return false;
  };
  for (size_t i = 1; i < args.size(); ++i) {
    std::string_view arg = args[i];
    if (arg == "--" &&
        (command_->name == "run" || command_->name == "simulate")) {
      forwarded = {args.data() + i + 1, args.size() - i - 1};
      break;
    }
    if (arg == "--help" || arg == "-h") {
      help = true;
      continue;
    }
    if (arg.empty()) return fail("empty argument", args[i]);
    if (arg.front() != '-') {
      if (command_->name == "api" && !positional && !search &&
          arg == "search") {
        search = true;
        continue;
      }
      if (positional || command_->name == "stubs" ||
          command_->name == "version")
        return fail("unexpected argument", args[i]);
      if (arg.size() >= kMaxPathLength)
        return fail("argument too long", args[i]);
      positional = args[i];
      continue;
    }
    const auto equal = arg.find('=');
    const auto key = arg.substr(0, equal);
    size_t j = 0;
    for (; j < command_->flags.size(); ++j) {
      const auto& flag = command_->flags[j];
      if ((key.substr(0, 2) == "--" && key.substr(2) == flag.long_name) ||
          (arg.size() == 2 && arg[1] == flag.short_name))
        break;
    }
    if (j == command_->flags.size()) return fail("unknown option", args[i]);
    const auto& flag = command_->flags[j];
    if (values_[j] && flag.long_name != "set" && flag.long_name != "sweep")
      return fail("duplicate option", args[i]);
    const char* option = args[i];
    if (flag.arg_name.empty()) {
      if (equal != std::string_view::npos)
        return fail("unexpected value for", option);
      values_[j] = "";
      continue;
    }
    if (equal != std::string_view::npos) {
      values_[j] = option + equal + 1;
    } else {
      if (i + 1 == args.size() || args[i + 1][0] == '-')
        return fail("missing value for", option);
      values_[j] = args[++i];
    }
    std::string_view value(values_[j]);
    if (value.empty()) return fail("empty value for", option);
    if (value.size() >= kMaxPathLength && flag.long_name != "capture" &&
        flag.long_name != "seeds")
      return fail("value too long for", option);
    if (flag.long_name == "set" || flag.long_name == "sweep") {
      if (!parameters ||
          !parameters->Add(values_[j], flag.long_name == "sweep"))
        return false;
    }
    if (flag.long_name == "name" &&
        (value == "." || value == ".." ||
         value.find_first_of("/\\") != std::string_view::npos ||
         value.size() + 24 >= kMaxPathLength))
      return fail("expected a short file name for", option);
  }
  return true;
}

}  // namespace G
