// Resolve the scene on a coarse grid and retain a finer, still snapped
// sample for high-contrast strokes. Film frames use the finer grid throughout.
uniform float columns;
uniform float rows;
uniform float detailScale;
uniform float film;

vec4 effect(vec4 tint, sampler2D tex, vec2 st, vec2 screen) {
    vec2 grid = vec2(columns, rows);
    vec2 cell = floor(st * grid);
    vec2 uv = (cell + 0.5) / grid;
    const vec3 luma = vec3(.26, .62, .12);
    vec3 color = texture(tex, uv).rgb;
    if (detailScale > 1.) {
        vec2 fineGrid = grid * detailScale;
        vec2 fineUV = (floor(st * fineGrid) + .5) / fineGrid;
        vec3 detail = texture(tex, fineUV).rgb;
        float delta = abs(dot(detail - color, luma));
        // Short strokes and the gaps between letters need both sides of the edge.
        color = mix(color, detail, .90 * smoothstep(.035, .19, delta));
    }

    float light = dot(color, luma);
    color = mix(vec3(light), color, 1.08);
    color += mix(vec3(-.012, -.008, .024), vec3(.025, .01, -.014), light);

    // A stable 2x2 Bayer pattern for metal, sky and other gradients.
    vec2 parity = mod(cell, 2.);
    float rank = 2. * abs(parity.x - parity.y) + parity.y;
    float bias = (rank - 1.5) * mix(.17, .10, film);
    vec3 levels = mix(vec3(20., 24., 22.), vec3(32., 36., 34.), film);
    return vec4(floor(clamp(color, 0., 1.) * levels + .5 + bias) / levels, 1.);
}
