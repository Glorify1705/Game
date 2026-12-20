#include "shaders.h"

#include "units.h"

namespace G {
namespace {

constexpr std::string_view kPrePassVertexShader = R"(

    layout (location = 0) in vec3 input_position;
    layout (location = 1) in vec2 input_tex_coord;
    layout (location = 2) in vec2 origin;
    layout (location = 3) in float angle;
    layout (location = 4) in vec4 color;
        
    uniform mat4x4 projection;
    uniform mat4x4 transform;    
    uniform vec4 global_color;

    out vec2 tex_coord;
    out vec4 out_color;
    out vec2 screen_coord;

    void main() {
        vec2 p = input_position.xy;
        if (angle != 0.0) {
            float c = cos(angle), s = sin(angle);
            p = origin + mat2(c, s, -s, c) * (p - origin);
        }
        gl_Position = projection * (transform * vec4(p, input_position.z, 1.0));
        tex_coord = input_tex_coord;
        out_color = global_color * (color / 255.0);
        screen_coord = input_position.xy;
    }
  )";

constexpr std::string_view kPrePassFragmentShader = R"(
    out vec4 frag_color;

    in vec2 tex_coord;
    in vec4 out_color;
    in vec2 screen_coord;

    uniform sampler2D tex;

    void main() {
        vec4 color = texture(tex, tex_coord) * out_color;
        frag_color = color;
    }
  )";

// Effects pass parameters as vertex colors, so successive draws can have
// different strengths even when the renderer submits them in one batch.
constexpr std::string_view kFlashFragmentShader = R"(
    in vec2 tex_coord;
    in vec4 out_color;
    uniform sampler2D tex;
    out vec4 frag_color;

    void main() {
        vec4 src = texture(tex, tex_coord);
        frag_color = vec4(mix(src.rgb, vec3(src.a), out_color.r), src.a);
    }
  )";

// A small bright-pass convolution for local light sources. Outside the
// canvas sample transparent black, even for clamp-to-edge textures.
constexpr std::string_view kBloomFragmentShader = R"(
    in vec2 tex_coord;
    in vec4 out_color;
    uniform sampler2D tex;
    out vec4 frag_color;

    void main() {
        vec2 texel = 1.0 / vec2(textureSize(tex, 0));
        vec3 sum = vec3(0.0);
        const float weights[5] = float[5](1.0, 4.0, 6.0, 4.0, 1.0);
        for (int j = 0; j < 5; ++j) {
            for (int i = 0; i < 5; ++i) {
                vec2 uv = tex_coord + vec2(i - 2, j - 2) * texel;
                vec3 rgb = texture(tex, uv).rgb;
                if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThan(uv, vec2(1.0)))) {
                    float peak = max(rgb.r, max(rgb.g, rgb.b));
                    float bright = max(peak - out_color.g, 0.0) / max(peak, 0.001);
                    sum += rgb * bright * weights[i] * weights[j];
                }
            }
        }
        // Premultiplied blending with zero alpha adds light without
        // changing the coverage of the destination.
        frag_color = vec4(sum * (out_color.r * 4.0 / 256.0), 0.0);
    }
  )";

constexpr std::string_view kParticleVertexShader = R"(

    // Per-vertex: static unit quad.
    layout (location = 0) in vec2 input_position;
    layout (location = 1) in vec2 input_tex_coord;

    // Per-instance: one per particle (divisor = 1).
    layout (location = 2) in vec2 instance_pos;
    layout (location = 3) in float instance_size;
    layout (location = 4) in float instance_angle;
    layout (location = 5) in vec4 instance_color;

    uniform mat4x4 projection;
    uniform mat4x4 transform;
    uniform vec4 global_color;

    out vec2 tex_coord;
    out vec4 out_color;
    out vec2 screen_coord;

    void main() {
        float c = cos(instance_angle);
        float s = sin(instance_angle);
        vec2 rotated = vec2(
            input_position.x * c - input_position.y * s,
            input_position.x * s + input_position.y * c
        );
        vec2 world_pos = instance_pos + rotated * instance_size * 2.0;
        gl_Position = projection * transform * vec4(world_pos, 0.0, 1.0);
        tex_coord = input_tex_coord;
        out_color = global_color * instance_color;
        screen_coord = world_pos;
    }
  )";

constexpr std::string_view kPostPassVertexShader = R"(
  layout (location = 0) in vec2 input_position;
  layout (location = 1) in vec2 input_tex_coord;

  out vec2 tex_coord;

  void main()
  {
      gl_Position = vec4(input_position.x, input_position.y, 0.0, 1.0); 
      tex_coord = input_tex_coord;
  }  
  )";

constexpr std::string_view kPostPassFragmentShader = R"(
  out vec4 frag_color;

  in vec2 tex_coord;

  uniform sampler2D screen_texture;

  void main() {
      frag_color = texture(screen_texture, tex_coord);
  }
)";

// SDF fragment shader for distance-field text rendering.
//
// Convert the atlas footprint to SDF units per screen pixel. Unlike
// differentiating the sampled distance, this stays stable on narrow strokes.
constexpr std::string_view kSDFFragmentShader = R"(
    out vec4 frag_color;

    in vec2 tex_coord;
    in vec4 out_color;

    uniform sampler2D tex;
    uniform float u_weight;
    uniform float u_bevel;
    uniform float u_outline_thickness;
    uniform vec4 u_outline_color;

    void main() {
        vec2 atlas = vec2(textureSize(tex, 0));
        vec2 dx = dFdx(tex_coord);
        vec2 dy = dFdy(tex_coord);
        // Match kOnEdge / kPadding in renderer.cc.
        const float edge = 128.0 / 255.0;
        float pixel = max(0.0001, max(length(dx * atlas), length(dy * atlas)) * edge / 6.0);
        // At small sizes preserve stems that would land between pixel centers.
        float threshold = edge - min(0.1 * pixel, 0.04);
        // Positive weight expands stems. Stay inside the atlas padding.
        if (u_weight != 0.0)
            threshold = clamp(threshold - u_weight * pixel, min(threshold, 0.25 * pixel), 0.95);
        // Four subpixel samples retain small counters and diagonal strokes.
        vec2 a = (dx + dy) * 0.25;
        vec2 b = (dx - dy) * 0.25;
        vec4 dist = vec4(texture(tex, tex_coord + a).r,
                         texture(tex, tex_coord - a).r,
                         texture(tex, tex_coord + b).r,
                         texture(tex, tex_coord - b).r);
        vec4 coverage = clamp((dist - threshold) / pixel * 2.0 + 0.5, 0.0, 1.0);
        float fill = dot(coverage, vec4(0.25)) * out_color.a;
        vec3 face = out_color.rgb;
        if (u_bevel > 0.0) {
            // Window Y increases upwards. The +b sample is down and right.
            float slope = clamp((dist.z - dist.w) / pixel * 1.4, -1.0, 1.0);
            float depth = (dot(dist, vec4(0.25)) - threshold) / pixel;
            float light = slope * u_bevel * (1.0 - smoothstep(0.0, 1.6, depth));
            face = mix(face, light > 0.0 ? vec3(1.0) : vec3(0.0), abs(light));
        }
        if (u_outline_thickness <= 0.0) {
            frag_color = vec4(face, fill);
            return;
        }
        float border = max(threshold - pixel * u_outline_thickness, 0.25 * pixel);
        vec4 outer = clamp((dist - border) / pixel * 2.0 + 0.5, 0.0, 1.0);
        float ring = dot(max(outer - coverage, vec4(0.0)), vec4(0.25)) * u_outline_color.a;
        float alpha = fill + ring;
        // The standard blend mode expects straight RGB and applies alpha once.
        frag_color = vec4((face * fill + u_outline_color.rgb * ring)
                          / max(alpha, 0.00001), alpha);
    }
  )";

// GLSL version prelude prepended to every shader at compile time. Desktop
// targets OpenGL 4.1 core; the web target compiles the same sources as
// GLSL ES 3.00 for WebGL2, which additionally requires a default float
// precision in fragment shaders.
#ifdef GAME_WEB
constexpr std::string_view kShaderPrelude =
    "#version 300 es\nprecision highp float;\n";
#else
constexpr std::string_view kShaderPrelude = "#version 410 core\n";
#endif

constexpr std::string_view kFragmentShaderPreamble = R"(

  out vec4 frag_color;

  in vec2 tex_coord;
  in vec2 screen_coord;
  in vec4 out_color;

  uniform sampler2D tex;
  uniform vec2 g_ScreenSize;
  uniform float g_Time;

  #line 1
)";

constexpr std::string_view kFragmentShaderPostamble = R"(
  void main() {
      frag_color = effect(out_color, tex, tex_coord, screen_coord);
  }
)";

int GetLineNumber(std::string_view err) {
  auto beg = err.find('(');
  auto end = err.find(')');
  int l = 0;
  for (size_t i = beg + 1; i < end; ++i) {
    l = 10 * l + (err[i] - '0');
  }
  return l;
}

}  // namespace

Shaders::Shaders(Allocator* allocator)
    : allocator_(allocator),
      compiled_shaders_(allocator),
      compiled_programs_(allocator),
      gl_shader_handles_(128, allocator),
      gl_program_handles_(128, allocator) {
  // Ensure we have the basic shaders available.
  MUST(Compile(DbAssets::ShaderType::kVertex, "pre_pass.vert",
               kPrePassVertexShader, kUseCache));
  MUST(Compile(DbAssets::ShaderType::kFragment, "pre_pass.frag",
               kPrePassFragmentShader, kUseCache));
  MUST(Link("pre_pass", "pre_pass.vert", "pre_pass.frag", kUseCache));
  MUST(Compile(DbAssets::ShaderType::kFragment, "fx_flash.frag",
               kFlashFragmentShader, kUseCache));
  MUST(Link("fx_flash", "pre_pass.vert", "fx_flash.frag", kUseCache));
  MUST(Compile(DbAssets::ShaderType::kFragment, "fx_bloom.frag",
               kBloomFragmentShader, kUseCache));
  MUST(Link("fx_bloom", "pre_pass.vert", "fx_bloom.frag", kUseCache));
  MUST(Compile(DbAssets::ShaderType::kFragment, "sdf.frag", kSDFFragmentShader,
               kUseCache));
  MUST(Link("sdf", "pre_pass.vert", "sdf.frag", kUseCache));
  MUST(Compile(DbAssets::ShaderType::kVertex, "post_pass.vert",
               kPostPassVertexShader, kUseCache));
  MUST(Compile(DbAssets::ShaderType::kFragment, "post_pass.frag",
               kPostPassFragmentShader, kUseCache));
  MUST(Link("post_pass", "post_pass.vert", "post_pass.frag", kUseCache));
  MUST(Compile(DbAssets::ShaderType::kVertex, "particle.vert",
               kParticleVertexShader, kUseCache));
  MUST(Link("particle", "particle.vert", "pre_pass.frag", kUseCache));
}

Shaders::~Shaders() {
  for (GLuint handle : gl_shader_handles_) {
    glDeleteShader(handle);
  }
  for (GLuint handle : gl_program_handles_) {
    glDeleteProgram(handle);
  }
}

ErrorOr<void> Shaders::Compile(DbAssets::ShaderType type, std::string_view name,
                               std::string_view glsl, UseCache use_cache) {
  GLuint shader_idx;
  if (compiled_shaders_.Lookup(name, &shader_idx)) {
    if (use_cache == UseCache::kUseCache) {
      LOG("Ignoring already processed shader ", name);
      return {};
    } else {
      glDeleteShader(shader_idx);
    }
  }
  const GLuint shader_type = type == DbAssets::ShaderType::kVertex
                                 ? GL_VERTEX_SHADER
                                 : GL_FRAGMENT_SHADER;
  const GLuint shader = glCreateShader(shader_type);
  CHECK(shader != 0, "Could not compile shader ", name);
  const char* sources[] = {kShaderPrelude.data(), glsl.data()};
  const GLint sizes[] = {static_cast<GLint>(kShaderPrelude.size()),
                         static_cast<GLint>(glsl.size())};
  OPENGL_CALL(glShaderSource(shader, 2, sources, sizes));
  OPENGL_CALL(glCompileShader(shader), "Compiling shader ", name, ": ", glsl);
  int success;
  glGetShaderiv(shader, GL_COMPILE_STATUS, &success);
  if (!success) {
    char info_log[512] = {0};
    glGetShaderInfoLog(shader, sizeof(info_log), nullptr, info_log);
    LOG("Shader compilation failed for ", name, " at line ",
        GetLineNumber(info_log), ": ", info_log);
    return Error::Message("Shader compilation failed");
  }
  LOG("Compiled ",
      (type == DbAssets::ShaderType::kVertex ? "vertex" : "fragment"),
      " shader ", name, " with id ", shader);
  gl_shader_handles_.Push(shader);
  compiled_shaders_.Insert(name, shader);
  return {};
}

ErrorOr<void> Shaders::Load(const DbAssets::Shader& shader) {
  ArenaAllocator scratch(allocator_, Kilobytes(64));
  const size_t total_size = kFragmentShaderPreamble.size() + shader.size +
                            kFragmentShaderPostamble.size() + 1;
  auto* buf = reinterpret_cast<char*>(scratch.Alloc(total_size, /*align=*/1));
  StringBuffer code(buf, total_size);
  code.Append(kFragmentShaderPreamble);
  code.Append(std::string_view(reinterpret_cast<const char*>(shader.contents),
                               shader.size));
  code.Append(kFragmentShaderPostamble);
  TRY(Compile(shader.type, shader.name, code.view(), kForceCompile));
  std::string_view program_name = shader.name;
  CHECK(ConsumeSuffix(&program_name, ".frag"),
        " cannot hot reload vertex shaders yet.");
  TRY(Link(program_name, "pre_pass.vert", shader.name, kForceCompile));
  return {};
}

ErrorOr<void> Shaders::Link(std::string_view name,
                            std::string_view vertex_shader,
                            std::string_view fragment_shader,
                            UseCache use_cache) {
  GLuint program_id;
  if (compiled_programs_.Lookup(name, &program_id)) {
    if (use_cache == UseCache::kUseCache) {
      return {};
    } else {
      glDeleteProgram(program_id);
    }
  }
  GLuint shader_program = glCreateProgram();
  GLuint vertex, fragment;
  if (!compiled_shaders_.Lookup(vertex_shader, &vertex)) {
    LOG("Could not find vertex shader ", vertex_shader);
    return Error::Message("Could not find vertex shader");
  }
  if (!compiled_shaders_.Lookup(fragment_shader, &fragment)) {
    LOG("Could not find fragment shader ", fragment_shader);
    return Error::Message("Could not find fragment shader");
  }
  CHECK(shader_program != 0, "Could not link shaders into ", name);
  OPENGL_CALL(glAttachShader(shader_program, vertex));
  OPENGL_CALL(glAttachShader(shader_program, fragment));
#ifndef GAME_WEB
  // Not present in GLES3: the single `out vec4` defaults to location 0.
  glBindFragDataLocation(shader_program, 0, "frag_color");
#endif
  glLinkProgram(shader_program);
  int success;
  OPENGL_CALL(glGetProgramiv(shader_program, GL_LINK_STATUS, &success));
  if (!success) {
    char info_log[512] = {0};
    glGetProgramInfoLog(shader_program, sizeof(info_log), nullptr, info_log);
    LOG("Could not link shaders into ", name, ": ", info_log);
    return Error::Message("Shader linking failed");
  }
  LOG("Linked program ", name, " with id ", shader_program,
      " from vertex shader ", vertex, " (", vertex_shader,
      ") and fragment shader ", fragment, " (", fragment_shader, ")");
  gl_program_handles_.Push(shader_program);
  compiled_programs_.Insert(name, shader_program);
  return {};
}

void Shaders::UseProgram(std::string_view program) {
  GLuint program_id;
  CHECK(compiled_programs_.Lookup(program, &program_id),
        " could not find program ", program);
  current_program_ = program_id;
  current_program_name_ = program.data();
  OPENGL_CALL(glUseProgram(current_program_));
}

}  // namespace G
