// Enlarges a picture and sharpens it. A port of the two steps of AMD FidelityFX
// Super Resolution 1.0 (ffx_fsr1.h) to WGSL.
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

var<private> easu_dir: vec2f;
var<private> easu_len: f32;
fn easu_set(w: f32, a: f32, b: f32, c: f32, d: f32, e: f32) {
    let x = d - b;
    let y = e - a;
    let lx = clamp(abs(x) / max(max(abs(d - c), abs(c - b)), 1e-5), 0.0, 1.0);
    let ly = clamp(abs(y) / max(max(abs(e - c), abs(c - a)), 1e-5), 0.0, 1.0);
    easu_dir += vec2f(x, y) * w;
    easu_len += (lx * lx + ly * ly) * w;
}

@fragment fn enlarge(in: Out) -> @location(0) vec4f {
    let last = vec2i(p.size) - 1;
    let at = in.uv * p.size - 0.5;
    let f = floor(at);
    let q = at - f;
    let o = vec2i(f);
    var spots = array<vec2i, 12>(
        vec2i(0, -1), vec2i(1, -1), vec2i(-1, 0), vec2i(0, 0), vec2i(1, 0), vec2i(2, 0),
        vec2i(-1, 1), vec2i(0, 1), vec2i(1, 1), vec2i(2, 1), vec2i(0, 2), vec2i(1, 2));
    var c: array<vec3f, 12>;
    var l: array<f32, 12>;
    for (var i = 0; i < 12; i++) {
        c[i] = textureLoad(cur, clamp(o + spots[i], vec2i(0), last), 0).rgb;
        l[i] = c[i].b * 0.5 + (c[i].r * 0.5 + c[i].g);
    }
    // Which way the edge here runs, and how clear it is.
    easu_dir = vec2f(0.0); easu_len = 0.0;
    easu_set((1.0 - q.x) * (1.0 - q.y), l[0], l[2], l[3], l[4], l[7]);
    easu_set(q.x * (1.0 - q.y), l[1], l[3], l[4], l[5], l[8]);
    easu_set((1.0 - q.x) * q.y, l[3], l[6], l[7], l[8], l[10]);
    easu_set(q.x * q.y, l[4], l[7], l[8], l[9], l[11]);
    let long = dot(easu_dir, easu_dir);
    let dir = select(easu_dir * inverseSqrt(max(long, 1e-9)), vec2f(1.0, 0.0), long < 1.0 / 32768.0);
    let len = easu_len * 0.5 * easu_len * 0.5;
    let stretch = 1.0 / max(abs(dir.x), abs(dir.y));
    let len2 = vec2f(1.0 + (stretch - 1.0) * len, 1.0 - 0.5 * len);
    let lob = 0.5 + (0.21 - 0.5) * len;
    let clp = 1.0 / lob;
    var sum = vec3f(0.0);
    var all = 0.0;
    for (var i = 0; i < 12; i++) {
        let off = vec2f(spots[i]) - q;
        let v = vec2f(dot(off, dir), dot(off, vec2f(-dir.y, dir.x))) * len2;
        let d2 = min(dot(v, v), clp);
        let wb = 0.4 * d2 - 1.0;
        let wa = lob * d2 - 1.0;
        let w = (1.5625 * wb * wb - 0.5625) * wa * wa;
        sum += c[i] * w;
        all += w;
    }
    let least = min(min(c[3], c[4]), min(c[7], c[8]));
    let most = max(max(c[3], c[4]), max(c[7], c[8]));
    return vec4f(clamp(sum / all, least, most), 1.0);
}

@fragment fn sharpen(in: Out) -> @location(0) vec4f {
    let last = vec2i(p.size) - 1;
    let o = vec2i(in.uv * p.size);
    let e = textureLoad(cur, clamp(o, vec2i(0), last), 0).rgb;
    let b = textureLoad(cur, clamp(o + vec2i(0, -1), vec2i(0), last), 0).rgb;
    let d = textureLoad(cur, clamp(o + vec2i(-1, 0), vec2i(0), last), 0).rgb;
    let f = textureLoad(cur, clamp(o + vec2i(1, 0), vec2i(0), last), 0).rgb;
    let h = textureLoad(cur, clamp(o + vec2i(0, 1), vec2i(0), last), 0).rgb;
    let least = min(min(b, d), min(f, h));
    let most = max(max(b, d), max(f, h));
    let low = min(least, e) / max(4.0 * most, vec3f(1e-4));
    let high = (1.0 - max(most, e)) / min(4.0 * least - 4.0, vec3f(-1e-4));
    let lobes = max(-low, high);
    let lobe = clamp(max(lobes.r, max(lobes.g, lobes.b)), -0.1875, 0.0) * p.sharp;
    return vec4f((lobe * (b + d + f + h) + e) / (4.0 * lobe + 1.0), 1.0);
}

// Before enlarging, on the game's own, much smaller picture: takes fine noise out and
// sharpens, both in one go. That is a quarter of the work that sharpening the large
// picture took, and noise that is gone cannot be enlarged. "t" turns the noise part on.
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
