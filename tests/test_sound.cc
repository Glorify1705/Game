#include "gtest/gtest.h"
#include "sdl_init.h"
#include "sound.h"

namespace G {

TEST(MasterLimiter, RespectsVolumeBeforeDetectingPeaks) {
  MasterLimiter limiter;
  float samples[] = {-1.5f, 0.5f, 0.25f, -1.0f};
  limiter.Process(samples, 2, 2, 0.25f);
  EXPECT_FLOAT_EQ(samples[0], -0.375f);
  EXPECT_FLOAT_EQ(samples[1], 0.125f);
  EXPECT_FLOAT_EQ(samples[2], 0.0625f);
  EXPECT_FLOAT_EQ(samples[3], -0.25f);
}

TEST(MasterLimiter, CatchesStackedHitsAndLinksStereo) {
  MasterLimiter limiter;
  float samples[] = {0.5f, -2.0f, 8.0f, 4.0f};
  limiter.Process(samples, 2, 2, 2.0f);
  EXPECT_FLOAT_EQ(samples[0], MasterLimiter::kCeiling / 4);
  EXPECT_FLOAT_EQ(samples[1], -MasterLimiter::kCeiling);
  EXPECT_FLOAT_EQ(samples[2], MasterLimiter::kCeiling);
  EXPECT_FLOAT_EQ(samples[3], MasterLimiter::kCeiling / 2);
}

TEST(MasterLimiter, HoldsAcrossCallbacksThenRecoversWithoutBoosting) {
  MasterLimiter limiter;
  float hit = 2.0f;
  limiter.Process(&hit, 1, 1, 1.0f);
  float last = 0.0f;
  for (int i = 0; i < 2 * kAudioSampleRate; ++i) {
    float quiet = 0.2f;
    limiter.Process(&quiet, 1, 1, 1.0f);
    if (i < kAudioSampleRate / 100) EXPECT_FLOAT_EQ(quiet, 0.05f);
    if (i == kAudioSampleRate / 10) EXPECT_NEAR(quiet, 0.13f, 0.01f);
    ASSERT_GE(quiet, last);
    ASSERT_LE(quiet, 0.2f);
    last = quiet;
  }
  EXPECT_FLOAT_EQ(last, 0.2f);
}

}  // namespace G
