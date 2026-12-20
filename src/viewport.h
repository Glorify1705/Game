#pragma once
#ifndef _GAME_VIEWPORT_H
#define _GAME_VIEWPORT_H

#include <algorithm>
#include <cmath>

#include "vec.h"

namespace G {

// SDL reports pointer positions in window units and GL draws in framebuffer
// pixels. Use the same rounded rectangle for presentation and picking.
struct ViewportMapping {
  IVec2 offset = IVec2::Zero();  // Top-left in framebuffer pixels.
  IVec2 size = IVec2::Zero();
  IVec2 pixels = IVec2::Zero();
  FVec2 window = FVec2::Zero();
  FVec2 origin = FVec2::Zero();  // Top-left in SDL window units.
  FVec2 scale = FVec(1, 1);      // Window units per game unit.

  ViewportMapping() = default;
  ViewportMapping(FVec2 win, FVec2 game, IVec2 framebuffer)
      : pixels(framebuffer), window(win) {
    if (win.x <= 0 || win.y <= 0 || game.x <= 0 || game.y <= 0 ||
        pixels.x <= 0 || pixels.y <= 0)
      return;
    const double fit =
        std::min(double(pixels.x) / game.x, double(pixels.y) / game.y);
    size = IVec(std::max(1, int(std::round(game.x * fit))),
                std::max(1, int(std::round(game.y * fit))));
    offset = IVec((pixels.x - size.x) / 2, (pixels.y - size.y) / 2);
    origin = FVec(offset.x * win.x / pixels.x, offset.y * win.y / pixels.y);
    scale = FVec(size.x * win.x / pixels.x / game.x,
                 size.y * win.y / pixels.y / game.y);
  }

  FVec2 ToGameDelta(FVec2 delta) const {
    return FVec(delta.x / scale.x, delta.y / scale.y);
  }
  FVec2 ToGame(FVec2 p) const { return ToGameDelta(p - origin); }
  FVec2 ToWindow(FVec2 p) const {
    return origin + FVec(p.x * scale.x, p.y * scale.y);
  }
};

}  // namespace G
#endif  // _GAME_VIEWPORT_H
