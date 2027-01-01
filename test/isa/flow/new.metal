// language: metal2.4
#include <metal_stdlib>
#include <simd/simd.h>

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
struct type_10 {
    metal::float2 inner[13];
};
struct type_11 {
    float inner[5];
};
struct type_13 {
    metal::float3 inner[108];
};
struct type_14 {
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
    uint i_19
) {
    metal::float2 uv_8 = metal::float2(static_cast<float>((i_19 << 1u) & 2u), static_cast<float>(i_19 & 2u));
    return Out {metal::float4((uv_8 * metal::float2(2.0, -2.0)) + metal::float2(-1.0, 1.0), 0.0, 1.0), uv_8};
}

bool inside(
    metal::float2 at
) {
    bool local_14 = {};
    if (metal::all(at >= metal::float2(0.0))) {
        local_14 = metal::all(at <= metal::float2(1.0));
    } else {
        local_14 = false;
    }
    bool _e12 = local_14;
    return _e12;
}

float light(
    metal::float3 c
) {
    return metal::dot(c, metal::float3(0.299, 0.587, 0.114));
}

float differs(
    metal::float2 uv,
    metal::float2 v_2,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    thread type_10& tap,
    thread type_10& here_1
) {
    type_10 d = {};
    float mean = 0.0;
    float all_3 = 0.0;
    int i_20 = 0;
    float sum_7 = 0.0;
    int i_21 = 0;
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
            int _e64 = i_20;
            i_20 = as_type<int>(as_type<uint>(_e64) + as_type<uint>(1));
        }
        loop_init = false;
        int _e13 = i_20;
        if (_e13 < 9) {
        } else {
            break;
        }
        {
            int _e20 = i_20;
            metal::float2 _e22 = tap.inner[_e20];
            metal::float2 _e25 = p.texel;
            metal::float4 _e29 = prev.sample(smp, (uv - v_2) + (_e22 * _e25), metal::level(0.0));
            metal::float2 c_5 = _e29.xy;
            int _e33 = i_20;
            float _e36 = here_1.inner[_e33].y;
            float w_1 = metal::max(1.0 - (2.0 * metal::max(c_5.y, _e36)), 0.0);
            int _e44 = i_20;
            int _e47 = i_20;
            float _e50 = here_1.inner[_e47].x;
            d.inner[_e44] = metal::float2(_e50 - c_5.x, w_1);
            float _e54 = mean;
            int _e55 = i_20;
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
            int _e97 = i_21;
            i_21 = as_type<int>(as_type<uint>(_e97) + as_type<uint>(1));
        }
        loop_init_1 = false;
        int _e77 = i_21;
        if (_e77 < 9) {
        } else {
            break;
        }
        {
            float _e80 = sum_7;
            int _e81 = i_21;
            float _e84 = d.inner[_e81].x;
            float _e85 = mean;
            int _e90 = i_21;
            float _e93 = d.inner[_e90].y;
            sum_7 = _e80 + (metal::abs(_e84 - (_e85 * 0.6)) * _e93);
        }
    }
    float _e99 = sum_7;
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
    metal::float3 a_8 = metal::cross(m[1], m[2]);
    metal::float3 b_6 = metal::cross(m[2], m[0]);
    metal::float3 c_6 = metal::cross(m[0], m[1]);
    return metal::float3x3(a_8, b_6, c_6) * (1.0 / metal::dot(m[0], a_8));
}

metal::float2 by_camera(
    metal::float2 uv_2,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask
) {
    metal::float4 a_9 = mask.read(metal::uint2(metal::int2(0, 0)), 0);
    metal::float4 b_7 = mask.read(metal::uint2(metal::int2(1, 0)), 0);
    metal::float2 c_7 = uv_2 - metal::float2(0.5);
    float _e18 = p.sharp;
    if (_e18 < 0.5) {
        return c_7 - ((c_7 + metal::float2((a_9.x + (a_9.y * c_7.x)) + (a_9.z * c_7.y), (a_9.w + (b_7.x * c_7.x)) + (b_7.y * c_7.y))) / metal::float2((1.0 + (b_7.z * c_7.x)) + (b_7.w * c_7.y)));
    }
    metal::float4 m_2 = metal::float4((1.0 + a_9.y) - (c_7.x * b_7.z), a_9.z - (c_7.x * b_7.w), b_7.x - (c_7.y * b_7.z), (1.0 + b_7.y) - (c_7.y * b_7.w));
    metal::float2 v_7 = metal::float2(c_7.x - a_9.x, c_7.y - a_9.w);
    float d_1 = (m_2.x * m_2.w) - (m_2.y * m_2.z);
    return c_7 - (metal::float2((m_2.w * v_7.x) - (m_2.y * v_7.y), (m_2.x * v_7.y) - (m_2.z * v_7.x)) / metal::float2((metal::abs(d_1) < 0.01) ? 1.0 : d_1));
}

float off(
    metal::float2 v_3,
    metal::float2 cam_1,
    float pull
) {
    return metal::min(metal::length(v_3 - cam_1) * pull, 0.008);
}

metal::float3 before(
    metal::float2 at_1,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp
) {
    metal::float4 _e4 = prev.sample(smp, at_1, metal::level(0.0));
    return _e4.xyz;
}

metal::float3 after(
    metal::float2 at_2,
    metal::texture2d<float, metal::access::sample> cur,
    metal::sampler smp
) {
    metal::float4 _e4 = cur.sample(smp, at_2, metal::level(0.0));
    return _e4.xyz;
}

float far(
    metal::float3 a_6,
    metal::float3 b_4
) {
    metal::float3 d_2 = metal::abs(a_6 - b_4) / (metal::float3(0.35) + (0.65 * metal::max(a_6, b_4)));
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
    thread type_10& tap
) {
    float sum_8 = 0.0;
    int i_22 = 0;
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
            int _e32 = i_22;
            i_22 = as_type<int>(as_type<uint>(_e32) + as_type<uint>(1));
        }
        loop_init_2 = false;
        int _e10 = i_22;
        if (_e10 < 5) {
        } else {
            break;
        }
        {
            int _e14 = i_22;
            metal::float2 _e16 = tap.inner[_e14];
            metal::float2 _e21 = p.texel;
            metal::float2 o_2 = (_e16 * 1.0) * _e21;
            float _e23 = sum_8;
            metal::float3 _e25 = after(uv_3 + o_2, cur, smp);
            metal::float3 _e28 = before((uv_3 + o_2) - v_5, prev, smp);
            float _e29 = far(_e25, _e28);
            sum_8 = _e23 + _e29;
        }
    }
    float _e34 = sum_8;
    return _e34 * 0.2;
}

metal::float4 in_cur(
    metal::float2 at_3,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp
) {
    metal::float4 _e4 = motion.sample(smp, at_3, metal::level(0.0));
    return _e4;
}

metal::float4 in_prev(
    metal::float2 at_4,
    metal::sampler smp,
    metal::texture2d<float, metal::access::sample> back
) {
    metal::float4 m_3 = back.sample(smp, at_4, metal::level(0.0));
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
    int i_23 = 0;
    bool local_15 = {};
    bool local_16 = {};
    uint2 loop_bound_3 = uint2(4294967295u);
    bool loop_init_3 = true;
    while(true) {
        if (metal::all(loop_bound_3 == uint2(0u))) { break; }
        loop_bound_3 -= uint2(loop_bound_3.y == 0u, 1u);
        if (!loop_init_3) {
            int _e72 = i_23;
            i_23 = as_type<int>(as_type<uint>(_e72) + as_type<uint>(1));
        }
        loop_init_3 = false;
        int _e4 = i_23;
        if (_e4 < 25) {
        } else {
            break;
        }
        {
            int _e7 = i_23;
            int _e11 = i_23;
            metal::float2 at_7 = (metal::float2(static_cast<float>(naga_mod(_e7, 5)), static_cast<float>(naga_div(_e11, 5))) + metal::float2(0.5)) / metal::float2(5.0);
            metal::float4 a_10 = motion.sample(smp, at_7, metal::level(0.0));
            metal::float4 b_8 = motion.sample(smp, at_7 + metal::float2(0.035, 0.0), metal::level(0.0));
            metal::float4 c_8 = motion.sample(smp, at_7 + metal::float2(0.0, 0.05), metal::level(0.0));
            float apart_3 = metal::max(metal::length(a_10.xy - b_8.xy), metal::length(a_10.xy - c_8.xy));
            if (!((a_10.z > 0.3))) {
                if (a_10.z > 0.05) {
                    local_16 = apart_3 > 0.012;
                } else {
                    local_16 = false;
                }
                bool _e65 = local_16;
                local_15 = _e65;
            } else {
                local_15 = true;
            }
            bool _e67 = local_15;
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
    thread type_10& tap
) {
    float sum_9 = 0.0;
    int i_24 = 0;
    float _e4 = p.t;
    metal::float2 a_11 = uv_4 - (v_6 * _e4);
    float _e9 = p.t;
    metal::float2 b_9 = uv_4 + (v_6 * (1.0 - _e9));
    uint2 loop_bound_4 = uint2(4294967295u);
    bool loop_init_4 = true;
    while(true) {
        if (metal::all(loop_bound_4 == uint2(0u))) { break; }
        loop_bound_4 -= uint2(loop_bound_4.y == 0u, 1u);
        if (!loop_init_4) {
            int _e39 = i_24;
            i_24 = as_type<int>(as_type<uint>(_e39) + as_type<uint>(1));
        }
        loop_init_4 = false;
        int _e18 = i_24;
        if (_e18 < 5) {
        } else {
            break;
        }
        {
            int _e22 = i_24;
            metal::float2 _e24 = tap.inner[_e22];
            metal::float2 _e29 = p.texel;
            metal::float2 o_3 = (_e24 * 1.0) * _e29;
            float _e31 = sum_9;
            metal::float3 _e33 = before(a_11 + o_3, prev, smp);
            metal::float3 _e35 = after(b_9 + o_3, cur, smp);
            float _e36 = far(_e33, _e35);
            sum_9 = _e31 + _e36;
        }
    }
    float _e41 = sum_9;
    return _e41 * 0.2;
}

bool covers(
    metal::float2 at_5,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask
) {
    metal::float2 _e3 = p.size;
    metal::float2 pixel = at_5 * _e3;
    metal::float2 _e7 = p.size;
    metal::float2 spot = metal::float2(2.0) / _e7;
    metal::float4 a_12 = mask.sample(smp, (metal::floor((pixel - metal::float2(0.5)) * 0.5) + metal::float2(0.5)) * spot, metal::level(0.0));
    metal::float4 b_10 = mask.sample(smp, (metal::floor((pixel + metal::float2(0.5)) * 0.5) + metal::float2(0.5)) * spot, metal::level(0.0));
    metal::float4 m_4 = metal::max(a_12, b_10);
    return metal::max(metal::max(m_4.x, m_4.y), metal::max(m_4.z, m_4.w)) > 0.6;
}

bool still_near(
    metal::float2 at_6,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask
) {
    metal::float4 most = metal::float4(0.0);
    int i_25 = 0;
    metal::float2 _e3 = p.size;
    metal::float2 spot_1 = metal::float2(2.0) / _e3;
    metal::float2 o_4 = metal::floor((at_6 / spot_1) + metal::float2(0.5));
    uint2 loop_bound_5 = uint2(4294967295u);
    bool loop_init_5 = true;
    while(true) {
        if (metal::all(loop_bound_5 == uint2(0u))) { break; }
        loop_bound_5 -= uint2(loop_bound_5.y == 0u, 1u);
        if (!loop_init_5) {
            int _e44 = i_25;
            i_25 = as_type<int>(as_type<uint>(_e44) + as_type<uint>(1));
        }
        loop_init_5 = false;
        int _e17 = i_25;
        if (_e17 < 9) {
        } else {
            break;
        }
        {
            metal::float4 _e20 = most;
            int _e23 = i_25;
            int _e29 = i_25;
            metal::float4 _e41 = mask.sample(smp, (o_4 + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e23, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e29, 3)) - as_type<uint>(1)))) * 2.0)) * spot_1, metal::level(0.0));
            most = metal::max(_e20, _e41);
        }
    }
    float _e47 = most.x;
    float _e49 = most.y;
    float _e52 = most.z;
    float _e54 = most.w;
    return metal::max(metal::max(_e47, _e49), metal::max(_e52, _e54)) > 0.19;
}

metal::float4 moved(
    metal::float2 uv_5,
    metal::float4 m_1,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask
) {
    float share_1 = {};
    bool local_17 = {};
    bool local_18 = {};
    float _e5 = p.t;
    metal::float2 a_at = uv_5 - (m_1.xy * _e5);
    float _e11 = p.t;
    metal::float2 b_at = uv_5 + (m_1.xy * (1.0 - _e11));
    share_1 = m_1.z;
    if (m_1.w < 0.0) {
        bool _e21 = covers(a_at, smp, p, mask);
        bool _e22 = covers(b_at, smp, p, mask);
        if (_e21) {
            local_17 = _e22;
        } else {
            local_17 = false;
        }
        bool _e26 = local_17;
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
        local_18 = _e36 < 0.99;
    } else {
        local_18 = false;
    }
    bool _e40 = local_18;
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

metal::float2 edge(
    float a_7,
    float b_5,
    float c_1
) {
    float all_4 = metal::abs(c_1 - a_7);
    return (all_4 > 0.06) ? metal::float2(metal::max(metal::abs(b_5 - a_7), metal::abs(c_1 - b_5)), all_4) : metal::float2(0.0);
}

metal::float4 kept(
    metal::float3 c_2,
    float added,
    metal::float2 uv_7,
    metal::texture2d<float, metal::access::sample> cur,
    metal::sampler smp,
    constant Params& p
) {
    float _e5 = p.sharp;
    float more = added * _e5;
    metal::float4 four = cur.gather(smp, uv_7, metal::int2(0), metal::component::y);
    float least_3 = metal::min(metal::min(four.x, four.y), metal::min(four.z, four.w));
    float most_1 = metal::max(metal::max(four.x, four.y), metal::max(four.z, four.w));
    float apart_4 = most_1 - least_3;
    float _e35 = p.t;
    float room = (apart_4 * ((_e35 < 0.0) ? (2.5 * metal::max(1.0 - (apart_4 * 2.5), 0.0)) : 0.3)) + 0.004;
    return metal::float4(c_2 + metal::float3(metal::clamp(more, (least_3 - room) - c_2.y, (most_1 + room) - c_2.y)), 1.0);
}

float differ(
    metal::float3 x_2,
    metal::float3 y_2
) {
    metal::float3 q_2 = x_2 - y_2;
    return metal::dot(q_2, q_2);
}

metal::float3 curve(
    metal::float3 c_3
) {
    metal::float3 a_13 = metal::abs(c_3);
    return metal::sign(c_3) * metal::select((1.055 * metal::pow(a_13, metal::float3(0.41666666))) - metal::float3(0.055), a_13 * 12.92, a_13 <= metal::float3(0.0031308));
}

metal::float3 linear(
    metal::float3 c_4
) {
    return metal::select(metal::pow((c_4 + metal::float3(0.055)) / metal::float3(1.055), metal::float3(2.4)), c_4 / metal::float3(12.92), c_4 <= metal::float3(0.04045));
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
            int _e62 = y;
            y = as_type<int>(as_type<uint>(_e62) + as_type<uint>(1));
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
                    int _e59 = x;
                    x = as_type<int>(as_type<uint>(_e59) + as_type<uint>(1));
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
                    metal::float4 _e38 = mask.sample(smp, at_9, metal::level(0.0));
                    float hide = metal::dot(metal::smoothstep(metal::float4(0.6), metal::float4(0.9), _e38), metal::float4(0.25)) * 0.999;
                    float _e45 = sum;
                    metal::float4 _e49 = cur.sample(smp, at_9, metal::level(0.0));
                    float _e51 = light(_e49.xyz);
                    sum = _e45 + (_e51 * (1.0 - hide));
                    float _e56 = covered;
                    covered = _e56 + hide;
                }
            }
        }
    }
    float _e64 = sum;
    float _e65 = covered;
    float _e70 = covered;
    return shrinkOutput { metal::float4(metal::sqrt(_e64 / (4.0 - _e65)), _e70 / 4.0, 0.0, 1.0) };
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
            metal::float2 c_9 = _e33.xy;
            float _e35 = sum_1;
            sum_1 = _e35 + (c_9.x * (1.001 - c_9.y));
            float _e42 = covered_1;
            covered_1 = _e42 + c_9.y;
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
    metal::float4 _e4 = cur.gather(smp, in_2.uv, metal::int2(0), metal::component::y);
    metal::float4 _e8 = prev.gather(smp, in_2.uv, metal::int2(0), metal::component::y);
    metal::float4 moved_1 = metal::abs(_e4 - _e8);
    metal::float4 _e16 = motion.read(metal::uint2(naga_f2i32(in_2.pos.xy)), 0);
    float _e19 = p.t;
    metal::float4 count = _e16 * _e19;
    return restOutput { metal::select(metal::float4(0.0), metal::min((count * 3.0) + metal::float4(0.02), metal::float4(1.0)), moved_1 < metal::float4(0.006)) };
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
    type_11 WIDE = type_11 {{1.0, 0.05, 0.02, 0.01, 0.005}};
    const Out in_3 = { pos_3, varyings_4.uv_8 };
    type_13 found = {};
    int i_2 = 0;
    type_14 k = {};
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
                    metal::float2 c_10 = ((metal::float2(static_cast<float>(naga_mod(_e79, 12)), static_cast<float>(naga_div(_e83, 12))) + metal::float2(0.5)) / metal::float2(12.0, 9.0)) - metal::float2(0.5);
                    int _e98 = i_3;
                    metal::float3 _e100 = found.inner[_e98];
                    metal::float2 to = c_10 - _e100.xy;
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
                        metal::float2 guess = (c_10 + metal::float2((_e112 + (_e114 * c_10.x)) + (_e119 * c_10.y), (_e124 + (_e126 * c_10.x)) + (_e131 * c_10.y))) / metal::float2((1.0 + (_e138 * c_10.x)) + (_e144 * c_10.y));
                        metal::float2 e_1 = (guess - to) / metal::float2(wide);
                        float u = 1.0 + metal::dot(e_1, e_1);
                        float _e156 = w;
                        w = _e156 / (u * u);
                    }
                    metal::float3 one = metal::float3(1.0, c_10);
                    int _e161 = i_3;
                    metal::float3 _e163 = found.inner[_e161];
                    metal::float2 m_5 = -(_e163.xy);
                    metal::float3x3 _e166 = s;
                    float _e167 = w;
                    s = _e166 + (_e167 * metal::float3x3(one, one * c_10.x, one * c_10.y));
                    metal::float3x3 _e175 = g;
                    float _e176 = w;
                    g = _e175 + (_e176 * metal::float3x3((-(one) * c_10.x) * to.x, (-(one) * c_10.y) * to.x, metal::float3(0.0)));
                    metal::float3x3 _e192 = h;
                    float _e193 = w;
                    h = _e192 + (_e193 * metal::float3x3((-(one) * c_10.x) * to.y, (-(one) * c_10.y) * to.y, metal::float3(0.0)));
                    metal::float3 _e209 = tx;
                    float _e210 = w;
                    tx = _e209 + ((_e210 * one) * m_5.x);
                    metal::float3 _e215 = ty;
                    float _e216 = w;
                    ty = _e215 + ((_e216 * one) * m_5.y);
                    float l = metal::dot(to, to);
                    metal::float3 _e222 = q;
                    float _e223 = w;
                    q = _e222 + ((_e223 * l) * metal::float3(c_10.x * c_10.x, c_10.x * c_10.y, c_10.y * c_10.y));
                    metal::float2 _e237 = r;
                    float _e238 = w;
                    r = _e237 - ((_e238 * metal::dot(to, m_5)) * c_10);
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
            float d_3 = 1.0 / metal::max((m00_ * m11_) - (m01_ * m01_), 0.000000001);
            metal::float2 z = metal::float2((m11_ * v0_) - (m01_ * v1_), (m00_ * v1_) - (m01_ * v0_)) * d_3;
            metal::float3 _e340 = tx;
            metal::float3 x_3 = ((_e262 * _e340) - (ga * z.x)) - (gb * z.y);
            metal::float3 _e348 = ty;
            metal::float3 y_3 = ((_e262 * _e348) - (ha * z.x)) - (hb * z.y);
            k = type_14 {{x_3.x, x_3.y, x_3.z, y_3.x, y_3.y, y_3.z, z.x, z.y}};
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
    type_10 tap = type_10 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    type_10 here_1 = {};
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
                        float c_11 = _e58 + (0.0012 * metal::length(metal::float2(static_cast<float>(_e59), static_cast<float>(_e61))));
                        float _e68 = cost;
                        if (c_11 < _e68) {
                            cost = c_11;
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
                float c_12 = (_e116 + (0.0005 * static_cast<float>(metal::min(_e117, 1)))) + _e125;
                float _e127 = cost;
                if (c_12 < _e127) {
                    cost = c_12;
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
                    float c_13 = (_e203 - 0.003) + _e207;
                    float _e209 = cost;
                    if (c_13 < _e209) {
                        cost = c_13;
                        best = v_10;
                    }
                }
            }
        }
        if (steady) {
            metal::float2 _e215 = cam;
            float _e216 = differs(in_4.uv, _e215, prev, smp, p, tap, here_1);
            float c_14 = _e216 - 0.004;
            float _e219 = cost;
            if (c_14 < _e219) {
                cost = c_14;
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
                float c_15 = ((_e246 + 0.0005) + (0.004 * metal::min(metal::length((v_11 - whole_1) / _e252), 4.0))) + _e261;
                float _e263 = cost;
                if (c_15 < _e263) {
                    cost = c_15;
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
    type_10 tap = type_10 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    const Out in_6 = { pos_6, varyings_7.uv_8 };
    type_17 v = {};
    float apart = 0.0;
    float covered_2 = {};
    int i_10 = 0;
    metal::float2 best_2 = {};
    float cost_1 = {};
    int i_11 = 0;
    metal::float2 _e4 = cell(in_6.uv, p);
    metal::float4 m_6 = motion.sample(smp, _e4, metal::level(0.0));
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
            float _e55 = long_(_e52 - m_6.xy, p);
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
    best_2 = m_6.xy;
    float _e86 = unlike(in_6.uv, m_6.xy, cur, prev, smp, p, tap);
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
        float c_16 = _e121 - 0.01;
        float _e124 = cost_1;
        if (c_16 < _e124) {
            cost_1 = c_16;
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
    type_10 tap = type_10 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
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
    int n = easy ? 1 : 8;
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
            metal::float2 a_14 = uv_9 - (_e98 * _e101);
            metal::float2 _e104 = v_1;
            float _e107 = p.t;
            metal::float2 b_11 = uv_9 + (_e104 * (1.0 - _e107));
            metal::float4 _e112 = in_prev(a_14, smp, back);
            metal::float4 _e113 = in_cur(b_11, motion, smp);
            bool _e114 = inside(a_14);
            if (_e114) {
                if (_e112.w > 0.0) {
                    bool _e122 = covers(a_14, smp, p, mask);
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
            bool _e128 = inside(b_11);
            if (_e128) {
                if (_e113.w > 0.0) {
                    bool _e136 = covers(b_11, smp, p, mask);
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
                float c_17 = _e180 + ((0.06 * (ea + eb)) * 0.5);
                float _e187 = cost_2;
                if (c_17 < (_e187 - 0.0005)) {
                    cost_2 = c_17;
                    metal::float2 _e191 = v_1;
                    best_4 = _e191;
                    float _e194 = p.t;
                    share = _e194;
                }
            }
            if (has_b) {
                float c_18 = ((0.07 + (0.12 * eb)) + (!(has_a) ? 0.0 : (0.04 * (1.0 - ea)))) - (metal::min(_e113.z, 0.1) * 0.3);
                float _e213 = cost_2;
                if (c_18 < _e213) {
                    cost_2 = c_18;
                    metal::float2 _e215 = v_1;
                    best_4 = _e215;
                    share = 1.0;
                }
            }
            if (has_a) {
                float c_19 = ((0.07 + (0.12 * ea)) + (!(has_b) ? 0.0 : (0.04 * (1.0 - eb)))) - (metal::min(_e112.z, 0.1) * 0.3);
                float _e235 = cost_2;
                if (c_19 < _e235) {
                    cost_2 = c_19;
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
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    const Out in_9 = { pos_9, varyings_11.uv_8 };
    type_18 all_2 = {};
    float apart_2 = 0.0;
    float shares = 0.0;
    int i_16 = 0;
    metal::float4 best_5 = {};
    float least_2 = 1000000000.0;
    int i_17 = 0;
    float sum_4 = {};
    int j_2 = {};
    bool local_7 = {};
    bool local_8 = {};
    bool local_9 = {};
    bool local_10 = {};
    bool local_11 = {};
    metal::float4 mid = motion.sample(smp, in_9.uv, metal::level(0.0));
    if (mid.w > 5.0) {
        return settleOutput { mid };
    }
    uint2 loop_bound_27 = uint2(4294967295u);
    bool loop_init_27 = true;
    while(true) {
        if (metal::all(loop_bound_27 == uint2(0u))) { break; }
        loop_bound_27 -= uint2(loop_bound_27.y == 0u, 1u);
        if (!loop_init_27) {
            int _e63 = i_16;
            i_16 = as_type<int>(as_type<uint>(_e63) + as_type<uint>(1));
        }
        loop_init_27 = false;
        int _e16 = i_16;
        if (_e16 < 9) {
        } else {
            break;
        }
        {
            int _e19 = i_16;
            int _e24 = i_16;
            int _e30 = i_16;
            metal::float2 _e39 = p.parent;
            metal::float4 _e43 = motion.sample(smp, in_9.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e24, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e30, 3)) - as_type<uint>(1)))) * _e39), metal::level(0.0));
            all_2.inner[_e19] = _e43;
            float _e44 = apart_2;
            int _e45 = i_16;
            metal::float4 _e47 = all_2.inner[_e45];
            float _e51 = long_(_e47.xy - mid.xy, p);
            apart_2 = metal::max(_e44, _e51);
            float _e53 = shares;
            int _e54 = i_16;
            float _e57 = all_2.inner[_e54].z;
            shares = metal::max(_e53, metal::abs(_e57 - mid.z));
        }
    }
    best_5 = mid;
    float _e66 = apart_2;
    float _e67 = shares;
    if ((_e66 + (9.0 * _e67)) >= 0.35) {
        uint2 loop_bound_28 = uint2(4294967295u);
        bool loop_init_28 = true;
        while(true) {
            if (metal::all(loop_bound_28 == uint2(0u))) { break; }
            loop_bound_28 -= uint2(loop_bound_28.y == 0u, 1u);
            if (!loop_init_28) {
                int _e139 = i_17;
                i_17 = as_type<int>(as_type<uint>(_e139) + as_type<uint>(1));
            }
            loop_init_28 = false;
            int _e77 = i_17;
            if (_e77 < 9) {
            } else {
                break;
            }
            {
                sum_4 = 0.0;
                j_2 = 0;
                uint2 loop_bound_29 = uint2(4294967295u);
                bool loop_init_29 = true;
                while(true) {
                    if (metal::all(loop_bound_29 == uint2(0u))) { break; }
                    loop_bound_29 -= uint2(loop_bound_29.y == 0u, 1u);
                    if (!loop_init_29) {
                        int _e123 = j_2;
                        j_2 = as_type<int>(as_type<uint>(_e123) + as_type<uint>(1));
                    }
                    loop_init_29 = false;
                    int _e84 = j_2;
                    if (_e84 < 9) {
                    } else {
                        break;
                    }
                    {
                        float _e87 = sum_4;
                        int _e88 = i_17;
                        metal::float4 _e90 = all_2.inner[_e88];
                        int _e92 = j_2;
                        metal::float4 _e94 = all_2.inner[_e92];
                        float _e97 = long_(_e90.xy - _e94.xy, p);
                        int _e100 = i_17;
                        float _e103 = all_2.inner[_e100].z;
                        int _e104 = j_2;
                        float _e107 = all_2.inner[_e104].z;
                        int _e113 = j_2;
                        float _e116 = all_2.inner[_e113].w;
                        sum_4 = _e87 + ((metal::min(_e97, 8.0) + (3.0 * metal::abs(_e103 - _e107))) / (0.02 + metal::abs(_e116)));
                    }
                }
                int _e125 = i_17;
                if (_e125 == 4) {
                    float _e128 = sum_4;
                    sum_4 = _e128 * 0.8;
                }
                float _e131 = sum_4;
                float _e132 = least_2;
                if (_e131 < _e132) {
                    float _e134 = sum_4;
                    least_2 = _e134;
                    int _e135 = i_17;
                    metal::float4 _e137 = all_2.inner[_e135];
                    best_5 = _e137;
                }
            }
        }
    }
    bool _e142 = still_near(in_9.uv, smp, p, mask);
    if (!(_e142)) {
        metal::float4 _e147 = best_5;
        float _e151 = p.t;
        bool _e154 = still_near(in_9.uv - (_e147.xy * _e151), smp, p, mask);
        local_7 = _e154;
    } else {
        local_7 = true;
    }
    bool _e156 = local_7;
    if (!(_e156)) {
        metal::float4 _e161 = best_5;
        float _e165 = p.t;
        bool _e170 = still_near(in_9.uv + (_e161.xy * (1.0 - _e165)), smp, p, mask);
        local_8 = _e170;
    } else {
        local_8 = true;
    }
    bool _e172 = local_8;
    if (_e172) {
        metal::float4 _e173 = best_5;
        return settleOutput { metal::float4(_e173.xyz, -1.0) };
    }
    float _e177 = apart_2;
    if (_e177 < 2.0) {
        float _e182 = shares;
        local_9 = _e182 < 0.001;
    } else {
        local_9 = false;
    }
    bool _e186 = local_9;
    if (_e186) {
        float _e190 = best_5.z;
        local_10 = _e190 > 0.001;
    } else {
        local_10 = false;
    }
    bool _e194 = local_10;
    if (_e194) {
        float _e198 = best_5.z;
        local_11 = _e198 < 0.999;
    } else {
        local_11 = false;
    }
    bool _e202 = local_11;
    if (_e202) {
        metal::float4 _e203 = best_5;
        return settleOutput { metal::float4(_e203.xyz, 3.0) };
    }
    metal::float4 _e207 = best_5;
    return settleOutput { metal::float4(_e207.xyz, 0.0) };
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
    const Out in_10 = { pos_10, varyings_12.uv_8 };
    bool local_12 = {};
    metal::float4 sum_5 = metal::float4(0.0);
    bool local_13 = {};
    metal::float4 all_5 = motion.sample(smp, in_10.uv, metal::level(0.0));
    if (metal::abs(all_5.w - 3.0) < 0.01) {
        float _e16 = p.t;
        metal::float3 _e19 = before(in_10.uv - (all_5.xy * _e16), prev, smp);
        float _e24 = p.t;
        metal::float3 _e29 = after(in_10.uv + (all_5.xy * (1.0 - _e24)), cur, smp);
        float _e32 = p.t;
        float _e35 = p.t;
        float _e38 = far(_e19, _e29);
        return drawOutput { metal::float4(metal::mix(_e19, _e29, metal::mix(_e32, metal::step(0.5, _e35), metal::smoothstep(0.03, 0.09, _e38))), 1.0) };
    }
    metal::float2 _e49 = p.parent;
    metal::float2 at_12 = (in_10.uv / _e49) - metal::float2(0.5);
    metal::float2 _e60 = p.parent;
    metal::float2 o_5 = (metal::floor(at_12) + metal::float2(0.5)) * _e60;
    metal::float2 f_1 = metal::fract(at_12);
    metal::float4 m00_1 = motion.sample(smp, o_5, metal::level(0.0));
    float _e72 = p.parent.x;
    metal::float4 m10_ = motion.sample(smp, o_5 + metal::float2(_e72, 0.0), metal::level(0.0));
    float _e83 = p.parent.y;
    metal::float4 m01_1 = motion.sample(smp, o_5 + metal::float2(0.0, _e83), metal::level(0.0));
    metal::float2 _e93 = p.parent;
    metal::float4 m11_1 = motion.sample(smp, o_5 + _e93, metal::level(0.0));
    if (m00_1.w > 5.0) {
        metal::float4 _e101 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e101 };
    }
    bool near_2 = metal::min(metal::min(m00_1.w, m10_.w), metal::min(m01_1.w, m11_1.w)) < 0.0;
    if (near_2) {
        bool _e114 = covers(in_10.uv, smp, p, mask);
        local_12 = _e114;
    } else {
        local_12 = false;
    }
    bool _e116 = local_12;
    if (_e116) {
        metal::float4 _e118 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e118 };
    }
    metal::float4 w_2 = metal::float4((1.0 - f_1.x) * (1.0 - f_1.y), f_1.x * (1.0 - f_1.y), (1.0 - f_1.x) * f_1.y, f_1.x * f_1.y);
    metal::float4 mean_1 = (((m00_1 * w_2.x) + (m10_ * w_2.y)) + (m01_1 * w_2.z)) + (m11_1 * w_2.w);
    float _e154 = long_(m00_1.xy - mean_1.xy, p);
    float _e158 = long_(m10_.xy - mean_1.xy, p);
    float _e163 = long_(m01_1.xy - mean_1.xy, p);
    float _e167 = long_(m11_1.xy - mean_1.xy, p);
    float d_4 = metal::max(metal::max(_e154, _e158), metal::max(_e163, _e167));
    if (d_4 < 0.5) {
        local_13 = metal::all(metal::float4(m00_1.z, m10_.z, m01_1.z, m11_1.z) == metal::float4(m00_1.z));
    } else {
        local_13 = false;
    }
    bool _e187 = local_13;
    if (_e187) {
        metal::float4 _e192 = moved(in_10.uv, metal::float4(mean_1.xyz, m00_1.w), cur, prev, smp, p, mask);
        sum_5 = _e192;
    } else {
        metal::float4 _e194 = moved(in_10.uv, m00_1, cur, prev, smp, p, mask);
        metal::float4 _e198 = moved(in_10.uv, m10_, cur, prev, smp, p, mask);
        metal::float4 _e203 = moved(in_10.uv, m01_1, cur, prev, smp, p, mask);
        metal::float4 _e208 = moved(in_10.uv, m11_1, cur, prev, smp, p, mask);
        sum_5 = (((_e194 * w_2.x) + (_e198 * w_2.y)) + (_e203 * w_2.z)) + (_e208 * w_2.w);
    }
    float _e213 = sum_5.w;
    if (_e213 < 0.01) {
        metal::float4 _e217 = real(in_10.uv, cur, prev, smp, p);
        return drawOutput { _e217 };
    }
    metal::float4 _e218 = sum_5;
    float _e221 = sum_5.w;
    return drawOutput { metal::float4(_e218.xyz / metal::float3(_e221), 1.0) };
}


struct gaugeInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct gaugeOutput {
    metal::float4 member_13 [[color(0)]];
};
fragment gaugeOutput gauge(
  gaugeInput varyings_13 [[stage_in]]
, metal::float4 pos_11 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_11 = { pos_11, varyings_13.uv_8 };
    metal::float2 sum_6 = metal::float2(0.0);
    int i_18 = 0;
    metal::float2 cell_1 = metal::floor(in_11.pos.xy) * 16.0;
    metal::float2 _e8 = p.size;
    metal::int2 last = as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e8)) - as_type<metal::uint2>(metal::int2(1)));
    uint2 loop_bound_30 = uint2(4294967295u);
    bool loop_init_30 = true;
    while(true) {
        if (metal::all(loop_bound_30 == uint2(0u))) { break; }
        loop_bound_30 -= uint2(loop_bound_30.y == 0u, 1u);
        if (!loop_init_30) {
            int _e98 = i_18;
            i_18 = as_type<int>(as_type<uint>(_e98) + as_type<uint>(1));
        }
        loop_init_30 = false;
        int _e18 = i_18;
        if (_e18 < 256) {
        } else {
            break;
        }
        {
            int _e21 = i_18;
            int _e25 = i_18;
            metal::float2 _e39 = p.size;
            metal::int2 at_13 = naga_f2i32((((cell_1 + metal::float2(static_cast<float>(naga_mod(_e21, 16)), static_cast<float>(naga_div(_e25, 16)))) + metal::float2(0.5)) / metal::float2(256.0)) * _e39);
            metal::float4 _e44 = cur.read(metal::uint2(at_13), 0);
            float _e46 = light(_e44.xyz);
            metal::float2 _e47 = sum_6;
            metal::float4 _e57 = cur.read(metal::uint2(metal::max(as_type<metal::int2>(as_type<metal::uint2>(at_13) - as_type<metal::uint2>(metal::int2(1, 0))), metal::int2(0))), 0);
            float _e59 = light(_e57.xyz);
            metal::float4 _e67 = cur.read(metal::uint2(metal::min(as_type<metal::int2>(as_type<metal::uint2>(at_13) + as_type<metal::uint2>(metal::int2(1, 0))), last)), 0);
            float _e69 = light(_e67.xyz);
            metal::float2 _e70 = edge(_e59, _e46, _e69);
            sum_6 = _e47 + _e70;
            metal::float2 _e72 = sum_6;
            metal::float4 _e82 = cur.read(metal::uint2(metal::max(as_type<metal::int2>(as_type<metal::uint2>(at_13) - as_type<metal::uint2>(metal::int2(0, 1))), metal::int2(0))), 0);
            float _e84 = light(_e82.xyz);
            metal::float4 _e92 = cur.read(metal::uint2(metal::min(as_type<metal::int2>(as_type<metal::uint2>(at_13) + as_type<metal::uint2>(metal::int2(0, 1))), last)), 0);
            float _e94 = light(_e92.xyz);
            metal::float2 _e95 = edge(_e84, _e46, _e94);
            sum_6 = _e72 + _e95;
        }
    }
    metal::float2 _e100 = sum_6;
    return gaugeOutput { metal::float4(_e100, 0.0, 1.0) };
}


struct enlargeInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct enlargeOutput {
    metal::float4 member_14 [[color(0)]];
};
fragment enlargeOutput enlarge(
  enlargeInput varyings_14 [[stage_in]]
, metal::float4 pos_12 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_12 = { pos_12, varyings_14.uv_8 };
    metal::float4 _e5 = cur.sample(smp, in_12.uv, metal::level(0.0));
    metal::float3 c_20 = _e5.xyz;
    metal::float2 _e10 = p.size;
    metal::float2 at_14 = ((in_12.uv * _e10) * 2.0) - metal::float2(0.5);
    metal::float2 whole_2 = metal::floor(at_14 + metal::float2(0.5));
    float _e23 = p.t;
    if (metal::abs(_e23) > 1.5) {
        float _e28 = quarter(naga_f2i32(whole_2), prev, p);
        metal::float4 _e30 = kept(c_20, _e28, in_12.uv, cur, smp, p);
        return enlargeOutput { _e30 };
    }
    metal::float2 o_6 = metal::floor(at_14);
    metal::float2 f_2 = at_14 - o_6;
    metal::int2 k_1 = naga_f2i32(o_6);
    float _e34 = quarter(k_1, prev, p);
    float _e39 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(1, 0))), prev, p);
    float _e46 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(0, 1))), prev, p);
    float _e50 = quarter(as_type<metal::int2>(as_type<metal::uint2>(k_1) + as_type<metal::uint2>(metal::int2(1))), prev, p);
    float more_1 = metal::mix(metal::mix(_e34, _e39, f_2.x), metal::mix(_e46, _e50, f_2.x), f_2.y);
    metal::float4 _e56 = kept(c_20, more_1, in_12.uv, cur, smp, p);
    return enlargeOutput { _e56 };
}


struct refineInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct refineOutput {
    metal::float4 member_15 [[color(0)]];
};
fragment refineOutput refine(
  refineInput varyings_15 [[stage_in]]
, metal::float4 pos_13 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_13 = { pos_13, varyings_15.uv_8 };
    metal::float3 e = {};
    float by = {};
    metal::float2 _e3 = p.size;
    metal::int2 last_1 = as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e3)) - as_type<metal::uint2>(metal::int2(1)));
    metal::float2 _e11 = p.size;
    metal::int2 o_7 = naga_f2i32(in_13.uv * _e11);
    metal::float4 _e19 = cur.read(metal::uint2(metal::clamp(o_7, metal::int2(0), last_1)), 0);
    e = _e19.xyz;
    metal::float4 _e31 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(0, -1))), metal::int2(0), last_1)), 0);
    metal::float3 b_12 = _e31.xyz;
    metal::float4 _e42 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, 0))), metal::int2(0), last_1)), 0);
    metal::float3 d_5 = _e42.xyz;
    metal::float4 _e53 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, 0))), metal::int2(0), last_1)), 0);
    metal::float3 f_3 = _e53.xyz;
    metal::float4 _e64 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(0, 1))), metal::int2(0), last_1)), 0);
    metal::float3 h_1 = _e64.xyz;
    metal::float3 least_4 = metal::min(metal::min(b_12, d_5), metal::min(f_3, h_1));
    metal::float3 most_2 = metal::max(metal::max(b_12, d_5), metal::max(f_3, h_1));
    float _e74 = p.sharp;
    by = _e74;
    float _e78 = p.t;
    if (_e78 > 0.0) {
        metal::float4 _e90 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, -1))), metal::int2(0), last_1)), 0);
        metal::float3 a_15 = _e90.xyz;
        metal::float4 _e101 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, -1))), metal::int2(0), last_1)), 0);
        metal::float3 c_21 = _e101.xyz;
        metal::float4 _e112 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(-1, 1))), metal::int2(0), last_1)), 0);
        metal::float3 g_1 = _e112.xyz;
        metal::float4 _e123 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_7) + as_type<metal::uint2>(metal::int2(1, 1))), metal::int2(0), last_1)), 0);
        metal::float3 i_26 = _e123.xyz;
        metal::float3 _e125 = e;
        float _e126 = differ(b_12, _e125);
        metal::float3 _e127 = e;
        float _e128 = differ(d_5, _e127);
        metal::float3 _e129 = e;
        float _e130 = differ(f_3, _e129);
        metal::float3 _e131 = e;
        float _e132 = differ(h_1, _e131);
        metal::float4 near_3 = metal::float4(1.0) / (metal::float4(1.0) + (2500.0 * metal::float4(_e126, _e128, _e130, _e132)));
        metal::float3 _e142 = e;
        float _e143 = differ(a_15, _e142);
        metal::float3 _e144 = e;
        float _e145 = differ(c_21, _e144);
        metal::float3 _e146 = e;
        float _e147 = differ(g_1, _e146);
        metal::float3 _e148 = e;
        float _e149 = differ(i_26, _e148);
        metal::float4 far_1 = metal::float4(0.7) / (metal::float4(1.0) + (2500.0 * metal::float4(_e143, _e145, _e147, _e149)));
        metal::float3 _e159 = e;
        metal::float3 sum_10 = (((((((_e159 + (b_12 * near_3.x)) + (d_5 * near_3.y)) + (f_3 * near_3.z)) + (h_1 * near_3.w)) + (a_15 * far_1.x)) + (c_21 * far_1.y)) + (g_1 * far_1.z)) + (i_26 * far_1.w);
        metal::float3 calm = sum_10 / metal::float3((1.0 + metal::dot(near_3, metal::float4(1.0))) + metal::dot(far_1, metal::float4(1.0)));
        metal::float3 around = (((b_12 + d_5) + f_3) + h_1) * 0.25;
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
    metal::float3 low = metal::min(least_4, _e229) / metal::max(4.0 * most_2, metal::float3(0.0001));
    metal::float3 _e237 = e;
    metal::float3 high = (metal::float3(1.0) - metal::max(most_2, _e237)) / metal::min((4.0 * least_4) - metal::float3(4.0), metal::float3(-0.0001));
    metal::float3 lobes = metal::max(-(low), high);
    float _e261 = by;
    float lobe = metal::clamp(metal::max(lobes.x, metal::max(lobes.y, lobes.z)), -0.1875, 0.0) * _e261;
    metal::float3 _e267 = e;
    return refineOutput { metal::float4(((lobe * (((b_12 + d_5) + f_3) + h_1)) + _e267) / metal::float3((4.0 * lobe) + 1.0), 1.0) };
}


struct liftInput {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct liftOutput {
    metal::float4 member_16 [[color(0)]];
};
fragment liftOutput lift(
  liftInput varyings_16 [[stage_in]]
, metal::float4 pos_14 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_14 = { pos_14, varyings_16.uv_8 };
    metal::float4 _e6 = cur.read(metal::uint2(naga_f2i32(in_14.pos.xy)), 0);
    metal::float3 c_22 = _e6.xyz;
    float _e10 = p.t;
    if (_e10 < 0.5) {
        metal::float3 _e18 = curve(metal::clamp(c_22, metal::float3(-0.5), metal::float3(125.0)));
        return liftOutput { metal::float4(_e18, 1.0) };
    }
    metal::float3 _e21 = linear(c_22);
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
  look1_Input varyings_17 [[stage_in]]
, metal::float4 pos_15 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_15 = { pos_15, varyings_17.uv_8 };
    metal::float4 a = metal::float4(0.005762, 0.013955, 0.01064, -0.001248);
    metal::float4 b = metal::float4(-0.000767, 0.006076, 0.017283, -0.000354);
    metal::int2 o_8 = naga_f2i32(in_15.pos.xy);
    {
        metal::int2 _e21 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 _e23 = cur.read(metal::uint2(_e21), 0);
        float _e25 = light(_e23.xyz);
        float l_1 = (_e25 * 0.0625) - 0.03125;
        metal::float4 _e30 = a;
        a = _e30 + (l_1 * metal::float4(-0.25, -0.8125, 0.03125, -0.4375));
        metal::float4 _e38 = b;
        b = _e38 + (l_1 * metal::float4(0.109375, -0.34375, -0.15625, 0.8125));
    }
    {
        metal::int2 _e51 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 _e53 = cur.read(metal::uint2(_e51), 0);
        float _e55 = light(_e53.xyz);
        float l_2 = (_e55 * 0.0625) - 0.03125;
        metal::float4 _e60 = a;
        a = _e60 + (l_2 * metal::float4(-0.6875, 0.625, 0.078125, 0.5625));
        metal::float4 _e68 = b;
        b = _e68 + (l_2 * metal::float4(-0.125, -0.53125, 0.109375, 0.375));
    }
    {
        metal::int2 _e81 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 _e83 = cur.read(metal::uint2(_e81), 0);
        float _e85 = light(_e83.xyz);
        float l_3 = (_e85 * 0.0625) - 0.03125;
        metal::float4 _e90 = a;
        a = _e90 + (l_3 * metal::float4(0.3125, 0.265625, 0.046875, -0.140625));
        metal::float4 _e98 = b;
        b = _e98 + (l_3 * metal::float4(0.0, 0.109375, -0.140625, -0.0625));
    }
    {
        metal::int2 _e111 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 _e113 = cur.read(metal::uint2(_e111), 0);
        float _e115 = light(_e113.xyz);
        float l_4 = (_e115 * 0.0625) - 0.03125;
        metal::float4 _e120 = a;
        a = _e120 + (l_4 * metal::float4(-0.375, -0.109375, 0.28125, 1.1875));
        metal::float4 _e128 = b;
        b = _e128 + (l_4 * metal::float4(0.0625, 0.40625, 0.171875, -1.0));
    }
    {
        metal::float4 _e138 = cur.read(metal::uint2(o_8), 0);
        float _e140 = light(_e138.xyz);
        float l_5 = (_e140 * 0.0625) - 0.03125;
        metal::float4 _e145 = a;
        a = _e145 + (l_5 * metal::float4(-0.125, 0.140625, -0.875, -0.71875));
        metal::float4 _e153 = b;
        b = _e153 + (l_5 * metal::float4(-1.5625, -0.453125, -0.328125, -0.53125));
    }
    {
        metal::int2 _e166 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 _e168 = cur.read(metal::uint2(_e166), 0);
        float _e170 = light(_e168.xyz);
        float l_6 = (_e170 * 0.0625) - 0.03125;
        metal::float4 _e175 = a;
        a = _e175 + (l_6 * metal::float4(-0.046875, -0.71875, -0.1875, -0.5625));
        metal::float4 _e183 = b;
        b = _e183 + (l_6 * metal::float4(0.6875, 0.078125, 1.3125, 0.421875));
    }
    {
        metal::int2 _e196 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 _e198 = cur.read(metal::uint2(_e196), 0);
        float _e200 = light(_e198.xyz);
        float l_7 = (_e200 * 0.0625) - 0.03125;
        metal::float4 _e205 = a;
        a = _e205 + (l_7 * metal::float4(0.0625, 0.09375, 0.09375, -0.265625));
        metal::float4 _e213 = b;
        b = _e213 + (l_7 * metal::float4(0.09375, -0.046875, 0.03125, -0.28125));
    }
    {
        metal::int2 _e226 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 _e228 = cur.read(metal::uint2(_e226), 0);
        float _e230 = light(_e228.xyz);
        float l_8 = (_e230 * 0.0625) - 0.03125;
        metal::float4 _e235 = a;
        a = _e235 + (l_8 * metal::float4(-0.140625, -0.140625, 0.109375, 0.09375));
        metal::float4 _e243 = b;
        b = _e243 + (l_8 * metal::float4(0.8125, -0.015625, 0.109375, 0.5625));
    }
    {
        metal::int2 _e256 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_8) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 _e258 = cur.read(metal::uint2(_e256), 0);
        float _e260 = light(_e258.xyz);
        float l_9 = (_e260 * 0.0625) - 0.03125;
        metal::float4 _e265 = a;
        a = _e265 + (l_9 * metal::float4(0.3125, 0.203125, 0.140625, 0.265625));
        metal::float4 _e273 = b;
        b = _e273 + (l_9 * metal::float4(-0.0625, -0.046875, -0.53125, -0.25));
    }
    metal::float4 _e281 = a;
    metal::float4 _e285 = b;
    const auto _tmp_2 = Two {metal::max(_e281, metal::float4(0.0)), metal::max(_e285, metal::float4(0.0))};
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
  look2_Input varyings_18 [[stage_in]]
, metal::float4 pos_16 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_16 = { pos_16, varyings_18.uv_8 };
    metal::float4 a_1 = metal::float4(0.012936, 0.002191, 0.041357, 0.017219);
    metal::float4 b_1 = metal::float4(0.00055, 0.048007, 0.010753, 0.015488);
    metal::int2 at_15 = naga_f2i32(in_16.pos.xy);
    {
        metal::int2 _e20 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_23 = cur.read(metal::uint2(_e20), 0);
        metal::float4 d_6 = prev.read(metal::uint2(_e20), 0);
        metal::float4 _e27 = a_1;
        a_1 = _e27 + ((metal::float4x4(metal::float4(-0.3125, 0.203125, -0.15625, 0.171875), metal::float4(0.046875, 0.046875, -0.3125, 0.296875), metal::float4(-0.0625, -0.15625, -0.328125, 0.625), metal::float4(-0.328125, -0.0625, -0.03125, -0.109375)) * c_23) + (metal::float4x4(metal::float4(-0.8125, 0.09375, 0.109375, 0.8125), metal::float4(0.109375, -0.34375, 0.015625, -0.046875), metal::float4(-0.28125, 0.203125, 1.3125, -0.8125), metal::float4(0.1875, -0.046875, -0.03125, 0.09375)) * d_6));
        metal::float4 _e74 = b_1;
        b_1 = _e74 + ((metal::float4x4(metal::float4(-0.15625, 0.171875, -0.140625, 0.09375), metal::float4(-0.03125, 0.296875, 0.5625, -0.015625), metal::float4(0.1875, 0.46875, -0.359375, -0.25), metal::float4(-0.453125, -0.125, -0.109375, -0.203125)) * c_23) + (metal::float4x4(metal::float4(-0.40625, 0.46875, -0.484375, -0.03125), metal::float4(-0.046875, -0.078125, 0.171875, 0.1875), metal::float4(-0.03125, -1.0625, -2.5, -0.171875), metal::float4(-0.0625, 0.03125, 0.25, 0.046875)) * d_6));
    }
    {
        metal::int2 _e125 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_24 = cur.read(metal::uint2(_e125), 0);
        metal::float4 d_7 = prev.read(metal::uint2(_e125), 0);
        metal::float4 _e132 = a_1;
        a_1 = _e132 + ((metal::float4x4(metal::float4(0.28125, 0.265625, 0.390625, 0.046875), metal::float4(0.28125, -0.015625, -0.203125, 0.34375), metal::float4(-0.84375, -0.3125, -0.296875, 0.046875), metal::float4(0.109375, 0.15625, 0.5625, 1.5625)) * c_24) + (metal::float4x4(metal::float4(0.8125, 0.09375, -0.40625, 1.0625), metal::float4(0.171875, -0.25, -0.28125, -0.03125), metal::float4(0.203125, 0.125, -0.71875, -0.484375), metal::float4(0.078125, 0.0, -0.0625, 0.875)) * d_7));
        metal::float4 _e179 = b_1;
        b_1 = _e179 + ((metal::float4x4(metal::float4(0.046875, -0.1875, 0.140625, -0.15625), metal::float4(0.328125, -0.046875, -0.84375, -0.21875), metal::float4(-0.484375, 1.0, 0.625, -0.9375), metal::float4(-0.171875, 0.28125, -0.078125, -0.03125)) * c_24) + (metal::float4x4(metal::float4(-0.4375, 0.5, -0.78125, 0.625), metal::float4(-0.0625, 0.15625, -0.53125, 0.25), metal::float4(-0.046875, 0.4375, 0.84375, 0.78125), metal::float4(0.4375, 0.1875, -1.5, 0.53125)) * d_7));
    }
    {
        metal::int2 _e230 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_25 = cur.read(metal::uint2(_e230), 0);
        metal::float4 d_8 = prev.read(metal::uint2(_e230), 0);
        metal::float4 _e237 = a_1;
        a_1 = _e237 + ((metal::float4x4(metal::float4(-0.078125, 0.140625, -0.265625, 0.484375), metal::float4(0.375, 0.046875, -0.109375, 0.28125), metal::float4(1.4375, -0.046875, 0.25, -0.109375), metal::float4(-0.4375, 0.015625, 0.03125, 0.03125)) * c_25) + (metal::float4x4(metal::float4(0.59375, 0.1875, 0.171875, -0.3125), metal::float4(-0.125, 0.015625, 0.28125, -0.21875), metal::float4(0.65625, -0.015625, 0.203125, 0.53125), metal::float4(-0.75, 0.0625, -0.125, -0.71875)) * d_8));
        metal::float4 _e284 = b_1;
        b_1 = _e284 + ((metal::float4x4(metal::float4(0.125, 0.03125, -0.09375, 0.171875), metal::float4(0.09375, 0.0625, 1.0, -0.03125), metal::float4(0.0, 0.65625, 0.65625, -0.390625), metal::float4(-0.53125, 0.1875, -0.375, 1.125)) * c_25) + (metal::float4x4(metal::float4(-0.046875, 0.0625, -0.75, 0.03125), metal::float4(-0.09375, -0.25, 0.75, 0.34375), metal::float4(0.125, 0.140625, 1.1875, 0.09375), metal::float4(-0.53125, -0.171875, 0.109375, 0.296875)) * d_8));
    }
    {
        metal::int2 _e335 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_26 = cur.read(metal::uint2(_e335), 0);
        metal::float4 d_9 = prev.read(metal::uint2(_e335), 0);
        metal::float4 _e342 = a_1;
        a_1 = _e342 + ((metal::float4x4(metal::float4(-0.109375, -0.265625, -0.1875, -0.046875), metal::float4(-0.65625, 0.203125, 0.34375, -1.0), metal::float4(-0.453125, 0.75, 0.015625, -0.8125), metal::float4(-1.1875, -0.21875, 0.03125, 0.34375)) * c_26) + (metal::float4x4(metal::float4(-1.0625, -0.078125, -0.0625, 0.46875), metal::float4(0.21875, -0.046875, 0.15625, 0.078125), metal::float4(1.3125, -0.9375, 0.171875, 1.375), metal::float4(-0.328125, 0.140625, -0.03125, -0.375)) * d_9));
        metal::float4 _e389 = b_1;
        b_1 = _e389 + ((metal::float4x4(metal::float4(0.5, 0.03125, 0.09375, -0.09375), metal::float4(-0.359375, -0.75, -0.6875, -0.109375), metal::float4(-0.21875, 0.046875, -0.046875, -0.40625), metal::float4(-1.375, 0.03125, -0.625, 0.15625)) * c_26) + (metal::float4x4(metal::float4(0.1875, 0.65625, -0.75, -0.1875), metal::float4(-0.046875, 0.234375, 0.53125, -0.328125), metal::float4(1.9375, 0.84375, 0.328125, -0.21875), metal::float4(-0.84375, -0.15625, -0.28125, 0.0)) * d_9));
    }
    {
        metal::float4 c_27 = cur.read(metal::uint2(at_15), 0);
        metal::float4 d_10 = prev.read(metal::uint2(at_15), 0);
        metal::float4 _e442 = a_1;
        a_1 = _e442 + ((metal::float4x4(metal::float4(-0.15625, 0.0625, -0.328125, -1.0625), metal::float4(0.84375, 0.359375, 0.78125, 1.125), metal::float4(-1.3125, 0.015625, -0.140625, 0.234375), metal::float4(-0.125, 1.125, 0.53125, 0.5625)) * c_27) + (metal::float4x4(metal::float4(-0.71875, 0.9375, 0.078125, -2.625), metal::float4(-0.078125, 0.203125, -0.5625, -0.46875), metal::float4(-2.5, -0.484375, -0.078125, -0.296875), metal::float4(-1.25, 0.3125, 0.09375, 1.3125)) * d_10));
        metal::float4 _e489 = b_1;
        b_1 = _e489 + ((metal::float4x4(metal::float4(0.203125, -0.375, 0.1875, 0.171875), metal::float4(-0.71875, 0.4375, -1.4375, 0.8125), metal::float4(-0.5625, -1.5625, 0.109375, 0.875), metal::float4(-1.25, -0.03125, -0.9375, -0.234375)) * c_27) + (metal::float4x4(metal::float4(0.6875, -0.34375, -1.3125, -1.125), metal::float4(-0.046875, -0.125, -0.59375, -0.078125), metal::float4(0.0, 0.0, -0.875, -1.1875), metal::float4(-0.875, 0.484375, -1.5, 0.296875)) * d_10));
    }
    {
        metal::int2 _e540 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_28 = cur.read(metal::uint2(_e540), 0);
        metal::float4 d_11 = prev.read(metal::uint2(_e540), 0);
        metal::float4 _e547 = a_1;
        a_1 = _e547 + ((metal::float4x4(metal::float4(-0.390625, 0.171875, 0.171875, 0.140625), metal::float4(-1.375, -0.015625, -1.0, -1.0), metal::float4(1.125, -0.5625, 0.15625, -0.25), metal::float4(0.84375, 0.65625, -0.1875, -0.28125)) * c_28) + (metal::float4x4(metal::float4(-1.0625, -0.015625, -0.265625, -1.25), metal::float4(-0.109375, 0.28125, -0.203125, -0.53125), metal::float4(0.625, 0.0, -0.40625, 0.046875), metal::float4(-0.328125, -0.359375, 0.296875, -1.125)) * d_11));
        metal::float4 _e594 = b_1;
        b_1 = _e594 + ((metal::float4x4(metal::float4(0.296875, -0.1875, -0.453125, -0.5), metal::float4(-0.140625, -0.28125, -1.125, 0.71875), metal::float4(0.1875, -0.09375, 1.25, 0.5), metal::float4(0.140625, 0.21875, 1.0625, -1.5625)) * c_28) + (metal::float4x4(metal::float4(0.25, -0.375, -0.09375, -0.4375), metal::float4(-0.265625, 0.125, 0.34375, -0.6875), metal::float4(0.109375, -0.03125, 0.4375, 0.34375), metal::float4(-2.875, 0.203125, -0.84375, 0.140625)) * d_11));
    }
    {
        metal::int2 _e645 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_29 = cur.read(metal::uint2(_e645), 0);
        metal::float4 d_12 = prev.read(metal::uint2(_e645), 0);
        metal::float4 _e652 = a_1;
        a_1 = _e652 + ((metal::float4x4(metal::float4(-0.125, 0.0625, 0.015625, 0.4375), metal::float4(0.078125, -0.3125, 0.265625, 0.5625), metal::float4(0.359375, -0.109375, -0.078125, -0.015625), metal::float4(-0.421875, -0.359375, 0.015625, 0.25)) * c_29) + (metal::float4x4(metal::float4(-0.78125, -0.234375, -0.046875, 0.0625), metal::float4(0.046875, 0.203125, 0.03125, 0.109375), metal::float4(-0.046875, 0.875, 0.15625, -0.015625), metal::float4(-0.046875, -0.015625, 0.015625, -0.140625)) * d_12));
        metal::float4 _e699 = b_1;
        b_1 = _e699 + ((metal::float4x4(metal::float4(-0.5, 0.21875, 0.25, -0.0625), metal::float4(0.875, 0.28125, -0.265625, -0.265625), metal::float4(0.34375, -0.421875, -0.34375, -0.0625), metal::float4(-0.25, 0.0625, -0.421875, -0.03125)) * c_29) + (metal::float4x4(metal::float4(-0.046875, 0.21875, -0.140625, -0.265625), metal::float4(-0.15625, 0.1875, 0.75, 0.171875), metal::float4(-1.4375, 0.125, 0.0, 0.109375), metal::float4(-0.09375, -0.0625, -0.03125, -0.078125)) * d_12));
    }
    {
        metal::int2 _e750 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_30 = cur.read(metal::uint2(_e750), 0);
        metal::float4 d_13 = prev.read(metal::uint2(_e750), 0);
        metal::float4 _e757 = a_1;
        a_1 = _e757 + ((metal::float4x4(metal::float4(0.15625, 0.25, -0.0625, -0.078125), metal::float4(0.328125, 0.71875, 0.3125, 0.375), metal::float4(-0.4375, -0.59375, -0.125, 0.71875), metal::float4(-0.1875, -0.71875, 0.046875, -0.25)) * c_30) + (metal::float4x4(metal::float4(0.34375, -2.0, 0.0, -0.75), metal::float4(0.5, -1.3125, -0.109375, 0.140625), metal::float4(-0.484375, 0.65625, 0.09375, -0.28125), metal::float4(-0.484375, 0.71875, -0.046875, -0.25)) * d_13));
        metal::float4 _e804 = b_1;
        b_1 = _e804 + ((metal::float4x4(metal::float4(-0.234375, -0.125, -0.453125, 0.140625), metal::float4(0.5, 0.5625, -0.046875, -0.59375), metal::float4(0.359375, -0.15625, -0.21875, 0.84375), metal::float4(0.1875, -0.28125, -0.125, -0.328125)) * c_30) + (metal::float4x4(metal::float4(-0.484375, -0.328125, 0.140625, -0.359375), metal::float4(0.25, -0.59375, 0.3125, -0.1875), metal::float4(-0.71875, 0.625, -0.09375, -0.09375), metal::float4(0.28125, 0.0625, 0.21875, -0.09375)) * d_13));
    }
    {
        metal::int2 _e855 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_15) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_31 = cur.read(metal::uint2(_e855), 0);
        metal::float4 d_14 = prev.read(metal::uint2(_e855), 0);
        metal::float4 _e862 = a_1;
        a_1 = _e862 + ((metal::float4x4(metal::float4(-0.0625, -0.28125, 0.0, 0.453125), metal::float4(-0.5, 0.109375, -0.015625, -1.5), metal::float4(0.4375, -0.59375, 0.046875, -0.375), metal::float4(-0.6875, -0.5625, -0.015625, -0.4375)) * c_31) + (metal::float4x4(metal::float4(-0.140625, -0.234375, -0.0625, -0.25), metal::float4(-0.015625, 0.53125, 0.03125, 0.28125), metal::float4(-0.015625, -0.234375, -0.046875, -0.59375), metal::float4(-0.78125, 0.9375, 0.0625, -1.125)) * d_14));
        metal::float4 _e909 = b_1;
        b_1 = _e909 + ((metal::float4x4(metal::float4(-0.21875, -0.09375, -0.34375, 0.078125), metal::float4(-0.421875, -0.75, -0.109375, -1.0625), metal::float4(0.046875, 0.0625, 0.6875, 0.140625), metal::float4(0.0, 0.015625, -0.40625, -0.421875)) * c_31) + (metal::float4x4(metal::float4(-0.375, 0.140625, 0.25, 0.125), metal::float4(0.28125, -0.46875, -0.25, 0.390625), metal::float4(-0.140625, -0.234375, 0.1875, -0.234375), metal::float4(0.140625, -0.171875, -0.5, -1.0625)) * d_14));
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
    metal::float4 member_19 [[color(0)]];
};
fragment look3_Output look3_(
  look3_Input varyings_19 [[stage_in]]
, metal::float4 pos_17 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_17 = { pos_17, varyings_19.uv_8 };
    metal::float4 a_2 = metal::float4(-0.000607, -0.000686, -0.000699, -0.000724);
    metal::int2 at_16 = naga_f2i32(in_17.pos.xy);
    {
        metal::int2 _e14 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_32 = cur.read(metal::uint2(_e14), 0);
        metal::float4 d_15 = prev.read(metal::uint2(_e14), 0);
        metal::float4 _e21 = a_2;
        a_2 = _e21 + ((metal::float4x4(metal::float4(-0.25, 0.21875, 0.203125, 0.03125), metal::float4(0.875, -0.140625, 0.15625, 0.0625), metal::float4(-0.09375, -0.09375, -0.046875, -0.03125), metal::float4(-0.09375, 0.046875, 0.140625, 0.046875)) * c_32) + (metal::float4x4(metal::float4(-0.203125, 0.0625, -0.359375, 0.265625), metal::float4(0.359375, -0.15625, -0.03125, -0.171875), metal::float4(0.0, -0.125, -0.015625, -0.015625), metal::float4(0.4375, 0.296875, -0.1875, -0.296875)) * d_15));
    }
    {
        metal::int2 _e72 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_33 = cur.read(metal::uint2(_e72), 0);
        metal::float4 d_16 = prev.read(metal::uint2(_e72), 0);
        metal::float4 _e79 = a_2;
        a_2 = _e79 + ((metal::float4x4(metal::float4(0.265625, -0.296875, 0.265625, 0.078125), metal::float4(-0.234375, 3.0, -1.8125, -0.3125), metal::float4(-0.25, -0.171875, -0.03125, 0.0), metal::float4(-0.296875, -0.484375, 0.25, 0.359375)) * c_33) + (metal::float4x4(metal::float4(0.625, -0.265625, -0.390625, -0.875), metal::float4(0.015625, 1.125, -0.53125, -0.0625), metal::float4(-0.0625, 0.3125, 0.09375, 0.0), metal::float4(-0.03125, 0.125, -0.015625, 0.015625)) * d_16));
    }
    {
        metal::int2 _e130 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_34 = cur.read(metal::uint2(_e130), 0);
        metal::float4 d_17 = prev.read(metal::uint2(_e130), 0);
        metal::float4 _e137 = a_2;
        a_2 = _e137 + ((metal::float4x4(metal::float4(0.109375, 0.359375, -0.046875, 0.1875), metal::float4(0.140625, -1.125, 0.421875, -0.34375), metal::float4(-0.125, -0.25, -0.046875, -0.125), metal::float4(-0.015625, -0.140625, 0.140625, 0.1875)) * c_34) + (metal::float4x4(metal::float4(0.234375, 0.71875, -0.265625, -0.359375), metal::float4(-0.015625, -0.359375, -0.0625, -0.34375), metal::float4(0.109375, 0.0625, 0.109375, 0.09375), metal::float4(-0.078125, -0.15625, 0.03125, 0.03125)) * d_17));
    }
    {
        metal::int2 _e188 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_35 = cur.read(metal::uint2(_e188), 0);
        metal::float4 d_18 = prev.read(metal::uint2(_e188), 0);
        metal::float4 _e195 = a_2;
        a_2 = _e195 + ((metal::float4x4(metal::float4(-0.4375, -1.125, -0.34375, 0.1875), metal::float4(0.15625, 0.171875, 0.8125, 0.0), metal::float4(-0.3125, 0.203125, -0.34375, -0.078125), metal::float4(-0.328125, 0.5, -0.59375, 0.296875)) * c_35) + (metal::float4x4(metal::float4(0.296875, 0.296875, 0.71875, -0.625), metal::float4(-0.046875, -0.390625, 0.90625, -0.28125), metal::float4(-1.125, 0.53125, -0.09375, 0.359375), metal::float4(-2.5, -1.3125, 1.8125, 0.65625)) * d_18));
    }
    {
        metal::float4 c_36 = cur.read(metal::uint2(at_16), 0);
        metal::float4 d_19 = prev.read(metal::uint2(at_16), 0);
        metal::float4 _e248 = a_2;
        a_2 = _e248 + ((metal::float4x4(metal::float4(-1.375, 2.625, -0.9375, 0.875), metal::float4(-0.90625, -0.625, -0.15625, 1.375), metal::float4(0.125, -0.265625, -0.59375, -0.28125), metal::float4(2.5, -1.3125, 0.140625, -2.375)) * c_36) + (metal::float4x4(metal::float4(-1.875, -0.96875, 1.0, 2.25), metal::float4(-0.78125, 0.96875, 1.0625, 3.5), metal::float4(1.75, -2.125, -0.34375, -0.1875), metal::float4(0.3125, -1.4375, 0.28125, 0.96875)) * d_19));
    }
    {
        metal::int2 _e299 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_37 = cur.read(metal::uint2(_e299), 0);
        metal::float4 d_20 = prev.read(metal::uint2(_e299), 0);
        metal::float4 _e306 = a_2;
        a_2 = _e306 + ((metal::float4x4(metal::float4(0.421875, -0.875, 0.4375, -0.234375), metal::float4(0.0625, -0.421875, 0.203125, -0.5625), metal::float4(-0.25, -0.078125, -0.265625, -0.375), metal::float4(-0.4375, 1.0, -0.34375, 0.109375)) * c_37) + (metal::float4x4(metal::float4(0.0, -0.78125, 0.421875, 0.4375), metal::float4(0.078125, -0.75, 0.015625, -0.59375), metal::float4(-0.328125, 0.625, -0.09375, -0.171875), metal::float4(-0.03125, 0.328125, -0.109375, -0.140625)) * d_20));
    }
    {
        metal::int2 _e357 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_38 = cur.read(metal::uint2(_e357), 0);
        metal::float4 d_21 = prev.read(metal::uint2(_e357), 0);
        metal::float4 _e364 = a_2;
        a_2 = _e364 + ((metal::float4x4(metal::float4(0.40625, 0.15625, 0.015625, -0.65625), metal::float4(0.125, 0.03125, 0.171875, 0.0625), metal::float4(-0.875, 0.078125, -1.125, 0.03125), metal::float4(-0.234375, -0.03125, -0.046875, 0.328125)) * c_38) + (metal::float4x4(metal::float4(-0.0625, -0.046875, -0.09375, 0.21875), metal::float4(-0.25, -0.171875, -0.8125, -0.359375), metal::float4(-0.28125, 0.0625, -0.90625, 0.4375), metal::float4(1.4375, 0.6875, -2.25, -0.359375)) * d_21));
    }
    {
        metal::int2 _e415 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_39 = cur.read(metal::uint2(_e415), 0);
        metal::float4 d_22 = prev.read(metal::uint2(_e415), 0);
        metal::float4 _e422 = a_2;
        a_2 = _e422 + ((metal::float4x4(metal::float4(-0.453125, 0.046875, -0.875, 1.25), metal::float4(-0.0625, 0.15625, -0.109375, 0.203125), metal::float4(2.875, -0.09375, 3.25, -0.328125), metal::float4(-0.3125, -0.234375, 1.25, -0.03125)) * c_39) + (metal::float4x4(metal::float4(0.171875, 0.09375, -0.21875, -0.484375), metal::float4(0.015625, -0.109375, -0.875, -1.0), metal::float4(0.9375, -0.75, 3.0, -2.25), metal::float4(0.625, 1.375, 0.015625, -1.5)) * d_22));
    }
    {
        metal::int2 _e473 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_16) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_40 = cur.read(metal::uint2(_e473), 0);
        metal::float4 d_23 = prev.read(metal::uint2(_e473), 0);
        metal::float4 _e480 = a_2;
        a_2 = _e480 + ((metal::float4x4(metal::float4(0.234375, -0.03125, 0.4375, -0.40625), metal::float4(0.015625, -0.078125, -0.03125, -0.1875), metal::float4(-0.3125, 0.4375, -0.3125, 0.6875), metal::float4(-0.015625, -0.1875, -0.375, 0.203125)) * c_40) + (metal::float4x4(metal::float4(0.0625, 0.09375, -0.046875, -0.140625), metal::float4(-0.015625, 0.03125, -0.015625, -0.296875), metal::float4(-0.71875, 0.0625, -0.8125, 0.9375), metal::float4(-0.0625, 0.140625, -0.125, 0.125)) * d_23));
    }
    metal::float4 _e527 = a_2;
    return look3_Output { _e527 };
}


struct soft1_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct soft1_Output {
    metal::float4 a [[color(0)]];
    metal::float4 b [[color(1)]];
};
fragment soft1_Output soft1_(
  soft1_Input varyings_20 [[stage_in]]
, metal::float4 pos_18 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_18 = { pos_18, varyings_20.uv_8 };
    metal::float4 a_3 = metal::float4(-0.000622, 0.012351, -0.001227, 0.00248);
    metal::float4 b_2 = metal::float4(-0.001385, 0.006052, 0.0, -0.001089);
    metal::int2 o_9 = naga_f2i32(in_18.pos.xy);
    {
        metal::int2 _e21 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 _e23 = cur.read(metal::uint2(_e21), 0);
        float _e25 = light(_e23.xyz);
        float l_10 = (_e25 * 0.0625) - 0.03125;
        metal::float4 _e30 = a_3;
        a_3 = _e30 + (l_10 * metal::float4(0.203125, -0.5625, -0.3125, -0.359375));
        metal::float4 _e38 = b_2;
        b_2 = _e38 + (l_10 * metal::float4(-0.0625, -0.03125, -0.40625, -0.53125));
    }
    {
        metal::int2 _e51 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 _e53 = cur.read(metal::uint2(_e51), 0);
        float _e55 = light(_e53.xyz);
        float l_11 = (_e55 * 0.0625) - 0.03125;
        metal::float4 _e60 = a_3;
        a_3 = _e60 + (l_11 * metal::float4(-0.875, 1.25, 0.328125, 1.1875));
        metal::float4 _e68 = b_2;
        b_2 = _e68 + (l_11 * metal::float4(0.5625, 0.421875, 0.875, 1.75));
    }
    {
        metal::int2 _e81 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 _e83 = cur.read(metal::uint2(_e81), 0);
        float _e85 = light(_e83.xyz);
        float l_12 = (_e85 * 0.0625) - 0.03125;
        metal::float4 _e90 = a_3;
        a_3 = _e90 + (l_12 * metal::float4(0.5, 0.109375, 0.0, -0.625));
        metal::float4 _e98 = b_2;
        b_2 = _e98 + (l_12 * metal::float4(-0.265625, -0.03125, -0.65625, -0.46875));
    }
    {
        metal::int2 _e111 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 _e113 = cur.read(metal::uint2(_e111), 0);
        float _e115 = light(_e113.xyz);
        float l_13 = (_e115 * 0.0625) - 0.03125;
        metal::float4 _e120 = a_3;
        a_3 = _e120 + (l_13 * metal::float4(-0.25, 0.0, 1.1875, 0.96875));
        metal::float4 _e128 = b_2;
        b_2 = _e128 + (l_13 * metal::float4(0.359375, 0.359375, 0.65625, 0.171875));
    }
    {
        metal::float4 _e138 = cur.read(metal::uint2(o_9), 0);
        float _e140 = light(_e138.xyz);
        float l_14 = (_e140 * 0.0625) - 0.03125;
        metal::float4 _e145 = a_3;
        a_3 = _e145 + (l_14 * metal::float4(1.3125, 0.046875, -1.875, -1.5625));
        metal::float4 _e153 = b_2;
        b_2 = _e153 + (l_14 * metal::float4(-2.125, -1.75, -1.4375, -1.6875));
    }
    {
        metal::int2 _e166 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 _e168 = cur.read(metal::uint2(_e166), 0);
        float _e170 = light(_e168.xyz);
        float l_15 = (_e170 * 0.0625) - 0.03125;
        metal::float4 _e175 = a_3;
        a_3 = _e175 + (l_15 * metal::float4(-0.84375, -0.65625, 0.4375, 0.5));
        metal::float4 _e183 = b_2;
        b_2 = _e183 + (l_15 * metal::float4(0.84375, 0.453125, 1.125, 0.46875));
    }
    {
        metal::int2 _e196 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 _e198 = cur.read(metal::uint2(_e196), 0);
        float _e200 = light(_e198.xyz);
        float l_16 = (_e200 * 0.0625) - 0.03125;
        metal::float4 _e205 = a_3;
        a_3 = _e205 + (l_16 * metal::float4(0.015625, -0.046875, -0.1875, -0.40625));
        metal::float4 _e213 = b_2;
        b_2 = _e213 + (l_16 * metal::float4(-0.046875, -0.046875, -0.34375, 0.078125));
    }
    {
        metal::int2 _e226 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 _e228 = cur.read(metal::uint2(_e226), 0);
        float _e230 = light(_e228.xyz);
        float l_17 = (_e230 * 0.0625) - 0.03125;
        metal::float4 _e235 = a_3;
        a_3 = _e235 + (l_17 * metal::float4(-0.375, 0.0, 0.5, 0.375));
        metal::float4 _e243 = b_2;
        b_2 = _e243 + (l_17 * metal::float4(0.53125, 0.40625, 0.71875, 0.21875));
    }
    {
        metal::int2 _e256 = near_1(as_type<metal::int2>(as_type<metal::uint2>(o_9) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 _e258 = cur.read(metal::uint2(_e256), 0);
        float _e260 = light(_e258.xyz);
        float l_18 = (_e260 * 0.0625) - 0.03125;
        metal::float4 _e265 = a_3;
        a_3 = _e265 + (l_18 * metal::float4(0.28125, 0.21875, -0.140625, -0.09375));
        metal::float4 _e273 = b_2;
        b_2 = _e273 + (l_18 * metal::float4(0.21875, -0.03125, -0.5625, -0.046875));
    }
    metal::float4 _e281 = a_3;
    metal::float4 _e285 = b_2;
    const auto _tmp_4 = Two {metal::max(_e281, metal::float4(0.0)), metal::max(_e285, metal::float4(0.0))};
    return soft1_Output { _tmp_4.a, _tmp_4.b };
}


struct soft2_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct soft2_Output {
    metal::float4 a [[color(0)]];
    metal::float4 b [[color(1)]];
};
fragment soft2_Output soft2_(
  soft2_Input varyings_21 [[stage_in]]
, metal::float4 pos_19 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_19 = { pos_19, varyings_21.uv_8 };
    metal::float4 a_4 = metal::float4(0.006265, 0.009638, 0.016711, 0.005866);
    metal::float4 b_3 = metal::float4(0.013486, 0.028561, 0.009725, -0.004218);
    metal::int2 at_17 = naga_f2i32(in_19.pos.xy);
    {
        metal::int2 _e20 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_41 = cur.read(metal::uint2(_e20), 0);
        metal::float4 d_24 = prev.read(metal::uint2(_e20), 0);
        metal::float4 _e27 = a_4;
        a_4 = _e27 + ((metal::float4x4(metal::float4(-0.4375, 0.171875, 0.109375, -0.9375), metal::float4(0.234375, 0.234375, -0.25, -0.125), metal::float4(-0.28125, 0.125, 0.359375, -0.09375), metal::float4(-0.0625, 0.046875, -0.046875, -0.359375)) * c_41) + (metal::float4x4(metal::float4(-0.5, 0.140625, -0.21875, -0.125), metal::float4(0.015625, 0.046875, -0.09375, 0.3125), metal::float4(-0.8125, -0.03125, 0.359375, 0.4375), metal::float4(-0.265625, -0.03125, 0.03125, -0.046875)) * d_24));
        metal::float4 _e74 = b_3;
        b_3 = _e74 + ((metal::float4x4(metal::float4(0.15625, 0.265625, -0.328125, 0.171875), metal::float4(0.296875, 0.3125, 0.109375, 0.4375), metal::float4(-0.171875, 0.0, 0.078125, 0.09375), metal::float4(0.125, 0.03125, -0.015625, -0.015625)) * c_41) + (metal::float4x4(metal::float4(0.375, 0.21875, 0.125, 0.328125), metal::float4(-0.1875, -0.109375, -0.109375, -0.25), metal::float4(-0.40625, -0.234375, -0.375, -0.234375), metal::float4(-0.234375, -0.078125, -0.125, -0.203125)) * d_24));
    }
    {
        metal::int2 _e125 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_42 = cur.read(metal::uint2(_e125), 0);
        metal::float4 d_25 = prev.read(metal::uint2(_e125), 0);
        metal::float4 _e132 = a_4;
        a_4 = _e132 + ((metal::float4x4(metal::float4(-0.96875, -0.1875, 0.03125, -1.625), metal::float4(-0.171875, -0.0625, -0.140625, -0.453125), metal::float4(-1.0625, 0.0, -0.5, 0.28125), metal::float4(0.0625, -0.03125, 0.53125, 0.078125)) * c_42) + (metal::float4x4(metal::float4(1.1875, -0.21875, -0.28125, 0.28125), metal::float4(0.3125, 0.046875, -1.0625, -0.3125), metal::float4(0.0, 0.109375, -0.28125, 0.15625), metal::float4(-0.453125, 0.203125, -0.34375, -0.125)) * d_25));
        metal::float4 _e179 = b_3;
        b_3 = _e179 + ((metal::float4x4(metal::float4(-0.421875, 0.0, -1.25, -0.21875), metal::float4(0.25, 0.0, -0.015625, 0.046875), metal::float4(0.34375, -0.078125, 0.296875, 0.0), metal::float4(-0.390625, -0.234375, -0.09375, -0.15625)) * c_42) + (metal::float4x4(metal::float4(0.75, 0.390625, 0.0625, 0.109375), metal::float4(0.140625, -0.0625, 0.34375, 0.59375), metal::float4(-0.53125, 0.234375, -0.8125, 0.0625), metal::float4(-0.0625, 0.203125, -0.015625, -0.09375)) * d_25));
    }
    {
        metal::int2 _e230 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_43 = cur.read(metal::uint2(_e230), 0);
        metal::float4 d_26 = prev.read(metal::uint2(_e230), 0);
        metal::float4 _e237 = a_4;
        a_4 = _e237 + ((metal::float4x4(metal::float4(0.140625, -0.140625, -0.4375, 0.046875), metal::float4(0.328125, 0.0625, 0.015625, 0.25), metal::float4(0.421875, -0.140625, 0.15625, 0.46875), metal::float4(0.140625, 0.109375, -0.265625, 0.15625)) * c_43) + (metal::float4x4(metal::float4(0.390625, -0.09375, 0.140625, -0.046875), metal::float4(-0.4375, -0.03125, -0.0625, 0.21875), metal::float4(0.46875, -0.09375, 0.0, 0.21875), metal::float4(-0.28125, -0.015625, 0.265625, -0.203125)) * d_26));
        metal::float4 _e284 = b_3;
        b_3 = _e284 + ((metal::float4x4(metal::float4(-0.78125, -0.1875, -0.9375, -0.359375), metal::float4(-0.21875, 0.03125, -0.078125, -0.03125), metal::float4(-0.28125, -0.203125, -0.5, -0.40625), metal::float4(-0.046875, 0.015625, -0.15625, 0.109375)) * c_43) + (metal::float4x4(metal::float4(0.421875, 0.0625, 0.25, 0.453125), metal::float4(0.234375, 0.078125, 0.5, 0.0), metal::float4(-0.3125, -0.09375, -0.203125, -0.015625), metal::float4(0.078125, 0.0, -0.03125, -0.15625)) * d_26));
    }
    {
        metal::int2 _e335 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_44 = cur.read(metal::uint2(_e335), 0);
        metal::float4 d_27 = prev.read(metal::uint2(_e335), 0);
        metal::float4 _e342 = a_4;
        a_4 = _e342 + ((metal::float4x4(metal::float4(-0.40625, -0.09375, -0.015625, 0.1875), metal::float4(-0.484375, -0.53125, 0.3125, 0.40625), metal::float4(-0.234375, 0.265625, -0.109375, -0.1875), metal::float4(0.203125, 0.0, 0.28125, 0.09375)) * c_44) + (metal::float4x4(metal::float4(0.53125, 0.75, 0.015625, 0.53125), metal::float4(0.5, -0.234375, 0.015625, -0.03125), metal::float4(0.1875, 0.625, -0.21875, -0.5625), metal::float4(-0.84375, -0.125, -0.125, -0.421875)) * d_27));
        metal::float4 _e389 = b_3;
        b_3 = _e389 + ((metal::float4x4(metal::float4(-1.0625, -0.203125, 0.015625, -0.40625), metal::float4(-0.5625, -0.96875, 0.0625, -0.8125), metal::float4(0.046875, 0.296875, -0.015625, -0.0625), metal::float4(0.265625, -0.03125, 0.1875, 0.359375)) * c_44) + (metal::float4x4(metal::float4(0.71875, 0.40625, 1.0625, 0.9375), metal::float4(-0.0625, -0.140625, -0.15625, 0.03125), metal::float4(-0.296875, 0.5, -0.328125, 0.53125), metal::float4(0.453125, 0.203125, -0.109375, 0.046875)) * d_27));
    }
    {
        metal::float4 c_45 = cur.read(metal::uint2(at_17), 0);
        metal::float4 d_28 = prev.read(metal::uint2(at_17), 0);
        metal::float4 _e442 = a_4;
        a_4 = _e442 + ((metal::float4x4(metal::float4(-0.46875, -0.046875, -0.453125, -0.265625), metal::float4(0.125, -0.21875, 0.5625, 0.046875), metal::float4(-4.0, -0.59375, 0.296875, -1.5625), metal::float4(-0.234375, 0.453125, -0.234375, 0.28125)) * c_45) + (metal::float4x4(metal::float4(-0.65625, -0.5, 0.125, -0.046875), metal::float4(-1.5, -0.84375, 0.28125, -1.5), metal::float4(-1.0, -0.25, 0.28125, -1.75), metal::float4(-1.5625, -0.328125, 0.265625, 0.046875)) * d_28));
        metal::float4 _e489 = b_3;
        b_3 = _e489 + ((metal::float4x4(metal::float4(1.125, -0.0625, 0.5, 0.53125), metal::float4(-0.15625, -0.28125, 0.09375, 0.078125), metal::float4(-1.375, -0.1875, -0.6875, -0.78125), metal::float4(-0.15625, 0.6875, -0.484375, -0.375)) * c_45) + (metal::float4x4(metal::float4(-1.3125, -0.6875, -0.59375, -2.375), metal::float4(-1.3125, -1.3125, -1.3125, -0.90625), metal::float4(-1.3125, -0.59375, -0.71875, -0.65625), metal::float4(0.53125, -0.375, -0.5625, -0.328125)) * d_28));
    }
    {
        metal::int2 _e540 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_46 = cur.read(metal::uint2(_e540), 0);
        metal::float4 d_29 = prev.read(metal::uint2(_e540), 0);
        metal::float4 _e547 = a_4;
        a_4 = _e547 + ((metal::float4x4(metal::float4(-0.0625, -0.34375, 0.0, -0.875), metal::float4(-0.046875, 0.21875, -0.1875, 0.453125), metal::float4(1.6875, -0.3125, 0.171875, 0.34375), metal::float4(0.25, -0.3125, 0.171875, 0.5)) * c_46) + (metal::float4x4(metal::float4(-0.234375, 0.3125, 0.015625, 0.296875), metal::float4(-0.03125, -0.21875, -0.125, 0.390625), metal::float4(-0.46875, -0.171875, -0.28125, -0.75), metal::float4(0.078125, 0.0, -0.25, -0.125)) * d_29));
        metal::float4 _e594 = b_3;
        b_3 = _e594 + ((metal::float4x4(metal::float4(-0.6875, -0.28125, -0.59375, -0.359375), metal::float4(-0.1875, -0.015625, -0.1875, -0.140625), metal::float4(1.5625, -0.15625, 1.375, 0.390625), metal::float4(0.4375, -0.46875, 0.90625, 0.8125)) * c_46) + (metal::float4x4(metal::float4(-0.5625, 0.359375, -0.28125, -0.5), metal::float4(-0.390625, 0.0625, -0.4375, 0.15625), metal::float4(-0.78125, -0.046875, -1.0625, -0.8125), metal::float4(-0.1875, 0.34375, -0.84375, -1.0)) * d_29));
    }
    {
        metal::int2 _e645 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_47 = cur.read(metal::uint2(_e645), 0);
        metal::float4 d_30 = prev.read(metal::uint2(_e645), 0);
        metal::float4 _e652 = a_4;
        a_4 = _e652 + ((metal::float4x4(metal::float4(-0.0625, 0.234375, -0.296875, 0.6875), metal::float4(-0.046875, -0.015625, -0.03125, 0.109375), metal::float4(-0.359375, -0.21875, -0.078125, -0.328125), metal::float4(0.28125, 0.359375, 0.28125, 0.234375)) * c_47) + (metal::float4x4(metal::float4(0.25, 0.09375, -0.046875, 0.203125), metal::float4(0.03125, 0.234375, -0.078125, 0.140625), metal::float4(0.09375, -0.34375, -0.203125, 0.03125), metal::float4(-0.1875, -0.109375, -0.125, -0.34375)) * d_30));
        metal::float4 _e699 = b_3;
        b_3 = _e699 + ((metal::float4x4(metal::float4(-0.453125, 0.140625, 0.453125, 0.078125), metal::float4(-0.3125, 0.234375, -0.53125, -0.375), metal::float4(-0.296875, 0.03125, -0.3125, -0.09375), metal::float4(0.203125, 0.296875, 0.234375, 0.40625)) * c_47) + (metal::float4x4(metal::float4(-0.078125, 0.140625, 0.015625, 0.25), metal::float4(0.171875, -0.109375, 0.125, -0.375), metal::float4(-0.5625, -0.109375, -0.171875, 0.046875), metal::float4(-0.359375, -0.15625, -0.375, -0.234375)) * d_30));
    }
    {
        metal::int2 _e750 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_48 = cur.read(metal::uint2(_e750), 0);
        metal::float4 d_31 = prev.read(metal::uint2(_e750), 0);
        metal::float4 _e757 = a_4;
        a_4 = _e757 + ((metal::float4x4(metal::float4(0.046875, -0.65625, 0.0, 1.1875), metal::float4(0.125, 0.96875, -0.21875, -0.96875), metal::float4(0.140625, 0.390625, 0.015625, 0.125), metal::float4(0.71875, -0.046875, 0.3125, 0.375)) * c_48) + (metal::float4x4(metal::float4(0.265625, 0.0625, -0.046875, 0.296875), metal::float4(-0.28125, 0.328125, -0.140625, -0.484375), metal::float4(-0.40625, 0.21875, -0.234375, -0.78125), metal::float4(0.65625, 1.125, 0.15625, 1.3125)) * d_31));
        metal::float4 _e804 = b_3;
        b_3 = _e804 + ((metal::float4x4(metal::float4(-1.9375, -0.59375, -0.171875, -1.5), metal::float4(0.53125, 1.3125, 0.21875, 1.25), metal::float4(0.171875, 0.125, 0.28125, 0.03125), metal::float4(-0.09375, -0.625, -0.21875, -0.328125)) * c_48) + (metal::float4x4(metal::float4(0.15625, 0.1875, 0.078125, -0.1875), metal::float4(0.140625, -0.359375, 0.046875, 0.46875), metal::float4(-0.328125, 0.09375, 0.09375, -0.0625), metal::float4(0.625, 0.015625, 1.5625, 0.53125)) * d_31));
    }
    {
        metal::int2 _e855 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_17) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_49 = cur.read(metal::uint2(_e855), 0);
        metal::float4 d_32 = prev.read(metal::uint2(_e855), 0);
        metal::float4 _e862 = a_4;
        a_4 = _e862 + ((metal::float4x4(metal::float4(-0.71875, -0.203125, -0.03125, -1.5), metal::float4(-0.4375, 0.09375, -0.015625, -0.125), metal::float4(-0.03125, -0.015625, 0.078125, 0.25), metal::float4(-1.125, 0.046875, 0.03125, -0.84375)) * c_49) + (metal::float4x4(metal::float4(-0.21875, -0.140625, -0.015625, -0.421875), metal::float4(0.78125, -0.1875, -0.0625, 0.65625), metal::float4(-0.125, -0.234375, -0.21875, -0.90625), metal::float4(0.09375, -0.328125, 0.046875, -0.421875)) * d_32));
        metal::float4 _e909 = b_3;
        b_3 = _e909 + ((metal::float4x4(metal::float4(-0.71875, 0.03125, -0.453125, -0.8125), metal::float4(-0.171875, -0.5, -0.078125, -0.265625), metal::float4(-0.109375, -0.234375, -0.046875, -0.359375), metal::float4(-0.65625, 0.21875, -0.75, -1.125)) * c_49) + (metal::float4x4(metal::float4(-0.140625, -0.078125, -0.171875, -0.140625), metal::float4(0.28125, -0.171875, 0.296875, 0.46875), metal::float4(0.046875, -0.375, 0.09375, 0.046875), metal::float4(0.6875, -0.5625, 0.6875, -0.125)) * d_32));
    }
    metal::float4 _e956 = a_4;
    metal::float4 _e960 = b_3;
    const auto _tmp_5 = Two {metal::max(_e956, metal::float4(0.0)), metal::max(_e960, metal::float4(0.0))};
    return soft2_Output { _tmp_5.a, _tmp_5.b };
}


struct soft3_Input {
    metal::float2 uv_8 [[user(loc0), center_perspective]];
};
struct soft3_Output {
    metal::float4 member_22 [[color(0)]];
};
fragment soft3_Output soft3_(
  soft3_Input varyings_22 [[stage_in]]
, metal::float4 pos_20 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_20 = { pos_20, varyings_22.uv_8 };
    metal::float4 a_5 = metal::float4(-0.001416, -0.001159, -0.001337, -0.001178);
    metal::int2 at_18 = naga_f2i32(in_20.pos.xy);
    {
        metal::int2 _e14 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(-1, -1))), p);
        metal::float4 c_50 = cur.read(metal::uint2(_e14), 0);
        metal::float4 d_33 = prev.read(metal::uint2(_e14), 0);
        metal::float4 _e21 = a_5;
        a_5 = _e21 + ((metal::float4x4(metal::float4(-0.25, 0.453125, 1.0, 1.0625), metal::float4(0.484375, -0.140625, -0.875, -0.34375), metal::float4(-0.625, -0.171875, -0.265625, -0.125), metal::float4(-2.125, 1.125, 2.25, 1.25)) * c_50) + (metal::float4x4(metal::float4(-1.3125, -1.9375, -0.140625, -0.6875), metal::float4(0.171875, 0.125, 0.21875, 0.109375), metal::float4(0.625, 0.40625, -1.625, -1.0), metal::float4(0.078125, 1.625, 1.6875, 1.6875)) * d_33));
    }
    {
        metal::int2 _e72 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(0, -1))), p);
        metal::float4 c_51 = cur.read(metal::uint2(_e72), 0);
        metal::float4 d_34 = prev.read(metal::uint2(_e72), 0);
        metal::float4 _e79 = a_5;
        a_5 = _e79 + ((metal::float4x4(metal::float4(1.0625, 0.1875, 0.40625, -0.03125), metal::float4(-4.5, -2.0, -1.6875, -2.25), metal::float4(-0.84375, -0.90625, -0.140625, -0.140625), metal::float4(0.203125, -4.75, 1.0625, 1.0625)) * c_51) + (metal::float4x4(metal::float4(-3.75, -2.625, -1.0625, -0.4375), metal::float4(5.0, 4.75, -0.75, 0.78125), metal::float4(3.375, 4.75, -0.21875, -0.265625), metal::float4(-0.109375, -3.125, 1.3125, 0.90625)) * d_34));
    }
    {
        metal::int2 _e130 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(1, -1))), p);
        metal::float4 c_52 = cur.read(metal::uint2(_e130), 0);
        metal::float4 d_35 = prev.read(metal::uint2(_e130), 0);
        metal::float4 _e137 = a_5;
        a_5 = _e137 + ((metal::float4x4(metal::float4(0.625, 0.125, -0.09375, -0.171875), metal::float4(-0.3125, -2.375, -0.03125, -0.203125), metal::float4(0.296875, -0.234375, 0.125, -0.046875), metal::float4(-0.4375, 0.421875, -0.25, 0.5)) * c_52) + (metal::float4x4(metal::float4(-1.375, -1.9375, -0.625, -0.9375), metal::float4(-0.59375, -0.78125, -0.71875, -2.375), metal::float4(0.65625, 0.03125, 0.28125, -0.203125), metal::float4(0.71875, 2.25, 0.71875, 1.875)) * d_35));
    }
    {
        metal::int2 _e188 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(-1, 0))), p);
        metal::float4 c_53 = cur.read(metal::uint2(_e188), 0);
        metal::float4 d_36 = prev.read(metal::uint2(_e188), 0);
        metal::float4 _e195 = a_5;
        a_5 = _e195 + ((metal::float4x4(metal::float4(3.375, -0.375, 0.453125, -0.109375), metal::float4(5.25, -0.5625, 4.25, -0.5625), metal::float4(-2.0, -1.375, -2.375, -1.0), metal::float4(-1.5, 0.25, -9.0, -0.875)) * c_53) + (metal::float4x4(metal::float4(2.75, -1.1875, 1.125, -1.6875), metal::float4(-2.625, -1.5, -1.875, -0.78125), metal::float4(-5.75, -0.15625, 2.5, 0.359375), metal::float4(-2.0, 1.25, -5.75, 1.0625)) * d_36));
    }
    {
        metal::float4 c_54 = cur.read(metal::uint2(at_18), 0);
        metal::float4 d_37 = prev.read(metal::uint2(at_18), 0);
        metal::float4 _e248 = a_5;
        a_5 = _e248 + ((metal::float4x4(metal::float4(-13.0, 5.75, -4.75, 4.5), metal::float4(-0.78125, 8.0, -5.5, 3.875), metal::float4(-3.0, -2.25, 0.3125, -1.375), metal::float4(10.5, 1.875, 4.25, -9.5)) * c_54) + (metal::float4x4(metal::float4(12.5, 18.0, -3.625, 2.75), metal::float4(1.625, 1.5625, 11.0, 7.5), metal::float4(-4.0, -14.0, 12.0, 12.0), metal::float4(0.75, -10.5, -1.625, -17.0)) * d_37));
    }
    {
        metal::int2 _e299 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(1, 0))), p);
        metal::float4 c_55 = cur.read(metal::uint2(_e299), 0);
        metal::float4 d_38 = prev.read(metal::uint2(_e299), 0);
        metal::float4 _e306 = a_5;
        a_5 = _e306 + ((metal::float4x4(metal::float4(0.9375, -4.5, 0.90625, -2.0), metal::float4(0.5625, -1.625, 0.15625, -3.75), metal::float4(1.1875, 0.90625, 1.9375, 2.875), metal::float4(-0.96875, 2.75, -0.421875, 1.6875)) * c_55) + (metal::float4x4(metal::float4(-1.875, -0.484375, -1.9375, -3.125), metal::float4(-1.875, -2.375, -1.5, 1.0625), metal::float4(-0.015625, 1.0, 0.0, 1.0), metal::float4(0.75, 1.9375, 0.5625, 3.125)) * d_38));
    }
    {
        metal::int2 _e357 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(-1, 1))), p);
        metal::float4 c_56 = cur.read(metal::uint2(_e357), 0);
        metal::float4 d_39 = prev.read(metal::uint2(_e357), 0);
        metal::float4 _e364 = a_5;
        a_5 = _e364 + ((metal::float4x4(metal::float4(0.84375, -0.3125, 2.375, -0.71875), metal::float4(0.234375, -0.40625, 1.9375, -0.59375), metal::float4(-2.875, -0.1875, -2.25, -0.8125), metal::float4(-0.625, -0.625, 1.6875, 0.65625)) * c_56) + (metal::float4x4(metal::float4(-1.625, -0.09375, -1.75, -0.203125), metal::float4(-1.5625, -0.65625, -2.125, -1.3125), metal::float4(1.125, 0.71875, -3.0, 0.140625), metal::float4(0.96875, 0.46875, 2.375, 1.25)) * d_39));
    }
    {
        metal::int2 _e415 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(0, 1))), p);
        metal::float4 c_57 = cur.read(metal::uint2(_e415), 0);
        metal::float4 d_40 = prev.read(metal::uint2(_e415), 0);
        metal::float4 _e422 = a_5;
        a_5 = _e422 + ((metal::float4x4(metal::float4(0.078125, 1.0625, -5.0, 3.0), metal::float4(-1.1875, -0.140625, 0.84375, 3.75), metal::float4(8.5, -0.5, 1.75, -2.75), metal::float4(-1.0, -1.4375, 3.875, 2.5)) * c_57) + (metal::float4x4(metal::float4(-1.8125, -2.625, 3.75, 2.75), metal::float4(-0.421875, -1.1875, -3.0, -2.5), metal::float4(0.421875, 0.5625, -3.5, -8.0), metal::float4(1.5625, 1.3125, 1.375, 0.6875)) * d_40));
    }
    {
        metal::int2 _e473 = near_1(as_type<metal::int2>(as_type<metal::uint2>(at_18) + as_type<metal::uint2>(metal::int2(1, 1))), p);
        metal::float4 c_58 = cur.read(metal::uint2(_e473), 0);
        metal::float4 d_41 = prev.read(metal::uint2(_e473), 0);
        metal::float4 _e480 = a_5;
        a_5 = _e480 + ((metal::float4x4(metal::float4(0.625, 0.1875, 1.0625, -1.1875), metal::float4(0.1875, -0.59375, 0.484375, -0.171875), metal::float4(0.3125, 5.25, 1.75, 3.875), metal::float4(-0.59375, -0.875, -1.25, 0.28125)) * c_58) + (metal::float4x4(metal::float4(-0.71875, -1.6875, -0.90625, -0.96875), metal::float4(-0.203125, -0.296875, -1.375, -2.5), metal::float4(-0.1875, 0.6875, -0.9375, 0.21875), metal::float4(0.75, 1.875, 1.375, 1.6875)) * d_41));
    }
    metal::float4 _e527 = a_5;
    return soft3_Output { _e527 };
}
