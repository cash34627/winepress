// language: metal2.4
#include <metal_stdlib>
#include <simd/simd.h>
using metal::uint;

using metal::uint;

struct Params {
    metal::float2 texel;
    metal::float2 parent;
    float t;
    float sharp;
    metal::float2 size;
};
struct Out {
    metal::float4 pos;
    metal::float2 uv;
    char _pad2[8];
};
struct type_9 {
    metal::float2 inner[13];
};
struct type_10 {
    float inner[5];
};
struct type_12 {
    metal::float3 inner[108];
};
struct type_13 {
    float inner[8];
};
struct type_15 {
    metal::float3 inner[9];
};
struct type_16 {
    float inner[9];
};
struct type_17 {
    metal::float2 inner[8];
};
struct type_18 {
    metal::float4 inner[9];
};
struct Scene {
    metal::float4 pos;
    metal::float2 uv;
    uint cut;
    char _pad3[4];
};
struct type_19 {
    metal::float2 inner[12];
};
struct Two {
    metal::float4 a;
    metal::float4 b;
};

Out corner(
    uint i_18
) {
    metal::float2 uv_8 = metal::float2(static_cast<float>((i_18 << 1u) & 2u), static_cast<float>(i_18 & 2u));
    return Out {metal::float4((uv_8 * metal::float2(2.0, -2.0)) + metal::float2(-1.0, 1.0), 0.0, 1.0), uv_8};
}

bool inside(
    metal::float2 at
) {
    bool local_9 = {};
    if (metal::all(at >= metal::float2(0.0))) {
        local_9 = metal::all(at <= metal::float2(1.0));
    } else {
        local_9 = false;
    }
    bool _e12 = local_9;
    return _e12;
}

float light(
    metal::float3 c
) {
    return metal::dot(c, metal::float3(0.299, 0.587, 0.114));
}

bool rests(
    metal::float2 at_1,
    metal::sampler smp,
    metal::texture2d<float, metal::access::sample> mask
) {
    metal::float4 _e4 = mask.sample(smp, at_1, metal::level(0.0));
    return _e4.x > 0.8;
}

float differs(
    metal::float2 uv,
    metal::float2 v_2,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    thread type_9& tap,
    thread type_9& here_1
) {
    type_9 d = {};
    float mean = 0.0;
    float all_3 = 0.0;
    int i_19 = 0;
    float sum_6 = 0.0;
    int i_20 = 0;
    bool _e3 = inside(uv - v_2);
    if (!(_e3)) {
        return 0.03;
    }
    uint2 loop_bound = uint2(4294967295u);
    bool loop_init = true;
    while(true) {
        if (metal::all(loop_bound == uint2(0u))) { break; }
        loop_bound -= uint2(loop_bound.y == 0u, 1u);
        if (!loop_init) {
            int _e64 = i_19;
            i_19 = as_type<int>(as_type<uint>(_e64) + as_type<uint>(1));
        }
        loop_init = false;
        int _e13 = i_19;
        if (_e13 < 9) {
        } else {
            break;
        }
        {
            int _e20 = i_19;
            metal::float2 _e22 = tap.inner[_e20];
            metal::float2 _e25 = p.texel;
            metal::float4 _e29 = prev.sample(smp, (uv - v_2) + (_e22 * _e25), metal::level(0.0));
            metal::float2 c_4 = _e29.xy;
            int _e33 = i_19;
            float _e36 = here_1.inner[_e33].y;
            float w_1 = metal::max(1.0 - (2.0 * metal::max(c_4.y, _e36)), 0.0);
            int _e44 = i_19;
            int _e47 = i_19;
            float _e50 = here_1.inner[_e47].x;
            d.inner[_e44] = metal::float2(_e50 - c_4.x, w_1);
            float _e54 = mean;
            int _e55 = i_19;
            float _e58 = d.inner[_e55].x;
            mean = _e54 + (_e58 * w_1);
            float _e61 = all_3;
            all_3 = _e61 + w_1;
        }
    }
    float _e66 = all_3;
    if (_e66 < 3.0) {
        return 0.03;
    }
    float _e70 = mean;
    float _e71 = all_3;
    mean = _e70 / _e71;
    uint2 loop_bound_1 = uint2(4294967295u);
    bool loop_init_1 = true;
    while(true) {
        if (metal::all(loop_bound_1 == uint2(0u))) { break; }
        loop_bound_1 -= uint2(loop_bound_1.y == 0u, 1u);
        if (!loop_init_1) {
            int _e97 = i_20;
            i_20 = as_type<int>(as_type<uint>(_e97) + as_type<uint>(1));
        }
        loop_init_1 = false;
        int _e77 = i_20;
        if (_e77 < 9) {
        } else {
            break;
        }
        {
            float _e80 = sum_6;
            int _e81 = i_20;
            float _e84 = d.inner[_e81].x;
            float _e85 = mean;
            int _e90 = i_20;
            float _e93 = d.inner[_e90].y;
            sum_6 = _e80 + (metal::abs(_e84 - (_e85 * 0.6)) * _e93);
        }
    }
    float _e99 = sum_6;
    float _e100 = all_3;
    return _e99 / _e100;
}

float lowest(
    float left,
    float here,
    float right
) {
    return metal::clamp((left - right) / metal::max(2.0 * (metal::max(left, right) - here), 0.0005), -1.0, 1.0);
}

metal::float2 cell(
    metal::float2 uv_1,
    constant Params& p
) {
    metal::float2 _e3 = p.parent;
    metal::float2 _e11 = p.parent;
    return (metal::floor(uv_1 / _e3) + metal::float2(0.5)) * _e11;
}

metal::float3x3 turned(
    metal::float3x3 m
) {
    metal::float3 a_4 = metal::cross(m[1], m[2]);
    metal::float3 b_3 = metal::cross(m[2], m[0]);
    metal::float3 c_5 = metal::cross(m[0], m[1]);
    return metal::float3x3(a_4, b_3, c_5) * (1.0 / metal::dot(m[0], a_4));
}

metal::float2 by_camera(
    metal::float2 uv_2,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask
) {
    metal::float4 a_5 = mask.read(metal::uint2(metal::int2(0, 0)), 0);
    metal::float4 b_4 = mask.read(metal::uint2(metal::int2(1, 0)), 0);
    metal::float2 c_6 = uv_2 - metal::float2(0.5);
    float _e18 = p.sharp;
    if (_e18 < 0.5) {
        return c_6 - ((c_6 + metal::float2((a_5.x + (a_5.y * c_6.x)) + (a_5.z * c_6.y), (a_5.w + (b_4.x * c_6.x)) + (b_4.y * c_6.y))) / metal::float2((1.0 + (b_4.z * c_6.x)) + (b_4.w * c_6.y)));
    }
    metal::float4 m_2 = metal::float4((1.0 + a_5.y) - (c_6.x * b_4.z), a_5.z - (c_6.x * b_4.w), b_4.x - (c_6.y * b_4.z), (1.0 + b_4.y) - (c_6.y * b_4.w));
    metal::float2 v_7 = metal::float2(c_6.x - a_5.x, c_6.y - a_5.w);
    float d_1 = (m_2.x * m_2.w) - (m_2.y * m_2.z);
    return c_6 - (metal::float2((m_2.w * v_7.x) - (m_2.y * v_7.y), (m_2.x * v_7.y) - (m_2.z * v_7.x)) / metal::float2((metal::abs(d_1) < 0.01) ? 1.0 : d_1));
}

float off(
    metal::float2 v_3,
    metal::float2 cam_1,
    float pull
) {
    return metal::min(metal::length(v_3 - cam_1) * pull, 0.008);
}

metal::float3 before(
    metal::float2 at_2,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp
) {
    metal::float4 _e4 = prev.sample(smp, at_2, metal::level(0.0));
    return _e4.xyz;
}

metal::float3 after(
    metal::float2 at_3,
    metal::texture2d<float, metal::access::sample> cur,
    metal::sampler smp
) {
    metal::float4 _e4 = cur.sample(smp, at_3, metal::level(0.0));
    return _e4.xyz;
}

float far(
    metal::float3 a_3,
    metal::float3 b_2
) {
    metal::float3 d_2 = metal::abs(a_3 - b_2) / (metal::float3(0.35) + (0.65 * metal::max(a_3, b_2)));
    return metal::max(d_2.x, metal::max(d_2.y, d_2.z));
}

float long_(
    metal::float2 v_4,
    constant Params& p
) {
    metal::float2 _e3 = p.size;
    return metal::length(v_4 * _e3);
}

float unlike(
    metal::float2 uv_3,
    metal::float2 v_5,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    thread type_9& tap
) {
    float sum_7 = 0.0;
    int i_21 = 0;
    bool _e3 = inside(uv_3 - v_5);
    if (!(_e3)) {
        return 0.25;
    }
    uint2 loop_bound_2 = uint2(4294967295u);
    bool loop_init_2 = true;
    while(true) {
        if (metal::all(loop_bound_2 == uint2(0u))) { break; }
        loop_bound_2 -= uint2(loop_bound_2.y == 0u, 1u);
        if (!loop_init_2) {
            int _e32 = i_21;
            i_21 = as_type<int>(as_type<uint>(_e32) + as_type<uint>(1));
        }
        loop_init_2 = false;
        int _e10 = i_21;
        if (_e10 < 5) {
        } else {
            break;
        }
        {
            int _e14 = i_21;
            metal::float2 _e16 = tap.inner[_e14];
            metal::float2 _e21 = p.texel;
            metal::float2 o_2 = (_e16 * 1.0) * _e21;
            float _e23 = sum_7;
            metal::float3 _e25 = after(uv_3 + o_2, cur, smp);
            metal::float3 _e28 = before((uv_3 + o_2) - v_5, prev, smp);
            float _e29 = far(_e25, _e28);
            sum_7 = _e23 + _e29;
        }
    }
    float _e34 = sum_7;
    return _e34 * 0.2;
}

metal::float4 in_cur(
    metal::float2 at_4,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp
) {
    metal::float4 _e4 = motion.sample(smp, at_4, metal::level(0.0));
    return _e4;
}

metal::float4 in_prev(
    metal::float2 at_5,
    metal::sampler smp,
    metal::texture2d<float, metal::access::sample> back
) {
    metal::float4 m_3 = back.sample(smp, at_5, metal::level(0.0));
    return metal::float4(-(m_3.xy), m_3.zw);
}

int naga_mod(int lhs, int rhs) {
    int divisor = metal::select(rhs, 1, (lhs == (-2147483647 - 1) & rhs == -1) | (rhs == 0));
    return lhs - (lhs / divisor) * divisor;
}

int naga_div(int lhs, int rhs) {
    return lhs / metal::select(rhs, 1, (lhs == (-2147483647 - 1) & rhs == -1) | (rhs == 0));
}

bool is_cut(
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp
) {
    int bad = 0;
    int i_22 = 0;
    bool local_10 = {};
    bool local_11 = {};
    uint2 loop_bound_3 = uint2(4294967295u);
    bool loop_init_3 = true;
    while(true) {
        if (metal::all(loop_bound_3 == uint2(0u))) { break; }
        loop_bound_3 -= uint2(loop_bound_3.y == 0u, 1u);
        if (!loop_init_3) {
            int _e72 = i_22;
            i_22 = as_type<int>(as_type<uint>(_e72) + as_type<uint>(1));
        }
        loop_init_3 = false;
        int _e4 = i_22;
        if (_e4 < 25) {
        } else {
            break;
        }
        {
            int _e7 = i_22;
            int _e11 = i_22;
            metal::float2 at_7 = (metal::float2(static_cast<float>(naga_mod(_e7, 5)), static_cast<float>(naga_div(_e11, 5))) + metal::float2(0.5)) / metal::float2(5.0);
            metal::float4 a_6 = motion.sample(smp, at_7, metal::level(0.0));
            metal::float4 b_5 = motion.sample(smp, at_7 + metal::float2(0.035, 0.0), metal::level(0.0));
            metal::float4 c_7 = motion.sample(smp, at_7 + metal::float2(0.0, 0.05), metal::level(0.0));
            float apart_3 = metal::max(metal::length(a_6.xy - b_5.xy), metal::length(a_6.xy - c_7.xy));
            if (!((a_6.z > 0.3))) {
                if (a_6.z > 0.05) {
                    local_11 = apart_3 > 0.012;
                } else {
                    local_11 = false;
                }
                bool _e65 = local_11;
                local_10 = _e65;
            } else {
                local_10 = true;
            }
            bool _e67 = local_10;
            if (_e67) {
                int _e69 = bad;
                bad = as_type<int>(as_type<uint>(_e69) + as_type<uint>(1));
            }
        }
    }
    int _e74 = bad;
    return _e74 >= 11;
}

float misfit(
    metal::float2 uv_4,
    metal::float2 v_6,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    thread type_9& tap
) {
    float sum_8 = 0.0;
    int i_23 = 0;
    float _e4 = p.t;
    metal::float2 a_7 = uv_4 - (v_6 * _e4);
    float _e9 = p.t;
    metal::float2 b_6 = uv_4 + (v_6 * (1.0 - _e9));
    uint2 loop_bound_4 = uint2(4294967295u);
    bool loop_init_4 = true;
    while(true) {
        if (metal::all(loop_bound_4 == uint2(0u))) { break; }
        loop_bound_4 -= uint2(loop_bound_4.y == 0u, 1u);
        if (!loop_init_4) {
            int _e39 = i_23;
            i_23 = as_type<int>(as_type<uint>(_e39) + as_type<uint>(1));
        }
        loop_init_4 = false;
        int _e18 = i_23;
        if (_e18 < 5) {
        } else {
            break;
        }
        {
            int _e22 = i_23;
            metal::float2 _e24 = tap.inner[_e22];
            metal::float2 _e29 = p.texel;
            metal::float2 o_3 = (_e24 * 1.0) * _e29;
            float _e31 = sum_8;
            metal::float3 _e33 = before(a_7 + o_3, prev, smp);
            metal::float3 _e35 = after(b_6 + o_3, cur, smp);
            float _e36 = far(_e33, _e35);
            sum_8 = _e31 + _e36;
        }
    }
    float _e41 = sum_8;
    return _e41 * 0.2;
}

bool covers(
    metal::float2 at_6,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask,
    thread type_9& tap
) {
    float most = 0.0;
    int i_24 = 0;
    uint2 loop_bound_5 = uint2(4294967295u);
    bool loop_init_5 = true;
    while(true) {
        if (metal::all(loop_bound_5 == uint2(0u))) { break; }
        loop_bound_5 -= uint2(loop_bound_5.y == 0u, 1u);
        if (!loop_init_5) {
            int _e25 = i_24;
            i_24 = as_type<int>(as_type<uint>(_e25) + as_type<uint>(1));
        }
        loop_init_5 = false;
        int _e5 = i_24;
        if (_e5 < 5) {
        } else {
            break;
        }
        {
            float _e8 = most;
            int _e12 = i_24;
            metal::float2 _e14 = tap.inner[_e12];
            metal::float2 _e17 = p.texel;
            metal::float4 _e21 = mask.sample(smp, at_6 + (_e14 * _e17), metal::level(0.0));
            most = metal::max(_e8, _e21.x);
        }
    }
    float _e27 = most;
    return _e27 > 0.6;
}

metal::float4 moved(
    metal::float2 uv_5,
    metal::float4 m_1,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask,
    thread type_9& tap
) {
    float share_1 = {};
    bool local_12 = {};
    bool local_13 = {};
    float _e5 = p.t;
    metal::float2 a_at = uv_5 - (m_1.xy * _e5);
    float _e11 = p.t;
    metal::float2 b_at = uv_5 + (m_1.xy * (1.0 - _e11));
    share_1 = m_1.z;
    if (m_1.w < 0.0) {
        bool _e21 = covers(a_at, smp, p, mask, tap);
        bool _e22 = covers(b_at, smp, p, mask, tap);
        if (_e21) {
            local_12 = _e22;
        } else {
            local_12 = false;
        }
        bool _e26 = local_12;
        if (_e26) {
            return metal::float4(0.0);
        }
        if (_e21) {
            share_1 = 1.0;
        } else {
            if (_e22) {
                share_1 = 0.0;
            }
        }
    }
    float _e31 = share_1;
    if (_e31 > 0.01) {
        float _e36 = share_1;
        local_13 = _e36 < 0.99;
    } else {
        local_13 = false;
    }
    bool _e40 = local_13;
    if (_e40) {
        metal::float3 _e41 = before(a_at, prev, smp);
        metal::float3 _e42 = after(b_at, cur, smp);
        float _e43 = share_1;
        float _e46 = p.t;
        float _e49 = far(_e41, _e42);
        return metal::float4(metal::mix(_e41, _e42, metal::mix(_e43, metal::step(0.5, _e46), metal::smoothstep(0.03, 0.09, _e49))), 1.0);
    }
    float _e57 = share_1;
    if (_e57 < 0.5) {
        metal::float3 _e60 = before(a_at, prev, smp);
        return metal::float4(_e60, 1.0);
    }
    metal::float3 _e63 = after(b_at, cur, smp);
    return metal::float4(_e63, 1.0);
}

metal::float4 real(
    metal::float2 uv_6,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p
) {
    float _e3 = p.t;
    if (_e3 < 0.5) {
        metal::float3 _e6 = before(uv_6, prev, smp);
        return metal::float4(_e6, 1.0);
    }
    metal::float3 _e9 = after(uv_6, cur, smp);
    return metal::float4(_e9, 1.0);
}

metal::int2 naga_f2i32(metal::float2 value) {
    return static_cast<metal::int2>(metal::clamp(value, -2147483600.0, 2147483500.0));
}

metal::int2 naga_div(metal::int2 lhs, metal::int2 rhs) {
    return lhs / metal::select(rhs, 1, (lhs == (-2147483647 - 1) & rhs == -1) | (rhs == 0));
}

float quarter(
    metal::int2 q_1,
    metal::texture2d<float, metal::access::sample> prev,
    constant Params& p
) {
    metal::float2 _e5 = p.size;
    metal::int2 at_8 = metal::clamp(q_1, metal::int2(0), as_type<metal::int2>(as_type<metal::uint2>(as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e5)) * as_type<uint>(2))) - as_type<metal::uint2>(metal::int2(1))));
    metal::float4 _e18 = prev.read(metal::uint2(naga_div(at_8, metal::int2(2))), 0);
    return _e18[as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(naga_mod(at_8.y, 2)) * as_type<uint>(2))) + as_type<uint>(naga_mod(at_8.x, 2)))];
}

metal::float4 kept(
    metal::float3 c_1,
    float more,
    metal::float2 uv_7,
    metal::texture2d<float, metal::access::sample> cur,
    metal::sampler smp
) {
    metal::float4 four = cur.gather(smp, uv_7, metal::int2(0), metal::component::y);
    float least_3 = metal::min(metal::min(four.x, four.y), metal::min(four.z, four.w));
    float most_1 = metal::max(metal::max(four.x, four.y), metal::max(four.z, four.w));
    float room = ((most_1 - least_3) * 0.3) + 0.004;
    return metal::float4(c_1 + metal::float3(metal::clamp(more, (least_3 - room) - c_1.y, (most_1 + room) - c_1.y)), 1.0);
}

float differ(
    metal::float3 x_2,
    metal::float3 y_2
) {
    metal::float3 q_2 = x_2 - y_2;
    return metal::dot(q_2, q_2);
}

metal::float3 curve(
    metal::float3 c_2
) {
    metal::float3 a_8 = metal::abs(c_2);
    return metal::sign(c_2) * metal::select((1.055 * metal::pow(a_8, metal::float3(0.41666666))) - metal::float3(0.055), a_8 * 12.92, a_8 <= metal::float3(0.0031308));
}

metal::float3 linear(
    metal::float3 c_3
) {
    return metal::select(metal::pow((c_3 + metal::float3(0.055)) / metal::float3(1.055), metal::float3(2.4)), c_3 / metal::float3(12.92), c_3 <= metal::float3(0.04045));
}

metal::int2 near_1(
    metal::int2 o_1,
    constant Params& p
) {
    metal::float2 _e5 = p.size;
    return metal::clamp(o_1, metal::int2(0), as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e5)) - as_type<metal::uint2>(metal::int2(1))));
}

struct wholeInput {
};
struct wholeOutput {
    metal::float4 pos [[position]];
    metal::float2 uv [[user(loc0), center_perspective]];
};
vertex wholeOutput whole(
  uint i [[vertex_id]]
) {
    Out _e1 = corner(i);
    const auto _tmp = _e1;
    return wholeOutput { _tmp.pos, _tmp.uv };
}


struct shrinkInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct shrinkOutput {
    metal::float4 member_1 [[color(0)]];
};
fragment shrinkOutput shrink(
  shrinkInput varyings_1 [[stage_in]]
, metal::float4 pos [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    const Out in = { pos, varyings_1.uv_8 };
    float sum = 0.0;
    float covered = 0.0;
    int y = 0;
    int x = {};
    uint2 loop_bound_6 = uint2(4294967295u);
    bool loop_init_6 = true;
    while(true) {
        if (metal::all(loop_bound_6 == uint2(0u))) { break; }
        loop_bound_6 -= uint2(loop_bound_6.y == 0u, 1u);
        if (!loop_init_6) {
            int _e58 = y;
            y = as_type<int>(as_type<uint>(_e58) + as_type<uint>(1));
        }
        loop_init_6 = false;
        int _e7 = y;
        if (_e7 < 2) {
        } else {
            break;
        }
        {
            x = 0;
            uint2 loop_bound_7 = uint2(4294967295u);
            bool loop_init_7 = true;
            while(true) {
                if (metal::all(loop_bound_7 == uint2(0u))) { break; }
                loop_bound_7 -= uint2(loop_bound_7.y == 0u, 1u);
                if (!loop_init_7) {
                    int _e55 = x;
                    x = as_type<int>(as_type<uint>(_e55) + as_type<uint>(1));
                }
                loop_init_7 = false;
                int _e12 = x;
                if (_e12 < 2) {
                } else {
                    break;
                }
                {
                    int _e16 = x;
                    int _e18 = y;
                    metal::float2 _e28 = p.texel;
                    metal::float2 at_9 = in.uv + (((metal::float2(static_cast<float>(_e16), static_cast<float>(_e18)) - metal::float2(0.5)) * 0.5) * _e28);
                    metal::float4 _e34 = mask.sample(smp, at_9, metal::level(0.0));
                    float hide = metal::smoothstep(0.6, 0.9, _e34.x) * 0.999;
                    float _e41 = sum;
                    metal::float4 _e45 = cur.sample(smp, at_9, metal::level(0.0));
                    float _e47 = light(_e45.xyz);
                    sum = _e41 + (_e47 * (1.0 - hide));
                    float _e52 = covered;
                    covered = _e52 + hide;
                }
            }
        }
    }
    float _e60 = sum;
    float _e61 = covered;
    float _e66 = covered;
    return shrinkOutput { metal::float4(metal::sqrt(_e60 / (4.0 - _e61)), _e66 / 4.0, 0.0, 1.0) };
}


struct halveInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct halveOutput {
    metal::float4 member_2 [[color(0)]];
};
fragment halveOutput halve(
  halveInput varyings_2 [[stage_in]]
, metal::float4 pos_1 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_1 = { pos_1, varyings_2.uv_8 };
    float sum_1 = 0.0;
    float covered_1 = 0.0;
    int i_1 = 0;
    uint2 loop_bound_8 = uint2(4294967295u);
    bool loop_init_8 = true;
    while(true) {
        if (metal::all(loop_bound_8 == uint2(0u))) { break; }
        loop_bound_8 -= uint2(loop_bound_8.y == 0u, 1u);
        if (!loop_init_8) {
            int _e46 = i_1;
            i_1 = as_type<int>(as_type<uint>(_e46) + as_type<uint>(1));
        }
        loop_init_8 = false;
        int _e7 = i_1;
        if (_e7 < 4) {
        } else {
            break;
        }
        {
            int _e13 = i_1;
            int _e17 = i_1;
            metal::float2 _e29 = p.texel;
            metal::float4 _e33 = cur.sample(smp, in_1.uv + (((metal::float2(static_cast<float>(_e13 & 1), static_cast<float>(_e17 >> 1u)) - metal::float2(0.5)) * 0.5) * _e29), metal::level(0.0));
            metal::float2 c_8 = _e33.xy;
            float _e35 = sum_1;
            sum_1 = _e35 + (c_8.x * (1.001 - c_8.y));
            float _e42 = covered_1;
            covered_1 = _e42 + c_8.y;
        }
    }
    float _e48 = sum_1;
    float _e49 = covered_1;
    float _e53 = covered_1;
    return halveOutput { metal::float4(_e48 / (4.004 - _e49), _e53 / 4.0, 0.0, 1.0) };
}


struct restInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct restOutput {
    metal::float4 member_3 [[color(0)]];
};
fragment restOutput rest(
  restInput varyings_3 [[stage_in]]
, metal::float4 pos_2 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_2 = { pos_2, varyings_3.uv_8 };
    metal::float4 _e5 = cur.sample(smp, in_2.uv, metal::level(0.0));
    metal::float4 _e11 = prev.sample(smp, in_2.uv, metal::level(0.0));
    metal::float3 d_3 = metal::abs(_e5.xyz - _e11.xyz);
    metal::float4 _e19 = motion.sample(smp, in_2.uv, metal::level(0.0));
    float _e23 = p.t;
    float count = _e19.x * _e23;
    return restOutput { metal::float4((metal::max(d_3.x, metal::max(d_3.y, d_3.z)) < 0.006) ? metal::min(count + 0.17, 1.0) : 0.0, 0.0, 0.0, 1.0) };
}


struct cameraInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct cameraOutput {
    metal::float4 member_4 [[color(0)]];
};
fragment cameraOutput camera(
  cameraInput varyings_4 [[stage_in]]
, metal::float4 pos_3 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    type_10 WIDE = type_10 {{1.0, 0.05, 0.02, 0.01, 0.005}};
    const Out in_3 = { pos_3, varyings_4.uv_8 };
    type_12 found = {};
    int i_2 = 0;
    type_13 k = {};
    int round = 0;
    metal::float3x3 s = {};
    metal::float3x3 g = {};
    metal::float3x3 h = {};
    metal::float3 tx = {};
    metal::float3 ty = {};
    metal::float3 q = {};
    metal::float2 r = {};
    int i_3 = {};
    float w = {};
    uint2 loop_bound_9 = uint2(4294967295u);
    bool loop_init_9 = true;
    while(true) {
        if (metal::all(loop_bound_9 == uint2(0u))) { break; }
        loop_bound_9 -= uint2(loop_bound_9.y == 0u, 1u);
        if (!loop_init_9) {
            int _e44 = i_2;
            i_2 = as_type<int>(as_type<uint>(_e44) + as_type<uint>(1));
        }
        loop_init_9 = false;
        int _e4 = i_2;
        if (_e4 < 108) {
        } else {
            break;
        }
        {
            int _e7 = i_2;
            int _e11 = i_2;
            metal::float2 at_10 = (metal::float2(static_cast<float>(naga_mod(_e7, 12)), static_cast<float>(naga_div(_e11, 12))) + metal::float2(0.5)) / metal::float2(12.0, 9.0);
            metal::float2 _e25 = cell(at_10, p);
            metal::float4 _e27 = motion.sample(smp, _e25, metal::level(0.0));
            metal::float3 f = _e27.xyz;
            int _e29 = i_2;
            bool _e34 = inside(at_10 - f.xy);
            found.inner[_e29] = metal::float3(f.xy, (_e34 ? 1.0 : 0.05) / (0.01 + f.z));
        }
    }
    uint2 loop_bound_10 = uint2(4294967295u);
    bool loop_init_10 = true;
    while(true) {
        if (metal::all(loop_bound_10 == uint2(0u))) { break; }
        loop_bound_10 -= uint2(loop_bound_10.y == 0u, 1u);
        if (!loop_init_10) {
            int _e366 = round;
            round = as_type<int>(as_type<uint>(_e366) + as_type<uint>(1));
        }
        loop_init_10 = false;
        int _e49 = round;
        if (_e49 < 5) {
        } else {
            break;
        }
        {
            s = metal::float3x3 {};
            g = metal::float3x3 {};
            h = metal::float3x3 {};
            tx = metal::float3(0.0);
            ty = metal::float3(0.0);
            q = metal::float3(0.0);
            r = metal::float2(0.0);
            int _e71 = round;
            float wide = WIDE.inner[_e71];
            i_3 = 0;
            uint2 loop_bound_11 = uint2(4294967295u);
            bool loop_init_11 = true;
            while(true) {
                if (metal::all(loop_bound_11 == uint2(0u))) { break; }
                loop_bound_11 -= uint2(loop_bound_11.y == 0u, 1u);
                if (!loop_init_11) {
                    int _e244 = i_3;
                    i_3 = as_type<int>(as_type<uint>(_e244) + as_type<uint>(1));
                }
                loop_init_11 = false;
                int _e76 = i_3;
                if (_e76 < 108) {
                } else {
                    break;
                }
                {
                    int _e79 = i_3;
                    int _e83 = i_3;
                    metal::float2 c_9 = ((metal::float2(static_cast<float>(naga_mod(_e79, 12)), static_cast<float>(naga_div(_e83, 12))) + metal::float2(0.5)) / metal::float2(12.0, 9.0)) - metal::float2(0.5);
                    int _e98 = i_3;
                    metal::float3 _e100 = found.inner[_e98];
                    metal::float2 to = c_9 - _e100.xy;
                    int _e103 = i_3;
                    float _e106 = found.inner[_e103].z;
                    w = _e106;
                    int _e108 = round;
                    if (_e108 > 0) {
                        float _e112 = k.inner[0];
                        float _e114 = k.inner[1];
                        float _e119 = k.inner[2];
                        float _e124 = k.inner[3];
                        float _e126 = k.inner[4];
                        float _e131 = k.inner[5];
                        float _e138 = k.inner[6];
                        float _e144 = k.inner[7];
                        metal::float2 guess = (c_9 + metal::float2((_e112 + (_e114 * c_9.x)) + (_e119 * c_9.y), (_e124 + (_e126 * c_9.x)) + (_e131 * c_9.y))) / metal::float2((1.0 + (_e138 * c_9.x)) + (_e144 * c_9.y));
                        metal::float2 e_1 = (guess - to) / metal::float2(wide);
                        float u = 1.0 + metal::dot(e_1, e_1);
                        float _e156 = w;
                        w = _e156 / (u * u);
                    }
                    metal::float3 one = metal::float3(1.0, c_9);
                    int _e161 = i_3;
                    metal::float3 _e163 = found.inner[_e161];
                    metal::float2 m_4 = -(_e163.xy);
                    metal::float3x3 _e166 = s;
                    float _e167 = w;
                    s = _e166 + (_e167 * metal::float3x3(one, one * c_9.x, one * c_9.y));
                    metal::float3x3 _e175 = g;
                    float _e176 = w;
                    g = _e175 + (_e176 * metal::float3x3((-(one) * c_9.x) * to.x, (-(one) * c_9.y) * to.x, metal::float3(0.0)));
                    metal::float3x3 _e192 = h;
                    float _e193 = w;
                    h = _e192 + (_e193 * metal::float3x3((-(one) * c_9.x) * to.y, (-(one) * c_9.y) * to.y, metal::float3(0.0)));
                    metal::float3 _e209 = tx;
                    float _e210 = w;
                    tx = _e209 + ((_e210 * one) * m_4.x);
                    metal::float3 _e215 = ty;
                    float _e216 = w;
                    ty = _e215 + ((_e216 * one) * m_4.y);
                    float l = metal::dot(to, to);
                    metal::float3 _e222 = q;
                    float _e223 = w;
                    q = _e222 + ((_e223 * l) * metal::float3(c_9.x * c_9.x, c_9.x * c_9.y, c_9.y * c_9.y));
                    metal::float2 _e237 = r;
                    float _e238 = w;
                    r = _e237 - ((_e238 * metal::dot(to, m_4)) * c_9);
                }
            }
            float _e248 = s[0].x;
            s[0].x = _e248 + 0.01;
            float _e253 = s[1].y;
            s[1].y = _e253 + 0.01;
            float _e258 = s[2].z;
            s[2].z = _e258 + 0.01;
            metal::float3x3 _e261 = s;
            metal::float3x3 _e262 = turned(_e261);
            metal::float3 _e264 = g[0];
            metal::float3 ga = _e262 * _e264;
            metal::float3 _e267 = g[1];
            metal::float3 gb = _e262 * _e267;
            metal::float3 _e270 = h[0];
            metal::float3 ha = _e262 * _e270;
            metal::float3 _e273 = h[1];
            metal::float3 hb = _e262 * _e273;
            float _e276 = q.x;
            metal::float3 _e280 = g[0];
            metal::float3 _e284 = h[0];
            float m00_ = ((_e276 + 1.0) - metal::dot(_e280, ga)) - metal::dot(_e284, ha);
            float _e288 = q.y;
            metal::float3 _e290 = g[0];
            metal::float3 _e294 = h[0];
            float m01_ = (_e288 - metal::dot(_e290, gb)) - metal::dot(_e294, hb);
            float _e298 = q.z;
            metal::float3 _e302 = g[1];
            metal::float3 _e306 = h[1];
            float m11_ = ((_e298 + 1.0) - metal::dot(_e302, gb)) - metal::dot(_e306, hb);
            float _e310 = r.x;
            metal::float3 _e311 = tx;
            metal::float3 _e314 = ty;
            float v0_ = (_e310 - metal::dot(ga, _e311)) - metal::dot(ha, _e314);
            float _e318 = r.y;
            metal::float3 _e319 = tx;
            metal::float3 _e322 = ty;
            float v1_ = (_e318 - metal::dot(gb, _e319)) - metal::dot(hb, _e322);
            float d_4 = 1.0 / metal::max((m00_ * m11_) - (m01_ * m01_), 0.000000001);
            metal::float2 z = metal::float2((m11_ * v0_) - (m01_ * v1_), (m00_ * v1_) - (m01_ * v0_)) * d_4;
            metal::float3 _e340 = tx;
            metal::float3 x_3 = ((_e262 * _e340) - (ga * z.x)) - (gb * z.y);
            metal::float3 _e348 = ty;
            metal::float3 y_3 = ((_e262 * _e348) - (ha * z.x)) - (hb * z.y);
            k = type_13 {{x_3.x, x_3.y, x_3.z, y_3.x, y_3.y, y_3.z, z.x, z.y}};
        }
    }
    if (in_3.uv.x < 0.5) {
        float _e373 = k.inner[0];
        float _e375 = k.inner[1];
        float _e377 = k.inner[2];
        float _e379 = k.inner[3];
        return cameraOutput { metal::float4(_e373, _e375, _e377, _e379) };
    }
    float _e382 = k.inner[4];
    float _e384 = k.inner[5];
    float _e386 = k.inner[6];
    float _e388 = k.inner[7];
    return cameraOutput { metal::float4(_e382, _e384, _e386, _e388) };
}


struct searchInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct searchOutput {
    metal::float4 member_5 [[color(0)]];
};
fragment searchOutput search(
  searchInput varyings_5 [[stage_in]]
, metal::float4 pos_4 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> back [[texture(3)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    type_9 here_1 = {};
    const Out in_4 = { pos_4, varyings_5.uv_8 };
    int i_4 = 0;
    metal::float2 best = metal::float2(0.0);
    float cost = 1000000000.0;
    int y_1 = -5;
    int x_1 = {};
    metal::float2 cam = metal::float2(0.0);
    int i_5 = 0;
    int i_6 = 0;
    int i_7 = 1;
    metal::float2 o = {};
    uint2 loop_bound_12 = uint2(4294967295u);
    bool loop_init_12 = true;
    while(true) {
        if (metal::all(loop_bound_12 == uint2(0u))) { break; }
        loop_bound_12 -= uint2(loop_bound_12.y == 0u, 1u);
        if (!loop_init_12) {
            int _e25 = i_4;
            i_4 = as_type<int>(as_type<uint>(_e25) + as_type<uint>(1));
        }
        loop_init_12 = false;
        int _e3 = i_4;
        if (_e3 < 9) {
        } else {
            break;
        }
        {
            int _e7 = i_4;
            int _e13 = i_4;
            metal::float2 _e15 = tap.inner[_e13];
            metal::float2 _e18 = p.texel;
            metal::float4 _e22 = cur.sample(smp, in_4.uv + (_e15 * _e18), metal::level(0.0));
            here_1.inner[_e7] = _e22.xy;
        }
    }
    float _e35 = p.parent.x;
    if (_e35 == 0.0) {
        uint2 loop_bound_13 = uint2(4294967295u);
        bool loop_init_13 = true;
        while(true) {
            if (metal::all(loop_bound_13 == uint2(0u))) { break; }
            loop_bound_13 -= uint2(loop_bound_13.y == 0u, 1u);
            if (!loop_init_13) {
                int _e74 = y_1;
                y_1 = as_type<int>(as_type<uint>(_e74) + as_type<uint>(1));
            }
            loop_init_13 = false;
            int _e40 = y_1;
            if (_e40 <= 5) {
            } else {
                break;
            }
            {
                x_1 = -8;
                uint2 loop_bound_14 = uint2(4294967295u);
                bool loop_init_14 = true;
                while(true) {
                    if (metal::all(loop_bound_14 == uint2(0u))) { break; }
                    loop_bound_14 -= uint2(loop_bound_14.y == 0u, 1u);
                    if (!loop_init_14) {
                        int _e71 = x_1;
                        x_1 = as_type<int>(as_type<uint>(_e71) + as_type<uint>(1));
                    }
                    loop_init_14 = false;
                    int _e45 = x_1;
                    if (_e45 <= 8) {
                    } else {
                        break;
                    }
                    {
                        int _e48 = x_1;
                        int _e50 = y_1;
                        metal::float2 _e55 = p.texel;
                        metal::float2 v_8 = metal::float2(static_cast<float>(_e48), static_cast<float>(_e50)) * _e55;
                        float _e58 = differs(in_4.uv, v_8, prev, smp, p, tap, here_1);
                        int _e59 = x_1;
                        int _e61 = y_1;
                        float c_10 = _e58 + (0.0012 * metal::length(metal::float2(static_cast<float>(_e59), static_cast<float>(_e61))));
                        float _e68 = cost;
                        if (c_10 < _e68) {
                            cost = c_10;
                            best = v_8;
                        }
                    }
                }
            }
        }
    } else {
        bool steady = metal::uint2(mask.get_width(), mask.get_height()).x == 2u;
        if (steady) {
            metal::float2 _e85 = by_camera(in_4.uv, p, mask);
            cam = _e85;
        }
        float _e92 = p.texel.x;
        float pull_1 = (steady ? 0.001 : 0.0) / _e92;
        uint2 loop_bound_15 = uint2(4294967295u);
        bool loop_init_15 = true;
        while(true) {
            if (metal::all(loop_bound_15 == uint2(0u))) { break; }
            loop_bound_15 -= uint2(loop_bound_15.y == 0u, 1u);
            if (!loop_init_15) {
                int _e130 = i_5;
                i_5 = as_type<int>(as_type<uint>(_e130) + as_type<uint>(1));
            }
            loop_init_15 = false;
            int _e96 = i_5;
            if (_e96 < 5) {
            } else {
                break;
            }
            {
                int _e103 = i_5;
                metal::float2 _e105 = tap.inner[_e103];
                metal::float2 _e108 = p.parent;
                metal::float2 _e111 = cell(in_4.uv + (_e105 * _e108), p);
                metal::float4 _e113 = motion.sample(smp, _e111, metal::level(0.0));
                metal::float2 v_9 = _e113.xy;
                float _e116 = differs(in_4.uv, v_9, prev, smp, p, tap, here_1);
                int _e117 = i_5;
                metal::float2 _e124 = cam;
                float _e125 = off(v_9, _e124, pull_1);
                float c_11 = (_e116 + (0.0005 * static_cast<float>(metal::min(_e117, 1)))) + _e125;
                float _e127 = cost;
                if (c_11 < _e127) {
                    cost = c_11;
                    best = v_9;
                }
            }
        }
        metal::float2 _e135 = cell(in_4.uv, p);
        metal::float4 _e137 = motion.sample(smp, _e135, metal::level(0.0));
        metal::float2 whole_1 = _e137.xy;
        float _e139 = cost;
        metal::float2 _e140 = best;
        metal::float2 _e144 = p.texel;
        cost = _e139 + (0.004 * metal::min(metal::length((_e140 - whole_1) / _e144), 4.0));
        float _e155 = differs(in_4.uv, metal::float2(0.0), prev, smp, p, tap, here_1);
        metal::float2 _e158 = cam;
        float _e159 = off(metal::float2(0.0), _e158, pull_1);
        metal::float2 _e163 = p.texel;
        float still = (_e155 + _e159) + (0.004 * metal::min(metal::length(whole_1 / _e163), 4.0));
        float _e171 = cost;
        if (still < _e171) {
            cost = still;
            best = metal::float2(0.0);
        }
        float _e177 = p.t;
        if (_e177 > 0.0) {
            uint2 loop_bound_16 = uint2(4294967295u);
            bool loop_init_16 = true;
            while(true) {
                if (metal::all(loop_bound_16 == uint2(0u))) { break; }
                loop_bound_16 -= uint2(loop_bound_16.y == 0u, 1u);
                if (!loop_init_16) {
                    int _e212 = i_6;
                    i_6 = as_type<int>(as_type<uint>(_e212) + as_type<uint>(1));
                }
                loop_init_16 = false;
                int _e182 = i_6;
                if (_e182 < 2) {
                } else {
                    break;
                }
                {
                    int _e189 = i_6;
                    metal::float2 _e193 = tap.inner[as_type<int>(as_type<uint>(_e189) * as_type<uint>(5))];
                    metal::float2 _e196 = p.parent;
                    metal::float4 _e200 = back.sample(smp, in_4.uv + (_e193 * _e196), metal::level(0.0));
                    metal::float2 v_10 = _e200.xy;
                    float _e203 = differs(in_4.uv, v_10, prev, smp, p, tap, here_1);
                    metal::float2 _e206 = cam;
                    float _e207 = off(v_10, _e206, pull_1);
                    float c_12 = (_e203 - 0.003) + _e207;
                    float _e209 = cost;
                    if (c_12 < _e209) {
                        cost = c_12;
                        best = v_10;
                    }
                }
            }
        }
        if (steady) {
            metal::float2 _e215 = cam;
            float _e216 = differs(in_4.uv, _e215, prev, smp, p, tap, here_1);
            float c_13 = _e216 - 0.004;
            float _e219 = cost;
            if (c_13 < _e219) {
                cost = c_13;
                metal::float2 _e221 = cam;
                best = _e221;
            }
        }
        metal::float2 start = best;
        uint2 loop_bound_17 = uint2(4294967295u);
        bool loop_init_17 = true;
        while(true) {
            if (metal::all(loop_bound_17 == uint2(0u))) { break; }
            loop_bound_17 -= uint2(loop_bound_17.y == 0u, 1u);
            if (!loop_init_17) {
                int _e266 = i_7;
                i_7 = as_type<int>(as_type<uint>(_e266) + as_type<uint>(1));
            }
            loop_init_17 = false;
            int _e225 = i_7;
            if (_e225 < 9) {
            } else {
                break;
            }
            {
                int _e229 = i_7;
                metal::float2 _e231 = tap.inner[_e229];
                o = _e231;
                int _e233 = i_7;
                if (_e233 > 4) {
                    metal::float2 _e236 = o;
                    o = _e236 * 0.5;
                }
                metal::float2 _e239 = o;
                metal::float2 _e242 = p.texel;
                metal::float2 v_11 = start + (_e239 * _e242);
                float _e246 = differs(in_4.uv, v_11, prev, smp, p, tap, here_1);
                metal::float2 _e252 = p.texel;
                metal::float2 _e260 = cam;
                float _e261 = off(v_11, _e260, pull_1);
                float c_14 = ((_e246 + 0.0005) + (0.004 * metal::min(metal::length((v_11 - whole_1) / _e252), 4.0))) + _e261;
                float _e263 = cost;
                if (c_14 < _e263) {
                    cost = c_14;
                    best = v_11;
                }
            }
        }
        metal::float2 _e269 = best;
        float _e270 = differs(in_4.uv, _e269, prev, smp, p, tap, here_1);
        metal::float2 _e272 = best;
        metal::float2 _e278 = p.texel;
        float _e281 = differs(in_4.uv, _e272 - (metal::float2(0.5, 0.0) * _e278), prev, smp, p, tap, here_1);
        metal::float2 _e283 = best;
        metal::float2 _e289 = p.texel;
        float _e292 = differs(in_4.uv, _e283 + (metal::float2(0.5, 0.0) * _e289), prev, smp, p, tap, here_1);
        metal::float2 _e294 = best;
        metal::float2 _e300 = p.texel;
        float _e303 = differs(in_4.uv, _e294 - (metal::float2(0.0, 0.5) * _e300), prev, smp, p, tap, here_1);
        metal::float2 _e305 = best;
        metal::float2 _e311 = p.texel;
        float _e314 = differs(in_4.uv, _e305 + (metal::float2(0.0, 0.5) * _e311), prev, smp, p, tap, here_1);
        metal::float4 side = metal::float4(_e281, _e292, _e303, _e314);
        metal::float2 _e316 = best;
        float _e319 = lowest(side.x, _e270, side.y);
        float _e322 = lowest(side.z, _e270, side.w);
        metal::float2 _e328 = p.texel;
        best = _e316 + ((0.5 * metal::float2(_e319, _e322)) * _e328);
    }
    metal::float2 _e331 = best;
    float _e332 = cost;
    return searchOutput { metal::float4(_e331, metal::max(_e332, 0.0), 1.0) };
}


struct agreeInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct agreeOutput {
    metal::float4 member_6 [[color(0)]];
};
fragment agreeOutput agree(
  agreeInput varyings_6 [[stage_in]]
, metal::float4 pos_5 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_5 = { pos_5, varyings_6.uv_8 };
    type_15 all = {};
    type_16 weight = {};
    int i_8 = 0;
    metal::float3 best_1 = {};
    float least = 1000000000.0;
    int i_9 = 0;
    float sum_2 = {};
    int j = {};
    uint2 loop_bound_18 = uint2(4294967295u);
    bool loop_init_18 = true;
    while(true) {
        if (metal::all(loop_bound_18 == uint2(0u))) { break; }
        loop_bound_18 -= uint2(loop_bound_18.y == 0u, 1u);
        if (!loop_init_18) {
            int _e45 = i_8;
            i_8 = as_type<int>(as_type<uint>(_e45) + as_type<uint>(1));
        }
        loop_init_18 = false;
        int _e5 = i_8;
        if (_e5 < 9) {
        } else {
            break;
        }
        {
            int _e8 = i_8;
            int _e13 = i_8;
            int _e19 = i_8;
            metal::float2 _e28 = p.parent;
            metal::float4 _e32 = motion.sample(smp, in_5.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e13, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e19, 3)) - as_type<uint>(1)))) * _e28), metal::level(0.0));
            all.inner[_e8] = _e32.xyz;
            int _e34 = i_8;
            int _e36 = i_8;
            float _e39 = all.inner[_e36].z;
            weight.inner[_e34] = 1.0 / (0.004 + _e39);
        }
    }
    metal::float3 _e48 = all.inner[4];
    best_1 = _e48;
    uint2 loop_bound_19 = uint2(4294967295u);
    bool loop_init_19 = true;
    while(true) {
        if (metal::all(loop_bound_19 == uint2(0u))) { break; }
        loop_bound_19 -= uint2(loop_bound_19.y == 0u, 1u);
        if (!loop_init_19) {
            int _e91 = i_9;
            i_9 = as_type<int>(as_type<uint>(_e91) + as_type<uint>(1));
        }
        loop_init_19 = false;
        int _e54 = i_9;
        if (_e54 < 9) {
        } else {
            break;
        }
        {
            sum_2 = 0.0;
            j = 0;
            uint2 loop_bound_20 = uint2(4294967295u);
            bool loop_init_20 = true;
            while(true) {
                if (metal::all(loop_bound_20 == uint2(0u))) { break; }
                loop_bound_20 -= uint2(loop_bound_20.y == 0u, 1u);
                if (!loop_init_20) {
                    int _e81 = j;
                    j = as_type<int>(as_type<uint>(_e81) + as_type<uint>(1));
                }
                loop_init_20 = false;
                int _e61 = j;
                if (_e61 < 9) {
                } else {
                    break;
                }
                {
                    float _e64 = sum_2;
                    int _e65 = j;
                    float _e67 = weight.inner[_e65];
                    int _e68 = i_9;
                    metal::float3 _e70 = all.inner[_e68];
                    int _e72 = j;
                    metal::float3 _e74 = all.inner[_e72];
                    sum_2 = _e64 + (_e67 * metal::length(_e70.xy - _e74.xy));
                }
            }
            float _e83 = sum_2;
            float _e84 = least;
            if (_e83 < _e84) {
                float _e86 = sum_2;
                least = _e86;
                int _e87 = i_9;
                metal::float3 _e89 = all.inner[_e87];
                best_1 = _e89;
            }
        }
    }
    metal::float3 _e93 = best_1;
    float _e97 = all.inner[4].z;
    return agreeOutput { metal::float4(_e93.xy, _e97, 1.0) };
}


struct outlineInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct outlineOutput {
    metal::float4 member_7 [[color(0)]];
};
fragment outlineOutput outline(
  outlineInput varyings_7 [[stage_in]]
, metal::float4 pos_6 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> back [[texture(3)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    const Out in_6 = { pos_6, varyings_7.uv_8 };
    type_17 v = {};
    float apart = 0.0;
    float covered_2 = {};
    int i_10 = 0;
    metal::float2 best_2 = {};
    float cost_1 = {};
    int i_11 = 0;
    metal::float2 _e4 = cell(in_6.uv, p);
    metal::float4 m_5 = motion.sample(smp, _e4, metal::level(0.0));
    metal::float4 _e14 = back.sample(smp, in_6.uv, metal::level(0.0));
    covered_2 = _e14.y;
    uint2 loop_bound_21 = uint2(4294967295u);
    bool loop_init_21 = true;
    while(true) {
        if (metal::all(loop_bound_21 == uint2(0u))) { break; }
        loop_bound_21 -= uint2(loop_bound_21.y == 0u, 1u);
        if (!loop_init_21) {
            int _e80 = i_10;
            i_10 = as_type<int>(as_type<uint>(_e80) + as_type<uint>(1));
        }
        loop_init_21 = false;
        int _e19 = i_10;
        if (_e19 < 8) {
        } else {
            break;
        }
        {
            int _e22 = i_10;
            int _e28 = i_10;
            metal::float2 _e32 = tap.inner[as_type<int>(as_type<uint>(_e28) + as_type<uint>(1))];
            int _e33 = i_10;
            metal::float2 _e42 = p.parent;
            metal::float2 _e45 = cell(in_6.uv + ((_e32 * ((_e33 > 3) ? 0.5 : 1.0)) * _e42), p);
            metal::float4 _e47 = motion.sample(smp, _e45, metal::level(0.0));
            v.inner[_e22] = _e47.xy;
            float _e49 = apart;
            int _e50 = i_10;
            metal::float2 _e52 = v.inner[_e50];
            float _e55 = long_(_e52 - m_5.xy, p);
            apart = metal::max(_e49, _e55);
            int _e57 = i_10;
            if (_e57 < 4) {
                float _e60 = covered_2;
                int _e65 = i_10;
                metal::float2 _e69 = tap.inner[as_type<int>(as_type<uint>(_e65) + as_type<uint>(1))];
                metal::float2 _e72 = p.parent;
                metal::float4 _e76 = back.sample(smp, in_6.uv + (_e69 * _e72), metal::level(0.0));
                covered_2 = metal::max(_e60, _e76.y);
            }
        }
    }
    best_2 = m_5.xy;
    float _e86 = unlike(in_6.uv, m_5.xy, cur, prev, smp, p, tap);
    cost_1 = _e86;
    float _e88 = apart;
    if (_e88 < 0.35) {
        metal::float4 _e95 = motion.sample(smp, in_6.uv, metal::level(0.0));
        best_2 = _e95.xy;
    } else {
        float _e97 = cost_1;
        cost_1 = _e97 - 0.01;
        uint2 loop_bound_22 = uint2(4294967295u);
        bool loop_init_22 = true;
        while(true) {
            if (metal::all(loop_bound_22 == uint2(0u))) { break; }
            loop_bound_22 -= uint2(loop_bound_22.y == 0u, 1u);
            if (!loop_init_22) {
                int _e116 = i_11;
                i_11 = as_type<int>(as_type<uint>(_e116) + as_type<uint>(1));
            }
            loop_init_22 = false;
            int _e102 = i_11;
            if (_e102 < 8) {
            } else {
                break;
            }
            {
                int _e106 = i_11;
                metal::float2 _e108 = v.inner[_e106];
                float _e109 = unlike(in_6.uv, _e108, cur, prev, smp, p, tap);
                float _e110 = cost_1;
                if (_e109 < _e110) {
                    cost_1 = _e109;
                    int _e112 = i_11;
                    metal::float2 _e114 = v.inner[_e112];
                    best_2 = _e114;
                }
            }
        }
    }
    {
        metal::float2 _e119 = by_camera(in_6.uv, p, mask);
        float _e121 = unlike(in_6.uv, _e119, cur, prev, smp, p, tap);
        float c_15 = _e121 - 0.01;
        float _e124 = cost_1;
        if (c_15 < _e124) {
            cost_1 = c_15;
            best_2 = _e119;
        }
    }
    float _e126 = cost_1;
    if (_e126 > 0.04) {
        metal::float2 _e130 = by_camera(in_6.uv, p, mask);
        bool _e133 = inside(in_6.uv - _e130);
        if (!(_e133)) {
            best_2 = _e130;
            cost_1 = 0.03;
        }
    }
    metal::float2 _e136 = best_2;
    float _e137 = cost_1;
    float _e140 = covered_2;
    return outlineOutput { metal::float4(_e136, metal::max(_e137, 0.0), _e140) };
}


struct smoothInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct smoothOutput {
    metal::float4 member_8 [[color(0)]];
};
fragment smoothOutput smooth(
  smoothInput varyings_8 [[stage_in]]
, metal::float4 pos_7 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_7 = { pos_7, varyings_8.uv_8 };
    type_18 all_1 = {};
    float apart_1 = 0.0;
    int i_12 = 0;
    metal::float4 best_3 = {};
    float least_1 = 1000000000.0;
    int i_13 = 0;
    float sum_3 = {};
    int j_1 = {};
    uint2 loop_bound_23 = uint2(4294967295u);
    bool loop_init_23 = true;
    while(true) {
        if (metal::all(loop_bound_23 == uint2(0u))) { break; }
        loop_bound_23 -= uint2(loop_bound_23.y == 0u, 1u);
        if (!loop_init_23) {
            int _e46 = i_12;
            i_12 = as_type<int>(as_type<uint>(_e46) + as_type<uint>(1));
        }
        loop_init_23 = false;
        int _e6 = i_12;
        if (_e6 < 9) {
        } else {
            break;
        }
        {
            int _e9 = i_12;
            int _e14 = i_12;
            int _e20 = i_12;
            metal::float2 _e29 = p.parent;
            metal::float4 _e33 = motion.sample(smp, in_7.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e14, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e20, 3)) - as_type<uint>(1)))) * _e29), metal::level(0.0));
            all_1.inner[_e9] = _e33;
            float _e34 = apart_1;
            int _e35 = i_12;
            metal::float4 _e37 = all_1.inner[_e35];
            metal::float4 _e40 = all_1.inner[0];
            float _e43 = long_(_e37.xy - _e40.xy, p);
            apart_1 = metal::max(_e34, _e43);
        }
    }
    float _e48 = apart_1;
    if (_e48 < 0.35) {
        metal::float4 _e52 = all_1.inner[4];
        return smoothOutput { _e52 };
    }
    metal::float4 _e54 = all_1.inner[4];
    best_3 = _e54;
    uint2 loop_bound_24 = uint2(4294967295u);
    bool loop_init_24 = true;
    while(true) {
        if (metal::all(loop_bound_24 == uint2(0u))) { break; }
        loop_bound_24 -= uint2(loop_bound_24.y == 0u, 1u);
        if (!loop_init_24) {
            int _e102 = i_13;
            i_13 = as_type<int>(as_type<uint>(_e102) + as_type<uint>(1));
        }
        loop_init_24 = false;
        int _e60 = i_13;
        if (_e60 < 9) {
        } else {
            break;
        }
        {
            sum_3 = 0.0;
            j_1 = 0;
            uint2 loop_bound_25 = uint2(4294967295u);
            bool loop_init_25 = true;
            while(true) {
                if (metal::all(loop_bound_25 == uint2(0u))) { break; }
                loop_bound_25 -= uint2(loop_bound_25.y == 0u, 1u);
                if (!loop_init_25) {
                    int _e92 = j_1;
                    j_1 = as_type<int>(as_type<uint>(_e92) + as_type<uint>(1));
                }
                loop_init_25 = false;
                int _e67 = j_1;
                if (_e67 < 9) {
                } else {
                    break;
                }
                {
                    float _e70 = sum_3;
                    int _e71 = i_13;
                    metal::float4 _e73 = all_1.inner[_e71];
                    int _e75 = j_1;
                    metal::float4 _e77 = all_1.inner[_e75];
                    float _e80 = long_(_e73.xy - _e77.xy, p);
                    int _e83 = j_1;
                    float _e86 = all_1.inner[_e83].z;
                    sum_3 = _e70 + (metal::min(_e80, 8.0) / (0.02 + _e86));
                }
            }
            float _e94 = sum_3;
            float _e95 = least_1;
            if (_e94 < _e95) {
                float _e97 = sum_3;
                least_1 = _e97;
                int _e98 = i_13;
                metal::float4 _e100 = all_1.inner[_e98];
                best_3 = _e100;
            }
        }
    }
    metal::float4 _e104 = best_3;
    float _e108 = all_1.inner[4].w;
    return smoothOutput { metal::float4(_e104.xyz, _e108) };
}


struct sceneInput {
};
struct sceneOutput {
    metal::float4 pos [[position]];
    metal::float2 uv [[user(loc0), center_perspective]];
    uint cut [[user(loc1), flat]];
};
vertex sceneOutput scene(
  uint i_14 [[vertex_id]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
) {
    Out _e1 = corner(i_14);
    bool _e6 = is_cut(motion, smp);
    const auto _tmp_1 = Scene {_e1.pos, _e1.uv, _e6 ? 1u : 0u};
    return sceneOutput { _tmp_1.pos, _tmp_1.uv, _tmp_1.cut };
}


struct chooseInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
    uint cut [[user(loc1), flat]];
};
struct chooseOutput {
    metal::float4 member_10 [[color(0)]];
};
fragment chooseOutput choose(
  chooseInput varyings_10 [[stage_in]]
, metal::float4 pos_8 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> back [[texture(3)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    type_19 round_1 = type_19 {{metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(4.0, 0.0), metal::float2(-4.0, 0.0), metal::float2(0.0, 4.0), metal::float2(0.0, -4.0)}};
    const Scene in_8 = { pos_8, varyings_10.uv_8, varyings_10.cut };
    metal::float2 best_4 = {};
    float cost_2 = 1000000000.0;
    float share = {};
    bool near = {};
    int i_15 = 0;
    metal::float2 v_1 = {};
    bool local = {};
    bool local_1 = {};
    bool local_2 = {};
    bool local_3 = {};
    bool local_4 = {};
    bool local_5 = {};
    bool local_6 = {};
    if (in_8.cut == 1u) {
        float _e6 = p.t;
        return chooseOutput { metal::float4(0.0, 0.0, metal::step(0.5, _e6), 9.0) };
    }
    metal::float2 uv_9 = in_8.uv;
    metal::float4 _e14 = in_cur(uv_9, motion, smp);
    metal::float2 c0_ = _e14.xy;
    metal::float4 _e16 = in_prev(uv_9, smp, back);
    metal::float2 c1_ = _e16.xy;
    float _e20 = p.t;
    metal::float4 _e25 = in_cur(uv_9 + (c0_ * (1.0 - _e20)), motion, smp);
    metal::float2 c2_ = _e25.xy;
    float _e29 = p.t;
    metal::float4 _e32 = in_prev(uv_9 - (c1_ * _e29), smp, back);
    metal::float2 c3_ = _e32.xy;
    best_4 = c2_;
    float _e39 = p.t;
    share = _e39;
    metal::float4 _e41 = in_cur(uv_9, motion, smp);
    near = _e41.w > 0.0;
    float _e47 = long_(c0_ - c1_, p);
    float _e49 = long_(c0_ - c2_, p);
    float _e52 = long_(c0_ - c3_, p);
    bool easy = ((_e47 + _e49) + _e52) < 1.0;
    int n = easy ? 1 : 16;
    uint2 loop_bound_26 = uint2(4294967295u);
    bool loop_init_26 = true;
    while(true) {
        if (metal::all(loop_bound_26 == uint2(0u))) { break; }
        loop_bound_26 -= uint2(loop_bound_26.y == 0u, 1u);
        if (!loop_init_26) {
            int _e240 = i_15;
            i_15 = as_type<int>(as_type<uint>(_e240) + as_type<uint>(1));
        }
        loop_init_26 = false;
        int _e61 = i_15;
        if (_e61 < n) {
        } else {
            break;
        }
        {
            v_1 = c2_;
            int _e64 = i_15;
            if (_e64 == 1) {
                v_1 = c3_;
            } else {
                int _e67 = i_15;
                if (_e67 == 2) {
                    v_1 = c0_;
                } else {
                    int _e70 = i_15;
                    if (_e70 == 3) {
                        v_1 = c1_;
                    } else {
                        int _e73 = i_15;
                        if (_e73 > 3) {
                            int _e77 = i_15;
                            metal::float2 _e81 = round_1.inner[as_type<int>(as_type<uint>(_e77) - as_type<uint>(4))];
                            metal::float2 _e86 = p.texel;
                            metal::float2 at_11 = uv_9 + ((_e81 * 6.0) * _e86);
                            int _e89 = i_15;
                            if (naga_mod(_e89, 2) == 0) {
                                metal::float4 _e94 = in_cur(at_11, motion, smp);
                                v_1 = _e94.xy;
                            } else {
                                metal::float4 _e96 = in_prev(at_11, smp, back);
                                v_1 = _e96.xy;
                            }
                        }
                    }
                }
            }
            metal::float2 _e98 = v_1;
            float _e101 = p.t;
            metal::float2 a_9 = uv_9 - (_e98 * _e101);
            metal::float2 _e104 = v_1;
            float _e107 = p.t;
            metal::float2 b_7 = uv_9 + (_e104 * (1.0 - _e107));
            metal::float4 _e112 = in_prev(a_9, smp, back);
            metal::float4 _e113 = in_cur(b_7, motion, smp);
            bool _e114 = inside(a_9);
            if (_e114) {
                if (_e112.w > 0.0) {
                    bool _e122 = covers(a_9, smp, p, mask, tap);
                    local_1 = _e122;
                } else {
                    local_1 = false;
                }
                bool _e124 = local_1;
                local = !(_e124);
            } else {
                local = false;
            }
            bool has_a = local;
            bool _e128 = inside(b_7);
            if (_e128) {
                if (_e113.w > 0.0) {
                    bool _e136 = covers(b_7, smp, p, mask, tap);
                    local_3 = _e136;
                } else {
                    local_3 = false;
                }
                bool _e138 = local_3;
                local_2 = !(_e138);
            } else {
                local_2 = false;
            }
            bool has_b = local_2;
            bool _e142 = near;
            if (!(_e142)) {
                local_4 = _e112.w > 0.0;
            } else {
                local_4 = true;
            }
            bool _e150 = local_4;
            if (!(_e150)) {
                local_5 = _e113.w > 0.0;
            } else {
                local_5 = true;
            }
            bool _e158 = local_5;
            near = _e158;
            metal::float2 _e160 = v_1;
            float _e162 = long_(_e112.xy - _e160, p);
            float ea = metal::min(_e162 * 0.5, 1.0);
            metal::float2 _e168 = v_1;
            float _e170 = long_(_e113.xy - _e168, p);
            float eb = metal::min(_e170 * 0.5, 1.0);
            if (has_a) {
                local_6 = has_b;
            } else {
                local_6 = false;
            }
            bool _e178 = local_6;
            if (_e178) {
                metal::float2 _e179 = v_1;
                float _e180 = misfit(uv_9, _e179, cur, prev, smp, p, tap);
                float c_16 = _e180 + ((0.06 * (ea + eb)) * 0.5);
                float _e187 = cost_2;
                if (c_16 < (_e187 - 0.0005)) {
                    cost_2 = c_16;
                    metal::float2 _e191 = v_1;
                    best_4 = _e191;
                    float _e194 = p.t;
                    share = _e194;
                }
            }
            if (has_b) {
                float c_17 = ((0.07 + (0.12 * eb)) + (!(has_a) ? 0.0 : (0.04 * (1.0 - ea)))) - (metal::min(_e113.z, 0.1) * 0.3);
                float _e213 = cost_2;
                if (c_17 < _e213) {
                    cost_2 = c_17;
                    metal::float2 _e215 = v_1;
                    best_4 = _e215;
                    share = 1.0;
                }
            }
            if (has_a) {
                float c_18 = ((0.07 + (0.12 * ea)) + (!(has_b) ? 0.0 : (0.04 * (1.0 - eb)))) - (metal::min(_e112.z, 0.1) * 0.3);
                float _e235 = cost_2;
                if (c_18 < _e235) {
                    cost_2 = c_18;
                    metal::float2 _e237 = v_1;
                    best_4 = _e237;
                    share = 0.0;
                }
            }
        }
    }
    metal::float2 _e242 = best_4;
    float _e243 = share;
    float _e244 = cost_2;
    float _e245 = cost_2;
    bool _e249 = near;
    return chooseOutput { metal::float4(_e242, _e243, _e249 ? (-(_e245) - 0.001) : _e244) };
}


struct settleInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct settleOutput {
    metal::float4 member_11 [[color(0)]];
};
fragment settleOutput settle(
  settleInput varyings_11 [[stage_in]]
, metal::float4 pos_9 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_9 = { pos_9, varyings_11.uv_8 };
    type_18 all_2 = {};
    float apart_2 = 0.0;
    int i_16 = 0;
    metal::float4 best_5 = {};
    float least_2 = 1000000000.0;
    float low = 9.0;
    int i_17 = 0;
    float sum_4 = {};
    int j_2 = {};
    uint2 loop_bound_27 = uint2(4294967295u);
    bool loop_init_27 = true;
    while(true) {
        if (metal::all(loop_bound_27 == uint2(0u))) { break; }
        loop_bound_27 -= uint2(loop_bound_27.y == 0u, 1u);
        if (!loop_init_27) {
            int _e58 = i_16;
            i_16 = as_type<int>(as_type<uint>(_e58) + as_type<uint>(1));
        }
        loop_init_27 = false;
        int _e6 = i_16;
        if (_e6 < 9) {
        } else {
            break;
        }
        {
            int _e9 = i_16;
            int _e14 = i_16;
            int _e20 = i_16;
            metal::float2 _e29 = p.parent;
            metal::float4 _e33 = motion.sample(smp, in_9.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e14, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e20, 3)) - as_type<uint>(1)))) * _e29), metal::level(0.0));
            all_2.inner[_e9] = _e33;
            float _e34 = apart_2;
            int _e35 = i_16;
            metal::float4 _e37 = all_2.inner[_e35];
            metal::float4 _e40 = all_2.inner[0];
            float _e43 = long_(_e37.xy - _e40.xy, p);
            int _e44 = i_16;
            float _e47 = all_2.inner[_e44].z;
            float _e50 = all_2.inner[0].z;
            apart_2 = metal::max(_e34, _e43 + (9.0 * metal::abs(_e47 - _e50)));
        }
    }
    float _e60 = apart_2;
    if (_e60 < 0.35) {
        metal::float4 _e64 = all_2.inner[4];
        return settleOutput { _e64 };
    }
    metal::float4 _e66 = all_2.inner[4];
    best_5 = _e66;
    uint2 loop_bound_28 = uint2(4294967295u);
    bool loop_init_28 = true;
    while(true) {
        if (metal::all(loop_bound_28 == uint2(0u))) { break; }
        loop_bound_28 -= uint2(loop_bound_28.y == 0u, 1u);
        if (!loop_init_28) {
            int _e142 = i_17;
            i_17 = as_type<int>(as_type<uint>(_e142) + as_type<uint>(1));
        }
        loop_init_28 = false;
        int _e74 = i_17;
        if (_e74 < 9) {
        } else {
            break;
        }
        {
            sum_4 = 0.0;
            float _e79 = low;
            int _e80 = i_17;
            float _e83 = all_2.inner[_e80].w;
            low = metal::min(_e79, _e83);
            j_2 = 0;
            uint2 loop_bound_29 = uint2(4294967295u);
            bool loop_init_29 = true;
            while(true) {
                if (metal::all(loop_bound_29 == uint2(0u))) { break; }
                loop_bound_29 -= uint2(loop_bound_29.y == 0u, 1u);
                if (!loop_init_29) {
                    int _e126 = j_2;
                    j_2 = as_type<int>(as_type<uint>(_e126) + as_type<uint>(1));
                }
                loop_init_29 = false;
                int _e87 = j_2;
                if (_e87 < 9) {
                } else {
                    break;
                }
                {
                    float _e90 = sum_4;
                    int _e91 = i_17;
                    metal::float4 _e93 = all_2.inner[_e91];
                    int _e95 = j_2;
                    metal::float4 _e97 = all_2.inner[_e95];
                    float _e100 = long_(_e93.xy - _e97.xy, p);
                    int _e103 = i_17;
                    float _e106 = all_2.inner[_e103].z;
                    int _e107 = j_2;
                    float _e110 = all_2.inner[_e107].z;
                    int _e116 = j_2;
                    float _e119 = all_2.inner[_e116].w;
                    sum_4 = _e90 + ((metal::min(_e100, 8.0) + (3.0 * metal::abs(_e106 - _e110))) / (0.02 + metal::abs(_e119)));
                }
            }
            int _e128 = i_17;
            if (_e128 == 4) {
                float _e131 = sum_4;
                sum_4 = _e131 * 0.8;
            }
            float _e134 = sum_4;
            float _e135 = least_2;
            if (_e134 < _e135) {
                float _e137 = sum_4;
                least_2 = _e137;
                int _e138 = i_17;
                metal::float4 _e140 = all_2.inner[_e138];
                best_5 = _e140;
            }
        }
    }
    metal::float4 _e144 = best_5;
    float _e147 = best_5.w;
    float _e149 = low;
    return settleOutput { metal::float4(_e144.xyz, (_e149 < 0.0) ? -1.0 : metal::abs(_e147)) };
}


struct drawInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct drawOutput {
    metal::float4 member_12 [[color(0)]];
};
fragment drawOutput draw(
  drawInput varyings_12 [[stage_in]]
, metal::float4 pos_10 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    const Out in_10 = { pos_10, varyings_12.uv_8 };
    bool local_7 = {};
    metal::float4 sum_5 = metal::float4(0.0);
    bool local_8 = {};
    metal::float2 _e4 = p.parent;
    metal::float2 at_12 = (in_10.uv / _e4) - metal::float2(0.5);
    metal::float2 _e15 = p.parent;
    metal::float2 o_4 = (metal::floor(at_12) + metal::float2(0.5)) * _e15;
    metal::float2 f_1 = metal::fract(at_12);
    metal::float4 m00_1 = motion.sample(smp, o_4, metal::level(0.0));
    float _e27 = p.parent.x;
    metal::float4 m10_ = motion.sample(smp, o_4 + metal::float2(_e27, 0.0), metal::level(0.0));
    float _e38 = p.parent.y;
    metal::float4 m01_1 = motion.sample(smp, o_4 + metal::float2(0.0, _e38), metal::level(0.0));
    metal::float2 _e48 = p.parent;
    metal::float4 m11_1 = motion.sample(smp, o_4 + _e48, metal::level(0.0));
    if (m00_1.w > 5.0) {
        metal::float4 _e56 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e56 };
    }
    bool near_2 = metal::min(metal::min(m00_1.w, m10_.w), metal::min(m01_1.w, m11_1.w)) < 0.0;
    if (near_2) {
        bool _e69 = covers(in_10.uv, smp, p, mask, tap);
        local_7 = _e69;
    } else {
        local_7 = false;
    }
    bool _e71 = local_7;
    if (_e71) {
        metal::float4 _e73 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e73 };
    }
    metal::float4 w_2 = metal::float4((1.0 - f_1.x) * (1.0 - f_1.y), f_1.x * (1.0 - f_1.y), (1.0 - f_1.x) * f_1.y, f_1.x * f_1.y);
    metal::float4 mean_1 = (((m00_1 * w_2.x) + (m10_ * w_2.y)) + (m01_1 * w_2.z)) + (m11_1 * w_2.w);
    float _e109 = long_(m00_1.xy - mean_1.xy, p);
    float _e113 = long_(m10_.xy - mean_1.xy, p);
    float _e118 = long_(m01_1.xy - mean_1.xy, p);
    float _e122 = long_(m11_1.xy - mean_1.xy, p);
    float d_5 = metal::max(metal::max(_e109, _e113), metal::max(_e118, _e122));
    if (d_5 < 0.5) {
        local_8 = metal::all(metal::float4(m00_1.z, m10_.z, m01_1.z, m11_1.z) == metal::float4(m00_1.z));
    } else {
        local_8 = false;
    }
    bool _e142 = local_8;
    if (_e142) {
        metal::float4 _e147 = moved(in_10.uv, metal::float4(mean_1.xyz, m00_1.w), cur, prev, smp, p, mask, tap);
        sum_5 = _e147;
    } else {
        metal::float4 _e149 = moved(in_10.uv, m00_1, cur, prev, smp, p, mask, tap);
        metal::float4 _e153 = moved(in_10.uv, m10_, cur, prev, smp, p, mask, tap);
        metal::float4 _e158 = moved(in_10.uv, m01_1, cur, prev, smp, p, mask, tap);
        metal::float4 _e163 = moved(in_10.uv, m11_1, cur, prev, smp, p, mask, tap);
        sum_5 = (((_e149 * w_2.x) + (_e153 * w_2.y)) + (_e158 * w_2.z)) + (_e163 * w_2.w);
    }
    float _e168 = sum_5.w;
    if (_e168 < 0.01) {
        metal::float4 _e172 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e172 };
    }
    metal::float4 _e173 = sum_5;
    float _e176 = sum_5.w;
    return drawOutput { metal::float4(_e173.xyz / metal::float3(_e176), 1.0) };
}


struct enlargeInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct enlargeOutput {
    metal::float4 member_13 [[color(0)]];
};
fragment enlargeOutput enlarge(
  enlargeInput varyings_13 [[stage_in]]
, metal::float4 pos_11 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_11 = { pos_11, varyings_13.uv_8 };
    metal::float4 _e5 = cur.sample(smp, in_11.uv, metal::level(0.0));
    metal::float3 c_19 = _e5.xyz;
    metal::float2 _e10 = p.size;
    metal::float2 at_13 = ((in_11.uv * _e10) * 2.0) - metal::float2(0.5);
    metal::float2 whole_2 = metal::floor(at_13 + metal::float2(0.5));
    float _e23 = p.t;
    if (_e23 > 1.5) {
        float _e27 = quarter(naga_f2i32(whole_2), prev, p);
        metal::float4 _e29 = kept(c_19, _e27, in_11.uv, cur, smp);
        return enlargeOutput { _e29 };
    }
    metal::float2 o_5 = metal::floor(at_13);
    metal::float2 f_2 = at_13 - o_5;
    metal::int2 k_1 = naga_f2i32(o_5);
    float _e33 = quarter(k_1, prev, p);
    float _e38 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(1, 0))), prev, p);
    float _e45 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(0, 1))), prev, p);
    float _e49 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(1))), prev, p);
    float more_1 = metal::mix(metal::mix(_e33, _e38, f_2.x), metal::mix(_e45, _e49, f_2.x), f_2.y);
    metal::float4 _e55 = kept(c_19, more_1, in_11.uv, cur, smp);
    return enlargeOutput { _e55 };
}


struct refineInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct refineOutput {
    metal::float4 member_14 [[color(0)]];
};
fragment refineOutput refine(
  refineInput varyings_14 [[stage_in]]
, metal::float4 pos_12 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_12 = { pos_12, varyings_14.uv_8 };
    metal::float3 e = {};
    float by = {};
    metal::float2 _e3 = p.size;
    metal::int2 last = as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e3)) - as_type<metal::uint2>(metal::int2(1)));
    metal::float2 _e11 = p.size;
    metal::int2 o_6 = naga_f2i32(in_12.uv * _e11);
    metal::float4 _e19 = cur.read(metal::uint2(metal::clamp(o_6, metal::int2(0), last)), 0);
    e = _e19.xyz;
    metal::float4 _e31 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(0, -1))), metal::int2(0), last)), 0);
    metal::float3 b_8 = _e31.xyz;
    metal::float4 _e42 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(-1, 0))), metal::int2(0), last)), 0);
    metal::float3 d_6 = _e42.xyz;
    metal::float4 _e53 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(1, 0))), metal::int2(0), last)), 0);
    metal::float3 f_3 = _e53.xyz;
    metal::float4 _e64 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(0, 1))), metal::int2(0), last)), 0);
    metal::float3 h_1 = _e64.xyz;
    metal::float3 least_4 = metal::min(metal::min(b_8, d_6), metal::min(f_3, h_1));
    metal::float3 most_2 = metal::max(metal::max(b_8, d_6), metal::max(f_3, h_1));
    float _e74 = p.sharp;
    by = _e74;
    float _e78 = p.t;
    if (_e78 > 0.0) {
        metal::float4 _e90 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(-1, -1))), metal::int2(0), last)), 0);
        metal::float3 a_10 = _e90.xyz;
        metal::float4 _e101 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(1, -1))), metal::int2(0), last)), 0);
        metal::float3 c_20 = _e101.xyz;
        metal::float4 _e112 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(-1, 1))), metal::int2(0), last)), 0);
        metal::float3 g_1 = _e112.xyz;
        metal::float4 _e123 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_6) + as_type<metal::uint2>(metal::int2(1, 1))), metal::int2(0), last)), 0);
        metal::float3 i_25 = _e123.xyz;
        metal::float3 _e125 = e;
        float _e126 = differ(b_8, _e125);
        metal::float3 _e127 = e;
        float _e128 = differ(d_6, _e127);
        metal::float3 _e129 = e;
        float _e130 = differ(f_3, _e129);
        metal::float3 _e131 = e;
        float _e132 = differ(h_1, _e131);
        metal::float4 near_3 = metal::float4(1.0) / (metal::float4(1.0) + (2500.0 * metal::float4(_e126, _e128, _e130, _e132)));
        metal::float3 _e142 = e;
        float _e143 = differ(a_10, _e142);
        metal::float3 _e144 = e;
        float _e145 = differ(c_20, _e144);
        metal::float3 _e146 = e;
        float _e147 = differ(g_1, _e146);
        metal::float3 _e148 = e;
        float _e149 = differ(i_25, _e148);
        metal::float4 far_1 = metal::float4(0.7) / (metal::float4(1.0) + (2500.0 * metal::float4(_e143, _e145, _e147, _e149)));
        metal::float3 _e159 = e;
        metal::float3 sum_9 = (((((((_e159 + (b_8 * near_3.x)) + (d_6 * near_3.y)) + (f_3 * near_3.z)) + (h_1 * near_3.w)) + (a_10 * far_1.x)) + (c_20 * far_1.y)) + (g_1 * far_1.z)) + (i_25 * far_1.w);
        metal::float3 calm = sum_9 / metal::float3((1.0 + metal::dot(near_3, metal::float4(1.0))) + metal::dot(far_1, metal::float4(1.0)));
        metal::float3 around = (((b_8 + d_6) + f_3) + h_1) * 0.25;
        float _e200 = light(around);
        metal::float3 _e201 = e;
        float _e202 = light(_e201);
        metal::float3 _e205 = e;
        float _e207 = light(metal::max(most_2, _e205));
        metal::float3 _e208 = e;
        float _e210 = light(metal::min(least_4, _e208));
        float alone = metal::clamp(metal::abs(_e200 - _e202) / metal::max(_e207 - _e210, 0.001), 0.0, 1.0);
        float _e218 = by;
        by = _e218 * (1.0 - (0.5 * alone));
        metal::float3 _e224 = e;
        float _e227 = p.t;
        e = metal::mix(_e224, calm, _e227);
    }
    metal::float3 _e229 = e;
    metal::float3 low_1 = metal::min(least_4, _e229) / metal::max(4.0 * most_2, metal::float3(0.0001));
    metal::float3 _e237 = e;
    metal::float3 high = (metal::float3(1.0) - metal::max(most_2, _e237)) / metal::min((4.0 * least_4) - metal::float3(4.0), metal::float3(-0.0001));
    metal::float3 lobes = metal::max(-(low_1), high);
    float _e261 = by;
    float lobe = metal::clamp(metal::max(lobes.x, metal::max(lobes.y, lobes.z)), -0.1875, 0.0) * _e261;
    metal::float3 _e267 = e;
    return refineOutput { metal::float4(((lobe * (((b_8 + d_6) + f_3) + h_1)) + _e267) / metal::float3((4.0 * lobe) + 1.0), 1.0) };
}


struct liftInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct liftOutput {
    metal::float4 member_15 [[color(0)]];
};
fragment liftOutput lift(
  liftInput varyings_15 [[stage_in]]
, metal::float4 pos_13 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_13 = { pos_13, varyings_15.uv_8 };
    metal::float4 _e6 = cur.read(metal::uint2(naga_f2i32(in_13.pos.xy)), 0);
    metal::float3 c_21 = _e6.xyz;
    float _e10 = p.t;
    if (_e10 < 0.5) {
        metal::float3 _e18 = curve(metal::clamp(c_21, metal::float3(-0.5), metal::float3(125.0)));
        return liftOutput { metal::float4(_e18, 1.0) };
    }
    metal::float3 _e21 = linear(c_21);
    float most_3 = metal::max(_e21.x, metal::max(_e21.y, _e21.z));
    float x_4 = metal::max(most_3 - 0.45, 0.0) / 0.55;
    float _e35 = p.sharp;
    metal::float3 _e43 = curve(_e21 * (1.0 + (((_e35 - 1.0) * x_4) * x_4)));
    return liftOutput { metal::float4(_e43, 1.0) };
}


struct look1_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct look1_Output {
    metal::float4 a [[color(0)]];
    metal::float4 b [[color(1)]];
};
fragment look1_Output look1_(
  look1_Input varyings_16 [[stage_in]]
, metal::float4 pos_14 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_14 = { pos_14, varyings_16.uv_8 };
    metal::float4 a = metal::float4(0.1095, 0.2716, 0.2289, -0.0267);
    metal::float4 b = metal::float4(-0.0154, 0.1046, 0.352, -0.0025);
    metal::int2 o_7 = naga_f2i32(in_14.pos.xy);
    {
        metal::int2 _e21 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 _e23 = cur.read(metal::uint2(_e21), 0);
        float _e25 = light(_e23.xyz);
        float l_1 = _e25 - 0.5;
        metal::float4 _e28 = a;
        a = _e28 + (l_1 * metal::float4(-0.4431, -1.0256, 0.0852, -0.5504));
        metal::float4 _e36 = b;
        b = _e36 + (l_1 * metal::float4(0.1919, -0.4664, -0.2118, 1.0125));
    }
    {
        metal::int2 _e49 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 _e51 = cur.read(metal::uint2(_e49), 0);
        float _e53 = light(_e51.xyz);
        float l_2 = _e53 - 0.5;
        metal::float4 _e56 = a;
        a = _e56 + (l_2 * metal::float4(-0.654, 0.8143, 0.03, 0.8492));
        metal::float4 _e64 = b;
        b = _e64 + (l_2 * metal::float4(-0.2077, -0.6154, 0.1636, 0.4654));
    }
    {
        metal::int2 _e77 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 _e79 = cur.read(metal::uint2(_e77), 0);
        float _e81 = light(_e79.xyz);
        float l_3 = _e81 - 0.5;
        metal::float4 _e84 = a;
        a = _e84 + (l_3 * metal::float4(0.3239, 0.3571, 0.049, -0.364));
        metal::float4 _e92 = b;
        b = _e92 + (l_3 * metal::float4(-0.0184, 0.1414, -0.1992, -0.0843));
    }
    {
        metal::int2 _e105 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 _e107 = cur.read(metal::uint2(_e105), 0);
        float _e109 = light(_e107.xyz);
        float l_4 = _e109 - 0.5;
        metal::float4 _e112 = a;
        a = _e112 + (l_4 * metal::float4(-0.3911, -0.1757, 0.362, 1.3831));
        metal::float4 _e120 = b;
        b = _e120 + (l_4 * metal::float4(-0.1201, 0.4752, 0.2542, -1.1983));
    }
    {
        metal::float4 _e130 = cur.read(metal::uint2(o_7), 0);
        float _e132 = light(_e130.xyz);
        float l_5 = _e132 - 0.5;
        metal::float4 _e135 = a;
        a = _e135 + (l_5 * metal::float4(-0.1698, 0.2063, -1.0583, -0.6541));
        metal::float4 _e143 = b;
        b = _e143 + (l_5 * metal::float4(-1.757, -0.6385, -0.4541, -0.87));
    }
    {
        metal::int2 _e156 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 _e158 = cur.read(metal::uint2(_e156), 0);
        float _e160 = light(_e158.xyz);
        float l_6 = _e160 - 0.5;
        metal::float4 _e163 = a;
        a = _e163 + (l_6 * metal::float4(-0.1419, -0.9768, -0.2898, -0.7692));
        metal::float4 _e171 = b;
        b = _e171 + (l_6 * metal::float4(0.7328, 0.0775, 1.6407, 0.5854));
    }
    {
        metal::int2 _e184 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 _e186 = cur.read(metal::uint2(_e184), 0);
        float _e188 = light(_e186.xyz);
        float l_7 = _e188 - 0.5;
        metal::float4 _e191 = a;
        a = _e191 + (l_7 * metal::float4(0.0226, 0.1439, 0.1071, -0.41));
        metal::float4 _e199 = b;
        b = _e199 + (l_7 * metal::float4(0.3695, -0.1078, 0.0729, -0.4116));
    }
    {
        metal::int2 _e212 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 _e214 = cur.read(metal::uint2(_e212), 0);
        float _e216 = light(_e214.xyz);
        float l_8 = _e216 - 0.5;
        metal::float4 _e219 = a;
        a = _e219 + (l_8 * metal::float4(-0.3142, -0.1817, 0.0623, 0.2681));
        metal::float4 _e227 = b;
        b = _e227 + (l_8 * metal::float4(0.7446, -0.0002, 0.1416, 0.7522));
    }
    {
        metal::int2 _e240 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 _e242 = cur.read(metal::uint2(_e240), 0);
        float _e244 = light(_e242.xyz);
        float l_9 = _e244 - 0.5;
        metal::float4 _e247 = a;
        a = _e247 + (l_9 * metal::float4(0.4662, 0.2803, 0.2626, 0.2154));
        metal::float4 _e255 = b;
        b = _e255 + (l_9 * metal::float4(0.0701, 0.013, -0.7008, -0.2541));
    }
    metal::float4 _e263 = a;
    metal::float4 _e267 = b;
    const auto _tmp_2 = Two {metal::max(_e263, metal::float4(0.0)), metal::max(_e267, metal::float4(0.0))};
    return look1_Output { _tmp_2.a, _tmp_2.b };
}


struct look2_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct look2_Output {
    metal::float4 a [[color(0)]];
    metal::float4 b [[color(1)]];
};
fragment look2_Output look2_(
  look2_Input varyings_17 [[stage_in]]
, metal::float4 pos_15 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_15 = { pos_15, varyings_17.uv_8 };
    metal::float4 a_1 = metal::float4(0.0905, -0.041, 0.3506, 0.1171);
    metal::float4 b_1 = metal::float4(0.0703, 0.4072, 0.0856, 0.0946);
    metal::int2 at_14 = naga_f2i32(in_15.pos.xy);
    {
        metal::int2 _e20 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_22 = cur.read(metal::uint2(_e20), 0);
        metal::float4 d_7 = prev.read(metal::uint2(_e20), 0);
        metal::float4 _e27 = a_1;
        a_1 = _e27 + ((metal::float4x4(metal::float4(-0.2257, 0.1236, -0.0733, 0.0917), metal::float4(0.0146, 0.0261, -0.1485, 0.1461), metal::float4(-0.1021, -0.0971, -0.1525, 0.3696), metal::float4(-0.2062, -0.0234, -0.0311, 0.0464)) * c_22) + (metal::float4x4(metal::float4(-0.3965, 0.1034, 0.0556, 0.3793), metal::float4(0.0443, -0.2063, -0.0175, -0.0208), metal::float4(-0.1226, 0.1299, 0.7205, -0.3541), metal::float4(0.0612, -0.0175, -0.0016, 0.0491)) * d_7));
        metal::float4 _e74 = b_1;
        b_1 = _e74 + ((metal::float4x4(metal::float4(-0.0844, 0.1093, -0.0796, 0.0494), metal::float4(0.0, 0.1563, 0.3131, -0.0261), metal::float4(0.0819, 0.2502, -0.1424, -0.1493), metal::float4(-0.2646, -0.0399, -0.0085, -0.1327)) * c_22) + (metal::float4x4(metal::float4(-0.1421, 0.1649, -0.2828, 0.0144), metal::float4(0.0082, -0.0352, 0.0907, 0.0976), metal::float4(-0.033, -0.5765, -1.2824, -0.0512), metal::float4(0.0034, 0.0174, 0.0987, 0.0204)) * d_7));
    }
    {
        metal::int2 _e125 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_23 = cur.read(metal::uint2(_e125), 0);
        metal::float4 d_8 = prev.read(metal::uint2(_e125), 0);
        metal::float4 _e132 = a_1;
        a_1 = _e132 + ((metal::float4x4(metal::float4(0.1662, 0.1375, 0.173, 0.0139), metal::float4(0.1675, -0.002, -0.0591, 0.2467), metal::float4(-0.3929, -0.1631, -0.1288, 0.0037), metal::float4(0.0377, 0.0958, 0.2967, 0.743)) * c_23) + (metal::float4x4(metal::float4(0.4136, 0.0861, -0.1724, 0.4727), metal::float4(0.1077, -0.1554, -0.1611, -0.0331), metal::float4(0.0568, 0.0963, -0.396, -0.2844), metal::float4(0.0607, -0.0188, -0.0424, 0.4782)) * d_8));
        metal::float4 _e179 = b_1;
        b_1 = _e179 + ((metal::float4x4(metal::float4(-0.0047, -0.0926, 0.0577, -0.0954), metal::float4(0.1734, 0.0063, -0.4683, -0.1417), metal::float4(-0.276, 0.5498, 0.3258, -0.4868), metal::float4(-0.1135, 0.0841, -0.0445, 0.0024)) * c_23) + (metal::float4x4(metal::float4(-0.253, 0.1775, -0.3824, 0.3313), metal::float4(-0.0375, 0.059, -0.2619, 0.1594), metal::float4(-0.0607, 0.2618, 0.4492, 0.4154), metal::float4(0.1998, 0.1203, -1.0124, 0.2937)) * d_8));
    }
    {
        metal::int2 _e230 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_24 = cur.read(metal::uint2(_e230), 0);
        metal::float4 d_9 = prev.read(metal::uint2(_e230), 0);
        metal::float4 _e237 = a_1;
        a_1 = _e237 + ((metal::float4x4(metal::float4(-0.0482, 0.123, -0.1162, 0.253), metal::float4(0.2279, 0.0558, -0.0407, 0.1372), metal::float4(0.7687, -0.0453, 0.153, -0.0561), metal::float4(-0.2039, -0.0165, 0.0031, -0.009)) * c_24) + (metal::float4x4(metal::float4(0.3676, 0.1189, 0.0458, -0.0523), metal::float4(-0.0931, 0.014, 0.18, -0.1387), metal::float4(0.4493, -0.0031, 0.1476, 0.316), metal::float4(-0.5544, 0.0561, -0.0703, -0.5181)) * d_9));
        metal::float4 _e284 = b_1;
        b_1 = _e284 + ((metal::float4x4(metal::float4(0.0794, -0.0035, -0.0406, 0.0398), metal::float4(0.0248, 0.0414, 0.4925, 0.0235), metal::float4(0.0452, 0.3814, 0.3219, -0.1464), metal::float4(-0.2181, 0.1281, -0.2185, 0.5184)) * c_24) + (metal::float4x4(metal::float4(-0.0491, 0.1191, -0.3099, 0.0866), metal::float4(-0.0279, -0.1777, 0.3227, 0.18), metal::float4(0.0962, 0.112, 0.6512, 0.0548), metal::float4(-0.3408, -0.1723, -0.0796, 0.1061)) * d_9));
    }
    {
        metal::int2 _e335 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_25 = cur.read(metal::uint2(_e335), 0);
        metal::float4 d_10 = prev.read(metal::uint2(_e335), 0);
        metal::float4 _e342 = a_1;
        a_1 = _e342 + ((metal::float4x4(metal::float4(-0.085, -0.0908, -0.1095, -0.0084), metal::float4(-0.343, 0.1315, 0.2107, -0.5061), metal::float4(-0.3092, 0.4448, 0.0272, -0.397), metal::float4(-0.6396, -0.0245, 0.0286, 0.2576)) * c_25) + (metal::float4x4(metal::float4(-0.4927, -0.0447, -0.0489, 0.0528), metal::float4(0.0918, -0.0691, 0.0653, 0.0087), metal::float4(0.6599, -0.4542, 0.1001, 0.7029), metal::float4(-0.2401, 0.0945, -0.0043, -0.1687)) * d_10));
        metal::float4 _e389 = b_1;
        b_1 = _e389 + ((metal::float4x4(metal::float4(0.2879, -0.0116, 0.0437, -0.0639), metal::float4(-0.2271, -0.395, -0.3797, -0.0487), metal::float4(-0.1645, 0.1062, -0.0106, -0.2014), metal::float4(-0.6731, 0.0136, -0.2958, 0.0923)) * c_25) + (metal::float4x4(metal::float4(0.1798, 0.2032, -0.1894, -0.0117), metal::float4(-0.0602, 0.1238, 0.2808, -0.1608), metal::float4(0.9829, 0.4148, 0.1462, -0.1131), metal::float4(-0.539, -0.0487, -0.1987, 0.0022)) * d_10));
    }
    {
        metal::float4 c_26 = cur.read(metal::uint2(at_14), 0);
        metal::float4 d_11 = prev.read(metal::uint2(at_14), 0);
        metal::float4 _e442 = a_1;
        a_1 = _e442 + ((metal::float4x4(metal::float4(-0.0686, 0.0087, -0.144, -0.5121), metal::float4(0.3953, 0.1914, 0.4197, 0.6033), metal::float4(-0.6575, -0.0007, -0.056, 0.1064), metal::float4(-0.0143, 0.6623, 0.3193, 0.2488)) * c_26) + (metal::float4x4(metal::float4(0.0744, 0.3111, -0.0136, -0.9256), metal::float4(-0.041, 0.0504, -0.266, -0.2754), metal::float4(-1.2629, -0.2238, -0.0103, -0.1494), metal::float4(-0.6164, 0.1272, 0.0878, 0.6294)) * d_11));
        metal::float4 _e489 = b_1;
        b_1 = _e489 + ((metal::float4x4(metal::float4(0.071, -0.2147, 0.1124, 0.0642), metal::float4(-0.3416, 0.2287, -0.7735, 0.4306), metal::float4(-0.292, -0.7107, 0.0859, 0.4597), metal::float4(-0.6119, 0.003, -0.3629, -0.1291)) * c_26) + (metal::float4x4(metal::float4(0.0235, -0.1514, -0.5344, -0.4799), metal::float4(-0.0533, -0.0602, -0.2336, -0.0025), metal::float4(-0.0298, -0.0052, -0.5048, -0.5716), metal::float4(-0.7703, 0.1924, -0.8177, 0.1289)) * d_11));
    }
    {
        metal::int2 _e540 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_27 = cur.read(metal::uint2(_e540), 0);
        metal::float4 d_12 = prev.read(metal::uint2(_e540), 0);
        metal::float4 _e547 = a_1;
        a_1 = _e547 + ((metal::float4x4(metal::float4(-0.1643, 0.0914, 0.0484, 0.0903), metal::float4(-0.7011, 0.0207, -0.4997, -0.5546), metal::float4(0.6231, -0.2842, 0.0788, -0.1572), metal::float4(0.4809, 0.2433, -0.0979, -0.0751)) * c_27) + (metal::float4x4(metal::float4(-0.4907, -0.099, -0.137, -0.4818), metal::float4(-0.0256, 0.1844, -0.1194, -0.2923), metal::float4(0.289, 0.0143, -0.228, 0.0267), metal::float4(-0.341, -0.2514, 0.1305, -0.5909)) * d_12));
        metal::float4 _e594 = b_1;
        b_1 = _e594 + ((metal::float4x4(metal::float4(0.1359, -0.1435, -0.2463, -0.2898), metal::float4(-0.1181, -0.1437, -0.6096, 0.3544), metal::float4(0.1404, -0.0103, 0.6622, 0.2339), metal::float4(0.039, 0.2241, 0.5704, -0.8782)) * c_27) + (metal::float4x4(metal::float4(0.0954, -0.1991, -0.0784, -0.2501), metal::float4(-0.1244, 0.0554, 0.1652, -0.3201), metal::float4(0.0492, -0.0023, 0.2477, 0.1887), metal::float4(-1.2737, 0.0568, -0.4524, 0.0348)) * d_12));
    }
    {
        metal::int2 _e645 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_28 = cur.read(metal::uint2(_e645), 0);
        metal::float4 d_13 = prev.read(metal::uint2(_e645), 0);
        metal::float4 _e652 = a_1;
        a_1 = _e652 + ((metal::float4x4(metal::float4(-0.0349, 0.0666, 0.0242, 0.2115), metal::float4(0.0646, -0.1512, 0.1503, 0.3133), metal::float4(0.1585, -0.1136, -0.0459, 0.0186), metal::float4(-0.3127, -0.1937, 0.009, 0.1905)) * c_28) + (metal::float4x4(metal::float4(-0.3951, -0.0496, -0.0333, 0.0035), metal::float4(0.0396, 0.1036, 0.0289, 0.0691), metal::float4(-0.0151, 0.5163, 0.0963, 0.01), metal::float4(-0.0593, 0.0082, 0.007, -0.0484)) * d_13));
        metal::float4 _e699 = b_1;
        b_1 = _e699 + ((metal::float4x4(metal::float4(-0.1736, 0.0981, 0.1021, -0.0452), metal::float4(0.4824, 0.1241, -0.1453, -0.1315), metal::float4(0.1178, -0.1847, -0.172, -0.0009), metal::float4(-0.1194, -0.0025, -0.2274, -0.0554)) * c_28) + (metal::float4x4(metal::float4(-0.0207, 0.0609, -0.0356, -0.1232), metal::float4(-0.1811, 0.118, 0.3943, 0.136), metal::float4(-0.7227, 0.102, 0.0138, 0.0167), metal::float4(-0.0173, -0.0235, -0.0031, -0.0504)) * d_13));
    }
    {
        metal::int2 _e750 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_29 = cur.read(metal::uint2(_e750), 0);
        metal::float4 d_14 = prev.read(metal::uint2(_e750), 0);
        metal::float4 _e757 = a_1;
        a_1 = _e757 + ((metal::float4x4(metal::float4(0.06, 0.0969, -0.0235, -0.0297), metal::float4(0.1526, 0.3541, 0.1833, 0.2363), metal::float4(-0.2259, -0.2602, -0.0659, 0.3593), metal::float4(-0.0301, -0.3028, 0.0253, -0.162)) * c_29) + (metal::float4x4(metal::float4(0.0823, -0.8763, -0.0065, -0.371), metal::float4(0.2817, -0.6172, -0.0902, 0.0915), metal::float4(-0.2654, 0.3128, 0.0892, -0.1389), metal::float4(-0.2203, 0.3996, -0.0058, -0.1783)) * d_14));
        metal::float4 _e804 = b_1;
        b_1 = _e804 + ((metal::float4x4(metal::float4(-0.0845, -0.01, -0.2226, 0.0921), metal::float4(0.2272, 0.2998, 0.0038, -0.2755), metal::float4(0.191, -0.0319, -0.0683, 0.492), metal::float4(0.0886, -0.1337, 0.0652, -0.2063)) * c_29) + (metal::float4x4(metal::float4(-0.1901, -0.1803, -0.0402, -0.1852), metal::float4(0.0951, -0.2973, 0.2201, -0.0783), metal::float4(-0.376, 0.3297, -0.0665, -0.05), metal::float4(0.1102, 0.0112, 0.0908, -0.0687)) * d_14));
    }
    {
        metal::int2 _e855 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_14) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_30 = cur.read(metal::uint2(_e855), 0);
        metal::float4 d_15 = prev.read(metal::uint2(_e855), 0);
        metal::float4 _e862 = a_1;
        a_1 = _e862 + ((metal::float4x4(metal::float4(-0.0148, -0.1837, -0.0164, 0.2297), metal::float4(-0.1942, 0.0781, 0.011, -0.8151), metal::float4(0.254, -0.3311, 0.0197, -0.2058), metal::float4(-0.3207, -0.3505, -0.0057, -0.1645)) * c_30) + (metal::float4x4(metal::float4(-0.0095, -0.0846, -0.0329, -0.0451), metal::float4(-0.0006, 0.2844, 0.0102, 0.1454), metal::float4(0.002, -0.1168, -0.0181, -0.3203), metal::float4(-0.4601, 0.4294, 0.0591, -0.6359)) * d_15));
        metal::float4 _e909 = b_1;
        b_1 = _e909 + ((metal::float4x4(metal::float4(-0.0423, -0.0677, -0.1745, 0.0275), metal::float4(-0.2123, -0.3462, -0.0888, -0.5557), metal::float4(0.0047, 0.0376, 0.3445, 0.0843), metal::float4(0.0331, 0.0424, -0.2211, -0.2232)) * c_30) + (metal::float4x4(metal::float4(-0.2521, 0.0927, 0.1318, 0.0769), metal::float4(0.119, -0.2778, -0.1494, 0.2026), metal::float4(-0.0783, -0.1069, 0.1065, -0.1025), metal::float4(0.0666, -0.0273, -0.3262, -0.6287)) * d_15));
    }
    metal::float4 _e956 = a_1;
    metal::float4 _e960 = b_1;
    const auto _tmp_3 = Two {metal::max(_e956, metal::float4(0.0)), metal::max(_e960, metal::float4(0.0))};
    return look2_Output { _tmp_3.a, _tmp_3.b };
}


struct look3_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct look3_Output {
    metal::float4 member_18 [[color(0)]];
};
fragment look3_Output look3_(
  look3_Input varyings_18 [[stage_in]]
, metal::float4 pos_16 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_16 = { pos_16, varyings_18.uv_8 };
    metal::float4 a_2 = metal::float4(-0.0004, -0.0005, -0.0006, -0.0007);
    metal::int2 at_15 = naga_f2i32(in_16.pos.xy);
    {
        metal::int2 _e14 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_31 = cur.read(metal::uint2(_e14), 0);
        metal::float4 d_16 = prev.read(metal::uint2(_e14), 0);
        metal::float4 _e21 = a_2;
        a_2 = _e21 + ((metal::float4x4(metal::float4(-0.0184, 0.0258, 0.0222, 0.0066), metal::float4(0.0732, -0.0093, 0.0145, 0.0094), metal::float4(-0.009, -0.0091, -0.0045, -0.0034), metal::float4(-0.0092, -0.0017, 0.0172, 0.0024)) * c_31) + (metal::float4x4(metal::float4(-0.0206, 0.0063, -0.0305, 0.0307), metal::float4(0.0319, -0.0162, -0.0051, -0.0181), metal::float4(0.0021, -0.0104, 0.0003, -0.0046), metal::float4(0.0468, 0.0328, -0.0175, -0.0275)) * d_16));
    }
    {
        metal::int2 _e72 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_32 = cur.read(metal::uint2(_e72), 0);
        metal::float4 d_17 = prev.read(metal::uint2(_e72), 0);
        metal::float4 _e79 = a_2;
        a_2 = _e79 + ((metal::float4x4(metal::float4(0.0176, -0.0184, 0.0185, 0.0098), metal::float4(-0.0229, 0.267, -0.1651, -0.0175), metal::float4(-0.0246, -0.0161, -0.001, 0.0003), metal::float4(-0.0278, -0.045, 0.0256, 0.0374)) * c_32) + (metal::float4x4(metal::float4(0.0607, -0.0229, -0.0454, -0.0848), metal::float4(0.0028, 0.1062, -0.0486, -0.0036), metal::float4(-0.0061, 0.0294, 0.0062, 0.0019), metal::float4(-0.0051, 0.0134, -0.0035, 0.0006)) * d_17));
    }
    {
        metal::int2 _e130 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_33 = cur.read(metal::uint2(_e130), 0);
        metal::float4 d_18 = prev.read(metal::uint2(_e130), 0);
        metal::float4 _e137 = a_2;
        a_2 = _e137 + ((metal::float4x4(metal::float4(0.0119, 0.0284, -0.0068, 0.0114), metal::float4(0.008, -0.1085, 0.0352, -0.039), metal::float4(-0.0116, -0.0266, -0.0019, -0.0115), metal::float4(-0.0011, -0.0151, 0.0118, 0.0167)) * c_33) + (metal::float4x4(metal::float4(0.0248, 0.0695, -0.0264, -0.0404), metal::float4(0.0003, -0.0309, -0.0058, -0.0329), metal::float4(0.0138, 0.0032, 0.009, 0.0043), metal::float4(-0.0055, -0.0142, 0.0033, 0.0033)) * d_18));
    }
    {
        metal::int2 _e188 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_34 = cur.read(metal::uint2(_e188), 0);
        metal::float4 d_19 = prev.read(metal::uint2(_e188), 0);
        metal::float4 _e195 = a_2;
        a_2 = _e195 + ((metal::float4x4(metal::float4(-0.0297, -0.1006, -0.0206, 0.0182), metal::float4(0.021, 0.0202, 0.0765, 0.0041), metal::float4(-0.0271, 0.0165, -0.0323, -0.0089), metal::float4(-0.0239, 0.0478, -0.0548, 0.0253)) * c_34) + (metal::float4x4(metal::float4(0.031, 0.0388, 0.0556, -0.0547), metal::float4(-0.005, -0.0379, 0.0832, -0.0277), metal::float4(-0.1055, 0.0508, -0.0078, 0.0385), metal::float4(-0.2364, -0.1208, 0.1808, 0.0647)) * d_19));
    }
    {
        metal::float4 c_35 = cur.read(metal::uint2(at_15), 0);
        metal::float4 d_20 = prev.read(metal::uint2(at_15), 0);
        metal::float4 _e248 = a_2;
        a_2 = _e248 + ((metal::float4x4(metal::float4(-0.1441, 0.2396, -0.1, 0.089), metal::float4(-0.1062, -0.0592, -0.0177, 0.1328), metal::float4(0.0098, -0.0294, -0.0562, -0.0264), metal::float4(0.2292, -0.12, 0.0132, -0.2208)) * c_35) + (metal::float4x4(metal::float4(-0.169, -0.0967, 0.0992, 0.1902), metal::float4(-0.0656, 0.0972, 0.0969, 0.3294), metal::float4(0.1678, -0.1972, -0.0377, -0.0206), metal::float4(0.0256, -0.1422, 0.0238, 0.0964)) * d_20));
    }
    {
        metal::int2 _e299 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_36 = cur.read(metal::uint2(_e299), 0);
        metal::float4 d_21 = prev.read(metal::uint2(_e299), 0);
        metal::float4 _e306 = a_2;
        a_2 = _e306 + ((metal::float4x4(metal::float4(0.0441, -0.0855, 0.0457, -0.0258), metal::float4(0.0038, -0.0487, 0.0161, -0.0562), metal::float4(-0.0204, -0.0084, -0.0252, -0.0377), metal::float4(-0.04, 0.1045, -0.0349, 0.0036)) * c_36) + (metal::float4x4(metal::float4(-0.004, -0.0756, 0.0476, 0.0547), metal::float4(0.0073, -0.0678, 0.0026, -0.0527), metal::float4(-0.0322, 0.0632, -0.0093, -0.0226), metal::float4(-0.0004, 0.0359, -0.0125, -0.0157)) * d_21));
    }
    {
        metal::int2 _e357 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_37 = cur.read(metal::uint2(_e357), 0);
        metal::float4 d_22 = prev.read(metal::uint2(_e357), 0);
        metal::float4 _e364 = a_2;
        a_2 = _e364 + ((metal::float4x4(metal::float4(0.0425, 0.0189, 0.0049, -0.0572), metal::float4(0.0143, 0.0022, 0.0216, 0.0067), metal::float4(-0.083, 0.0057, -0.1058, 0.0027), metal::float4(-0.027, -0.0052, -0.0072, 0.03)) * c_37) + (metal::float4x4(metal::float4(-0.0089, -0.0075, -0.0082, 0.0239), metal::float4(-0.0267, -0.0171, -0.0787, -0.0337), metal::float4(-0.0185, 0.0054, -0.0771, 0.0411), metal::float4(0.1374, 0.0653, -0.2072, -0.0304)) * d_22));
    }
    {
        metal::int2 _e415 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_38 = cur.read(metal::uint2(_e415), 0);
        metal::float4 d_23 = prev.read(metal::uint2(_e415), 0);
        metal::float4 _e422 = a_2;
        a_2 = _e422 + ((metal::float4x4(metal::float4(-0.0451, 0.0067, -0.0855, 0.1193), metal::float4(-0.0078, 0.0196, -0.0137, 0.0248), metal::float4(0.2647, -0.0082, 0.3043, -0.0299), metal::float4(-0.0227, -0.0239, 0.1206, -0.0088)) * c_38) + (metal::float4x4(metal::float4(0.0181, 0.0099, -0.0189, -0.0472), metal::float4(0.0009, -0.0147, -0.0821, -0.0975), metal::float4(0.0829, -0.0666, 0.2844, -0.2135), metal::float4(0.0631, 0.1308, 0.0029, -0.1405)) * d_23));
    }
    {
        metal::int2 _e473 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_39 = cur.read(metal::uint2(_e473), 0);
        metal::float4 d_24 = prev.read(metal::uint2(_e473), 0);
        metal::float4 _e480 = a_2;
        a_2 = _e480 + ((metal::float4x4(metal::float4(0.0215, -0.0013, 0.0432, -0.0353), metal::float4(0.0011, -0.0099, -0.0048, -0.0227), metal::float4(-0.0299, 0.039, -0.0269, 0.0648), metal::float4(-0.0006, -0.0199, -0.0393, 0.017)) * c_39) + (metal::float4x4(metal::float4(0.0113, 0.0139, -0.0047, -0.0136), metal::float4(-0.0013, 0.0056, 0.0002, -0.024), metal::float4(-0.0715, 0.0011, -0.0775, 0.0944), metal::float4(-0.003, 0.0169, -0.0127, 0.0112)) * d_24));
    }
    metal::float4 _e527 = a_2;
    return look3_Output { _e527 };
}
