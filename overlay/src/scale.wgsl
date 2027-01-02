// Winepress's own way to enlarge a picture. A small network, trained on photographs and drawn
// scenes that were made small and soft the way games' pictures are (see look.wgsl and
// test/learn), says how bright each quarter of a pixel really is, compared with what the
// graphics chip makes of it by plain blending. "look1" and so on work at the game's size.

// "cur" is the picture, "prev" what the network found: a value for each quarter of a pixel.
fn quarter(q: vec2i) -> f32 {
    let at = clamp(q, vec2i(0), vec2i(p.size) * 2 - 1);
    return textureLoad(prev, at / 2, 0)[(at.y % 2) * 2 + at.x % 2];
}
// How soft the game's picture is. Games that smooth their edges over time hand over a softer
// one than those that do not, and take more of what the network adds. At every clear edge, how
// much of the change over two pixels happens within one of them: all of it if the edge is hard,
// half of it if it is soft. This draws 16x16 pixels; each looks at 256 places of its part.
@fragment fn gauge(in: Out) -> @location(0) vec4f {
    let cell = floor(in.pos.xy) * 16.0;
    let last = vec2i(p.size) - 1;
    var sum = vec2f(0.0);
    for (var i = 0; i < 256; i++) {
        let at = vec2i((cell + vec2f(f32(i % 16), f32(i / 16)) + 0.5) / 256.0 * p.size);
        let c = light(textureLoad(cur, at, 0).rgb);
        sum += edge(light(textureLoad(cur, max(at - vec2i(1, 0), vec2i(0)), 0).rgb), c, light(textureLoad(cur, min(at + vec2i(1, 0), last), 0).rgb));
        sum += edge(light(textureLoad(cur, max(at - vec2i(0, 1), vec2i(0)), 0).rgb), c, light(textureLoad(cur, min(at + vec2i(0, 1), last), 0).rgb));
    }
    return vec4f(sum, 0.0, 1.0);
}
fn edge(a: f32, b: f32, c: f32) -> vec2f {
    let all_ = abs(c - a);
    return select(vec2f(0.0), vec2f(max(abs(b - a), abs(c - b)), all_), all_ > 0.06);
}
// Crisp, but without bright and dark seams. What is added may take a spot beyond the four pixels
// around it, in proportion to how different those are. In a soft picture even the pixels along an
// edge hardly differ, and with so little room slanting edges would turn into stairs: there it
// gets plenty, but less the harder an edge already is. So writing stays clean, which games put
// on top of soft scenes.
fn kept(c: vec3f, added: f32, uv: vec2f) -> vec4f {
    let more = added * p.sharp;
    let four = textureGather(1, cur, smp, uv);
    let least = min(min(four.x, four.y), min(four.z, four.w));
    let most = max(max(four.x, four.y), max(four.z, four.w));
    let apart = most - least;
    let room = apart * select(0.3, 2.5 * max(1.0 - apart * 2.5, 0.0), p.t < 0.0) + 0.004;
    return vec4f(c + clamp(more, least - room - c.g, most + room - c.g), 1.0);
}
@fragment fn enlarge(in: Out) -> @location(0) vec4f {
    let c = textureSampleLevel(cur, smp, in.uv, 0.0).rgb;
    // Twice the size is the usual case: each of the screen's pixels is one of those quarters.
    let at = in.uv * p.size * 2.0 - 0.5;
    let whole_ = floor(at + 0.5);
    if (abs(p.t) > 1.5) { return kept(c, quarter(vec2i(whole_)), in.uv); }
    let o = floor(at); let f = at - o; let k = vec2i(o);
    let more = mix(mix(quarter(k), quarter(k + vec2i(1, 0)), f.x), mix(quarter(k + vec2i(0, 1)), quarter(k + 1), f.x), f.y);
    return kept(c, more, in.uv);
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

// Pictures with more light than a plain screen shows. All other steps expect values the way
// the eye sees them, so this one comes first where it is needed: a game's linear light
// ("t" is 0) gets the curve of plain pictures, continued above 1. A plain picture ("t" is 1)
// gets its brightest parts raised, up to "sharp" times the white of a plain one; whatever
// is darker than they are stays as it is.
fn curve(c: vec3f) -> vec3f {
    let a = abs(c);
    return sign(c) * select(1.055 * pow(a, vec3f(1.0 / 2.4)) - 0.055, a * 12.92, a <= vec3f(0.0031308));
}
fn linear(c: vec3f) -> vec3f { return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045)); }
const KNEE = 0.45;
@fragment fn lift(in: Out) -> @location(0) vec4f {
    let c = textureLoad(cur, vec2i(in.pos.xy), 0).rgb;
    if (p.t < 0.5) { return vec4f(curve(clamp(c, vec3f(-0.5), vec3f(125.0))), 1.0); }
    return vec4f(raised(c, p.sharp), 1.0);
}
fn raised(c: vec3f, up_to: f32) -> vec3f {
    let l = linear(c);
    // The brightest color decides, so that no color changes its tone. White text on plain
    // ground counts as well, so the rise is gentle until shortly before the end.
    let most = max(l.r, max(l.g, l.b));
    let x = max(most - KNEE, 0.0) / (1.0 - KNEE);
    return curve(l * (1.0 + (up_to - 1.0) * x * x));
}

// The engine's large picture "prev" has detail from several frames, and says how sure it is of each place.
// Elsewhere, such as in writing on top of the scene, the game's own picture is enlarged with crisp edges.
// "sharp" above 1: the large one still has to be raised, like the game's own was.
@fragment fn merge(in: Out) -> @location(0) vec4f {
    let large = textureSampleLevel(prev, smp, in.uv, 0.0);
    let detail = select(large.rgb, raised(large.rgb, p.sharp), p.sharp > 1.0);
    if (large.a > 0.996) { return vec4f(detail, 1.0); }
    let at = in.uv * p.size - 0.5; let o = floor(at); let f = at - o; let one = 1.0 / p.size;
    let w0 = f * (-0.5 + f * (1.0 - 0.5 * f)); let w3 = f * f * (-0.5 + 0.5 * f);
    let w2 = f * (0.5 + f * (2.0 - 1.5 * f)); let w12 = 1.0 - w0 - w3;
    let a = (o - 0.5) * one; let b = (o + 0.5 + w2 / w12) * one; let d = (o + 2.5) * one;
    let sum = textureSampleLevel(cur, smp, vec2f(b.x, a.y), 0.0).rgb * (w12.x * w0.y) + textureSampleLevel(cur, smp, vec2f(a.x, b.y), 0.0).rgb * (w0.x * w12.y)
        + textureSampleLevel(cur, smp, b, 0.0).rgb * (w12.x * w12.y) + textureSampleLevel(cur, smp, vec2f(d.x, b.y), 0.0).rgb * (w3.x * w12.y)
        + textureSampleLevel(cur, smp, vec2f(b.x, d.y), 0.0).rgb * (w12.x * w3.y);
    let own = sum / (w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y);
    return vec4f(mix(kept(own, 0.0, in.uv).rgb, detail, large.a), 1.0);
}
