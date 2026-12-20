#include <cstdio>
#include <cstring>
#include <string_view>

#include "cli.h"
#include "cli_metadata.h"
#include "platform.h"
#include "stringlib.h"

namespace G {

namespace {

// Deletes every file in the blob cache directory, then the directory itself.
void RemoveBlobsDir(const char* blobs_dir) {
  if (!DirectoryExists(blobs_dir)) return;
  auto result = IterateDirectory(
      blobs_dir,
      [](const DirEntry& entry, void* ud) {
        CmdBuffer path(static_cast<const char*>(ud), "/", entry.name);
        remove(path.str());
      },
      const_cast<char*>(blobs_dir));
  if (result.is_error()) {
    fprintf(stderr, "Warning: could not enumerate '%s'\n", blobs_dir);
    return;
  }
  remove(blobs_dir);
  printf("Deleted %s\n", blobs_dir);
}

}  // namespace

int CmdClean(Slice<const char*> args, Allocator*) {
  CliArgs cli;
  if (!cli.Parse(args)) return 1;
  if (cli.help) return CmdHelp("game", args[0]);
  const char* source_directory = cli.positional ? cli.positional : ".";

  if (!DirectoryExists(source_directory)) {
    fprintf(stderr, "Error: directory '%s' does not exist.\n",
            source_directory);
    return 1;
  }

  char cache_dir[1024];
  ComputeCacheDir(source_directory, cache_dir, sizeof(cache_dir));

  CmdBuffer db_path(cache_dir, "/assets.sqlite3");

  if (FileExists(db_path.str())) {
    remove(db_path.str());
    printf("Deleted %s\n", db_path.str());
  } else {
    printf("No cached database for '%s'\n", source_directory);
  }

  CmdBuffer blobs_dir(cache_dir, "/blobs");
  RemoveBlobsDir(blobs_dir.str());
  return 0;
}

}  // namespace G
