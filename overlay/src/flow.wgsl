// Makes the pictures that a game did not draw, from the ones it did, without any
// help from the game. First it finds how each part of the picture moved between
// "prev" and "cur". Then it draws the picture at any moment t, where 0 is prev
// and 1 is cur.
// Motion is stored as a fraction of the picture's size.

struct Params {
    texel: vec2f,    // one pixel of the texture being read
    parent: vec2f,   // one pixel of the motion texture being read; 0 if there is none
    t: f32,
    sharp: f32,
    size: vec2f,     // of the picture, in pixels
}
@group(0) @binding(0) var cur: texture_2d<f32>;
@group(0) @binding(1) var prev: texture_2d<f32>;
@group(0) @binding(2) var motion: texture_2d<f32>;
@group(0) @binding(3) var smp: sampler;
@group(0) @binding(4) var<uniform> p: Params;
@group(0) @binding(5) var back: texture_2d<f32>;
@group(0) @binding(6) var mask: texture_2d<f32>;

struct Out { @builtin(position) pos: vec4f, @location(0) uv: vec2f }

fn corner(i: u32) -> Out {
    let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return Out(vec4f(uv * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0), uv);
}
@vertex fn whole(@builtin(vertex_index) i: u32) -> Out { return corner(i); }
fn inside(at: vec2f) -> bool { return all(at >= vec2f(0.0)) && all(at <= vec2f(1.0)); }
fn light(c: vec3f) -> f32 { return dot(c, vec3f(0.299, 0.587, 0.114)); }

const SAME = 0.4;
const EDGE = 0.1;
const PLAIN = 0.01;

// Brightness of the picture, shrunk, and how much of each place a score display
// covers, which is left out. "texel" is one pixel of the result here.
// The square root gives dark scenes as much weight as bright ones.
@fragment fn shrink(in: Out) -> @location(0) vec4f {
    var sum = 0.0; var covered = 0.0;
    for (var y = 0; y < 2; y++) { for (var x = 0; x < 2; x++) {
        let at = in.uv + (vec2f(f32(x), f32(y)) - 0.5) * 0.5 * p.texel;
        let hide = dot(smoothstep(vec4f(0.6), vec4f(0.9), textureSampleLevel(mask, smp, at, 0.0)), vec4f(0.25)) * 0.999;
        sum += light(textureSampleLevel(cur, smp, at, 0.0).rgb) * (1.0 - hide);
        covered += hide;
    } }
    return vec4f(sqrt(sum / (4.0 - covered)), covered / 4.0, 0.0, 1.0);
}
@fragment fn halve(in: Out) -> @location(0) vec4f {
    var sum = 0.0; var covered = 0.0;
    for (var i = 0; i < 4; i++) {
        let c = textureSampleLevel(cur, smp, in.uv + (vec2f(f32(i & 1), f32(i >> 1)) - 0.5) * 0.5 * p.texel, 0.0).rg;
        sum += c.r * (1.001 - c.g); covered += c.g;
    }
    return vec4f(sum / (4.004 - covered), covered / 4.0, 0.0, 1.0);
}

// How long each pixel stood still, up to 1, in steps that grow: what stood still only for a moment hardly
// shows, even where several pixels are read as one. After a few pictures only score
// displays and the like are left, because everything else moves at times. "t" is 0
// if there is no count from before.
// Four pixels share one spot of the result, in the order of textureGather, which saves most of the reading.
@fragment fn rest(in: Out) -> @location(0) vec4f {
    let moved_ = abs(textureGather(1, cur, smp, in.uv) - textureGather(1, prev, smp, in.uv));
    let count = textureLoad(motion, vec2i(in.pos.xy), 0) * p.t;
    return select(vec4f(0.0), min(count * 3.0 + 0.02, vec4f(1.0)), moved_ < vec4f(0.006));
}

const TAPS = 9;
const TRUE = 0.02;
const LOST = 0.04;
const DOUBT = 0.045;
const NEAR = 0.004;
const LASTS = 0.003;
var<private> tap: array<vec2f, 13> = array<vec2f, 13>(
    vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(-1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, -1.0),
    vec2f(2.0, 2.0), vec2f(-2.0, 2.0), vec2f(2.0, -2.0), vec2f(-2.0, -2.0),
    vec2f(3.0, 0.0), vec2f(-3.0, 0.0), vec2f(0.0, 3.0), vec2f(0.0, -3.0));
var<private> here: array<vec2f, 13>;

// Compares shapes more than brightness, so that a flickering lamp is no motion.
fn differs(uv: vec2f, v: vec2f) -> f32 {
    // Came into view just now: its motion cannot be seen, only supposed.
    if (!inside(uv - v)) { return 0.03; }
    var d: array<vec2f, 13>;
    var mean = 0.0; var all = 0.0;
    for (var i = 0; i < TAPS; i++) {
        let c = textureSampleLevel(prev, smp, uv - v + tap[i] * p.texel, 0.0).rg;
        let w = max(1.0 - 2.0 * max(c.g, here[i].g), 0.0);
        d[i] = vec2f(here[i].r - c.r, w);
        mean += d[i].x * w; all += w;
    }
    if (all < 3.0) { return 0.03; } // covered
    mean /= all;
    var sum = 0.0;
    for (var i = 0; i < TAPS; i++) { sum += abs(d[i].x - mean * 0.6) * d[i].y; }
    return sum / all;
}

// Where between two neighbours, at -1 and 1, the value is least.
fn lowest(left: f32, here_: f32, right: f32) -> f32 {
    return clamp((left - right) / max(2.0 * (max(left, right) - here_), 0.0005), -1.0, 1.0);
}

// How the camera moved. Most of what moves in a game does so because the camera turned or
// went on. A turn moves the whole picture the way a flat picture moves when it is seen from another
// angle, which takes eight numbers: from cur to prev, x' = (x + a + bx + cy) / (1 + gx + hy), and the
// same for y with d, e, f. They are fitted to what one level found, while whatever does not go along,
// like people, loses its say from round to round. "motion" is what was found. The result has two
// pixels: a, b, c, d and e, f, g, h.
const ACROSS = 12; const DOWN = 9; const ROUNDS = 5;
@fragment fn camera(in: Out) -> @location(0) vec4f {
    var found: array<vec3f, 108>;
    for (var i = 0; i < ACROSS * DOWN; i++) {
        let at = (vec2f(f32(i % ACROSS), f32(i / ACROSS)) + 0.5) / vec2f(f32(ACROSS), f32(DOWN));
        let f = textureSampleLevel(motion, smp, cell(at), 0.0).xyz;
        found[i] = vec3f(f.xy, select(0.05, 1.0, inside(at - f.xy)) / (0.01 + f.z));
    }
    var k: array<f32, 8>;
    for (var round_ = 0; round_ < ROUNDS; round_++) {
        // Both halves of the sum look the same but for the last two columns.
        var s = mat3x3f(); var g = mat3x3f(); var h = mat3x3f(); var tx = vec3f(0.0); var ty = vec3f(0.0);
        var q = vec3f(0.0); var r_ = vec2f(0.0);
        let wide = WIDE[round_];
        for (var i = 0; i < ACROSS * DOWN; i++) {
            let c = (vec2f(f32(i % ACROSS), f32(i / ACROSS)) + 0.5) / vec2f(f32(ACROSS), f32(DOWN)) - 0.5;
            let to = c - found[i].xy;
            var w = found[i].z;
            if (round_ > 0) {
                let guess = (c + vec2f(k[0] + k[1] * c.x + k[2] * c.y, k[3] + k[4] * c.x + k[5] * c.y)) / (1.0 + k[6] * c.x + k[7] * c.y);
                let e = (guess - to) / wide; let u = 1.0 + dot(e, e);
                w /= u * u;
            }
            let one = vec3f(1.0, c); let m = -found[i].xy;
            s += w * mat3x3f(one, one * c.x, one * c.y);
            g += w * mat3x3f(-one * c.x * to.x, -one * c.y * to.x, vec3f(0.0));
            h += w * mat3x3f(-one * c.x * to.y, -one * c.y * to.y, vec3f(0.0));
            tx += w * one * m.x; ty += w * one * m.y;
            let l = dot(to, to);
            q += w * l * vec3f(c.x * c.x, c.x * c.y, c.y * c.y);
            r_ -= w * dot(to, m) * c;
        }
        s[0][0] += 0.01; s[1][1] += 0.01; s[2][2] += 0.01;
        // The last two first, without the others, then those.
        let si = turned(s);
        let ga = si * g[0]; let gb = si * g[1]; let ha = si * h[0]; let hb = si * h[1];
        let m00 = q.x + 1.0 - dot(g[0], ga) - dot(h[0], ha);
        let m01 = q.y - dot(g[0], gb) - dot(h[0], hb);
        let m11 = q.z + 1.0 - dot(g[1], gb) - dot(h[1], hb);
        let v0 = r_.x - dot(ga, tx) - dot(ha, ty); let v1 = r_.y - dot(gb, tx) - dot(hb, ty);
        let d = 1.0 / max(m00 * m11 - m01 * m01, 1e-9);
        let z = vec2f(m11 * v0 - m01 * v1, m00 * v1 - m01 * v0) * d;
        let x = si * tx - ga * z.x - gb * z.y; let y = si * ty - ha * z.x - hb * z.y;
        k = array<f32, 8>(x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y);
    }
    if (in.uv.x < 0.5) { return vec4f(k[0], k[1], k[2], k[3]); }
    return vec4f(k[4], k[5], k[6], k[7]);
}
var<private> WIDE: array<f32, 5> = array<f32, 5>(1.0, 0.05, 0.02, 0.01, 0.005);
// The inverse of a matrix that is the same on both sides of its diagonal.
fn turned(m: mat3x3f) -> mat3x3f {
    let a = cross(m[1], m[2]); let b = cross(m[2], m[0]); let c = cross(m[0], m[1]);
    return mat3x3f(a, b, c) * (1.0 / dot(m[0], a));
}
// What that means for one place of the picture that is "cur" now. "mask" holds it, and "sharp" is 1 if old and
// new have changed sides.
fn by_camera(uv: vec2f) -> vec2f {
    let a = textureLoad(mask, vec2i(0, 0), 0); let b = textureLoad(mask, vec2i(1, 0), 0);
    let c = uv - 0.5;
    if (p.sharp < 0.5) { return c - (c + vec2f(a.x + a.y * c.x + a.z * c.y, a.w + b.x * c.x + b.y * c.y)) / (1.0 + b.z * c.x + b.w * c.y); }
    // Backwards: c = (x + a + bx + cy) / (1 + gx + hy), solved for x and y.
    let m = vec4f(1.0 + a.y - c.x * b.z, a.z - c.x * b.w, b.x - c.y * b.z, 1.0 + b.y - c.y * b.w);
    let v = vec2f(c.x - a.x, c.y - a.w);
    let d = m.x * m.w - m.y * m.z;
    return c - vec2f(m.w * v.x - m.y * v.y, m.x * v.y - m.z * v.x) / select(d, 1.0, abs(d) < 0.01);
}
const TURNS = 0.004;

// Finds the motion at one level, starting from what the coarser level found.
const PULL = 0.001;
fn off(v: vec2f, cam: vec2f, pull: f32) -> f32 { return min(length(v - cam) * pull, 8.0 * PULL); }
@fragment fn search(in: Out) -> @location(0) vec4f {
    for (var i = 0; i < TAPS; i++) { here[i] = textureSampleLevel(cur, smp, in.uv + tap[i] * p.texel, 0.0).rg; }
    var best = vec2f(0.0);
    var cost = 1e9;
    if (p.parent.x == 0.0) {
        for (var y = -5; y <= 5; y++) { for (var x = -8; x <= 8; x++) {
            let v = vec2f(f32(x), f32(y)) * p.texel;
            let c = differs(in.uv, v) + 0.0012 * length(vec2f(f32(x), f32(y)));
            if (c < cost) { cost = c; best = v; }
        } }
    } else {
        // Stripes and bars look the same one step further. In doubt, a thing stands still and only the camera moves.
        let steady = textureDimensions(mask).x == 2u;
        var cam = vec2f(0.0); if (steady) { cam = by_camera(in.uv); }
        let pull = select(0.0, PULL, steady) / p.texel.x;
        for (var i = 0; i < 5; i++) {
            let v = textureSampleLevel(motion, smp, cell(in.uv + tap[i] * p.parent), 0.0).xy;
            let c = differs(in.uv, v) + 0.0005 * f32(min(i, 1)) + off(v, cam, pull);
            if (c < cost) { cost = c; best = v; }
        }
        // Railings and signs look the same one step further, so what the coarser
        // level saw as a whole counts too.
        let whole_ = textureSampleLevel(motion, smp, cell(in.uv), 0.0).xy;
        cost += NEAR * min(length((best - whole_) / p.texel), 4.0);
        let still_ = differs(in.uv, vec2f(0.0)) + off(vec2f(0.0), cam, pull) + NEAR * min(length(whole_ / p.texel), 4.0);
        if (still_ < cost) { cost = still_; best = vec2f(0.0); }
        // What moved here a moment ago most likely still does, so that wins a tie. "t" is
        // 0 if nothing is known about that.
        if (p.t > 0.0) {
            for (var i = 0; i < 2; i++) {
                let v = textureSampleLevel(back, smp, in.uv + tap[i * 5] * p.parent, 0.0).xy;
                let c = differs(in.uv, v) - LASTS + off(v, cam, pull);
                if (c < cost) { cost = c; best = v; }
            }
        }
        if (steady) {
            let c = differs(in.uv, cam) - TURNS;
            if (c < cost) { cost = c; best = cam; }
        }
        let start = best;
        for (var i = 1; i < 9; i++) {
            var o = tap[i]; if (i > 4) { o *= 0.5; }
            let v = start + o * p.texel;
            let c = differs(in.uv, v) + 0.0005 + NEAR * min(length((v - whole_) / p.texel), 4.0) + off(v, cam, pull);
            if (c < cost) { cost = c; best = v; }
        }
        // Between the pixels, from how fast it gets worse to either side.
        let m = differs(in.uv, best);
        let side = vec4f(differs(in.uv, best - vec2f(0.5, 0.0) * p.texel), differs(in.uv, best + vec2f(0.5, 0.0) * p.texel), differs(in.uv, best - vec2f(0.0, 0.5) * p.texel), differs(in.uv, best + vec2f(0.0, 0.5) * p.texel));
        best += 0.5 * vec2f(lowest(side.x, m, side.y), lowest(side.z, m, side.w)) * p.texel;
    }
    return vec4f(best, max(cost, 0.0), 1.0);
}

// Replaces each motion by the one its neighbours agree on most. Neighbours that
// matched badly count less, so good motion spreads into places seen only once.
@fragment fn agree(in: Out) -> @location(0) vec4f {
    var all: array<vec3f, 9>;
    var weight: array<f32, 9>;
    for (var i = 0; i < 9; i++) {
        all[i] = textureSampleLevel(motion, smp, in.uv + vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * p.parent, 0.0).xyz;
        weight[i] = 1.0 / (0.004 + all[i].z);
    }
    var best = all[4]; var least = 1e9;
    for (var i = 0; i < 9; i++) {
        var sum = 0.0;
        for (var j = 0; j < 9; j++) { sum += weight[j] * length(all[i].xy - all[j].xy); }
        if (sum < least) { least = sum; best = all[i]; }
    }
    return vec4f(best.xy, all[4].z, 1.0);
}

fn before(at: vec2f) -> vec3f { return textureSampleLevel(prev, smp, at, 0.0).rgb; }
fn after(at: vec2f) -> vec3f { return textureSampleLevel(cur, smp, at, 0.0).rgb; }
fn far(a: vec3f, b: vec3f) -> f32 { let d = abs(a - b) / (0.35 + 0.65 * max(a, b)); return max(d.r, max(d.g, d.b)); }
// The middle of the motion texture's pixel here: two motions must not mix.
fn cell(uv: vec2f) -> vec2f { return (floor(uv / p.parent) + 0.5) * p.parent; }
// The length of a motion, in the picture's pixels.
fn long(v: vec2f) -> f32 { return length(v * p.size); }

// The motion of each small spot of "cur", out of what the places around it found, by
// comparing the full pictures. It gives things their true outlines. "motion" holds what was
// found, "texel" is one pixel of the picture. Result: motion, misfit.
fn unlike(uv: vec2f, v: vec2f) -> f32 {
    if (!inside(uv - v)) { return 0.25; }
    var sum = 0.0;
    for (var i = 0; i < 5; i++) { let o = tap[i] * SPOT * p.texel; sum += far(after(uv + o), before(uv + o - v)); }
    return sum * 0.2;
}
const SPOT = 1.0;
const FIRST = 0.01;
@fragment fn outline(in: Out) -> @location(0) vec4f {
    let m = textureSampleLevel(motion, smp, cell(in.uv), 0.0);
    var v: array<vec2f, 8>; var apart_ = 0.0; var covered = textureSampleLevel(back, smp, in.uv, 0.0).g;
    for (var i = 0; i < 8; i++) {
        v[i] = textureSampleLevel(motion, smp, cell(in.uv + tap[i + 1] * select(1.0, 0.5, i > 3) * p.parent), 0.0).xy;
        apart_ = max(apart_, long(v[i] - m.xy));
        if (i < 4) { covered = max(covered, textureSampleLevel(back, smp, in.uv + tap[i + 1] * p.parent, 0.0).g); }
    }
    var best = m.xy; var cost = unlike(in.uv, m.xy);
    if (apart_ < 0.35) { best = textureSampleLevel(motion, smp, in.uv, 0.0).xy; }
    else {
        cost -= FIRST;
        for (var i = 0; i < 8; i++) {
            let c = unlike(in.uv, v[i]);
            if (c < cost) { cost = c; best = v[i]; }
        }
    }
    { let n = by_camera(in.uv); let c = unlike(in.uv, n) - FIRST; if (c < cost) { cost = c; best = n; } }
    // What came into the picture just now has no match, and what was found for it means little.
    // It moves like the next thing further in.
    if (cost > UNSURE) { let n = by_camera(in.uv); if (!inside(in.uv - n)) { best = n; cost = 0.03; } }
    return vec4f(best, max(cost, 0.0), covered);
}
const UNSURE = 0.04;

// The same size as "outline": what most of the spots around a spot say, so that no single one stands out.
@fragment fn smooth_(in: Out) -> @location(0) vec4f {
    var all: array<vec4f, 9>; var apart_ = 0.0;
    for (var i = 0; i < 9; i++) {
        all[i] = textureSampleLevel(motion, smp, in.uv + vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * p.parent, 0.0);
        apart_ = max(apart_, long(all[i].xy - all[0].xy));
    }
    if (apart_ < 0.35) { return all[4]; }
    var best = all[4]; var least = 1e9;
    for (var i = 0; i < 9; i++) {
        var sum = 0.0;
        for (var j = 0; j < 9; j++) { sum += min(long(all[i].xy - all[j].xy), 8.0) / (0.02 + all[j].z); }
        if (sum < least) { least = sum; best = all[i]; }
    }
    return vec4f(best.xyz, all[4].w);
}

// The motion of what is at a place in cur, or in prev, both from old to new.
fn in_cur(at: vec2f) -> vec4f { return textureSampleLevel(motion, smp, at, 0.0); }
fn in_prev(at: vec2f) -> vec4f { let m = textureSampleLevel(back, smp, at, 0.0); return vec4f(-m.xy, m.zw); }

// Whether this is another scene, asked once for the whole picture: then nothing matches well, and neighbouring
// parts of the picture seem to move in unrelated ways.
fn is_cut() -> bool {
    var bad = 0;
    for (var i = 0; i < 25; i++) {
        let at = (vec2f(f32(i % 5), f32(i / 5)) + 0.5) / 5.0;
        let a = textureSampleLevel(motion, smp, at, 0.0);
        let b = textureSampleLevel(motion, smp, at + vec2f(0.035, 0.0), 0.0);
        let c = textureSampleLevel(motion, smp, at + vec2f(0.0, 0.05), 0.0);
        let apart = max(length(a.xy - b.xy), length(a.xy - c.xy));
        if (a.z > 0.3 || (a.z > 0.05 && apart > 0.012)) { bad++; }
    }
    return bad >= 11;
}
struct Scene { @builtin(position) pos: vec4f, @location(0) uv: vec2f, @location(1) @interpolate(flat) cut: u32 }
@vertex fn scene(@builtin(vertex_index) i: u32) -> Scene {
    let at = corner(i);
    return Scene(at.pos, at.uv, select(0u, 1u, is_cut()));
}

fn misfit(uv: vec2f, v: vec2f) -> f32 {
    let a = uv - v * p.t; let b = uv + v * (1.0 - p.t);
    var sum = 0.0;
    for (var i = 0; i < 5; i++) { let o = tap[i] * SPOT * p.texel; sum += far(before(a + o), after(b + o)); }
    return sum * 0.2;
}
const HIDDEN = 0.07;
const AGREE = 0.06;
// For the moment t: the motion that passes through each spot, and the share of "cur" in
// it: something in between if it can be seen in both pictures, 0 or 1 if in one only.
var<private> round: array<vec2f, 12> = array<vec2f, 12>(
    vec2f(1.0, 0.0), vec2f(-1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, -1.0),
    vec2f(2.0, 2.0), vec2f(-2.0, 2.0), vec2f(2.0, -2.0), vec2f(-2.0, -2.0),
    vec2f(4.0, 0.0), vec2f(-4.0, 0.0), vec2f(0.0, 4.0), vec2f(0.0, -4.0));
@fragment fn choose(in: Scene) -> @location(0) vec4f {
    if (in.cut == 1u) { return vec4f(0.0, 0.0, step(0.5, p.t), 9.0); }
    let uv = in.uv;
    let c0 = in_cur(uv).xy; let c1 = in_prev(uv).xy;
    let c2 = in_cur(uv + c0 * (1.0 - p.t)).xy; let c3 = in_prev(uv - c1 * p.t).xy;
    var best = c2; var cost = 1e9; var share = p.t; var near = in_cur(uv).w > 0.0;
    let easy = long(c0 - c1) + long(c0 - c2) + long(c0 - c3) < 1.0;
    let n = select(8, 1, easy);
    for (var i = 0; i < n; i++) {
        var v = c2;
        if (i == 1) { v = c3; } else if (i == 2) { v = c0; } else if (i == 3) { v = c1; }
        else if (i > 3) { let at = uv + round[i - 4] * REACH * p.texel; if (i % 2 == 0) { v = in_cur(at).xy; } else { v = in_prev(at).xy; } }
        let a = uv - v * p.t; let b = uv + v * (1.0 - p.t);
                // Things there must really move that way, or it is only a likeness.
        let ma = in_prev(a); let mb = in_cur(b);
        let has_a = inside(a) && !(ma.w > 0.0 && covers(a)); let has_b = inside(b) && !(mb.w > 0.0 && covers(b));
        near = near || ma.w > 0.0 || mb.w > 0.0;
        let ea = min(long(ma.xy - v) * 0.5, 1.0); let eb = min(long(mb.xy - v) * 0.5, 1.0);
        if (has_a && has_b) {
            let c = misfit(uv, v) + AGREE * (ea + eb) * 0.5;
            if (c < cost - 0.0005) { cost = c; best = v; share = p.t; }
        }
        // Seen in cur only: there it moves so, and in prev something else is in front of it.
        if (has_b) { let c = HIDDEN + AGREE * 2.0 * eb + select(0.04 * (1.0 - ea), 0.0, !has_a) - min(mb.z, 0.1) * 0.3; if (c < cost) { cost = c; best = v; share = 1.0; } }
        if (has_a) { let c = HIDDEN + AGREE * 2.0 * ea + select(0.04 * (1.0 - eb), 0.0, !has_b) - min(ma.z, 0.1) * 0.3; if (c < cost) { cost = c; best = v; share = 0.0; } }
    }
    return vec4f(best, share, select(cost, -cost - 0.001, near));
}
const REACH = 6.0;

const CALM = 3.0;
const ALIKE = 2.0;
// Whether anything that stands still may be within the pixels that are mixed from this spot.
fn still_near(at: vec2f) -> bool {
    let spot = 2.0 / p.size; let o = floor(at / spot + 0.5);
    var most = vec4f(0.0);
    for (var i = 0; i < 9; i++) { most = max(most, textureSampleLevel(mask, smp, (o + vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * 2.0) * spot, 0.0)); }
    return max(max(most.x, most.y), max(most.z, most.w)) > 0.19;
}
// Tidies the choice up: a spot that differs from all around it is a mistake. The last number of the result says
// how "draw" has to look at a spot: below 0 if there is something near that stands still, CALM if all around moves alike.
@fragment fn settle(in: Out) -> @location(0) vec4f {
    var all: array<vec4f, 9>; var apart_ = 0.0; var shares = 0.0;
    let mid = textureSampleLevel(motion, smp, in.uv, 0.0);
    if (mid.w > 5.0) { return mid; }
    for (var i = 0; i < 9; i++) {
        all[i] = textureSampleLevel(motion, smp, in.uv + vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * p.parent, 0.0);
        apart_ = max(apart_, long(all[i].xy - mid.xy)); shares = max(shares, abs(all[i].z - mid.z));
    }
    var best = mid;
    if (apart_ + 9.0 * shares >= 0.35) {
        var least = 1e9;
        for (var i = 0; i < 9; i++) {
            var sum = 0.0;
            for (var j = 0; j < 9; j++) { sum += (min(long(all[i].xy - all[j].xy), 8.0) + 3.0 * abs(all[i].z - all[j].z)) / (0.02 + abs(all[j].w)); }
            if (i == 4) { sum *= 0.8; }
            if (sum < least) { least = sum; best = all[i]; }
        }
    }
    if (still_near(in.uv) || still_near(in.uv - best.xy * p.t) || still_near(in.uv + best.xy * (1.0 - p.t))) { return vec4f(best.xyz, -1.0); }
    if (apart_ < ALIKE && shares < 0.001 && best.z > 0.001 && best.z < 0.999) { return vec4f(best.xyz, CALM); }
    return vec4f(best.xyz, 0.0);
}

// The pixel here or one next to it stands still.
fn covers(at: vec2f) -> bool {
    let pixel = at * p.size; let spot = 2.0 / p.size;
    let a = textureSampleLevel(mask, smp, (floor((pixel - 0.5) * 0.5) + 0.5) * spot, 0.0);
    let b = textureSampleLevel(mask, smp, (floor((pixel + 0.5) * 0.5) + 0.5) * spot, 0.0);
    let m = max(a, b);
    return max(max(m.x, m.y), max(m.z, m.w)) > 0.6;
}
fn moved(uv: vec2f, m: vec4f) -> vec4f {
    let a_at = uv - m.xy * p.t; let b_at = uv + m.xy * (1.0 - p.t);
    var share = m.z;
    if (m.w < 0.0) {
        let no_a = covers(a_at); let no_b = covers(b_at);
        if (no_a && no_b) { return vec4f(0.0); }
        if (no_a) { share = 1.0; } else if (no_b) { share = 0.0; }
    }
    if (share > 0.01 && share < 0.99) {
        let a = before(a_at); let b = after(b_at);
        return vec4f(mix(a, b, mix(share, step(0.5, p.t), smoothstep(0.03, 0.09, far(a, b)))), 1.0);
    }
    if (share < 0.5) { return vec4f(before(a_at), 1.0); }
    return vec4f(after(b_at), 1.0);
}
fn real(uv: vec2f) -> vec4f { if (p.t < 0.5) { return vec4f(before(uv), 1.0); } return vec4f(after(uv), 1.0); }
// The picture at the moment t. Where motions meet, each pixel is mixed from the spots
// around it, which smooths outlines.
@fragment fn draw(in: Out) -> @location(0) vec4f {
    let all_ = textureSampleLevel(motion, smp, in.uv, 0.0);
    if (abs(all_.w - CALM) < 0.01) {
        let a = before(in.uv - all_.xy * p.t); let b = after(in.uv + all_.xy * (1.0 - p.t));
        return vec4f(mix(a, b, mix(p.t, step(0.5, p.t), smoothstep(0.03, 0.09, far(a, b)))), 1.0);
    }
    let at = in.uv / p.parent - 0.5; let o = (floor(at) + 0.5) * p.parent; let f = fract(at);
    let m00 = textureSampleLevel(motion, smp, o, 0.0);
    let m10 = textureSampleLevel(motion, smp, o + vec2f(p.parent.x, 0.0), 0.0);
    let m01 = textureSampleLevel(motion, smp, o + vec2f(0.0, p.parent.y), 0.0);
    let m11 = textureSampleLevel(motion, smp, o + p.parent, 0.0);
    if (m00.w > 5.0) { return real(in.uv); }
    let near = min(min(m00.w, m10.w), min(m01.w, m11.w)) < 0.0;
    if (near && covers(in.uv)) { return real(in.uv); }
    let w = vec4f((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
    let mean = m00 * w.x + m10 * w.y + m01 * w.z + m11 * w.w;
    let d = max(max(long(m00.xy - mean.xy), long(m10.xy - mean.xy)), max(long(m01.xy - mean.xy), long(m11.xy - mean.xy)));
    var sum = vec4f(0.0);
    if (d < 0.5 && all(vec4f(m00.z, m10.z, m01.z, m11.z) == vec4f(m00.z))) { sum = moved(in.uv, vec4f(mean.xyz, m00.w)); }
    else { sum = moved(in.uv, m00) * w.x + moved(in.uv, m10) * w.y + moved(in.uv, m01) * w.z + moved(in.uv, m11) * w.w; }
    if (sum.a < 0.01) { return real(in.uv); }
    return vec4f(sum.rgb / sum.a, 1.0);
}
