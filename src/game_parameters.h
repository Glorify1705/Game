#pragma once
#ifndef GAME_PARAMETERS_H
#define GAME_PARAMETERS_H

#include <string_view>

#include "array.h"
#include "constants.h"

struct yyjson_doc;
struct yyjson_val;
struct yyjson_mut_doc;
struct yyjson_mut_val;

namespace G {

// Owned by the CLI for the duration of run or simulate. Retain the original
// argument for subprocesses and the parsed scalar for Lua and JSON reports.
struct GameParameters {
  struct Entry {
    const char* argument;
    std::string_view name;
    yyjson_doc* value;
    bool used = false;
    yyjson_val* selected = nullptr;
    char option[kMaxPathLength] = {};
    const char* Argument() const { return selected ? option : argument; }
  };
  DynArray<Entry> entries;
  explicit GameParameters(Allocator* allocator) : entries(allocator) {}
  ~GameParameters();

  bool Add(const char* argument, bool sweep = false);
  // Select one combination in declaration order, last axis varying fastest.
  bool Select(size_t index);
  Entry* Find(std::string_view name);
  bool CheckUsage();
  void Write(yyjson_mut_doc* doc, yyjson_mut_val* root) const;
};

}  // namespace G
#endif
