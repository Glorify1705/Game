#include <SDL3/SDL.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <string_view>

#include "cli.h"
#include "cli_metadata.h"
#include "constants.h"
#include "defer.h"
#include "game_parameters.h"
#include "json_alc.h"
#include "platform.h"
#include "stringlib.h"

namespace G {
namespace {

using Text = std::string_view;
constexpr size_t kMaxSeeds = 10000;

bool ParseSeeds(Text list, DynArray<uint32_t>* seeds) {
  while (true) {
    const auto comma = list.find(',');
    Text item = list.substr(0, comma);
    const auto dash = item.find('-');
    uint32_t first, last;
    if (!ParseUnsigned(item.substr(0, dash), &first)) return false;
    last = first;
    if (dash != Text::npos && !ParseUnsigned(item.substr(dash + 1), &last))
      return false;
    if (last < first || uint64_t(last) - first + 1 > kMaxSeeds - seeds->size())
      return false;
    for (uint64_t seed = first; seed <= last; ++seed)
      seeds->Push(static_cast<uint32_t>(seed));
    if (comma == Text::npos) break;
    list.remove_prefix(comma + 1);
  }
  std::sort(seeds->begin(), seeds->end());
  return std::adjacent_find(seeds->begin(), seeds->end()) == seeds->end();
}

// A fresh process isolates SDL, SQLite and the engine's process-lifetime arena.
// Pass argv directly so game arguments and paths never go through a shell.
int Play(const char* exe, const CliArgs& cli, const GameParameters& parameters,
         const char* directory, uint32_t seed, const char* output,
         uint32_t timeout) {
  CmdBuffer path(output, "/run.log");
  auto* log = SDL_IOFromFile(path.str(), "wb");
  if (!log) return -1;
  DEFER([log] { SDL_CloseIO(log); });
  CmdBuffer seed_arg("--seed=", seed);
  CmdBuffer output_arg("--output=", output);
  CmdBuffer scenario_arg("--scenario=", cli.Get("scenario", ""));
  DynArray<const char*> args(SystemAllocator::Instance());
  const char* fixed[] = {exe,
                         "run",
                         directory,
                         "--headless",
                         "--test",
                         "--frames",
                         cli.Get("frames"),
                         seed_arg.str(),
                         output_arg.str()};
  args.Insert(fixed, std::size(fixed));
  if (cli.Get("scenario")) args.Push(scenario_arg.str());
  for (const auto& entry : MakeSlice(parameters.entries)) {
    args.Push("--set");
    args.Push(entry.Argument());
  }
  args.Push("--");
  for (const char* arg : cli.forwarded) args.Push(arg);
  args.Push(nullptr);
  auto props = SDL_CreateProperties();
  if (!props) return -1;
  DEFER([props] { SDL_DestroyProperties(props); });
  if (!SDL_SetPointerProperty(props, SDL_PROP_PROCESS_CREATE_ARGS_POINTER,
                              args.data()) ||
      !SDL_SetNumberProperty(props, SDL_PROP_PROCESS_CREATE_STDOUT_NUMBER,
                             SDL_PROCESS_STDIO_REDIRECT) ||
      !SDL_SetPointerProperty(props, SDL_PROP_PROCESS_CREATE_STDOUT_POINTER,
                              log) ||
      !SDL_SetBooleanProperty(
          props, SDL_PROP_PROCESS_CREATE_STDERR_TO_STDOUT_BOOLEAN, true))
    return -1;
  auto* child = SDL_CreateProcessWithProperties(props);
  if (!child) return -1;
  DEFER([child] { SDL_DestroyProcess(child); });
  int code = -1;
  if (timeout) {
    const auto start = SDL_GetTicks();
    while (!SDL_WaitProcess(child, false, &code)) {
      if (SDL_GetTicks() - start >= uint64_t(timeout) * 1000) {
        if (!SDL_KillProcess(child, true)) return -1;
        SDL_WaitProcess(child, true, nullptr);
        return 124;
      }
      SDL_Delay(10);
    }
  } else if (!SDL_WaitProcess(child, true, &code)) {
    return -1;
  }
  return code;
}

bool Matches(yyjson_val* obj, const char* key, uint32_t number) {
  auto* value = yyjson_obj_get(obj, key);
  return yyjson_is_uint(value) && yyjson_get_uint(value) == number;
}

bool ValidMetrics(yyjson_val* metrics) {
  if (!metrics) return true;
  if (!yyjson_is_obj(metrics)) return false;
  size_t i, n;
  yyjson_val *key, *value;
  yyjson_obj_foreach(metrics, i, n, key, value) {
    if (!yyjson_is_num(value) || !std::isfinite(yyjson_get_num(value)))
      return false;
  }
  return true;
}

bool ValidBaseline(yyjson_val* root, const DynArray<uint32_t>& seeds,
                   uint32_t frames, const char* scenario) {
  auto* runs = yyjson_obj_get(root, "runs");
  auto* name = yyjson_obj_get(root, "scenario");
  if (!Matches(root, "frame_limit", frames) ||
      yyjson_arr_size(runs) != seeds.size() ||
      (scenario ? !yyjson_equals_str(name, scenario) : !yyjson_is_null(name)))
    return false;
  size_t i, n;
  yyjson_val* run;
  yyjson_arr_foreach(runs, i, n, run) {
    auto* status = yyjson_obj_get(run, "status");
    if (!Matches(run, "seed", seeds[i]) || !yyjson_is_str(status) ||
        !yyjson_is_int(yyjson_obj_get(run, "exit_code")) ||
        yyjson_equals_str(status, "passed") != Matches(run, "exit_code", 0) ||
        !ValidMetrics(yyjson_obj_get(run, "metrics")))
      return false;
  }
  return true;
}

struct Metric {
  Text name;
  size_t count;
  double min, max;
  long double mean;
};

struct Metrics {
  Allocator* memory;
  DynArray<Metric> values;
  explicit Metrics(Allocator* allocator)
      : memory(allocator), values(allocator) {}

  void Add(Text name, long double value) {
    for (auto& m : values) {
      if (m.name != name) continue;
      m.min = std::min(m.min, double(value));
      m.max = std::max(m.max, double(value));
      m.mean += (value - m.mean) / ++m.count;
      return;
    }
    values.Push({memory->StrDup(name), 1, double(value), double(value), value});
  }

  void Write(yyjson_mut_doc* doc, yyjson_mut_val* parent, bool print) {
    auto* obj = yyjson_mut_obj_add_obj(doc, parent, "metrics");
    for (const auto& m : values) {
      auto* stats = yyjson_mut_obj(doc);
      yyjson_mut_obj_add(
          obj, yyjson_mut_strncpy(doc, m.name.data(), m.name.size()), stats);
      yyjson_mut_obj_add_uint(doc, stats, "count", m.count);
      yyjson_mut_obj_add_real(doc, stats, "min", m.min);
      yyjson_mut_obj_add_real(doc, stats, "mean", double(m.mean));
      yyjson_mut_obj_add_real(doc, stats, "max", m.max);
      if (print)
        printf("  %.*s  mean %.6g  min %.6g  max %.6g  (n=%zu)\n",
               int(m.name.size()), m.name.data(), double(m.mean), m.min, m.max,
               m.count);
    }
  }
};

bool Save(yyjson_mut_doc* doc, const char* path, bool json_stdout) {
  char* json =
      yyjson_mut_write(doc, YYJSON_WRITE_ALLOW_INVALID_UNICODE, nullptr);
  DEFER([json] { std::free(json); });
  if (!json || WriteFile(path, json).is_error()) {
    fprintf(stderr, "Could not write %s\n", path);
    return false;
  }
  if (json_stdout) puts(json);
  return true;
}

struct Target {
  Text metric;
  double value = 0;
  size_t combinations = 1;

  bool Parse(const char* raw, const GameParameters& parameters, size_t seeds) {
    Text spec = raw;
    auto equal = spec.find('=');
    if (!equal || equal == Text::npos) return false;
    metric = spec.substr(0, equal);
    yyjson_val number{};
    auto* end =
        yyjson_read_number(raw + equal + 1, &number, 0, nullptr, nullptr);
    if (!end || *end || !std::isfinite(yyjson_get_num(&number))) return false;
    value = yyjson_get_num(&number);
    for (const auto& entry : MakeSlice(parameters.entries)) {
      size_t count = yyjson_arr_size(yyjson_doc_get_root(entry.value));
      if (!count) continue;
      if (count > kMaxSeeds / seeds / combinations) return false;
      combinations *= count;
    }
    return true;
  }
};

struct Simulation {
  const CliArgs& cli;
  Slice<uint32_t> seeds;
  uint32_t frames, timeout;
  const char* exe;
  const char* directory;
  const char* scenario;
  yyjson_val* prior;
  Allocator* allocator;

  bool Batch(const GameParameters& parameters, const char* output,
             yyjson_mut_doc* doc, bool standalone) const;
  int Sweep(GameParameters& parameters, const char* output,
            const Target& target, bool print) const;
};

// All candidates and ordinary simulations use the same seed runner and report.
bool Simulation::Batch(const GameParameters& parameters, const char* output,
                       yyjson_mut_doc* doc, bool standalone) const {
  const bool detail = standalone && !cli.Get("json");
  auto* root = yyjson_mut_obj(doc);
  yyjson_mut_doc_set_root(doc, root);
  parameters.Write(doc, root);
  if (scenario)
    yyjson_mut_obj_add_str(doc, root, "scenario", scenario);
  else
    yyjson_mut_obj_add_null(doc, root, "scenario");
  yyjson_mut_obj_add_uint(doc, root, "frame_limit", frames);
  if (timeout) yyjson_mut_obj_add_uint(doc, root, "timeout_seconds", timeout);
  auto* runs = yyjson_mut_obj_add_arr(doc, root, "runs");
  yyjson_arr_iter old_iter =
      yyjson_arr_iter_with(yyjson_obj_get(prior, "runs"));
  Metrics metrics(allocator), changes(allocator);
  size_t passed = 0, old_passed = 0, paired = 0;
  for (uint32_t seed : seeds) {
    // Never consume a stale result if the child crashes before writing one.
    CmdBuffer folder("seed-", seed);
    CmdBuffer path(output, "/", folder.view());
    for (unsigned attempt = 2; DirectoryExists(path.str()); ++attempt) {
      folder.Clear();
      folder.Append("seed-", seed, "-", attempt);
      path.Clear();
      path.Append(output, "/", folder.view());
    }
    int code =
        MakeDir(path.str()).is_error()
            ? -1
            : Play(exe, cli, parameters, directory, seed, path.str(), timeout);
    if (code < 0)
      fprintf(stderr, "Cannot run seed %u: %s\n", seed, SDL_GetError());
    CmdBuffer file(path.view(), "/results.json");
    auto* result = yyjson_read_file(file.str(), 0, nullptr, nullptr);
    DEFER([result] {
      if (result) yyjson_doc_free(result);
    });
    auto* report = result ? yyjson_doc_get_root(result) : nullptr;
    auto* values = yyjson_obj_get(report, "metrics");
    auto* status = yyjson_obj_get(report, "status");
    bool valid = code >= 0 && Matches(report, "seed", seed) &&
                 Matches(report, "exit_code", code) && yyjson_is_str(status) &&
                 yyjson_equals_str(status, "passed") == (code == 0) &&
                 yyjson_is_uint(yyjson_obj_get(report, "frames")) &&
                 ValidMetrics(values);
    if (!valid && code == 0) code = 1;
    auto* run = yyjson_mut_arr_add_obj(doc, runs);
    yyjson_mut_obj_add_uint(doc, run, "seed", seed);
    yyjson_mut_obj_add_strncpy(doc, run, "directory", folder.str(),
                               folder.view().size());
    yyjson_mut_obj_add_int(doc, run, "exit_code", code);
    const char* state = valid         ? yyjson_get_str(status)
                        : code == 124 ? "wall_timeout"
                                      : "run_error";
    yyjson_mut_obj_add_strcpy(doc, run, "status", state);
    if (valid) {
      yyjson_mut_obj_add_uint(
          doc, run, "frames",
          yyjson_get_uint(yyjson_obj_get(report, "frames")));
      if (values)
        yyjson_mut_obj_add_val(doc, run, "metrics",
                               yyjson_val_mut_copy(doc, values));
    }
    if (detail) {
      printf("Seed %u  %s  %s\n", seed, state, path.str());
      fflush(stdout);
    }
    auto* old_run = prior ? yyjson_arr_iter_next(&old_iter) : nullptr;
    bool was_ok = Matches(old_run, "exit_code", 0);
    if (was_ok) ++old_passed;
    if (code != 0) continue;
    ++passed;
    if (was_ok) ++paired;
    size_t i, n;
    yyjson_val *key, *value;
    yyjson_obj_foreach(values, i, n, key, value) {
      Text name = YyjsonStrView(key);
      double sample = yyjson_get_num(value);
      metrics.Add(name, sample);
      if (!was_ok) continue;
      auto* old = yyjson_obj_getn(yyjson_obj_get(old_run, "metrics"),
                                  name.data(), name.size());
      if (old) {
        double delta = sample - yyjson_get_num(old);
        if (std::isfinite(delta))
          changes.Add(name, delta);
        else
          fprintf(stderr, "Skipping out-of-range metric delta for seed %u.\n",
                  seed);
      }
    }
  }
  yyjson_mut_obj_add_uint(doc, root, "total", seeds.size());
  yyjson_mut_obj_add_uint(doc, root, "passed", passed);
  yyjson_mut_obj_add_uint(doc, root, "failed", seeds.size() - passed);
  yyjson_mut_obj_add_real(doc, root, "pass_rate",
                          double(passed) / seeds.size());
  if (detail) printf("%zu/%zu passed\n", passed, seeds.size());
  metrics.Write(doc, root, detail);
  if (prior) {
    auto* comparison = yyjson_mut_obj_add_obj(doc, root, "comparison");
    if (auto* overrides = yyjson_obj_get(prior, "overrides");
        yyjson_is_obj(overrides))
      yyjson_mut_obj_add_val(doc, comparison, "baseline_overrides",
                             yyjson_val_mut_copy(doc, overrides));
    yyjson_mut_obj_add_uint(doc, comparison, "paired", paired);
    double delta = (double(passed) - old_passed) / seeds.size();
    yyjson_mut_obj_add_real(doc, comparison, "pass_rate_delta", delta);
    if (detail)
      printf("Change from baseline (%zu paired), pass rate %+.2f pp\n", paired,
             100 * delta);
    changes.Write(doc, comparison, detail);
  }
  CmdBuffer path(output, "/summary.json");
  return Save(doc, path.str(), standalone && cli.Get("json"));
}

int Simulation::Sweep(GameParameters& parameters, const char* output,
                      const Target& target, bool print) const {
  auto* doc = yyjson_mut_doc_new(nullptr);
  if (!doc) return 1;
  DEFER([doc] { yyjson_mut_doc_free(doc); });
  auto* root = yyjson_mut_obj(doc);
  yyjson_mut_doc_set_root(doc, root);
  if (scenario)
    yyjson_mut_obj_add_str(doc, root, "scenario", scenario);
  else
    yyjson_mut_obj_add_null(doc, root, "scenario");
  yyjson_mut_obj_add_uint(doc, root, "frame_limit", frames);
  auto* list = yyjson_mut_obj_add_arr(doc, root, "seeds");
  for (auto seed : seeds) yyjson_mut_arr_add_uint(doc, list, seed);
  yyjson_mut_obj_add_strn(doc, root, "metric", target.metric.data(),
                          target.metric.size());
  yyjson_mut_obj_add_real(doc, root, "target", target.value);
  yyjson_mut_obj_add_uint(doc, root, "combinations", target.combinations);
  auto* ranking = yyjson_mut_obj_add_arr(doc, root, "ranking");
  auto* excluded = yyjson_mut_obj_add_arr(doc, root, "excluded");
  struct Candidate {
    size_t index;
    double error;
    yyjson_mut_val* row;
  };
  DynArray<Candidate> eligible(target.combinations, allocator);
  size_t next = 1;
  for (size_t i = 0; i < target.combinations; ++i) {
    CmdBuffer folder, path;
    do {
      folder.Clear();
      folder.Append("trial-", next++);
      path.Clear();
      path.Append(output, "/", folder.view());
    } while (DirectoryExists(path.str()));
    if (!parameters.Select(i) || MakeDir(path.str()).is_error() ||
        !DirectoryExists(path.str())) {
      fprintf(stderr, "Cannot prepare sweep trial %zu in %s.\n", i + 1,
              path.str());
      return 1;
    }
    auto* batch = yyjson_mut_doc_new(nullptr);
    if (!batch) return 1;
    DEFER([batch] { yyjson_mut_doc_free(batch); });
    if (!Batch(parameters, path.str(), batch, false)) return 1;
    auto* summary = yyjson_mut_doc_get_root(batch);
    auto* row = yyjson_mut_obj(doc);
    parameters.Write(doc, row);
    yyjson_mut_obj_add_strcpy(doc, row, "directory", folder.str());
    size_t passed = yyjson_mut_get_uint(yyjson_mut_obj_get(summary, "passed"));
    yyjson_mut_obj_add_uint(doc, row, "passed", passed);
    auto* metrics = yyjson_mut_obj_get(summary, "metrics");
    auto* stats = yyjson_mut_obj_getn(metrics, target.metric.data(),
                                      target.metric.size());
    size_t samples = yyjson_mut_get_uint(yyjson_mut_obj_get(stats, "count"));
    yyjson_mut_obj_add_uint(doc, row, "samples", samples);
    double mean = yyjson_mut_get_num(yyjson_mut_obj_get(stats, "mean"));
    double error = std::abs(mean - target.value);
    const char* reason = nullptr;
    if (passed != seeds.size())
      reason = "failed_run";
    else if (samples != seeds.size())
      reason = "missing_metric";
    else if (!std::isfinite(error))
      reason = "out_of_range";
    if (reason) {
      yyjson_mut_obj_add_str(doc, row, "reason", reason);
      yyjson_mut_arr_append(excluded, row);
    } else {
      yyjson_mut_obj_add_real(doc, row, "mean", mean);
      yyjson_mut_obj_add_real(doc, row, "error", error);
      eligible.Push({i, error, row});
    }
    if (print) {
      printf("[%zu/%zu] %s  ", i + 1, target.combinations, folder.str());
      if (reason)
        printf("excluded (%s)\n", reason);
      else
        printf("mean %.6g  error %.6g\n", mean, error);
      fflush(stdout);
    }
  }
  std::sort(eligible.begin(), eligible.end(),
            [](const Candidate& a, const Candidate& b) {
              return a.error == b.error ? a.index < b.index : a.error < b.error;
            });
  for (auto& candidate : eligible)
    yyjson_mut_arr_append(ranking, candidate.row);
  CmdBuffer report(output, "/sweep.json");
  if (!Save(doc, report.str(), !print)) return 1;
  if (print) {
    printf("%zu of %zu combinations ranked for %s\n", eligible.size(),
           target.combinations, cli.Get("target"));
    for (const auto& candidate : eligible) {
      auto* row = candidate.row;
      char* settings = yyjson_mut_val_write(
          yyjson_mut_obj_get(row, "overrides"), 0, nullptr);
      printf("  %s  mean %.6g  error %.6g  %s\n",
             yyjson_mut_get_str(yyjson_mut_obj_get(row, "directory")),
             yyjson_mut_get_num(yyjson_mut_obj_get(row, "mean")),
             candidate.error, settings ? settings : "");
      std::free(settings);
    }
    printf("Sweep written to %s\n", report.str());
  }
  return eligible.size() == target.combinations ? 0 : 1;
}

}  // namespace

int CmdSimulate(Slice<const char*> args, Allocator* allocator) {
  CliArgs cli;
  GameParameters parameters(allocator);
  if (!cli.Parse(args, &parameters)) return 1;
  if (cli.help) return CmdHelp("game", "simulate");
  DynArray<uint32_t> seeds(allocator);
  uint32_t frames;
  if (!ParseSeeds(cli.Get("seeds", ""), &seeds) ||
      !ParseUnsigned(cli.Get("frames", ""), &frames) || !frames) {
    fprintf(stderr,
            "Expected --seeds with 1 to %zu unique uint32 seeds (e.g. 0,2-5) "
            "and a positive --frames limit.\n",
            kMaxSeeds);
    return 1;
  }
  uint32_t timeout = 0;
  if (cli.Get("timeout") &&
      (!ParseUnsigned(cli.Get("timeout"), &timeout) || !timeout)) {
    fprintf(stderr, "Expected positive seconds for --timeout.\n");
    return 1;
  }
  const char* directory = cli.positional ? cli.positional : ".";
  const char* output = cli.Get("output", "artifacts/simulation");
  const char* scenario = cli.Get("scenario");
  bool print = !cli.Get("json");
  const bool sweep = cli.Get("sweep") != nullptr;
  Target target;
  if (sweep != (cli.Get("target") != nullptr) ||
      (sweep && !target.Parse(cli.Get("target"), parameters, seeds.size()))) {
    fprintf(stderr,
            "Use --sweep 'name=[values]' with --target metric=number and at "
            "most %zu total seed runs.\n",
            kMaxSeeds);
    return 1;
  }
  if (!FileExists(CmdBuffer(directory, "/conf.json").str()) ||
      Text(output).size() + (sweep ? 72 : 48) >= kMaxPathLength) {
    fprintf(stderr, "Missing project conf.json or output path too long.\n");
    return 1;
  }
  CmdBuffer summary(output, "/summary.json");
  const char* baseline = cli.Get("baseline");
  if (!sweep && baseline && FileExists(summary.str())) {
    FixedStringBuffer<4096> source(AbsolutePath(baseline));
    if (source.view() == AbsolutePath(summary.str())) {
      fprintf(stderr,
              "Choose a different --output to preserve the baseline.\n");
      return 1;
    }
  }
  auto* previous =
      baseline ? yyjson_read_file(baseline, 0, nullptr, nullptr) : nullptr;
  DEFER([previous] {
    if (previous) yyjson_doc_free(previous);
  });
  auto* prior = previous ? yyjson_doc_get_root(previous) : nullptr;
  if (baseline && !ValidBaseline(prior, seeds, frames, scenario)) {
    fprintf(stderr,
            "Expected a valid baseline summary with matching scenario, seeds "
            "and frame limit.\n");
    return 1;
  }
  char exe[4096];
  if (GetExePath(exe, sizeof(exe)).is_error() || MakeDirs(output).is_error() ||
      !DirectoryExists(output)) {
    fprintf(stderr,
            "Cannot locate game executable or create simulation output.\n");
    return 1;
  }

  Simulation simulation{cli,       MakeSlice(seeds), frames, timeout,  exe,
                        directory, scenario,         prior,  allocator};
  if (sweep) return simulation.Sweep(parameters, output, target, print);
  auto* doc = yyjson_mut_doc_new(nullptr);
  if (!doc) return 1;
  DEFER([doc] { yyjson_mut_doc_free(doc); });
  if (!simulation.Batch(parameters, output, doc, true)) return 1;
  if (print) printf("Summary written to %s\n", summary.str());
  return yyjson_mut_get_uint(
             yyjson_mut_obj_get(yyjson_mut_doc_get_root(doc), "failed"))
             ? 1
             : 0;
}

}  // namespace G
