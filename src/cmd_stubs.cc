#include <cstdio>
#include <cstring>
#include <string_view>

#include "cli.h"
#include "cli_metadata.h"
#include "lua_stubs.h"
#include "platform.h"

namespace G {

int CmdStubs(Slice<const char*> args, Allocator* /*allocator*/) {
  CliArgs cli;
  if (!cli.Parse(args)) return 1;
  if (cli.help) return CmdHelp("game", args[0]);
  const char* output = cli.Get("output", "definitions/game.lua");

  // Ensure the parent directory exists.
  if (const char* slash = strrchr(output, '/')) {
    char parent[1024];
    size_t len = slash - output;
    if (len >= sizeof(parent)) {
      fprintf(stderr, "Error: output directory too long.\n");
      return 1;
    }
    memcpy(parent, output, len);
    parent[len] = '\0';
    if (len && MakeDirs(parent).is_error()) {
      fprintf(stderr, "Error: cannot create directory '%s'.\n", parent);
      return 1;
    }
  }

  const auto defs = LuaLibraries();
  if (!WriteLuaLSStubs(output, defs.data(), defs.size())) {
    fprintf(stderr, "Error: could not write '%s'.\n", output);
    return 1;
  }
  printf("Wrote LuaLS stubs to %s\n", output);
  return 0;
}

}  // namespace G
