// Winepress's own way to enlarge a picture. What a pixel between others should look like
// was learned from photographs and drawn scenes (see test/learn): for every direction,
// strength and clearness of an edge there is a filter of 4x4 pixels, which also undoes
// some of the blur that games leave.

// For each of the game's pixels: its brightness, and which of the filters suits it.
@fragment fn sense(in: Out) -> @location(0) vec4f {
    let last = vec2i(p.size) - 1;
    let o = vec2i(in.uv * p.size);
    var l: array<f32, 9>;
    for (var i = 0; i < 9; i++) { l[i] = light(textureLoad(cur, clamp(o + vec2i(i % 3 - 1, i / 3 - 1), vec2i(0), last), 0).rgb); }
    var s = vec3f(0.0);
    for (var i = 0; i < 4; i++) {
        let k = i % 2 + 3 * (i / 2);
        let g = 0.5 * vec2f(l[k + 1] + l[k + 4] - l[k] - l[k + 3], l[k + 3] + l[k + 4] - l[k] - l[k + 1]);
        s += vec3f(g.x * g.x, g.x * g.y, g.y * g.y);
    }
    let half_ = (s.x + s.z) * 0.5;
    let d = sqrt((s.x - s.z) * (s.x - s.z) * 0.25 + s.y * s.y);
    let along = sqrt(half_ + d); let across = sqrt(max(half_ - d, 0.0));
    var angle = 0.0;
    if (d > 1e-9) { angle = atan2(2.0 * s.y, s.x - s.z) * 0.5; }
    if (angle < 0.0) { angle += 3.14159265; }
    let way = min(i32(angle * (12.0 / 3.14159265)), 11);
    let clear = (along - across) / (along + across + 1e-5);
    let strong = select(select(select(3, 2, along < 0.1), 1, along < 0.035), 0, along < 0.012);
    return vec4f(l[4], f32((way * 4 + strong) * 3 + select(select(2, 1, clear < 0.5), 0, clear < 0.25)), 0.0, 1.0);
}

// "cur" is the picture, "prev" what "sense" made of it, and "motion" holds the filters:
// one row for each, with 17x17 places between two pixels, four values to a texel.
@fragment fn enlarge(in: Out) -> @location(0) vec4f {
    let at = in.uv * p.size - 0.5;
    let o = floor(at);
    let f = at - o;
    let row = i32(textureLoad(prev, clamp(vec2i(in.uv * p.size), vec2i(0), vec2i(p.size) - 1), 0).g + 0.5);
    let spot = vec2i(f * 16.0 + 0.5);
    let first = (spot.y * 17 + spot.x) * 4;
    let a = textureGather(0, prev, smp, o / p.size);
    let b = textureGather(0, prev, smp, (o + vec2f(2.0, 0.0)) / p.size);
    let c = textureGather(0, prev, smp, (o + vec2f(0.0, 2.0)) / p.size);
    let d = textureGather(0, prev, smp, (o + 2.0) / p.size);
    // Gathered counterclockwise from the lower left. In the middle are a.y, b.x, c.z and d.w.
    let plain = mix(mix(a.y, b.x, f.x), mix(c.z, d.w, f.x), f.y);
    let w0 = textureLoad(motion, vec2i(first, row), 0);
    let w1 = textureLoad(motion, vec2i(first + 1, row), 0);
    let w2 = textureLoad(motion, vec2i(first + 2, row), 0);
    let w3 = textureLoad(motion, vec2i(first + 3, row), 0);
    let more = dot(w0, vec4f(a.wz, b.wz) - plain) + dot(w1, vec4f(a.xy, b.xy) - plain) + dot(w2, vec4f(c.wz, d.wz) - plain) + dot(w3, vec4f(c.xy, d.xy) - plain);
    let low = min(min(min(a, b), min(c, d)) , vec4f(plain)); let high = max(max(max(a, b), max(c, d)), vec4f(plain));
    let made = clamp(plain + more, min(min(low.x, low.y), min(low.z, low.w)), max(max(high.x, high.y), max(high.z, high.w)));
    return vec4f(textureSampleLevel(cur, smp, in.uv, 0.0).rgb + made - plain, 1.0);
}

// The sharpening in here is a port of a step of AMD FidelityFX Super Resolution 1.0
// (ffx_fsr1.h) to WGSL.
//
// Copyright (c) 2021 Advanced Micro Devices, Inc. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

// On the game's own picture: takes fine noise out ("t" is 1), sharpens ("sharp"), or
// both in one go. Noise that is gone before enlarging cannot be enlarged.
@fragment fn refine(in: Out) -> @location(0) vec4f {
    let last = vec2i(p.size) - 1;
    let o = vec2i(in.uv * p.size);
    var e = textureLoad(cur, clamp(o, vec2i(0), last), 0).rgb;
    let b = textureLoad(cur, clamp(o + vec2i(0, -1), vec2i(0), last), 0).rgb;
    let d = textureLoad(cur, clamp(o + vec2i(-1, 0), vec2i(0), last), 0).rgb;
    let f = textureLoad(cur, clamp(o + vec2i(1, 0), vec2i(0), last), 0).rgb;
    let h = textureLoad(cur, clamp(o + vec2i(0, 1), vec2i(0), last), 0).rgb;
    let least = min(min(b, d), min(f, h));
    let most = max(max(b, d), max(f, h));
    var by = p.sharp;
    if p.t > 0.0 {
        let a = textureLoad(cur, clamp(o + vec2i(-1, -1), vec2i(0), last), 0).rgb;
        let c = textureLoad(cur, clamp(o + vec2i(1, -1), vec2i(0), last), 0).rgb;
        let g = textureLoad(cur, clamp(o + vec2i(-1, 1), vec2i(0), last), 0).rgb;
        let i = textureLoad(cur, clamp(o + vec2i(1, 1), vec2i(0), last), 0).rgb;
        // Neighbours that differ by no more than noise does count; edges do not.
        let near = 1.0 / (1.0 + 2500.0 * vec4f(differ(b, e), differ(d, e), differ(f, e), differ(h, e)));
        let far = 0.7 / (1.0 + 2500.0 * vec4f(differ(a, e), differ(c, e), differ(g, e), differ(i, e)));
        let sum = e + b * near.x + d * near.y + f * near.z + h * near.w + a * far.x + c * far.y + g * far.z + i * far.w;
        let calm = sum / (1.0 + dot(near, vec4f(1.0)) + dot(far, vec4f(1.0)));
        // A pixel that stands out from all around it is noise, which sharpening must not lift.
        let around = (b + d + f + h) * 0.25;
        let alone = clamp(abs(light(around) - light(e)) / max(light(max(most, e)) - light(min(least, e)), 1e-3), 0.0, 1.0);
        by *= 1.0 - 0.5 * alone;
        e = mix(e, calm, p.t);
    }
    let low = min(least, e) / max(4.0 * most, vec3f(1e-4));
    let high = (1.0 - max(most, e)) / min(4.0 * least - 4.0, vec3f(-1e-4));
    let lobes = max(-low, high);
    let lobe = clamp(max(lobes.r, max(lobes.g, lobes.b)), -0.1875, 0.0) * by;
    return vec4f((lobe * (b + d + f + h) + e) / (4.0 * lobe + 1.0), 1.0);
}
fn differ(x: vec3f, y: vec3f) -> f32 { let q = x - y; return dot(q, q); }
