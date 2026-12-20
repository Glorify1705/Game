#include "stats.h"

#include <algorithm>
#include <limits>

#include "stringlib.h"

namespace G {
namespace {

// Half-millisecond bins through 128 ms, then logarithmic bins for stalls.
constexpr size_t kLinearBins = 256;

}  // namespace

Stats::Stats() {
  std::memset(this, 0, sizeof(Stats));
  min_ = std::numeric_limits<double>::max();
  max_ = std::numeric_limits<double>::lowest();
}

void Stats::AddSample(double sample) {
  samples_ += 1;
  sum_ += sample;
  min_ = std::min(min_, sample);
  max_ = std::max(max_, sample);
  const double prev_avg = avg_;
  avg_ = ((samples_ - 1) * prev_avg + sample) / samples_;
  // Welford's algorithm.
  m2n_ += (sample - prev_avg) * (sample - avg_);
  stdev2_ = m2n_ / samples_;
  const double ms = std::max(0.0, sample);
  size_t index =
      ms < kLinearBins * 0.5
          ? static_cast<size_t>(ms * 2)
          : kLinearBins +
                static_cast<size_t>(std::min(
                    31.0, std::floor(std::log2(ms / (kLinearBins * 0.5)))));
  buckets_[index]++;
}

double Stats::Percentile(double percentile) const {
  if (!samples_) return 0;
  const double rank = std::max(1.0, samples_ * percentile / 100.0);
  double sum = 0;
  for (size_t i = 0; i < buckets_.size(); ++i) {
    sum += buckets_[i];
    if (sum >= rank) {
      const double lower = i < kLinearBins
                               ? i * 0.5
                               : std::ldexp(kLinearBins * 0.5,
                                            static_cast<int>(i - kLinearBins));
      return std::clamp(lower, min_, max_);
    }
  }
  return max_;
}

void AppendToString(const Stats& stats, StringBuffer& sink) {
  if (stats.samples() > 1) {
    sink.Append(
        "min = ", stats.min(), " max = ", stats.max(), " avg = ", stats.avg(),
        " stdev = ", stats.stdev(), " p50 = ", stats.Percentile(50),
        " p90 = ", stats.Percentile(90), " p99 = ", stats.Percentile(99));
  }
}

}  // namespace G
