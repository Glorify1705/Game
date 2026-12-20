#pragma once
#ifndef _GAME_CLI_METADATA_H
#define _GAME_CLI_METADATA_H

#include <charconv>
#include <string_view>

#include "array.h"

namespace G {

struct GameParameters;

// Describes a single CLI flag (e.g. --strip, -o/--output <dir>).
struct CliFlag {
  std::string_view long_name;  // e.g. "output" (without --)
  char short_name;             // e.g. 'o', or '\0' if none
  std::string_view arg_name;   // e.g. "dir" for value flags, "" for booleans
  std::string_view description;
};

// Describes a CLI subcommand.
struct CliCommand {
  std::string_view name;
  std::string_view summary;      // one-line for command listing
  std::string_view description;  // paragraph for detailed help
  std::string_view
      usage_suffix;  // part after "game <cmd>", e.g. "[dir] [-- args]"
  Slice<const CliFlag> flags;
  std::string_view extra_help;  // optional freeform text, "" if none
};

// Parsed command, borrowing strings from argv and the command metadata.
struct CliArgs {
  bool search = false;
  const char* positional = nullptr;
  Slice<const char*> forwarded;
  bool help = false;

  // Parse once, before any command side effects.
  bool Parse(Slice<const char*> args, GameParameters* parameters = nullptr);
  // Returns the option value, an empty string for switches, or fallback.
  const char* Get(std::string_view name, const char* fallback = nullptr) const;

 private:
  const CliCommand* command_ = nullptr;
  const char* values_[32] = {};
};

// Require a complete, in-range decimal value, without signs or whitespace.
template <typename T>
bool ParseUnsigned(std::string_view text, T* out) {
  if (text.empty() || text.front() < '0' || text.front() > '9') return false;
  const char* end = text.data() + text.size();
  auto result = std::from_chars(text.data(), end, *out);
  return result.ec == std::errc{} && result.ptr == end;
}

// Returns the static array of all CLI commands.
Slice<const CliCommand> GetCommands();

// Finds a command by name. Returns nullptr if not found.
const CliCommand* FindCommand(std::string_view name);

}  // namespace G

#endif  // _GAME_CLI_METADATA_H
