#include "game_parameters.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>

#include "libraries/yyjson.h"

namespace G {

GameParameters::~GameParameters() {
  for (auto& entry : entries) yyjson_doc_free(entry.value);
}

GameParameters::Entry* GameParameters::Find(std::string_view name) {
  for (auto& entry : entries)
    if (entry.name == name) return &entry;
  return nullptr;
}

namespace {
bool Scalar(yyjson_val* value) {
  return yyjson_is_bool(value) || yyjson_is_str(value) ||
         (yyjson_is_num(value) && std::isfinite(yyjson_get_num(value)));
}

bool ValidChoices(yyjson_val* array) {
  auto* first = yyjson_arr_get_first(array);
  if (!Scalar(first)) return false;
  size_t i, n;
  yyjson_val* item;
  yyjson_arr_foreach(array, i, n, item) {
    if (!Scalar(item) || yyjson_get_type(item) != yyjson_get_type(first))
      return false;
    for (size_t j = 0; j < i; ++j) {
      auto* other = yyjson_arr_get(array, j);
      if (yyjson_is_num(item) ? yyjson_get_num(item) == yyjson_get_num(other)
                              : yyjson_equals(item, other))
        return false;
    }
  }
  return true;
}
}  // namespace

bool GameParameters::Add(const char* argument, bool sweep) {
  std::string_view text(argument);
  const auto equal = text.find('=');
  auto name = text.substr(0, equal);
  constexpr auto allowed =
      "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789";
  if (equal == text.npos || name.empty() ||
      (name.front() >= '0' && name.front() <= '9') ||
      name.find_first_not_of(allowed) != name.npos) {
    fprintf(stderr,
            "Expected NAME=VALUE with an identifier such as start_hp.\n");
    return false;
  }
  if (Find(name)) {
    fprintf(stderr, "Duplicate parameter '%.*s'.\n", int(name.size()),
            name.data());
    return false;
  }
  auto input = text.substr(equal + 1);
  auto* doc = yyjson_read(input.data(), input.size(), 0);
  auto* value = doc ? yyjson_doc_get_root(doc) : nullptr;
  if (sweep ? !ValidChoices(value) : !Scalar(value)) {
    if (doc) yyjson_doc_free(doc);
    if (sweep)
      fprintf(stderr,
              "Expected a nonempty JSON array of distinct scalars of one type "
              "for --sweep %.*s.\n",
              int(name.size()), name.data());
    else
      fprintf(
          stderr,
          "Expected a finite number, boolean or JSON string for --set %.*s.\n",
          int(name.size()), name.data());
    return false;
  }
  entries.Push({argument, name, doc});
  return true;
}

bool GameParameters::Select(size_t index) {
  for (size_t i = entries.size(); i > 0; --i) {
    auto& entry = entries[i - 1];
    auto* choices = yyjson_doc_get_root(entry.value);
    const auto count = yyjson_arr_size(choices);
    if (!count) continue;
    entry.selected = yyjson_arr_get(choices, index % count);
    index /= count;
    char* json = yyjson_val_write(entry.selected, 0, nullptr);
    if (!json) return false;
    int n = snprintf(entry.option, sizeof(entry.option), "%.*s=%s",
                     int(entry.name.size()), entry.name.data(), json);
    std::free(json);
    if (n < 0 || size_t(n) >= sizeof(entry.option)) return false;
  }
  return index == 0;
}

bool GameParameters::CheckUsage() {
  bool ok = true;
  for (const auto& entry : entries) {
    if (entry.used) continue;
    fprintf(stderr,
            "Unused --set parameter '%.*s'. Check G.system.param calls.\n",
            int(entry.name.size()), entry.name.data());
    ok = false;
  }
  return ok;
}

void GameParameters::Write(yyjson_mut_doc* doc, yyjson_mut_val* root) const {
  if (entries.empty()) return;
  auto* obj = yyjson_mut_obj_add_obj(doc, root, "overrides");
  for (const auto& entry : MakeSlice(entries)) {
    auto* key = yyjson_mut_strncpy(doc, entry.name.data(), entry.name.size());
    yyjson_mut_obj_add(
        obj, key,
        yyjson_val_mut_copy(doc, entry.selected
                                     ? entry.selected
                                     : yyjson_doc_get_root(entry.value)));
  }
}

}  // namespace G
