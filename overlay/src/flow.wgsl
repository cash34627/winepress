// Makes the pictures that a game did not draw, from the ones it did, without any
// help from the game. First it finds how each part of the picture moved between
// "prev" and "cur". Then it draws the picture at any moment t, where 0 is prev
// and 1 is cur: between the two, or (t > 1) a little into the future.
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

@vertex fn whole(@builtin(vertex_index) i: u32) -> Out {
    let uv = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return Out(vec4f(uv * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0), 0.0, 1.0), uv);
}
fn inside(at: vec2f) -> bool { return all(at >= vec2f(0.0)) && all(at <= vec2f(1.0)); }
fn light(c: vec3f) -> f32 { return dot(c, vec3f(0.299, 0.587, 0.114)); }

fn rests(at: vec2f) -> bool { return textureSampleLevel(mask, smp, at, 0.0).r > 0.8; }

// Brightness of the picture, shrunk, and how much of each place a score display
// covers, which is left out. "texel" is one pixel of the result here.
// The square root gives dark scenes as much weight as bright ones.
@fragment fn shrink(in: Out) -> @location(0) vec4f {
    var sum = 0.0; var covered = 0.0;
    for (var y = 0; y < 2; y++) { for (var x = 0; x < 2; x++) {
        let at = in.uv + (vec2f(f32(x), f32(y)) - 0.5) * 0.5 * p.texel;
        let hide = smoothstep(0.6, 0.9, textureSampleLevel(mask, smp, at, 0.0).r) * 0.999;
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

// How long each pixel stood still, up to 1: after a few pictures only score
// displays and the like are left, because everything else moves at times. "t" is 0
// if there is no count from before.
@fragment fn rest(in: Out) -> @location(0) vec4f {
    let d = abs(textureSampleLevel(cur, smp, in.uv, 0.0).rgb - textureSampleLevel(prev, smp, in.uv, 0.0).rgb);
    let count = textureSampleLevel(motion, smp, in.uv, 0.0).r * p.t;
    return vec4f(select(0.0, min(count + 0.17, 1.0), max(d.r, max(d.g, d.b)) < 0.006), 0.0, 0.0, 1.0);
}

const TAPS = 13;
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

// Finds the motion at one level, starting from what the coarser level found.
@fragment fn search(in: Out) -> @location(0) vec4f {
    for (var i = 0; i < TAPS; i++) { here[i] = textureSampleLevel(cur, smp, in.uv + tap[i] * p.texel, 0.0).rg; }
    var best = vec2f(0.0);
    var cost = 1e9;
    if (p.parent.x == 0.0) {
        for (var y = -4; y <= 4; y++) { for (var x = -5; x <= 5; x++) {
            let v = vec2f(f32(x), f32(y)) * p.texel;
            let c = differs(in.uv, v) + 0.0012 * length(vec2f(f32(x), f32(y)));
            if (c < cost) { cost = c; best = v; }
        } }
    } else {
        for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
            let v = textureSampleLevel(motion, smp, cell(in.uv + vec2f(f32(x), f32(y)) * p.parent), 0.0).xy;
            let c = differs(in.uv, v) + 0.0005 * f32(abs(x) + abs(y));
            if (c < cost) { cost = c; best = v; }
        } }
        // Railings and signs look the same one step further, so what the coarser
        // level saw as a whole counts too.
        let whole_ = textureSampleLevel(motion, smp, cell(in.uv), 0.0).xy;
        cost += NEAR * min(length((best - whole_) / p.texel), 4.0);
        let still_ = differs(in.uv, vec2f(0.0)) + NEAR * min(length(whole_ / p.texel), 4.0);
        if (still_ < cost) { cost = still_; best = vec2f(0.0); }
        // What moved here a moment ago most likely still does, so that wins a tie. "t" is
        // 0 if nothing is known about that.
        if (p.t > 0.0) {
            for (var i = 0; i < 5; i++) {
                let v = textureSampleLevel(back, smp, in.uv + tap[i] * p.parent, 0.0).xy;
                let c = differs(in.uv, v) - LASTS;
                if (c < cost) { cost = c; best = v; }
            }
        }
        for (var step = 1.0; step > 0.3; step *= 0.5) {
            let start = best;
            for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
                if (x == 0 && y == 0) { continue; }
                let v = start + vec2f(f32(x), f32(y)) * step * p.texel;
                let c = differs(in.uv, v) + 0.0005 * step + NEAR * min(length((v - whole_) / p.texel), 4.0);
                if (c < cost) { cost = c; best = v; }
            } }
        }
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

// How badly motion v explains what is at uv at the moment t.
fn misfit(uv: vec2f, v: vec2f, n: i32, spread: f32) -> f32 {
    let a = uv - v * p.t;
    let b = uv + v * (1.0 - p.t);
    if (!inside(a) || !inside(b)) { return 0.3; }
    if (rests(a) || rests(b)) { return 0.04; }
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
        let o = tap[i] * spread * p.texel;
        sum += far(before(a + o), after(b + o));
    }
    return sum / f32(n);
}

var<private> ring: array<vec2f, 8> = array<vec2f, 8>(
    vec2f(1.5, 0.0), vec2f(-1.5, 0.0), vec2f(0.0, 1.5), vec2f(0.0, -1.5),
    vec2f(4.0, 4.0), vec2f(-4.0, 4.0), vec2f(4.0, -4.0), vec2f(-4.0, -4.0));

// The motion of what is at a place in cur, or in prev, both from old to new.
fn in_cur(at: vec2f) -> vec3f { return textureSampleLevel(motion, smp, cell(at), 0.0).xyz; }
fn in_prev(at: vec2f) -> vec3f { let m = textureSampleLevel(back, smp, cell(at), 0.0).xyz; return vec3f(-m.xy, m.z); }
// How far apart two motions are, in motion pixels.
fn apart(a: vec2f, b: vec2f) -> f32 { return length((a - b) / p.parent); }
// Whether what is there in cur cannot be seen in prev, and the reverse.
fn appears(at: vec2f) -> f32 { let m = in_cur(at); return smoothstep(1.0, 3.0, apart(m.xy, in_prev(at - m.xy).xy)) + m.z * 8.0; }
fn vanishes(at: vec2f) -> f32 { let m = in_prev(at); return smoothstep(1.0, 3.0, apart(m.xy, in_cur(at + m.xy).xy)) + m.z * 8.0; }

// Whether this is another scene: then nothing matches well, and neighbouring
// parts of the picture seem to move in unrelated ways.
fn is_cut() -> bool {
    var bad = 0;
    for (var i = 0; i < 25; i++) {
        let at = (vec2f(f32(i % 5), f32(i / 5)) + 0.5) / 5.0;
        let a = textureSampleLevel(motion, smp, at, 0.0);
        let b = textureSampleLevel(motion, smp, at + vec2f(0.035, 0.0), 0.0);
        let c = textureSampleLevel(motion, smp, at + vec2f(0.0, 0.05), 0.0);
        let apart = max(length(a.xy - b.xy), length(a.xy - c.xy));
        if (a.z > 0.1 || (a.z > 0.006 && apart > 0.012)) { bad++; }
    }
    return bad >= 11;
}

// For the moment t: which motion passes through here, and whether it can only be
// seen in one of the pictures. Result: motion, share of "cur", misfit (9 at a cut).
@fragment fn choose(in: Out) -> @location(0) vec4f {
    if (is_cut()) { return vec4f(0.0, 0.0, step(0.5, p.t), 9.0); }
    let first = in_cur(in.uv).xy;
    let second = in_prev(in.uv).xy;
    var best = first;
    var cost = 1e9;
    for (var i = 0; i < 12; i++) {
        var v = first;
        if (i == 1) { v = second; }
        // Where that motion came from, and where it goes.
        else if (i == 2) { v = in_cur(in.uv + first * (1.0 - p.t)).xy; }
        else if (i == 3) { v = in_prev(in.uv - second * p.t).xy; }
        else { v = in_cur(in.uv + ring[i - 4] * p.parent).xy; }
        // Things there must really move that way, or it is only a likeness.
        let true_ = min(apart(v, in_cur(in.uv + v * (1.0 - p.t)).xy), apart(v, in_prev(in.uv - v * p.t).xy));
        let c = misfit(in.uv, v, 9, 1.6) + TRUE * min(true_ * 0.5, 1.0);
        if (c < cost - 0.0005) { cost = c; best = v; }
    }
    var share = clamp(p.t, 0.0, 1.0);
    if (cost > LOST) {
        // Something appears or vanishes here. It moves like the part around it that
        // it belongs to, and is taken whole from the picture that shows it.
        var one = 1e9;
        for (var i = 0; i < 16; i++) {
            let at = in.uv + ring[i % 8] * p.parent * 1.6;
            var m = in_cur(at);
            if (i >= 8) { m = in_prev(at); }
            let to = in.uv + m.xy * (1.0 - p.t);
            let from_ = in.uv - m.xy * p.t;
            var new_ = appears(to); var gone = vanishes(from_);
            if (!inside(from_)) { new_ = 2.0; gone = 0.0; }
            if (!inside(to)) { gone = 2.0; new_ = 0.0; }
            let c = m.z * 4.0 - abs(new_ - gone) + 0.05 * f32(i % 8 / 4);
            if (c < one) { one = c; best = m.xy; share = select(0.0, 1.0, new_ > gone); }
        }
    }
    if (p.t > 1.0) { share = 1.0; }
    return vec4f(best, share, cost);
}

// Like "agree", for the motion that was chosen.
fn settled(in: Out) -> vec4f {
    var all: array<vec4f, 9>;
    // Where nothing fits, the surroundings decide, not each place for itself.
    let lost = textureSampleLevel(motion, smp, in.uv, 0.0).w > 0.04;
    let reach = select(1.0, 2.0, lost);
    for (var i = 0; i < 9; i++) { all[i] = textureSampleLevel(motion, smp, cell(in.uv + vec2f(f32(i % 3 - 1), f32(i / 3 - 1)) * reach * p.parent), 0.0); }
    var best = all[4]; var least = 1e9;
    for (var i = 0; i < 9; i++) {
        var sum = 0.0;
        for (var j = 0; j < 9; j++) { sum += (min(length((all[i].xy - all[j].xy) / p.parent), 12.0) + 3.0 * abs(all[i].z - all[j].z)) / (0.02 + all[j].w); }
        if (i == 4 && !lost) { sum *= 0.8; }
        if (sum < least) { least = sum; best = all[i]; }
    }
    return best;
}

@fragment fn settle(in: Out) -> @location(0) vec4f { return settled(in); }

// 1 where the motion around here makes no sense: it does not fit, and differs
// from place to place.
fn doubt(uv: vec2f) -> f32 {
    var mean = vec2f(0.0); var fit = 0.0; var share = 0.0;
    var v: array<vec4f, 12>;
    for (var i = 0; i < 12; i++) {
        v[i] = textureSampleLevel(motion, smp, cell(uv + tap[i + 1] * 2.0 * p.parent), 0.0);
        mean += v[i].xy / 12.0; fit += min(v[i].w, 0.2) / 12.0; share += v[i].z / 12.0;
    }
    var mess = 0.0;
    for (var i = 0; i < 12; i++) { mess += min(length((v[i].xy - mean) / p.parent) / 6.0 + abs(v[i].z - share), 1.0) / 12.0; }
    return smoothstep(DOUBT, DOUBT * 2.5, fit * mess);
}

// The last round also stores the doubt, in place of the misfit.
@fragment fn judge(in: Out) -> @location(0) vec4f {
    let m = settled(in);
    return vec4f(m.xyz, select(doubt(in.uv), 9.0, m.w > 5.0));
}

// The picture at the moment t. Every pixel picks the motion that explains it best,
// so edges stay as sharp as in the real pictures; two that disagree never mix.
@fragment fn draw(in: Out) -> @location(0) vec4f {
    if (textureSampleLevel(motion, smp, in.uv, 0.0).w > 5.0) { return vec4f(select(before(in.uv), after(in.uv), p.t >= 0.5), 1.0); }
    if (rests(in.uv)) { return vec4f(after(in.uv), 1.0); }
    var best = textureSampleLevel(motion, smp, cell(in.uv), 0.0);
    var cost = misfit(in.uv, best.xy, 3, 0.7) - 0.006;
    // The light way, told by a size of 0, trusts the motion here as it is.
    let tries = select(5, 1, p.size.x == 0.0);
    for (var i = 1; i < tries; i++) {
        let m = textureSampleLevel(motion, smp, cell(in.uv + tap[i] * p.parent), 0.0);
        let c = misfit(in.uv, m.xy, 3, 0.7);
        if (c < cost) { cost = c; best = m; }
    }
    if (cost > 0.06) { best = textureSampleLevel(motion, smp, cell(in.uv), 0.0); }
    let a_at = in.uv - best.xy * p.t;
    let b_at = in.uv + best.xy * (1.0 - p.t);
    let a = before(a_at);
    let b = after(b_at);
    var share = clamp(p.t, 0.0, 1.0);
    if (p.t < 1.0) {
        let one = select(step(0.5, p.t), best.z, best.z < 0.01 || best.z > 0.99);
        share = mix(share, one, smoothstep(0.03, 0.09, far(a, b)));
        // A score display above it is no part of what moves.
        if (!inside(a_at) || rests(a_at)) { share = 1.0; }
        if (!inside(b_at) || rests(b_at)) {
            if (share == 1.0 && inside(a_at)) { return vec4f(after(in.uv), 1.0); }
            share = 0.0;
        }
    } else if (!inside(b_at) || rests(b_at)) { return vec4f(after(in.uv), 1.0); }
    // Better a spot that moves late than one that flickers.
    let real = select(before(in.uv), after(in.uv), p.t >= 0.5);
    return vec4f(mix(mix(a, b, share), real, clamp(textureSampleLevel(motion, smp, in.uv, 0.0).w, 0.0, 1.0)), 1.0);
}
