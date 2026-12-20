#include "lua_effects.h"

#include <algorithm>
#include <cmath>

#include "renderer.h"

namespace G {

// Owned by the Lua VM. Sampling and drawing require no heap allocations.
struct EffectTrail {
  struct Sample {
    FVec2 position;
    float age;
  };
  static constexpr size_t kCapacity = 64;
  Sample points[kCapacity];
  size_t first = 0;
  size_t count = 0;
  float lifetime = 0;

  Sample& At(size_t i) { return points[(first + i) % kCapacity]; }

  void DropOldest() {
    first = (first + 1) % kCapacity;
    --count;
  }

  void Update(float dt, const FVec2* position) {
    for (size_t i = 0; i < count; ++i) At(i).age += dt;
    while (count && At(0).age >= lifetime) DropOldest();
    if (!position) return;
    if (count && At(count - 1).position == *position) {
      At(count - 1).age = 0;
      return;
    }
    if (count == kCapacity) DropOldest();
    At(count) = {*position, 0};
    ++count;
  }
};

namespace {

float Number(lua_State* state, int index) {
  const float value = luaL_checknumber(state, index);
  if (!std::isfinite(value))
    luaL_argerror(state, index, "expected a finite number");
  return value;
}

float Positive(lua_State* state, int index) {
  const float value = Number(state, index);
  if (value <= 0) luaL_argerror(state, index, "expected a positive number");
  return value;
}

float Range(lua_State* state, int index, float maximum) {
  const float value = Number(state, index);
  if (value < 0 || value > maximum)
    luaL_argerror(state, index, "value outside effect range");
  return value;
}

Color Rgba(lua_State* state, int first) {
  return {static_cast<uint8_t>(Range(state, first, 255)),
          static_cast<uint8_t>(Range(state, first + 1, 255)),
          static_cast<uint8_t>(Range(state, first + 2, 255)),
          static_cast<uint8_t>(Range(state, first + 3, 255))};
}

uint8_t UnitByte(float value) {
  return static_cast<uint8_t>(std::round(value * 255));
}

// Restore the caller's shader, blend and tint. Validate Lua arguments before
// entering this scope because a Lua argument error can longjmp.
class EffectDraw {
 public:
  EffectDraw(lua_State* state, const char* program, Color color, BlendMode mode)
      : renderer(Registry<Renderer>::Retrieve(state)),
        batch_(Registry<BatchRenderer>::Retrieve(state)),
        shader_(batch_->GetCurrentShaderHandle()),
        blend_(batch_->GetCurrentBlendMode()),
        color_(renderer->SetColor(color)) {
    batch_->SetShaderProgram(program);
    batch_->SetActiveBlendMode(mode);
  }

  ~EffectDraw() {
    renderer->SetColor(color_);
    batch_->SetActiveBlendMode(blend_);
    if (shader_)
      batch_->SetShaderByHandle(shader_);
    else
      batch_->SetShaderProgram("pre_pass");
  }

  Renderer* renderer;

 private:
  BatchRenderer* batch_;
  uint32_t shader_;
  BlendMode blend_;
  Color color_;
};

int DrawCanvasEffect(lua_State* state, bool bloom) {
  const auto* canvas = AsUserdata<Canvas>(state, 1);
  auto* batch = Registry<BatchRenderer>::Retrieve(state);
  if (batch->IsActiveCanvas(*canvas)) {
    return luaL_argerror(state, 1, "cannot sample the current render target");
  }
  const FVec2 origin(Number(state, 2), Number(state, 3));
  const float amount = bloom ? Range(state, 4, 4) / 4 : Range(state, 4, 1);
  const float scale = lua_isnoneornil(state, 5) ? 1 : Positive(state, 5);
  const float threshold =
      bloom && !lua_isnoneornil(state, 6) ? Range(state, 6, 1) : 0.6f;
  if (bloom && amount == 0) return 0;
  const Color params{UnitByte(amount), UnitByte(threshold), 0, 255};
  EffectDraw draw(state, bloom ? "fx_bloom" : "fx_flash", params,
                  BLEND_PREMULTIPLIED);
  draw.renderer->SetCanvasTexture(*canvas);
  // Expand the glow past the source rectangle by the kernel radius.
  const float pad = bloom ? 2 : 0;
  const FVec2 uv(pad / canvas->width, pad / canvas->height);
  batch->PushQuad(
      origin - FVec(pad, pad) * scale,
      origin + FVec(canvas->width + pad, canvas->height + pad) * scale,
      FVec(-uv.x, 1 + uv.y), FVec(1 + uv.x, -uv.y), FVec(0, 0), 0);
  return 0;
}

int Transition(lua_State* state) {
  const auto style = GetLuaString(state, 1);
  if (style != "fade" && style != "wipe" && style != "curtain")
    return luaL_argerror(state, 1, "expected fade, wipe or curtain");
  const float coverage = Range(state, 2, 1);
  Color color = lua_gettop(state) > 2 ? Rgba(state, 3) : Color::Black();
  if (coverage == 0) return 0;
  if (style == "fade")
    color.a = static_cast<uint8_t>(std::round(color.a * coverage));
  EffectDraw draw(state, "pre_pass", color, BLEND_ALPHA);
  const auto size = Registry<BatchRenderer>::Retrieve(state)->TargetSize();
  const float width = size.x, height = size.y;
  const float edge =
      style == "fade" ? width
                      : width * coverage * (style == "curtain" ? 0.5f : 1.0f);
  draw.renderer->DrawRect(FVec(0, 0), FVec(edge, height), 0);
  if (style == "curtain")
    draw.renderer->DrawRect(FVec(width - edge, 0), FVec(width, height), 0);
  return 0;
}

int DrawTrail(lua_State* state) {
  auto* trail = AsUserdata<EffectTrail>(state, 1);
  const float half = Positive(state, 2) * 0.5f;
  Color color = Rgba(state, 3);
  if (trail->count < 2) return 0;
  EffectDraw draw(state, "pre_pass", color, BLEND_ALPHA);
  const float opacity = color.a;
  FVec2 left{}, right{};
  for (size_t i = 0; i < trail->count; ++i) {
    const auto& p = trail->At(i);
    const auto& prev = trail->At(i ? i - 1 : i);
    const auto& next = trail->At(std::min(i + 1, trail->count - 1));
    const auto tangent = next.position - prev.position;
    const float length = std::hypot(tangent.x, tangent.y);
    const float life = 1 - p.age / trail->lifetime;
    const auto normal =
        FVec(-tangent.y, tangent.x) * (half * life / std::max(0.0001f, length));
    const auto a = p.position + normal, b = p.position - normal;
    if (i > 0) {
      color.a = static_cast<uint8_t>(std::round(opacity * life));
      draw.renderer->SetColor(color);
      draw.renderer->DrawTriangle(left, right, a);
      draw.renderer->DrawTriangle(a, right, b);
    }
    left = a;
    right = b;
  }
  return 0;
}

constexpr luaL_Reg kTrailMethods[] = {
    {"update",
     [](lua_State* state) {
       auto* trail = AsUserdata<EffectTrail>(state, 1);
       const float dt = Number(state, 2);
       if (dt < 0) return luaL_argerror(state, 2, "dt must be nonnegative");
       if (lua_gettop(state) == 2) {
         trail->Update(dt, nullptr);
       } else {
         const FVec2 pos(Number(state, 3), Number(state, 4));
         trail->Update(dt, &pos);
       }
       lua_pushinteger(state, trail->count);
       return 1;
     }},
    {"clear",
     [](lua_State* state) {
       auto* trail = AsUserdata<EffectTrail>(state, 1);
       trail->count = trail->first = 0;
       return 0;
     }},
    {"draw", DrawTrail}};

const LuaApiFunction kEffects[] = {
    {"flash",
     "Draw a premultiplied canvas with a white hit flash, preserving its "
     "silhouette.",
     {{"canvas", "Source canvas", "canvas"},
      {"x", "Left", "number"},
      {"y", "Top", "number"},
      {"amount", "0 for original, 1 for white", "number"},
      {"scale?", "Positive zoom, default 1", "number"}},
     {},
     [](lua_State* state) { return DrawCanvasEffect(state, false); }},
    {"bloom",
     "Add a blurred glow from bright canvas pixels. Draw the source "
     "separately. Best for small layers.",
     {{"canvas", "Source canvas", "canvas"},
      {"x", "Left", "number"},
      {"y", "Top", "number"},
      {"strength", "Light gain from 0 to 4", "number"},
      {"scale?", "Positive zoom, default 1", "number"},
      {"threshold?", "Brightness cutoff from 0 to 1, default 0.6", "number"}},
     {},
     [](lua_State* state) { return DrawCanvasEffect(state, true); }},
    {"transition",
     "Draw a transition over the current target after detaching the camera. "
     "Omit RGBA for black.",
     {{"style", "fade, wipe or curtain", "string"},
      {"coverage", "0 for clear, 1 for covered", "number"},
      {"r?", "Red 0-255", "number"},
      {"g?", "Green 0-255", "number"},
      {"b?", "Blue 0-255", "number"},
      {"a?", "Alpha 0-255", "number"}},
     {},
     Transition},
    {"new_trail",
     "Create a tapered motion trail retaining the latest 64 distinct samples.",
     {{"lifetime", "Positive lifetime in seconds", "number"}},
     {{"trail", "Trail object", "effect_trail"}},
     [](lua_State* state) {
       const float lifetime = Positive(state, 1);
       NewUserdata<EffectTrail>(state)->lifetime = lifetime;
       return 1;
     }}};

}  // namespace

void AddEffectsLibrary(Lua* lua) {
  LOAD_METATABLE(lua, "effect_trail", kTrailMethods);
  lua->AddLibrary("effects", kEffects);
}

LuaLibraryDef GetEffectsLibraryDef() {
  static const LuaLibraryDef::Library libs[] = {
      {"effects", kEffects, std::size(kEffects)}};
  static const LuaUserdataMethod methods[] = {
      {"update",
       "Advance by seconds and optionally append a point. Omit both "
       "coordinates to decay.",
       {{"dt", "Elapsed seconds", "number"},
        {"x?", "X position", "number"},
        {"y?", "Y position", "number"}},
       {{"count", "Live samples", "integer"}}},
      {"draw",
       "Draw a fading ribbon with the current transform.",
       {{"width", "Head width in pixels", "number"},
        {"r", "Red", "number"},
        {"g", "Green", "number"},
        {"b", "Blue", "number"},
        {"a", "Alpha", "number"}},
       {}},
      {"clear", "Discard all samples.", {}, {}}};
  static const LuaUserdataType types[] = {{"effect_trail", "effect_trail",
                                           "A motion trail", nullptr, 0,
                                           methods, std::size(methods)}};
  return {libs, std::size(libs), types, std::size(types)};
}

}  // namespace G
