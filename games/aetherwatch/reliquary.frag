// The vault. Distances are in metres, with the altar at the origin.
uniform float reel;
const vec3 amber = vec3(1.0, .46, .12);
const vec3 ice = vec3(.13, .87, 1.);
mat2 spin(float a) { return mat2(cos(a), sin(a), -sin(a), cos(a)); }
float hash(vec2 v) {
    vec3 p = fract(vec3(v.xyx) * .1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}
float valueNoise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3. - 2. * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
               mix(hash(i + vec2(0, 1)), hash(i + 1.), f.x), f.y);
}
float cloud(vec2 p) {
    return .54 * valueNoise(p) + .27 * valueNoise(p * 2.16) + .13 * valueNoise(p * 4.7) +
           .06 * valueNoise(p * 9.7);
}
float box(vec3 p, vec3 halfSize) {
    vec3 q = abs(p) - halfSize;
    // Chamfered edges catch narrow highlights.
    return max(max(q.x, max(q.y, q.z)),
               .7071 * (max(q.x + q.y, max(q.y + q.z, q.z + q.x)) + .029));
}
vec2 closer(vec2 a, float d, float m) { return d < a.x ? vec2(d, m) : a; }
vec2 vault(vec3 p) {
    vec2 d = vec2(p.y, 1.);
    // Fluted pillars, with stepped bases and hanging standards.
    vec3 c = vec3(abs(p.x) - 3.6, p.y, mod(p.z + 2., 4.) - 2.);
    float radius = length(c.xz);
    d = closer(d, radius - .48 - .045 * cos(12. * atan(c.z, c.x + .0001)), 2.);
    d = closer(d, max(radius - .73, c.y - .37), 3.);
    d = closer(d, max(radius - .59, abs(c.y - .55) - .1), 3.);
    if (reel >= 6.) {
        vec3 flag = c + vec3(1.34, 0., 0.);
        float tip = 1.1 + 4. * (1. - smoothstep(6., 8., reel)) + abs(flag.x) * .64;
        float fold = .08 * sin(9. * flag.x + flag.y + reel * 3.);
        d = closer(d, max(abs(flag.x) - .73, max(tip - p.y, abs(flag.z - fold) - .04)), 6.);
    }
    // Onyx tomb, gold bands, stepped lid and inset lozenge.
    vec3 q = abs(p);
    d = closer(d, box(p, vec3(1.53, .16, 2.26)), 2.);
    d = closer(d, box(p, vec3(1.27, .32, 2.05)), 3.);
    d = closer(d, box(p, vec3(1.08, 1.03, 1.86)), 2.);
    d = closer(d, box(p - vec3(0, .94, 0), vec3(1.23, .079, 2.)), 3.);
    d = closer(d, box(p - vec3(0, 1.067, 0), vec3(1.17, .06, 1.93)), 2.);
    d = closer(d, box(q - vec3(.88, .62, 1.87), vec3(.059, .34, .036)), 3.);
    d = closer(d, abs(p.x) * .81 + abs(p.y - .63) * .55 + abs(p.z - 1.88) * .4 - .145, 4.);
    d = closer(d, max(abs(length(p.xz) - .71) - .04, abs(p.y - 1.13) - .02), 3.);
    // Rows of votive candles.
    vec3 v = vec3(q.x - 1.8, p.y, mod(p.z + .4, .8) - .4);
    float h = .19 + .29 * hash(vec2(floor((p.z + .4) / .8), sign(p.x)));
    d = closer(d, max(length(v.xz) - .079, p.y - h), 3.);
    d = closer(d, length((v - vec3(0, h + .09, 0)) * vec3(1., .5, 1.)) - .05, 5.);
    // Suspended seed crystal and the League's gimballed induction coils.
    vec3 a = p - vec3(0, 2.33 + .08 * sin(2. * reel), 0);
    a.xz = spin(reel * .73) * a.xz;
    d = closer(d, (abs(a.x) + abs(a.z) + abs(a.y) * .47 - .26) * .66, 4.);
    if (reel >= 12.) {
        a.xy = spin(reel * .58) * a.xy;
        d = closer(d, max(abs(length(a.xy) - .94) - .065, abs(a.z) - .065), 3.);
        a.yz = spin(reel * 1.13) * a.yz;
        float tooth = .041 * step(0., cos(32. * atan(a.y, a.x + .0001)));
        d = closer(d, max(abs(length(a.xy) - 1.27) - .084 - tooth, abs(a.z) - .082), 3.);
        d = closer(d, max(abs(length(a.xy) - 1.27) - .023, abs(a.z) - .09), 5.);
    }
    return d;
}
// Project dust into successive planes perpendicular to the nave. Stop at
// the first surface so the far shafts disappear behind the columns.
vec3 air(vec3 eye, vec3 ray, float t, float power) {
    vec3 haze = vec3(0.);
    for (int i = 0; i < 9; i++) {
        float z = 2. * float(i) - 5.;
        if (ray.z > -.01) break;
        float travel = (z - eye.z) / ray.z;
        if (travel < .5 || travel > t) continue;
        vec2 q = eye.xy + travel * ray.xy;
        float shaft = abs(q.x - .56 * q.y + 1.5 + .48 * sin(z));
        float sun = exp(-shaft * shaft * 2.) * (.4 + valueNoise(q * 2. + reel * .23));
        haze += vec3(.043, .063, .105) * sun;
        vec2 dust = q * 3. + vec2(z * 5. + sin(z + reel * .54) * .45, -.46 * reel);
        vec2 id = floor(dust);
        vec2 r = fract(dust) - .2 - .6 * vec2(hash(id), hash(id + 4.));
        float d = dot(r, r);
        float lit = smoothstep(.79, 1., hash(id + 12.)) * (.3 + sun + power);
        haze += mix(amber, ice, power) * lit * .00054 / (d + .00055);
    }
    return haze;
}
vec3 chamber(vec3 eye, vec3 ray, float power) {
    float t = .05, aura = 0., fire = 0.;
    vec2 hit;
    for (int i = 0; i < 88; i++) {
        vec3 p = eye + t * ray;
        hit = vault(p);
        float r = length(p.xz);
        float beam = max(r - .09 * power, 1.13 - p.y);
        if (power > 0. && r < .7) {
            vec2 arc = p.xz - spin(5. * p.y - reel * 8.) *
                                  vec2(.23 + .075 * sin(p.y * 14. + reel * 9.), 0.);
            aura += power * hit.x * .011 / (.003 + dot(arc, arc));
        }
        aura += hit.x * (.099 / (.18 + dot(p - vec3(0, 2.33, 0), p - vec3(0, 2.33, 0))) +
                         power * .018 / (.016 + beam * beam));
        if (hit.y == 5.) fire += hit.x * .006 / (.005 + hit.x * hit.x);
        if (hit.x < .002 * t || t > 27.) break;
        t += hit.x * .84;
    }
    vec3 p = eye + t * ray;
    vec3 fog = mix(vec3(.068, .048, .14), vec3(.37, .46, .71), max(0., ray.y + .45));
    vec3 col = fog;
    if (t < 27. && hit.x < .002 * t) {
        vec2 e = vec2(.004, 0.);
        vec3 n =
            normalize(vec3(vault(p + e.xyy).x, vault(p + e.yxy).x, vault(p + e.yyx).x) - hit.x);
        // Anchor the veins and relief in the stone, independent of the camera.
        vec2 uv = p.xy + vec2(.64, .82) * p.z;
        float grain = cloud(uv * 3.);
        float veins = abs(sin(7. * uv.y + grain * 17. + uv.x * 3.));
        float patina = valueNoise(uv * 39.);
        vec3 bump = vec3(patina, valueNoise(uv * 36.), grain) - .5;
        float brass = hit.y == 3. ? 1. : 0.;
        vec3 base = vec3(.115, .116, .196) * (.52 + 1.05 * grain);
        base += vec3(.103, .085, .083) * (1. - smoothstep(.0, .16, veins));
        if (hit.y == 1.) {
            vec2 tile = abs(fract(p.xz) - .5);
            float seam = max(tile.x, tile.y);
            base *= .27 + .67 * (1. - smoothstep(.46, .499, seam));
            if (abs(abs(p.x) - 1.39) < .027 || abs(abs(p.x) - 1.52) < .013) brass = 1.;
        }
        if (hit.y == 2. && abs(p.z - 1.86) < .035 && p.y > .32 && p.y < .87) {
            vec2 panel = vec2(p.x, p.y - .61);
            float carving = abs(panel.y) + .072 * cos(panel.x * 26.);
            if (abs(carving - .117) < .022 || abs(length(panel) - .224) < .021) brass = 1.;
        }
        if (hit.y == 2. && abs(p.y - 1.127) < .025) {
            float radius = length(p.xz);
            float spoke = cos(36. * atan(p.z, p.x + .0001));
            if (abs(radius - .86) < .024 || abs(radius - .58) < .066 && spoke > .5) brass = 1.;
        }
        if (hit.y == 6.) {
            vec2 f = vec2(abs(p.x) - 2.26, p.y - 3.);
            float trim = min(abs(abs(f.x) - .63), abs(length(f) - .4));
            if (trim < .036 || abs(trim - .064) < .008 || abs(f.x) + abs(f.y) * .42 < .15)
                brass = 1.;
            base = vec3(.48, .015, .036) * (.5 + grain + .22 * patina);
        }
        // Contact shading, a flickering candle key and cool reflected light.
        float occ =
            clamp(.19 + 2.2 * vault(p + n * .14).x + 1.1 * vault(p + n * .46).x, .13, 1.);
        n = normalize(n + bump * mix(.16, .063, brass));
        vec3 ref = reflect(ray, n);
        float rim = pow(1. - clamp(dot(n, -ray), 0., 1.), 3.);
        vec3 l = vec3(0, 2.33, 0) - p;
        vec3 key = normalize(l);
        float light = max(0., dot(n, key));
        float pulse = .95 + .05 * sin(6. * reel) + power * .68;
        vec3 glow = ice * pulse / (.4 + dot(l, l));
        vec3 spec = ice * pow(max(0., dot(ref, key)), 40.) * pulse;
        vec3 candles = vec3(0.);
        for (int j = -1; j <= 1; j++) {
            float z = .8 * (floor(p.z / .8 + .5) + float(j));
            vec3 v = vec3(p.x < 0. ? -1.8 : 1.8, .36, z) - p;
            float flame = .92 + .08 * sin(reel * 11. + z * 8.);
            vec3 lamp = amber * flame / (.16 + dot(v, v));
            candles += lamp * (.069 + .29 * max(0., dot(n, normalize(v))));
            spec += lamp * pow(max(0., dot(ref, normalize(v))), 32.) * .64;
        }
        vec3 env = vec3(.44, .55, .83) * (.51 + .43 * n.y + rim);
        if (brass > .5) {
            base = mix(vec3(.49, .207, .052), vec3(1., .73, .32), grain);
            float strip = abs(ref.x + .43 * ref.z);
            env += vec3(1., .82, .55) *
                   (2. * exp(-22. * strip) + 1.1 * smoothstep(.48, .76, ref.y));
            env *= .52 + .36 * patina;
        }
        col = base * (env + candles * 2.6 + glow * (.36 + 2.6 * light)) * occ;
        col += spec * (.29 + brass) * occ + glow * .21;
        if (hit.y == 4.)
            col = ice * (.58 + .66 * light + rim + power) + vec3(.13, .12, .25) + .32 * n.y;
        if (hit.y == 5.) col = amber * 1.74;
        col = mix(col, fog, smoothstep(3., 26., t));
    }
    col += ice * aura * .56 + amber * fire + air(eye, ray, t, power);
    // Filmic shoulder retains colour in the brass and the ignition flash.
    col += vec3(.48, .73, 1.) * exp(-13. * abs(reel - 21.));
    return 1.22 * max(col, vec3(0.)) / (.83 + max(col, vec3(0.)) * .64);
}

// The horizon seen from the Academy, with seven moving layers of spires.
vec3 siege(vec2 uv, float time) {
    vec2 p = uv + vec2(.05 * time, .05);
    float sun = length(p - vec2(.47, .14));
    vec3 sky = mix(vec3(.96, .31, .16), vec3(.12, .07, .23), smoothstep(-.13, .65, p.y));
    sky += amber * (.078 / (sun + .06) + 1. - smoothstep(.163, .168, sun));
    sky += vec3(.86, .47, .18) * exp(-abs(p.y + .08) * 9.);
    vec2 wind = vec2(p.x * 2. + time * .082, p.y * 9.);
    float smoke = cloud(wind) + .38 * cloud(wind * 1.8 + time * .13);
    sky = mix(sky, vec3(.18, .082, .14), smoothstep(.57, 1.13, smoke) * .77);
    for (int i = 0; i < 7; i++) {
        float layer = float(i) / 6.;
        float scale = 6. - 4. * layer;
        vec2 q = vec2((p.x + time * layer * layer * .174) * scale, p.y + .05 + .34 * layer);
        float id = floor(q.x);
        float h = hash(vec2(id, float(i)));
        float x = abs(fract(q.x) - .5);
        float roof = q.y - .32 * h * h;
        if (x < .35 && roof < 0. || x < .19 && roof < .14 - x * .67) {
            vec3 wall = mix(vec3(.56, .24, .24), vec3(.034, .027, .082), .28 + .72 * layer);
            wall *= .44 + .56 * step(.5, fract(q.x));
            wall += amber * .32 * smoothstep(.30, .35, x) * (1. - layer * .76);
            wall *= .75 + .4 * valueNoise(q * vec2(32., 53.));
            vec2 pane = vec2(q.x * 10., roof * scale * 7.);
            if (fract(pane.x) < .38 && fract(pane.y) < .55 && roof < -.032)
                wall += amber * step(.53, hash(floor(pane))) * (.4 + .35 * layer);
            sky = wall;
        }
    }
    // A flight of League dirigibles passes between the sun and the cadets.
    for (int i = 2; i >= 0; i--) {
        float k = float(i);
        vec2 b = (uv - vec2(-1.12 + (.218 - .021 * k) * time + k * .661,
                            .23 + .04 * sin(k * 4. + time))) *
                 (1.55 + k * .96);
        float hull = length(b * vec2(1., 3.55));
        vec3 iron = vec3(.069, .032, .086);
        if (hull < .46) {
            float rib = step(.91, cos(52. * b.x));
            vec3 normal = normalize(vec3(b.x, 3.55 * b.y, sqrt(max(0., .2116 - hull * hull))));
            float sheen = pow(max(0., dot(normal, normalize(vec3(.22, .8, .54)))), 9.);
            sky = iron +
                  vec3(.44, .128, .062) * (.23 + .56 * normal.y + sheen) * (1. - .63 * rib);
            sky += amber * .54 * smoothstep(.43, .46, hull);
            sky *= .81 + .3 * valueNoise(b * 125.);
            if (abs(b.y) < .008) sky = amber * .77;
        }
        if (abs(b.x + .4) < .061 && abs(b.y) < .145 - abs(b.x + .46) * .65) sky = iron;
        if (abs(b.x) < .225 && abs(b.y + .16) < .042) {
            sky = iron + amber * step(.18, cos(101. * b.x)) * step(abs(b.y + .16), .012);
        }
        if (abs(b.x) < .17 && abs(b.y + .117) < .04 && cos(b.x * 73.) > .8) sky = iron;
        sky += amber * .014 / (length(b + vec2(.24, .16)) + .009);
    }
    // The close iron balustrade sweeps past the distant fleet.
    vec2 rail = vec2(uv.x + time * .68, uv.y + .49);
    float bar = abs(mod(rail.x + .85, 1.7) - .85);
    float cap = length(vec2(bar, rail.y - .16));
    if (rail.y < .06 || (bar < .042 && rail.y < .16) || cap < .07) {
        sky = vec3(.039, .02, .06) +
              amber * (.16 * exp(-100. * abs(rail.y - .052)) +
                       .58 * exp(-110. * abs(cap - .064)) + .11 * exp(-120. * abs(bar - .032)));
    }
    return sky;
}
vec4 effect(vec4 color, sampler2D tex, vec2 st, vec2 screen) {
    vec2 uv = (screen - vec2(640., 300.)) * vec2(1., -1.) / 600.;
    float f = mod(reel, 6.) / 6.;
    vec3 col;
    if (reel >= 24.) {
        col = siege(uv, reel - 24.);
    } else {
        vec3 eye = vec3(-1.43 + 2.52 * f, 1.03 + 1.31 * f, 12. - 6.5 * f);
        vec3 target = vec3(0., 1.52, 0.);
        if (reel >= 6.) eye = vec3(1.52 - f * 3.04, .62 + f * .48, 7.5 - 1.9 * f);
        if (reel >= 12.) {
            eye = vec3(3.8 * sin(f * 1.65 - 1.), 3.95 - f, 3.8 * cos(f * 1.65 - 1.));
            target.y = 2.08;
        }
        if (reel >= 18.) eye = vec3(-.86 + f * 1.81, 1.56 + .63 * f, 3.2 + 4.5 * f);
        vec3 z = normalize(target - eye);
        vec3 x = normalize(cross(z, vec3(0, 1, 0)));
        vec3 ray = normalize(z * 1.05 + x * uv.x + cross(x, z) * uv.y);
        col = chamber(eye, ray, smoothstep(18., 22., reel));
    }
    col *= 1. - .36 * dot(uv, uv);
    col += .012 * (hash(screen + floor(reel * 24.)) - .5);
    return vec4(col, 1.);
}
