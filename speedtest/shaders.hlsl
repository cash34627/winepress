cbuffer B : register(b0) { float4 place; float4 look; };
struct V { float4 pos : SV_Position; float3 n : NORMAL; float3 w : TEXCOORD0; };
V vs(uint id : SV_VertexID) {
    static const float3 c[8] = { float3(-1,-1,-1), float3(1,-1,-1), float3(1,1,-1), float3(-1,1,-1), float3(-1,-1,1), float3(1,-1,1), float3(1,1,1), float3(-1,1,1) };
    static const uint t[36] = { 0,2,1,0,3,2, 5,7,4,5,6,7, 4,3,0,4,7,3, 1,6,5,1,2,6, 3,6,2,3,7,6, 4,1,5,4,0,1 };
    static const float3 f[6] = { float3(0,0,-1), float3(0,0,1), float3(-1,0,0), float3(1,0,0), float3(0,1,0), float3(0,-1,0) };
    V o; float3 p = c[t[id]] * float3(1, place.w, 1) + float3(place.x, place.w, place.z);
    o.w = p; o.n = f[id / 6];
    float3 e = p - float3(look.x, 3.0, look.y);
    float x = e.x * look.z - e.z * look.w, z = e.x * look.w + e.z * look.z;
    o.pos = float4(x * 1.0, e.y * 1.6, z - 0.1, z); return o;
}
float4 ps(V i) : SV_Target {
    float3 light = normalize(float3(0.4, 0.8, -0.3));
    float2 g = abs(frac(i.w.xz * 0.5 + i.w.y * 0.7) - 0.5);
    float v = 0.0; float3 q = i.w * 0.6;
    for (int k = 0; k < 24; k++) { v += abs(sin(q.x + v) * cos(q.z - v)) * 0.05; q = q * 1.13 + 0.31; }
    float shade = 0.35 + 0.65 * saturate(dot(i.n, light));
    float3 color = lerp(float3(0.55, 0.13, 0.28), float3(0.9, 0.75, 0.6), saturate(v)) * (0.7 + step(0.1, min(g.x, g.y)) * 0.3) * shade;
    return float4(lerp(color, float3(0.62, 0.72, 0.86), saturate(i.pos.w / 90.0)), 1.0);
}
