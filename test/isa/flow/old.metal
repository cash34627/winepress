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
    metal::float3 inner[9];
};
struct type_11 {
    float inner[9];
};
struct type_12 {
    metal::float2 inner[8];
};
struct Scene {
    metal::float4 pos;
    metal::float2 uv;
    uint cut;
    char _pad3[4];
};
struct type_13 {
    metal::float4 inner[9];
};
struct type_14 {
    metal::float4 inner[12];
};

Out corner(
    uint i_17
) {
    metal::float2 uv_4 = metal::float2(static_cast<float>((i_17 << 1u) & 2u), static_cast<float>(i_17 & 2u));
    return Out {metal::float4((uv_4 * metal::float2(2.0, -2.0)) + metal::float2(-1.0, 1.0), 0.0, 1.0), uv_4};
}

bool inside(
    metal::float2 at
) {
    bool local_17 = {};
    if (metal::all(at >= metal::float2(0.0))) {
        local_17 = metal::all(at <= metal::float2(1.0));
    } else {
        local_17 = false;
    }
    bool _e12 = local_17;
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
    metal::float2 v_1,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    thread type_9& tap,
    thread type_9& here_1
) {
    type_9 d = {};
    float mean = 0.0;
    float all_1 = 0.0;
    int i_18 = 0;
    float sum_3 = 0.0;
    int i_19 = 0;
    bool _e3 = inside(uv - v_1);
    if (!(_e3)) {
        return 0.03;
    }
    uint2 loop_bound = uint2(4294967295u);
    bool loop_init = true;
    while(true) {
        if (metal::all(loop_bound == uint2(0u))) { break; }
        loop_bound -= uint2(loop_bound.y == 0u, 1u);
        if (!loop_init) {
            int _e64 = i_18;
            i_18 = as_type<int>(as_type<uint>(_e64) + as_type<uint>(1));
        }
        loop_init = false;
        int _e13 = i_18;
        if (_e13 < 9) {
        } else {
            break;
        }
        {
            int _e20 = i_18;
            metal::float2 _e22 = tap.inner[_e20];
            metal::float2 _e25 = p.texel;
            metal::float4 _e29 = prev.sample(smp, (uv - v_1) + (_e22 * _e25), metal::level(0.0));
            metal::float2 c_1 = _e29.xy;
            int _e33 = i_18;
            float _e36 = here_1.inner[_e33].y;
            float w = metal::max(1.0 - (2.0 * metal::max(c_1.y, _e36)), 0.0);
            int _e44 = i_18;
            int _e47 = i_18;
            float _e50 = here_1.inner[_e47].x;
            d.inner[_e44] = metal::float2(_e50 - c_1.x, w);
            float _e54 = mean;
            int _e55 = i_18;
            float _e58 = d.inner[_e55].x;
            mean = _e54 + (_e58 * w);
            float _e61 = all_1;
            all_1 = _e61 + w;
        }
    }
    float _e66 = all_1;
    if (_e66 < 3.0) {
        return 0.03;
    }
    float _e70 = mean;
    float _e71 = all_1;
    mean = _e70 / _e71;
    uint2 loop_bound_1 = uint2(4294967295u);
    bool loop_init_1 = true;
    while(true) {
        if (metal::all(loop_bound_1 == uint2(0u))) { break; }
        loop_bound_1 -= uint2(loop_bound_1.y == 0u, 1u);
        if (!loop_init_1) {
            int _e97 = i_19;
            i_19 = as_type<int>(as_type<uint>(_e97) + as_type<uint>(1));
        }
        loop_init_1 = false;
        int _e77 = i_19;
        if (_e77 < 9) {
        } else {
            break;
        }
        {
            float _e80 = sum_3;
            int _e81 = i_19;
            float _e84 = d.inner[_e81].x;
            float _e85 = mean;
            int _e90 = i_19;
            float _e93 = d.inner[_e90].y;
            sum_3 = _e80 + (metal::abs(_e84 - (_e85 * 0.6)) * _e93);
        }
    }
    float _e99 = sum_3;
    float _e100 = all_1;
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
    metal::float3 a,
    metal::float3 b
) {
    metal::float3 d_1 = metal::abs(a - b) / (metal::float3(0.35) + (0.65 * metal::max(a, b)));
    return metal::max(d_1.x, metal::max(d_1.y, d_1.z));
}

float misfit(
    metal::float2 uv_2,
    metal::float2 v_2,
    int n,
    float spread,
    bool near,
    metal::texture2d<float, metal::access::sample> cur,
    metal::texture2d<float, metal::access::sample> prev,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask,
    thread type_9& tap,
    thread float& seen
) {
    bool local_18 = {};
    bool local_19 = {};
    bool local_20 = {};
    float sum_4 = 0.0;
    metal::float3 low = metal::float3(1.0);
    metal::float3 high = metal::float3(0.0);
    int i_20 = 0;
    float _e7 = p.t;
    metal::float2 a_2 = uv_2 - (v_2 * _e7);
    float _e12 = p.t;
    metal::float2 b_2 = uv_2 + (v_2 * (1.0 - _e12));
    bool _e17 = inside(a_2);
    if (!(!(_e17))) {
        bool _e22 = inside(b_2);
        local_18 = !(_e22);
    } else {
        local_18 = true;
    }
    bool _e25 = local_18;
    if (_e25) {
        return 0.3;
    }
    if (near) {
        bool _e29 = rests(a_2, smp, mask);
        if (!(_e29)) {
            bool _e33 = rests(b_2, smp, mask);
            local_20 = _e33;
        } else {
            local_20 = true;
        }
        bool _e35 = local_20;
        local_19 = _e35;
    } else {
        local_19 = false;
    }
    bool _e37 = local_19;
    if (_e37) {
        return 0.04;
    }
    uint2 loop_bound_2 = uint2(4294967295u);
    bool loop_init_2 = true;
    while(true) {
        if (metal::all(loop_bound_2 == uint2(0u))) { break; }
        loop_bound_2 -= uint2(loop_bound_2.y == 0u, 1u);
        if (!loop_init_2) {
            int _e72 = i_20;
            i_20 = as_type<int>(as_type<uint>(_e72) + as_type<uint>(1));
        }
        loop_init_2 = false;
        int _e49 = i_20;
        if (_e49 < n) {
        } else {
            break;
        }
        {
            int _e52 = i_20;
            metal::float2 _e54 = tap.inner[_e52];
            metal::float2 _e58 = p.texel;
            metal::float2 o_1 = (_e54 * spread) * _e58;
            metal::float3 _e61 = after(b_2 + o_1, cur, smp);
            float _e62 = sum_4;
            metal::float3 _e64 = before(a_2 + o_1, prev, smp);
            float _e65 = far(_e64, _e61);
            sum_4 = _e62 + _e65;
            metal::float3 _e67 = low;
            low = metal::min(_e67, _e61);
            metal::float3 _e69 = high;
            high = metal::max(_e69, _e61);
        }
    }
    metal::float3 _e75 = low;
    metal::float3 _e76 = high;
    float _e77 = far(_e75, _e76);
    seen = _e77;
    float _e78 = sum_4;
    return _e78 / static_cast<float>(n);
}

metal::float3 in_cur(
    metal::float2 at_4,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp,
    constant Params& p
) {
    metal::float2 _e3 = cell(at_4, p);
    metal::float4 _e5 = motion.sample(smp, _e3, metal::level(0.0));
    return _e5.xyz;
}

metal::float3 in_prev(
    metal::float2 at_5,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> back
) {
    metal::float2 _e3 = cell(at_5, p);
    metal::float4 _e5 = back.sample(smp, _e3, metal::level(0.0));
    metal::float3 m_1 = _e5.xyz;
    return metal::float3(-(m_1.xy), m_1.z);
}

float apart(
    metal::float2 a_1,
    metal::float2 b_1,
    constant Params& p
) {
    metal::float2 _e5 = p.parent;
    return metal::length((a_1 - b_1) / _e5);
}

float appears(
    metal::float2 at_6,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> back
) {
    metal::float3 _e1 = in_cur(at_6, motion, smp, p);
    metal::float3 _e5 = in_prev(at_6 - _e1.xy, smp, p, back);
    float _e7 = apart(_e1.xy, _e5.xy, p);
    return metal::smoothstep(1.0, 3.0, _e7) + (_e1.z * 8.0);
}

float vanishes(
    metal::float2 at_7,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> back
) {
    metal::float3 _e1 = in_prev(at_7, smp, p, back);
    metal::float3 _e5 = in_cur(at_7 + _e1.xy, motion, smp, p);
    float _e7 = apart(_e1.xy, _e5.xy, p);
    return metal::smoothstep(1.0, 3.0, _e7) + (_e1.z * 8.0);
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
    int i_21 = 0;
    bool local_21 = {};
    bool local_22 = {};
    uint2 loop_bound_3 = uint2(4294967295u);
    bool loop_init_3 = true;
    while(true) {
        if (metal::all(loop_bound_3 == uint2(0u))) { break; }
        loop_bound_3 -= uint2(loop_bound_3.y == 0u, 1u);
        if (!loop_init_3) {
            int _e72 = i_21;
            i_21 = as_type<int>(as_type<uint>(_e72) + as_type<uint>(1));
        }
        loop_init_3 = false;
        int _e4 = i_21;
        if (_e4 < 25) {
        } else {
            break;
        }
        {
            int _e7 = i_21;
            int _e11 = i_21;
            metal::float2 at_9 = (metal::float2(static_cast<float>(naga_mod(_e7, 5)), static_cast<float>(naga_div(_e11, 5))) + metal::float2(0.5)) / metal::float2(5.0);
            metal::float4 a_3 = motion.sample(smp, at_9, metal::level(0.0));
            metal::float4 b_3 = motion.sample(smp, at_9 + metal::float2(0.035, 0.0), metal::level(0.0));
            metal::float4 c_2 = motion.sample(smp, at_9 + metal::float2(0.0, 0.05), metal::level(0.0));
            float apart_1 = metal::max(metal::length(a_3.xy - b_3.xy), metal::length(a_3.xy - c_2.xy));
            if (!((a_3.z > 0.1))) {
                if (a_3.z > 0.006) {
                    local_22 = apart_1 > 0.012;
                } else {
                    local_22 = false;
                }
                bool _e65 = local_22;
                local_21 = _e65;
            } else {
                local_21 = true;
            }
            bool _e67 = local_21;
            if (_e67) {
                int _e69 = bad;
                bad = as_type<int>(as_type<uint>(_e69) + as_type<uint>(1));
            }
        }
    }
    int _e74 = bad;
    return _e74 >= 11;
}

metal::float4 settled(
    Out in_12,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp,
    constant Params& p
) {
    type_13 all_2 = {};
    int i_22 = 0;
    metal::float4 best_4 = {};
    float least_1 = 1000000000.0;
    int i_23 = 0;
    float sum_5 = {};
    int j_1 = {};
    bool local_23 = {};
    metal::float4 _e6 = motion.sample(smp, in_12.uv, metal::level(0.0));
    bool lost = _e6.w > 0.04;
    float reach = lost ? 2.0 : 1.0;
    uint2 loop_bound_4 = uint2(4294967295u);
    bool loop_init_4 = true;
    while(true) {
        if (metal::all(loop_bound_4 == uint2(0u))) { break; }
        loop_bound_4 -= uint2(loop_bound_4.y == 0u, 1u);
        if (!loop_init_4) {
            int _e46 = i_22;
            i_22 = as_type<int>(as_type<uint>(_e46) + as_type<uint>(1));
        }
        loop_init_4 = false;
        int _e15 = i_22;
        if (_e15 < 9) {
        } else {
            break;
        }
        {
            int _e18 = i_22;
            int _e23 = i_22;
            int _e29 = i_22;
            metal::float2 _e39 = p.parent;
            metal::float2 _e42 = cell(in_12.uv + ((metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e23, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e29, 3)) - as_type<uint>(1)))) * reach) * _e39), p);
            metal::float4 _e44 = motion.sample(smp, _e42, metal::level(0.0));
            all_2.inner[_e18] = _e44;
        }
    }
    metal::float4 _e49 = all_2.inner[4];
    best_4 = _e49;
    uint2 loop_bound_5 = uint2(4294967295u);
    bool loop_init_5 = true;
    while(true) {
        if (metal::all(loop_bound_5 == uint2(0u))) { break; }
        loop_bound_5 -= uint2(loop_bound_5.y == 0u, 1u);
        if (!loop_init_5) {
            int _e125 = i_23;
            i_23 = as_type<int>(as_type<uint>(_e125) + as_type<uint>(1));
        }
        loop_init_5 = false;
        int _e55 = i_23;
        if (_e55 < 9) {
        } else {
            break;
        }
        {
            sum_5 = 0.0;
            j_1 = 0;
            uint2 loop_bound_6 = uint2(4294967295u);
            bool loop_init_6 = true;
            while(true) {
                if (metal::all(loop_bound_6 == uint2(0u))) { break; }
                loop_bound_6 -= uint2(loop_bound_6.y == 0u, 1u);
                if (!loop_init_6) {
                    int _e104 = j_1;
                    j_1 = as_type<int>(as_type<uint>(_e104) + as_type<uint>(1));
                }
                loop_init_6 = false;
                int _e62 = j_1;
                if (_e62 < 9) {
                } else {
                    break;
                }
                {
                    float _e65 = sum_5;
                    int _e66 = i_23;
                    metal::float4 _e68 = all_2.inner[_e66];
                    int _e70 = j_1;
                    metal::float4 _e72 = all_2.inner[_e70];
                    metal::float2 _e77 = p.parent;
                    int _e82 = i_23;
                    float _e85 = all_2.inner[_e82].z;
                    int _e86 = j_1;
                    float _e89 = all_2.inner[_e86].z;
                    int _e95 = j_1;
                    float _e98 = all_2.inner[_e95].w;
                    sum_5 = _e65 + ((metal::min(metal::length((_e68.xy - _e72.xy) / _e77), 12.0) + (3.0 * metal::abs(_e85 - _e89))) / (0.02 + _e98));
                }
            }
            int _e106 = i_23;
            if (_e106 == 4) {
                local_23 = !(lost);
            } else {
                local_23 = false;
            }
            bool _e113 = local_23;
            if (_e113) {
                float _e114 = sum_5;
                sum_5 = _e114 * 0.8;
            }
            float _e117 = sum_5;
            float _e118 = least_1;
            if (_e117 < _e118) {
                float _e120 = sum_5;
                least_1 = _e120;
                int _e121 = i_23;
                metal::float4 _e123 = all_2.inner[_e121];
                best_4 = _e123;
            }
        }
    }
    metal::float4 _e127 = best_4;
    return _e127;
}

float doubt(
    metal::float2 uv_3,
    metal::texture2d<float, metal::access::sample> motion,
    metal::sampler smp,
    constant Params& p,
    thread type_9& tap
) {
    metal::float2 mean_1 = metal::float2(0.0);
    float fit = 0.0;
    float share_2 = 0.0;
    type_14 v_3 = {};
    int i_24 = 0;
    float mess = 0.0;
    int i_25 = 0;
    uint2 loop_bound_7 = uint2(4294967295u);
    bool loop_init_7 = true;
    while(true) {
        if (metal::all(loop_bound_7 == uint2(0u))) { break; }
        loop_bound_7 -= uint2(loop_bound_7.y == 0u, 1u);
        if (!loop_init_7) {
            int _e62 = i_24;
            i_24 = as_type<int>(as_type<uint>(_e62) + as_type<uint>(1));
        }
        loop_init_7 = false;
        int _e11 = i_24;
        if (_e11 < 12) {
        } else {
            break;
        }
        {
            int _e14 = i_24;
            int _e19 = i_24;
            metal::float2 _e23 = tap.inner[as_type<int>(as_type<uint>(_e19) + as_type<uint>(1))];
            metal::float2 _e28 = p.parent;
            metal::float2 _e31 = cell(uv_3 + ((_e23 * 2.0) * _e28), p);
            metal::float4 _e33 = motion.sample(smp, _e31, metal::level(0.0));
            v_3.inner[_e14] = _e33;
            metal::float2 _e34 = mean_1;
            int _e35 = i_24;
            metal::float4 _e37 = v_3.inner[_e35];
            mean_1 = _e34 + (_e37.xy / metal::float2(12.0));
            float _e43 = fit;
            int _e44 = i_24;
            float _e47 = v_3.inner[_e44].w;
            fit = _e43 + (metal::min(_e47, 0.2) / 12.0);
            float _e53 = share_2;
            int _e54 = i_24;
            float _e57 = v_3.inner[_e54].z;
            share_2 = _e53 + (_e57 / 12.0);
        }
    }
    uint2 loop_bound_8 = uint2(4294967295u);
    bool loop_init_8 = true;
    while(true) {
        if (metal::all(loop_bound_8 == uint2(0u))) { break; }
        loop_bound_8 -= uint2(loop_bound_8.y == 0u, 1u);
        if (!loop_init_8) {
            int _e99 = i_25;
            i_25 = as_type<int>(as_type<uint>(_e99) + as_type<uint>(1));
        }
        loop_init_8 = false;
        int _e68 = i_25;
        if (_e68 < 12) {
        } else {
            break;
        }
        {
            float _e71 = mess;
            int _e72 = i_25;
            metal::float4 _e74 = v_3.inner[_e72];
            metal::float2 _e76 = mean_1;
            metal::float2 _e80 = p.parent;
            int _e85 = i_25;
            float _e88 = v_3.inner[_e85].z;
            float _e89 = share_2;
            mess = _e71 + (metal::min((metal::length((_e74.xy - _e76) / _e80) / 6.0) + metal::abs(_e88 - _e89), 1.0) / 12.0);
        }
    }
    float _e101 = fit;
    float _e102 = mess;
    return metal::smoothstep(0.045, 0.1125, _e101 * _e102);
}

bool covers(
    metal::float2 at_8,
    metal::sampler smp,
    constant Params& p,
    metal::texture2d<float, metal::access::sample> mask,
    thread type_9& tap
) {
    float most = 0.0;
    int i_26 = 0;
    uint2 loop_bound_9 = uint2(4294967295u);
    bool loop_init_9 = true;
    while(true) {
        if (metal::all(loop_bound_9 == uint2(0u))) { break; }
        loop_bound_9 -= uint2(loop_bound_9.y == 0u, 1u);
        if (!loop_init_9) {
            int _e25 = i_26;
            i_26 = as_type<int>(as_type<uint>(_e25) + as_type<uint>(1));
        }
        loop_init_9 = false;
        int _e5 = i_26;
        if (_e5 < 5) {
        } else {
            break;
        }
        {
            float _e8 = most;
            int _e12 = i_26;
            metal::float2 _e14 = tap.inner[_e12];
            metal::float2 _e17 = p.texel;
            metal::float4 _e21 = mask.sample(smp, at_8 + (_e14 * _e17), metal::level(0.0));
            most = metal::max(_e8, _e21.x);
        }
    }
    float _e27 = most;
    return _e27 > 0.6;
}

float differ(
    metal::float3 x_2,
    metal::float3 y_2
) {
    metal::float3 q = x_2 - y_2;
    return metal::dot(q, q);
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
    metal::float2 uv_4 [[user(loc0), center_perspective]];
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
    const Out in = { pos, varyings_1.uv_4 };
    float sum = 0.0;
    float covered = 0.0;
    int y = 0;
    int x = {};
    uint2 loop_bound_10 = uint2(4294967295u);
    bool loop_init_10 = true;
    while(true) {
        if (metal::all(loop_bound_10 == uint2(0u))) { break; }
        loop_bound_10 -= uint2(loop_bound_10.y == 0u, 1u);
        if (!loop_init_10) {
            int _e58 = y;
            y = as_type<int>(as_type<uint>(_e58) + as_type<uint>(1));
        }
        loop_init_10 = false;
        int _e7 = y;
        if (_e7 < 2) {
        } else {
            break;
        }
        {
            x = 0;
            uint2 loop_bound_11 = uint2(4294967295u);
            bool loop_init_11 = true;
            while(true) {
                if (metal::all(loop_bound_11 == uint2(0u))) { break; }
                loop_bound_11 -= uint2(loop_bound_11.y == 0u, 1u);
                if (!loop_init_11) {
                    int _e55 = x;
                    x = as_type<int>(as_type<uint>(_e55) + as_type<uint>(1));
                }
                loop_init_11 = false;
                int _e12 = x;
                if (_e12 < 2) {
                } else {
                    break;
                }
                {
                    int _e16 = x;
                    int _e18 = y;
                    metal::float2 _e28 = p.texel;
                    metal::float2 at_10 = in.uv + (((metal::float2(static_cast<float>(_e16), static_cast<float>(_e18)) - metal::float2(0.5)) * 0.5) * _e28);
                    metal::float4 _e34 = mask.sample(smp, at_10, metal::level(0.0));
                    float hide = metal::smoothstep(0.6, 0.9, _e34.x) * 0.999;
                    float _e41 = sum;
                    metal::float4 _e45 = cur.sample(smp, at_10, metal::level(0.0));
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
    metal::float2 uv_4 [[user(loc0), center_perspective]];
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
    const Out in_1 = { pos_1, varyings_2.uv_4 };
    float sum_1 = 0.0;
    float covered_1 = 0.0;
    int i_1 = 0;
    uint2 loop_bound_12 = uint2(4294967295u);
    bool loop_init_12 = true;
    while(true) {
        if (metal::all(loop_bound_12 == uint2(0u))) { break; }
        loop_bound_12 -= uint2(loop_bound_12.y == 0u, 1u);
        if (!loop_init_12) {
            int _e46 = i_1;
            i_1 = as_type<int>(as_type<uint>(_e46) + as_type<uint>(1));
        }
        loop_init_12 = false;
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
            metal::float2 c_3 = _e33.xy;
            float _e35 = sum_1;
            sum_1 = _e35 + (c_3.x * (1.001 - c_3.y));
            float _e42 = covered_1;
            covered_1 = _e42 + c_3.y;
        }
    }
    float _e48 = sum_1;
    float _e49 = covered_1;
    float _e53 = covered_1;
    return halveOutput { metal::float4(_e48 / (4.004 - _e49), _e53 / 4.0, 0.0, 1.0) };
}


struct restInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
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
    const Out in_2 = { pos_2, varyings_3.uv_4 };
    metal::float4 _e5 = cur.sample(smp, in_2.uv, metal::level(0.0));
    metal::float4 _e11 = prev.sample(smp, in_2.uv, metal::level(0.0));
    metal::float3 d_2 = metal::abs(_e5.xyz - _e11.xyz);
    metal::float4 _e19 = motion.sample(smp, in_2.uv, metal::level(0.0));
    float _e23 = p.t;
    float count = _e19.x * _e23;
    return restOutput { metal::float4((metal::max(d_2.x, metal::max(d_2.y, d_2.z)) < 0.006) ? metal::min(count + 0.17, 1.0) : 0.0, 0.0, 0.0, 1.0) };
}


struct searchInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct searchOutput {
    metal::float4 member_4 [[color(0)]];
};
fragment searchOutput search(
  searchInput varyings_4 [[stage_in]]
, metal::float4 pos_3 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> back [[texture(3)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    type_9 here_1 = {};
    const Out in_3 = { pos_3, varyings_4.uv_4 };
    int i_2 = 0;
    metal::float2 best = metal::float2(0.0);
    float cost = 1000000000.0;
    int y_1 = -4;
    int x_1 = {};
    int i_3 = 0;
    int i_4 = 0;
    int i_5 = 1;
    metal::float2 o = {};
    uint2 loop_bound_13 = uint2(4294967295u);
    bool loop_init_13 = true;
    while(true) {
        if (metal::all(loop_bound_13 == uint2(0u))) { break; }
        loop_bound_13 -= uint2(loop_bound_13.y == 0u, 1u);
        if (!loop_init_13) {
            int _e25 = i_2;
            i_2 = as_type<int>(as_type<uint>(_e25) + as_type<uint>(1));
        }
        loop_init_13 = false;
        int _e3 = i_2;
        if (_e3 < 9) {
        } else {
            break;
        }
        {
            int _e7 = i_2;
            int _e13 = i_2;
            metal::float2 _e15 = tap.inner[_e13];
            metal::float2 _e18 = p.texel;
            metal::float4 _e22 = cur.sample(smp, in_3.uv + (_e15 * _e18), metal::level(0.0));
            here_1.inner[_e7] = _e22.xy;
        }
    }
    float _e35 = p.parent.x;
    if (_e35 == 0.0) {
        uint2 loop_bound_14 = uint2(4294967295u);
        bool loop_init_14 = true;
        while(true) {
            if (metal::all(loop_bound_14 == uint2(0u))) { break; }
            loop_bound_14 -= uint2(loop_bound_14.y == 0u, 1u);
            if (!loop_init_14) {
                int _e74 = y_1;
                y_1 = as_type<int>(as_type<uint>(_e74) + as_type<uint>(1));
            }
            loop_init_14 = false;
            int _e40 = y_1;
            if (_e40 <= 4) {
            } else {
                break;
            }
            {
                x_1 = -5;
                uint2 loop_bound_15 = uint2(4294967295u);
                bool loop_init_15 = true;
                while(true) {
                    if (metal::all(loop_bound_15 == uint2(0u))) { break; }
                    loop_bound_15 -= uint2(loop_bound_15.y == 0u, 1u);
                    if (!loop_init_15) {
                        int _e71 = x_1;
                        x_1 = as_type<int>(as_type<uint>(_e71) + as_type<uint>(1));
                    }
                    loop_init_15 = false;
                    int _e45 = x_1;
                    if (_e45 <= 5) {
                    } else {
                        break;
                    }
                    {
                        int _e48 = x_1;
                        int _e50 = y_1;
                        metal::float2 _e55 = p.texel;
                        metal::float2 v_4 = metal::float2(static_cast<float>(_e48), static_cast<float>(_e50)) * _e55;
                        float _e58 = differs(in_3.uv, v_4, prev, smp, p, tap, here_1);
                        int _e59 = x_1;
                        int _e61 = y_1;
                        float c_4 = _e58 + (0.0012 * metal::length(metal::float2(static_cast<float>(_e59), static_cast<float>(_e61))));
                        float _e68 = cost;
                        if (c_4 < _e68) {
                            cost = c_4;
                            best = v_4;
                        }
                    }
                }
            }
        }
    } else {
        uint2 loop_bound_16 = uint2(4294967295u);
        bool loop_init_16 = true;
        while(true) {
            if (metal::all(loop_bound_16 == uint2(0u))) { break; }
            loop_bound_16 -= uint2(loop_bound_16.y == 0u, 1u);
            if (!loop_init_16) {
                int _e109 = i_3;
                i_3 = as_type<int>(as_type<uint>(_e109) + as_type<uint>(1));
            }
            loop_init_16 = false;
            int _e78 = i_3;
            if (_e78 < 5) {
            } else {
                break;
            }
            {
                int _e85 = i_3;
                metal::float2 _e87 = tap.inner[_e85];
                metal::float2 _e90 = p.parent;
                metal::float2 _e93 = cell(in_3.uv + (_e87 * _e90), p);
                metal::float4 _e95 = motion.sample(smp, _e93, metal::level(0.0));
                metal::float2 v_5 = _e95.xy;
                float _e98 = differs(in_3.uv, v_5, prev, smp, p, tap, here_1);
                int _e99 = i_3;
                float c_5 = _e98 + (0.0005 * static_cast<float>(metal::min(_e99, 1)));
                float _e106 = cost;
                if (c_5 < _e106) {
                    cost = c_5;
                    best = v_5;
                }
            }
        }
        metal::float2 _e114 = cell(in_3.uv, p);
        metal::float4 _e116 = motion.sample(smp, _e114, metal::level(0.0));
        metal::float2 whole_1 = _e116.xy;
        float _e118 = cost;
        metal::float2 _e119 = best;
        metal::float2 _e123 = p.texel;
        cost = _e118 + (0.004 * metal::min(metal::length((_e119 - whole_1) / _e123), 4.0));
        float _e134 = differs(in_3.uv, metal::float2(0.0), prev, smp, p, tap, here_1);
        metal::float2 _e137 = p.texel;
        float still = _e134 + (0.004 * metal::min(metal::length(whole_1 / _e137), 4.0));
        float _e145 = cost;
        if (still < _e145) {
            cost = still;
            best = metal::float2(0.0);
        }
        float _e151 = p.t;
        if (_e151 > 0.0) {
            uint2 loop_bound_17 = uint2(4294967295u);
            bool loop_init_17 = true;
            while(true) {
                if (metal::all(loop_bound_17 == uint2(0u))) { break; }
                loop_bound_17 -= uint2(loop_bound_17.y == 0u, 1u);
                if (!loop_init_17) {
                    int _e183 = i_4;
                    i_4 = as_type<int>(as_type<uint>(_e183) + as_type<uint>(1));
                }
                loop_init_17 = false;
                int _e156 = i_4;
                if (_e156 < 2) {
                } else {
                    break;
                }
                {
                    int _e163 = i_4;
                    metal::float2 _e167 = tap.inner[as_type<int>(as_type<uint>(_e163) * as_type<uint>(5))];
                    metal::float2 _e170 = p.parent;
                    metal::float4 _e174 = back.sample(smp, in_3.uv + (_e167 * _e170), metal::level(0.0));
                    metal::float2 v_6 = _e174.xy;
                    float _e177 = differs(in_3.uv, v_6, prev, smp, p, tap, here_1);
                    float c_6 = _e177 - 0.003;
                    float _e180 = cost;
                    if (c_6 < _e180) {
                        cost = c_6;
                        best = v_6;
                    }
                }
            }
        }
        metal::float2 start = best;
        uint2 loop_bound_18 = uint2(4294967295u);
        bool loop_init_18 = true;
        while(true) {
            if (metal::all(loop_bound_18 == uint2(0u))) { break; }
            loop_bound_18 -= uint2(loop_bound_18.y == 0u, 1u);
            if (!loop_init_18) {
                int _e226 = i_5;
                i_5 = as_type<int>(as_type<uint>(_e226) + as_type<uint>(1));
            }
            loop_init_18 = false;
            int _e188 = i_5;
            if (_e188 < 9) {
            } else {
                break;
            }
            {
                int _e192 = i_5;
                metal::float2 _e194 = tap.inner[_e192];
                o = _e194;
                int _e196 = i_5;
                if (_e196 > 4) {
                    metal::float2 _e199 = o;
                    o = _e199 * 0.5;
                }
                metal::float2 _e202 = o;
                metal::float2 _e205 = p.texel;
                metal::float2 v_7 = start + (_e202 * _e205);
                float _e209 = differs(in_3.uv, v_7, prev, smp, p, tap, here_1);
                metal::float2 _e215 = p.texel;
                float c_7 = (_e209 + 0.0005) + (0.004 * metal::min(metal::length((v_7 - whole_1) / _e215), 4.0));
                float _e223 = cost;
                if (c_7 < _e223) {
                    cost = c_7;
                    best = v_7;
                }
            }
        }
        metal::float2 _e229 = best;
        float _e230 = differs(in_3.uv, _e229, prev, smp, p, tap, here_1);
        metal::float2 _e232 = best;
        metal::float2 _e238 = p.texel;
        float _e241 = differs(in_3.uv, _e232 - (metal::float2(0.5, 0.0) * _e238), prev, smp, p, tap, here_1);
        metal::float2 _e243 = best;
        metal::float2 _e249 = p.texel;
        float _e252 = differs(in_3.uv, _e243 + (metal::float2(0.5, 0.0) * _e249), prev, smp, p, tap, here_1);
        metal::float2 _e254 = best;
        metal::float2 _e260 = p.texel;
        float _e263 = differs(in_3.uv, _e254 - (metal::float2(0.0, 0.5) * _e260), prev, smp, p, tap, here_1);
        metal::float2 _e265 = best;
        metal::float2 _e271 = p.texel;
        float _e274 = differs(in_3.uv, _e265 + (metal::float2(0.0, 0.5) * _e271), prev, smp, p, tap, here_1);
        metal::float4 side = metal::float4(_e241, _e252, _e263, _e274);
        metal::float2 _e276 = best;
        float _e279 = lowest(side.x, _e230, side.y);
        float _e282 = lowest(side.z, _e230, side.w);
        metal::float2 _e288 = p.texel;
        best = _e276 + ((0.5 * metal::float2(_e279, _e282)) * _e288);
    }
    metal::float2 _e291 = best;
    float _e292 = cost;
    return searchOutput { metal::float4(_e291, metal::max(_e292, 0.0), 1.0) };
}


struct agreeInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct agreeOutput {
    metal::float4 member_5 [[color(0)]];
};
fragment agreeOutput agree(
  agreeInput varyings_5 [[stage_in]]
, metal::float4 pos_4 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_4 = { pos_4, varyings_5.uv_4 };
    type_10 all = {};
    type_11 weight = {};
    int i_6 = 0;
    metal::float3 best_1 = {};
    float least = 1000000000.0;
    int i_7 = 0;
    float sum_2 = {};
    int j = {};
    uint2 loop_bound_19 = uint2(4294967295u);
    bool loop_init_19 = true;
    while(true) {
        if (metal::all(loop_bound_19 == uint2(0u))) { break; }
        loop_bound_19 -= uint2(loop_bound_19.y == 0u, 1u);
        if (!loop_init_19) {
            int _e45 = i_6;
            i_6 = as_type<int>(as_type<uint>(_e45) + as_type<uint>(1));
        }
        loop_init_19 = false;
        int _e5 = i_6;
        if (_e5 < 9) {
        } else {
            break;
        }
        {
            int _e8 = i_6;
            int _e13 = i_6;
            int _e19 = i_6;
            metal::float2 _e28 = p.parent;
            metal::float4 _e32 = motion.sample(smp, in_4.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e13, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e19, 3)) - as_type<uint>(1)))) * _e28), metal::level(0.0));
            all.inner[_e8] = _e32.xyz;
            int _e34 = i_6;
            int _e36 = i_6;
            float _e39 = all.inner[_e36].z;
            weight.inner[_e34] = 1.0 / (0.004 + _e39);
        }
    }
    metal::float3 _e48 = all.inner[4];
    best_1 = _e48;
    uint2 loop_bound_20 = uint2(4294967295u);
    bool loop_init_20 = true;
    while(true) {
        if (metal::all(loop_bound_20 == uint2(0u))) { break; }
        loop_bound_20 -= uint2(loop_bound_20.y == 0u, 1u);
        if (!loop_init_20) {
            int _e91 = i_7;
            i_7 = as_type<int>(as_type<uint>(_e91) + as_type<uint>(1));
        }
        loop_init_20 = false;
        int _e54 = i_7;
        if (_e54 < 9) {
        } else {
            break;
        }
        {
            sum_2 = 0.0;
            j = 0;
            uint2 loop_bound_21 = uint2(4294967295u);
            bool loop_init_21 = true;
            while(true) {
                if (metal::all(loop_bound_21 == uint2(0u))) { break; }
                loop_bound_21 -= uint2(loop_bound_21.y == 0u, 1u);
                if (!loop_init_21) {
                    int _e81 = j;
                    j = as_type<int>(as_type<uint>(_e81) + as_type<uint>(1));
                }
                loop_init_21 = false;
                int _e61 = j;
                if (_e61 < 9) {
                } else {
                    break;
                }
                {
                    float _e64 = sum_2;
                    int _e65 = j;
                    float _e67 = weight.inner[_e65];
                    int _e68 = i_7;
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
                int _e87 = i_7;
                metal::float3 _e89 = all.inner[_e87];
                best_1 = _e89;
            }
        }
    }
    metal::float3 _e93 = best_1;
    float _e97 = all.inner[4].z;
    return agreeOutput { metal::float4(_e93.xy, _e97, 1.0) };
}


struct sceneInput {
};
struct sceneOutput {
    metal::float4 pos [[position]];
    metal::float2 uv [[user(loc0), center_perspective]];
    uint cut [[user(loc1), flat]];
};
vertex sceneOutput scene(
  uint i_8 [[vertex_id]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
) {
    Out _e1 = corner(i_8);
    bool _e6 = is_cut(motion, smp);
    const auto _tmp_1 = Scene {_e1.pos, _e1.uv, _e6 ? 1u : 0u};
    return sceneOutput { _tmp_1.pos, _tmp_1.uv, _tmp_1.cut };
}


struct chooseInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
    uint cut [[user(loc1), flat]];
};
struct chooseOutput {
    metal::float4 member_7 [[color(0)]];
};
fragment chooseOutput choose(
  chooseInput varyings_7 [[stage_in]]
, metal::float4 pos_5 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> back [[texture(3)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    float seen = {};
    type_12 ring = type_12 {{metal::float2(1.5, 0.0), metal::float2(-1.5, 0.0), metal::float2(0.0, 1.5), metal::float2(0.0, -1.5), metal::float2(4.0, 4.0), metal::float2(-4.0, 4.0), metal::float2(4.0, -4.0), metal::float2(-4.0, -4.0)}};
    const Scene in_5 = { pos_5, varyings_7.uv_4, varyings_7.cut };
    metal::float2 best_2 = {};
    float cost_1 = 1000000000.0;
    int i_9 = 0;
    metal::float2 v = {};
    float share = {};
    float one = 1000000000.0;
    int i_10 = 0;
    metal::float3 m = {};
    float new_ = {};
    float gone = {};
    bool local = {};
    bool local_1 = {};
    bool local_2 = {};
    bool local_3 = {};
    bool local_4 = {};
    bool local_5 = {};
    int i_11 = 1;
    bool local_6 = {};
    bool local_7 = {};
    bool local_8 = {};
    if (in_5.cut == 1u) {
        float _e6 = p.t;
        return chooseOutput { metal::float4(0.0, 0.0, metal::step(0.5, _e6), 9.0) };
    }
    metal::float3 _e14 = in_cur(in_5.uv, motion, smp, p);
    metal::float2 first = _e14.xy;
    metal::float3 _e17 = in_prev(in_5.uv, smp, p, back);
    metal::float2 second = _e17.xy;
    best_2 = first;
    uint2 loop_bound_22 = uint2(4294967295u);
    bool loop_init_22 = true;
    while(true) {
        if (metal::all(loop_bound_22 == uint2(0u))) { break; }
        loop_bound_22 -= uint2(loop_bound_22.y == 0u, 1u);
        if (!loop_init_22) {
            int _e124 = i_9;
            i_9 = as_type<int>(as_type<uint>(_e124) + as_type<uint>(1));
        }
        loop_init_22 = false;
        int _e24 = i_9;
        if (_e24 < 12) {
        } else {
            break;
        }
        {
            v = first;
            int _e28 = i_9;
            if (_e28 == 1) {
                v = second;
            } else {
                int _e31 = i_9;
                if (_e31 == 2) {
                    float _e37 = p.t;
                    metal::float3 _e42 = in_cur(in_5.uv + (first * (1.0 - _e37)), motion, smp, p);
                    v = _e42.xy;
                } else {
                    int _e44 = i_9;
                    if (_e44 == 3) {
                        float _e50 = p.t;
                        metal::float3 _e53 = in_prev(in_5.uv - (second * _e50), smp, p, back);
                        v = _e53.xy;
                    } else {
                        int _e57 = i_9;
                        metal::float2 _e61 = ring.inner[as_type<int>(as_type<uint>(_e57) - as_type<uint>(4))];
                        metal::float2 _e64 = p.parent;
                        metal::float3 _e67 = in_cur(in_5.uv + (_e61 * _e64), motion, smp, p);
                        v = _e67.xy;
                    }
                }
            }
            metal::float2 _e69 = v;
            metal::float2 _e71 = v;
            float _e74 = p.t;
            metal::float3 _e79 = in_cur(in_5.uv + (_e71 * (1.0 - _e74)), motion, smp, p);
            float _e81 = apart(_e69, _e79.xy, p);
            metal::float2 _e82 = v;
            metal::float2 _e84 = v;
            float _e87 = p.t;
            metal::float3 _e90 = in_prev(in_5.uv - (_e84 * _e87), smp, p, back);
            float _e92 = apart(_e82, _e90.xy, p);
            float true_ = metal::min(_e81, _e92);
            metal::float2 _e95 = v;
            float _e99 = misfit(in_5.uv, _e95, 9, 1.6, true, cur, prev, smp, p, mask, tap, seen);
            float _e108 = seen;
            float c_8 = (_e99 + (0.02 * metal::min(true_ * 0.5, 1.0))) + (0.01 * (1.0 - metal::min(_e108 * 6.0, 1.0)));
            float _e118 = cost_1;
            if (c_8 < (_e118 - 0.0005)) {
                cost_1 = c_8;
                metal::float2 _e122 = v;
                best_2 = _e122;
            }
        }
    }
    float _e128 = p.t;
    share = metal::clamp(_e128, 0.0, 1.0);
    float _e133 = cost_1;
    if (_e133 > 0.04) {
        uint2 loop_bound_23 = uint2(4294967295u);
        bool loop_init_23 = true;
        while(true) {
            if (metal::all(loop_bound_23 == uint2(0u))) { break; }
            loop_bound_23 -= uint2(loop_bound_23.y == 0u, 1u);
            if (!loop_init_23) {
                int _e222 = i_10;
                i_10 = as_type<int>(as_type<uint>(_e222) + as_type<uint>(1));
            }
            loop_init_23 = false;
            int _e140 = i_10;
            if (_e140 < 16) {
            } else {
                break;
            }
            {
                int _e145 = i_10;
                metal::float2 _e149 = ring.inner[naga_mod(_e145, 8)];
                metal::float2 _e152 = p.parent;
                metal::float2 at_11 = in_5.uv + ((_e149 * _e152) * 1.6);
                metal::float3 _e157 = in_cur(at_11, motion, smp, p);
                m = _e157;
                int _e159 = i_10;
                if (_e159 >= 8) {
                    metal::float3 _e162 = in_prev(at_11, smp, p, back);
                    m = _e162;
                }
                metal::float3 _e164 = m;
                float _e168 = p.t;
                metal::float2 to = in_5.uv + (_e164.xy * (1.0 - _e168));
                metal::float3 _e174 = m;
                float _e178 = p.t;
                metal::float2 from = in_5.uv - (_e174.xy * _e178);
                float _e181 = appears(to, motion, smp, p, back);
                new_ = _e181;
                float _e183 = vanishes(from, motion, smp, p, back);
                gone = _e183;
                bool _e185 = inside(from);
                if (!(_e185)) {
                    new_ = 2.0;
                    gone = 0.0;
                }
                bool _e189 = inside(to);
                if (!(_e189)) {
                    gone = 2.0;
                    new_ = 0.0;
                }
                float _e194 = m.z;
                float _e197 = new_;
                float _e198 = gone;
                int _e202 = i_10;
                float c_9 = ((_e194 * 4.0) - metal::abs(_e197 - _e198)) + (0.05 * static_cast<float>(naga_div(naga_mod(_e202, 8), 4)));
                float _e211 = one;
                if (c_9 < _e211) {
                    one = c_9;
                    metal::float3 _e213 = m;
                    best_2 = _e213.xy;
                    float _e215 = new_;
                    float _e216 = gone;
                    share = (_e215 > _e216) ? 1.0 : 0.0;
                }
            }
        }
    }
    metal::float2 _e225 = best_2;
    float _e228 = p.t;
    metal::float2 from_1 = in_5.uv - (_e225 * _e228);
    metal::float2 _e232 = best_2;
    float _e235 = p.t;
    metal::float2 to_1 = in_5.uv + (_e232 * (1.0 - _e235));
    metal::float2 _e240 = best_2;
    metal::float3 _e241 = in_cur(to_1, motion, smp, p);
    float _e243 = apart(_e240, _e241.xy, p);
    metal::float2 _e244 = best_2;
    metal::float3 _e245 = in_prev(from_1, smp, p, back);
    float _e247 = apart(_e244, _e245.xy, p);
    if ((_e243 + _e247) < 2.0) {
        float _e253 = cost_1;
        local = _e253 < 0.02;
    } else {
        local = false;
    }
    bool sure = local;
    metal::float2 rim = sure ? metal::float2(0.0) : metal::float2(0.1);
    if (!((metal::min(from_1.x, to_1.x) < 0.0))) {
        local_1 = in_5.uv.x < rim.x;
    } else {
        local_1 = true;
    }
    bool _e276 = local_1;
    if (!((metal::max(from_1.x, to_1.x) > 1.0))) {
        local_2 = in_5.uv.x > (1.0 - rim.x);
    } else {
        local_2 = true;
    }
    bool _e295 = local_2;
    float out_x = (_e276 ? 1.0 : 0.0) - (_e295 ? 1.0 : 0.0);
    if (!((metal::min(from_1.y, to_1.y) < 0.0))) {
        local_3 = in_5.uv.y < rim.y;
    } else {
        local_3 = true;
    }
    bool _e313 = local_3;
    if (!((metal::max(from_1.y, to_1.y) > 1.0))) {
        local_4 = in_5.uv.y > (1.0 - rim.y);
    } else {
        local_4 = true;
    }
    bool _e332 = local_4;
    float out_y = (_e313 ? 1.0 : 0.0) - (_e332 ? 1.0 : 0.0);
    if (!((out_x != 0.0))) {
        local_5 = out_y != 0.0;
    } else {
        local_5 = true;
    }
    bool _e345 = local_5;
    if (_e345) {
        uint2 loop_bound_24 = uint2(4294967295u);
        bool loop_init_24 = true;
        while(true) {
            if (metal::all(loop_bound_24 == uint2(0u))) { break; }
            loop_bound_24 -= uint2(loop_bound_24.y == 0u, 1u);
            if (!loop_init_24) {
                int _e426 = i_11;
                i_11 = as_type<int>(as_type<uint>(_e426) + as_type<uint>(1));
            }
            loop_init_24 = false;
            int _e348 = i_11;
            if (_e348 < 16) {
            } else {
                break;
            }
            {
                int _e353 = i_11;
                metal::float2 _e360 = p.parent;
                metal::float2 at_12 = in_5.uv + (((metal::float2(out_x, out_y) * static_cast<float>(_e353)) * 2.0) * _e360);
                metal::float3 _e363 = in_cur(at_12, motion, smp, p);
                float _e367 = p.t;
                metal::float2 a_4 = at_12 - (_e363.xy * _e367);
                float _e373 = p.t;
                metal::float2 b_4 = at_12 + (_e363.xy * (1.0 - _e373));
                bool _e378 = inside(a_4);
                if (_e378) {
                    bool _e381 = inside(b_4);
                    local_6 = _e381;
                } else {
                    local_6 = false;
                }
                bool _e383 = local_6;
                if (_e383) {
                    local_7 = _e363.z < 0.02;
                } else {
                    local_7 = false;
                }
                bool _e390 = local_7;
                if (_e390) {
                    metal::float3 _e394 = in_prev(at_12, smp, p, back);
                    float _e396 = apart(_e363.xy, _e394.xy, p);
                    local_8 = _e396 < 3.0;
                } else {
                    local_8 = false;
                }
                bool _e400 = local_8;
                if (_e400) {
                    float _e405 = p.t;
                    bool _e408 = inside(in_5.uv - (_e363.xy * _e405));
                    float _e413 = p.t;
                    bool _e418 = inside(in_5.uv + (_e363.xy * (1.0 - _e413)));
                    if (_e408 != _e418) {
                        best_2 = _e363.xy;
                        share = _e418 ? 1.0 : 0.0;
                        cost_1 = 0.01;
                    }
                    break;
                }
            }
        }
    }
    metal::float2 _e428 = best_2;
    float _e429 = share;
    float _e430 = cost_1;
    return chooseOutput { metal::float4(_e428, _e429, _e430) };
}


struct settleInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct settleOutput {
    metal::float4 member_8 [[color(0)]];
};
fragment settleOutput settle(
  settleInput varyings_8 [[stage_in]]
, metal::float4 pos_6 [[position]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_6 = { pos_6, varyings_8.uv_4 };
    metal::float4 _e1 = settled(in_6, motion, smp, p);
    return settleOutput { _e1 };
}


struct judgeInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct judgeOutput {
    metal::float4 member_9 [[color(0)]];
};
fragment judgeOutput judge(
  judgeInput varyings_9 [[stage_in]]
, metal::float4 pos_7 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    const Out in_7 = { pos_7, varyings_9.uv_4 };
    float flags = 0.0;
    float covered_2 = 0.0;
    int i_12 = 0;
    bool local_9 = {};
    bool local_10 = {};
    int i_13 = 0;
    metal::float4 _e1 = settled(in_7, motion, smp, p);
    uint2 loop_bound_25 = uint2(4294967295u);
    bool loop_init_25 = true;
    while(true) {
        if (metal::all(loop_bound_25 == uint2(0u))) { break; }
        loop_bound_25 -= uint2(loop_bound_25.y == 0u, 1u);
        if (!loop_init_25) {
            int _e61 = i_12;
            i_12 = as_type<int>(as_type<uint>(_e61) + as_type<uint>(1));
        }
        loop_init_25 = false;
        int _e8 = i_12;
        if (_e8 < 9) {
        } else {
            break;
        }
        {
            int _e14 = i_12;
            int _e20 = i_12;
            metal::float2 _e29 = p.parent;
            metal::float2 _e32 = cell(in_7.uv + (metal::float2(static_cast<float>(as_type<int>(as_type<uint>(naga_mod(_e14, 3)) - as_type<uint>(1))), static_cast<float>(as_type<int>(as_type<uint>(naga_div(_e20, 3)) - as_type<uint>(1)))) * _e29), p);
            metal::float4 n_1 = motion.sample(smp, _e32, metal::level(0.0));
            float _e37 = apart(n_1.xy, _e1.xy, p);
            if (!((_e37 > 0.4))) {
                local_9 = n_1.w > 0.05;
            } else {
                local_9 = true;
            }
            bool _e47 = local_9;
            if (!(_e47)) {
                local_10 = metal::abs(n_1.z - _e1.z) > 0.01;
            } else {
                local_10 = true;
            }
            bool _e58 = local_10;
            if (_e58) {
                flags = 2.0;
            }
        }
    }
    uint2 loop_bound_26 = uint2(4294967295u);
    bool loop_init_26 = true;
    while(true) {
        if (metal::all(loop_bound_26 == uint2(0u))) { break; }
        loop_bound_26 -= uint2(loop_bound_26.y == 0u, 1u);
        if (!loop_init_26) {
            int _e116 = i_13;
            i_13 = as_type<int>(as_type<uint>(_e116) + as_type<uint>(1));
        }
        loop_init_26 = false;
        int _e65 = i_13;
        if (_e65 < 5) {
        } else {
            break;
        }
        {
            int _e69 = i_13;
            metal::float2 _e71 = tap.inner[_e69];
            metal::float2 _e74 = p.parent;
            metal::float2 o_2 = _e71 * _e74;
            float _e76 = covered_2;
            metal::float4 _e82 = cur.sample(smp, in_7.uv + o_2, metal::level(0.0));
            float _e91 = p.t;
            metal::float4 _e95 = cur.sample(smp, (in_7.uv + o_2) - (_e1.xy * _e91), metal::level(0.0));
            float _e105 = p.t;
            metal::float4 _e111 = cur.sample(smp, (in_7.uv + o_2) + (_e1.xy * (1.0 - _e105)), metal::level(0.0));
            covered_2 = _e76 + ((_e82.y + _e95.y) + _e111.y);
        }
    }
    float _e118 = covered_2;
    if (_e118 > 0.0) {
        float _e121 = flags;
        flags = _e121 + 4.0;
    }
    float _e126 = flags;
    float _e129 = doubt(in_7.uv, motion, smp, p, tap);
    return judgeOutput { metal::float4(_e1.xy, _e1.z + _e126, (_e1.w > 5.0) ? 9.0 : _e129) };
}


struct drawInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct drawOutput {
    metal::float4 member_10 [[color(0)]];
};
fragment drawOutput draw(
  drawInput varyings_10 [[stage_in]]
, metal::float4 pos_8 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
, metal::texture2d<float, metal::access::sample> mask [[texture(4)]]
) {
    type_9 tap = type_9 {{metal::float2(0.0, 0.0), metal::float2(1.0, 0.0), metal::float2(-1.0, 0.0), metal::float2(0.0, 1.0), metal::float2(0.0, -1.0), metal::float2(2.0, 2.0), metal::float2(-2.0, 2.0), metal::float2(2.0, -2.0), metal::float2(-2.0, -2.0), metal::float2(3.0, 0.0), metal::float2(-3.0, 0.0), metal::float2(0.0, 3.0), metal::float2(0.0, -3.0)}};
    float seen = {};
    const Out in_8 = { pos_8, varyings_10.uv_4 };
    metal::float4 best_3 = {};
    float cost_2 = {};
    int i_14 = 1;
    float share_1 = {};
    bool local_11 = {};
    bool local_12 = {};
    bool local_13 = {};
    bool local_14 = {};
    bool local_15 = {};
    bool local_16 = {};
    metal::float3 _e2 = before(in_8.uv, prev, smp);
    metal::float3 _e4 = after(in_8.uv, cur, smp);
    float _e7 = p.t;
    metal::float3 real = (_e7 >= 0.5) ? _e4 : _e2;
    metal::float2 _e14 = cell(in_8.uv, p);
    metal::float4 _e16 = motion.sample(smp, _e14, metal::level(0.0));
    best_3 = _e16;
    float _e19 = best_3.w;
    if (_e19 > 5.0) {
        return drawOutput { metal::float4(real, 1.0) };
    }
    float _e25 = best_3.z;
    bool near_1 = _e25 > 3.5;
    if (near_1) {
        float _e29 = best_3.z;
        best_3.z = _e29 - 4.0;
        bool _e33 = covers(in_8.uv, smp, p, mask, tap);
        if (_e33) {
            return drawOutput { metal::float4(real, 1.0) };
        }
    }
    float _e37 = best_3.z;
    if (_e37 > 1.5) {
        float _e41 = best_3.z;
        best_3.z = _e41 - 2.0;
        metal::float4 _e45 = best_3;
        float _e49 = misfit(in_8.uv, _e45.xy, 3, 0.7, near_1, cur, prev, smp, p, mask, tap, seen);
        cost_2 = _e49 - 0.006;
        metal::float4 usual = best_3;
        uint2 loop_bound_27 = uint2(4294967295u);
        bool loop_init_27 = true;
        while(true) {
            if (metal::all(loop_bound_27 == uint2(0u))) { break; }
            loop_bound_27 -= uint2(loop_bound_27.y == 0u, 1u);
            if (!loop_init_27) {
                int _e93 = i_14;
                i_14 = as_type<int>(as_type<uint>(_e93) + as_type<uint>(1));
            }
            loop_init_27 = false;
            int _e56 = i_14;
            if (_e56 < 5) {
            } else {
                break;
            }
            {
                int _e63 = i_14;
                metal::float2 _e65 = tap.inner[_e63];
                metal::float2 _e68 = p.parent;
                metal::float2 _e71 = cell(in_8.uv + (_e65 * _e68), p);
                metal::float4 m_2 = motion.sample(smp, _e71, metal::level(0.0));
                float _e78 = misfit(in_8.uv, m_2.xy, 3, 0.7, near_1, cur, prev, smp, p, mask, tap, seen);
                float _e79 = cost_2;
                if (_e78 < _e79) {
                    cost_2 = _e78;
                    best_3 = metal::float4(m_2.xy, m_2.z - (2.0 * metal::floor(m_2.z * 0.5)), m_2.w);
                }
            }
        }
        float _e95 = cost_2;
        if (_e95 > 0.06) {
            best_3 = usual;
        }
    } else {
        metal::float4 _e102 = motion.sample(smp, in_8.uv, metal::level(0.0));
        metal::float4 _e104 = best_3;
        best_3 = metal::float4(_e102.xy, _e104.zw);
    }
    metal::float4 _e108 = best_3;
    float _e112 = p.t;
    metal::float2 a_at = in_8.uv - (_e108.xy * _e112);
    metal::float4 _e116 = best_3;
    float _e120 = p.t;
    metal::float2 b_at = in_8.uv + (_e116.xy * (1.0 - _e120));
    metal::float3 _e125 = before(a_at, prev, smp);
    metal::float3 _e126 = after(b_at, cur, smp);
    float _e129 = p.t;
    share_1 = metal::clamp(_e129, 0.0, 1.0);
    float _e136 = p.t;
    float _e140 = best_3.z;
    float _e142 = best_3.z;
    if (!((_e142 < 0.01))) {
        float _e149 = best_3.z;
        local_11 = _e149 > 0.99;
    } else {
        local_11 = true;
    }
    bool _e153 = local_11;
    float one_1 = _e153 ? _e140 : metal::step(0.5, _e136);
    float _e155 = share_1;
    float _e156 = far(_e125, _e126);
    share_1 = metal::mix(_e155, one_1, metal::smoothstep(0.03, 0.09, _e156));
    bool _e161 = inside(a_at);
    if (!(!(_e161))) {
        if (near_1) {
            bool _e168 = covers(a_at, smp, p, mask, tap);
            local_13 = _e168;
        } else {
            local_13 = false;
        }
        bool _e170 = local_13;
        local_12 = _e170;
    } else {
        local_12 = true;
    }
    bool no_a = local_12;
    bool _e173 = inside(b_at);
    if (!(!(_e173))) {
        if (near_1) {
            bool _e180 = covers(b_at, smp, p, mask, tap);
            local_15 = _e180;
        } else {
            local_15 = false;
        }
        bool _e182 = local_15;
        local_14 = _e182;
    } else {
        local_14 = true;
    }
    bool no_b = local_14;
    if (no_a) {
        local_16 = no_b;
    } else {
        local_16 = false;
    }
    bool _e188 = local_16;
    if (_e188) {
        return drawOutput { metal::float4(real, 1.0) };
    }
    if (no_a) {
        share_1 = 1.0;
    }
    if (no_b) {
        share_1 = 0.0;
    }
    float _e193 = share_1;
    metal::float4 _e199 = motion.sample(smp, in_8.uv, metal::level(0.0));
    return drawOutput { metal::float4(metal::mix(metal::mix(_e125, _e126, _e193), real, metal::clamp(_e199.w, 0.0, 1.0)), 1.0) };
}

metal::int2 naga_f2i32(metal::float2 value) {
    return static_cast<metal::int2>(metal::clamp(value, -2147483600.0, 2147483500.0));
}

int naga_f2i32(float value) {
    return static_cast<int>(metal::clamp(value, -2147483600.0, 2147483500.0));
}


struct senseInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct senseOutput {
    metal::float4 member_11 [[color(0)]];
};
fragment senseOutput sense(
  senseInput varyings_11 [[stage_in]]
, metal::float4 pos_9 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_9 = { pos_9, varyings_11.uv_4 };
    type_11 l = {};
    int i_15 = 0;
    metal::float3 s = metal::float3(0.0);
    int i_16 = 0;
    float angle = 0.0;
    metal::float2 _e3 = p.size;
    metal::int2 last = as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e3)) - as_type<metal::uint2>(metal::int2(1)));
    metal::float2 _e11 = p.size;
    metal::int2 o_3 = naga_f2i32(in_9.uv * _e11);
    uint2 loop_bound_28 = uint2(4294967295u);
    bool loop_init_28 = true;
    while(true) {
        if (metal::all(loop_bound_28 == uint2(0u))) { break; }
        loop_bound_28 -= uint2(loop_bound_28.y == 0u, 1u);
        if (!loop_init_28) {
            int _e43 = i_15;
            i_15 = as_type<int>(as_type<uint>(_e43) + as_type<uint>(1));
        }
        loop_init_28 = false;
        int _e17 = i_15;
        if (_e17 < 9) {
        } else {
            break;
        }
        {
            int _e20 = i_15;
            int _e23 = i_15;
            int _e28 = i_15;
            metal::float4 _e39 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_3) + as_type<metal::uint2>(metal::int2(as_type<int>(as_type<uint>(naga_mod(_e23, 3)) - as_type<uint>(1)), as_type<int>(as_type<uint>(naga_div(_e28, 3)) - as_type<uint>(1))))), metal::int2(0), last)), 0);
            float _e41 = light(_e39.xyz);
            l.inner[_e20] = _e41;
        }
    }
    uint2 loop_bound_29 = uint2(4294967295u);
    bool loop_init_29 = true;
    while(true) {
        if (metal::all(loop_bound_29 == uint2(0u))) { break; }
        loop_bound_29 -= uint2(loop_bound_29.y == 0u, 1u);
        if (!loop_init_29) {
            int _e112 = i_16;
            i_16 = as_type<int>(as_type<uint>(_e112) + as_type<uint>(1));
        }
        loop_init_29 = false;
        int _e50 = i_16;
        if (_e50 < 4) {
        } else {
            break;
        }
        {
            int _e53 = i_16;
            int _e56 = i_16;
            int k = as_type<int>(as_type<uint>(naga_mod(_e53, 2)) + as_type<uint>(as_type<int>(as_type<uint>(3) * as_type<uint>(naga_div(_e56, 2)))));
            float _e65 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(1))];
            float _e69 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(4))];
            float _e72 = l.inner[k];
            float _e77 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(3))];
            float _e82 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(3))];
            float _e86 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(4))];
            float _e89 = l.inner[k];
            float _e94 = l.inner[as_type<int>(as_type<uint>(k) + as_type<uint>(1))];
            metal::float2 g = 0.5 * metal::float2(((_e65 + _e69) - _e72) - _e77, ((_e82 + _e86) - _e89) - _e94);
            metal::float3 _e99 = s;
            s = _e99 + metal::float3(g.x * g.x, g.x * g.y, g.y * g.y);
        }
    }
    float _e115 = s.x;
    float _e117 = s.z;
    float half_ = (_e115 + _e117) * 0.5;
    float _e122 = s.x;
    float _e124 = s.z;
    float _e127 = s.x;
    float _e129 = s.z;
    float _e135 = s.y;
    float _e137 = s.y;
    float d_3 = metal::sqrt((((_e122 - _e124) * (_e127 - _e129)) * 0.25) + (_e135 * _e137));
    float along = metal::sqrt(half_ + d_3);
    float across = metal::sqrt(metal::max(half_ - d_3, 0.0));
    if (d_3 > 0.000000001) {
        float _e152 = s.y;
        float _e156 = s.x;
        float _e158 = s.z;
        angle = metal::atan2(2.0 * _e152, _e156 - _e158) * 0.5;
    }
    float _e163 = angle;
    if (_e163 < 0.0) {
        float _e166 = angle;
        angle = _e166 + 3.1415927;
    }
    float _e169 = angle;
    int way = metal::min(naga_f2i32(_e169 * 3.8197186), 11);
    float clear = (along - across) / ((along + across) + 0.00001);
    int strong = (along < 0.012) ? 0 : ((along < 0.035) ? 1 : ((along < 0.1) ? 2 : 3));
    float _e194 = l.inner[4];
    return senseOutput { metal::float4(_e194, static_cast<float>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(way) * as_type<uint>(4))) + as_type<uint>(strong))) * as_type<uint>(3))) + as_type<uint>((clear < 0.25) ? 0 : ((clear < 0.5) ? 1 : 2)))), 0.0, 1.0) };
}


struct enlargeInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct enlargeOutput {
    metal::float4 member_12 [[color(0)]];
};
fragment enlargeOutput enlarge(
  enlargeInput varyings_12 [[stage_in]]
, metal::float4 pos_10 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, metal::texture2d<float, metal::access::sample> prev [[texture(1)]]
, metal::texture2d<float, metal::access::sample> motion [[texture(2)]]
, metal::sampler smp [[sampler(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_10 = { pos_10, varyings_12.uv_4 };
    metal::float2 _e4 = p.size;
    metal::float2 at_13 = (in_10.uv * _e4) - metal::float2(0.5);
    metal::float2 o_4 = metal::floor(at_13);
    metal::float2 f = at_13 - o_4;
    metal::float2 _e15 = p.size;
    metal::float2 _e22 = p.size;
    metal::float4 _e29 = prev.read(metal::uint2(metal::clamp(naga_f2i32(in_10.uv * _e15), metal::int2(0), as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e22)) - as_type<metal::uint2>(metal::int2(1))))), 0);
    int row = naga_f2i32(_e29.y + 0.5);
    metal::int2 spot = naga_f2i32((f * 16.0) + metal::float2(0.5));
    int first_1 = as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(as_type<int>(as_type<uint>(spot.y) * as_type<uint>(17))) + as_type<uint>(spot.x))) * as_type<uint>(4));
    metal::float2 _e51 = p.size;
    metal::float4 a_5 = prev.gather(smp, o_4 / _e51);
    metal::float2 _e62 = p.size;
    metal::float4 b_5 = prev.gather(smp, (o_4 + metal::float2(2.0, 0.0)) / _e62);
    metal::float2 _e73 = p.size;
    metal::float4 c_10 = prev.gather(smp, (o_4 + metal::float2(0.0, 2.0)) / _e73);
    metal::float2 _e83 = p.size;
    metal::float4 d_4 = prev.gather(smp, (o_4 + metal::float2(2.0)) / _e83);
    float plain = metal::mix(metal::mix(a_5.y, b_5.x, f.x), metal::mix(c_10.z, d_4.w, f.x), f.y);
    metal::float4 w0_ = motion.read(metal::uint2(metal::int2(first_1, row)), 0);
    metal::float4 w1_ = motion.read(metal::uint2(metal::int2(as_type<int>(as_type<uint>(first_1) + as_type<uint>(1)), row)), 0);
    metal::float4 w2_ = motion.read(metal::uint2(metal::int2(as_type<int>(as_type<uint>(first_1) + as_type<uint>(2)), row)), 0);
    metal::float4 w3_ = motion.read(metal::uint2(metal::int2(as_type<int>(as_type<uint>(first_1) + as_type<uint>(3)), row)), 0);
    float more = ((metal::dot(w0_, metal::float4(a_5.wz, b_5.wz) - metal::float4(plain)) + metal::dot(w1_, metal::float4(a_5.xy, b_5.xy) - metal::float4(plain))) + metal::dot(w2_, metal::float4(c_10.wz, d_4.wz) - metal::float4(plain))) + metal::dot(w3_, metal::float4(c_10.xy, d_4.xy) - metal::float4(plain));
    metal::float4 low_1 = metal::min(metal::min(metal::min(a_5, b_5), metal::min(c_10, d_4)), metal::float4(plain));
    metal::float4 high_1 = metal::max(metal::max(metal::max(a_5, b_5), metal::max(c_10, d_4)), metal::float4(plain));
    float made = metal::clamp(plain + more, metal::min(metal::min(low_1.x, low_1.y), metal::min(low_1.z, low_1.w)), metal::max(metal::max(high_1.x, high_1.y), metal::max(high_1.z, high_1.w)));
    metal::float4 _e175 = cur.sample(smp, in_10.uv, metal::level(0.0));
    return enlargeOutput { metal::float4((_e175.xyz + metal::float3(made)) - metal::float3(plain), 1.0) };
}


struct refineInput {
    metal::float2 uv_4 [[user(loc0), center_perspective]];
};
struct refineOutput {
    metal::float4 member_13 [[color(0)]];
};
fragment refineOutput refine(
  refineInput varyings_13 [[stage_in]]
, metal::float4 pos_11 [[position]]
, metal::texture2d<float, metal::access::sample> cur [[texture(0)]]
, constant Params& p [[buffer(0)]]
) {
    const Out in_11 = { pos_11, varyings_13.uv_4 };
    metal::float3 e = {};
    float by = {};
    metal::float2 _e3 = p.size;
    metal::int2 last_1 = as_type<metal::int2>(as_type<metal::uint2>(naga_f2i32(_e3)) - as_type<metal::uint2>(metal::int2(1)));
    metal::float2 _e11 = p.size;
    metal::int2 o_5 = naga_f2i32(in_11.uv * _e11);
    metal::float4 _e19 = cur.read(metal::uint2(metal::clamp(o_5, metal::int2(0), last_1)), 0);
    e = _e19.xyz;
    metal::float4 _e31 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(0, -1))), metal::int2(0), last_1)), 0);
    metal::float3 b_6 = _e31.xyz;
    metal::float4 _e42 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(-1, 0))), metal::int2(0), last_1)), 0);
    metal::float3 d_5 = _e42.xyz;
    metal::float4 _e53 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(1, 0))), metal::int2(0), last_1)), 0);
    metal::float3 f_1 = _e53.xyz;
    metal::float4 _e64 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(0, 1))), metal::int2(0), last_1)), 0);
    metal::float3 h = _e64.xyz;
    metal::float3 least_2 = metal::min(metal::min(b_6, d_5), metal::min(f_1, h));
    metal::float3 most_1 = metal::max(metal::max(b_6, d_5), metal::max(f_1, h));
    float _e74 = p.sharp;
    by = _e74;
    float _e78 = p.t;
    if (_e78 > 0.0) {
        metal::float4 _e90 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(-1, -1))), metal::int2(0), last_1)), 0);
        metal::float3 a_6 = _e90.xyz;
        metal::float4 _e101 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(1, -1))), metal::int2(0), last_1)), 0);
        metal::float3 c_11 = _e101.xyz;
        metal::float4 _e112 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(-1, 1))), metal::int2(0), last_1)), 0);
        metal::float3 g_1 = _e112.xyz;
        metal::float4 _e123 = cur.read(metal::uint2(metal::clamp(as_type<metal::int2>(as_type<metal::uint2>(o_5) + as_type<metal::uint2>(metal::int2(1, 1))), metal::int2(0), last_1)), 0);
        metal::float3 i_27 = _e123.xyz;
        metal::float3 _e125 = e;
        float _e126 = differ(b_6, _e125);
        metal::float3 _e127 = e;
        float _e128 = differ(d_5, _e127);
        metal::float3 _e129 = e;
        float _e130 = differ(f_1, _e129);
        metal::float3 _e131 = e;
        float _e132 = differ(h, _e131);
        metal::float4 near_2 = metal::float4(1.0) / (metal::float4(1.0) + (2500.0 * metal::float4(_e126, _e128, _e130, _e132)));
        metal::float3 _e142 = e;
        float _e143 = differ(a_6, _e142);
        metal::float3 _e144 = e;
        float _e145 = differ(c_11, _e144);
        metal::float3 _e146 = e;
        float _e147 = differ(g_1, _e146);
        metal::float3 _e148 = e;
        float _e149 = differ(i_27, _e148);
        metal::float4 far_1 = metal::float4(0.7) / (metal::float4(1.0) + (2500.0 * metal::float4(_e143, _e145, _e147, _e149)));
        metal::float3 _e159 = e;
        metal::float3 sum_6 = (((((((_e159 + (b_6 * near_2.x)) + (d_5 * near_2.y)) + (f_1 * near_2.z)) + (h * near_2.w)) + (a_6 * far_1.x)) + (c_11 * far_1.y)) + (g_1 * far_1.z)) + (i_27 * far_1.w);
        metal::float3 calm = sum_6 / metal::float3((1.0 + metal::dot(near_2, metal::float4(1.0))) + metal::dot(far_1, metal::float4(1.0)));
        metal::float3 around = (((b_6 + d_5) + f_1) + h) * 0.25;
        float _e200 = light(around);
        metal::float3 _e201 = e;
        float _e202 = light(_e201);
        metal::float3 _e205 = e;
        float _e207 = light(metal::max(most_1, _e205));
        metal::float3 _e208 = e;
        float _e210 = light(metal::min(least_2, _e208));
        float alone = metal::clamp(metal::abs(_e200 - _e202) / metal::max(_e207 - _e210, 0.001), 0.0, 1.0);
        float _e218 = by;
        by = _e218 * (1.0 - (0.5 * alone));
        metal::float3 _e224 = e;
        float _e227 = p.t;
        e = metal::mix(_e224, calm, _e227);
    }
    metal::float3 _e229 = e;
    metal::float3 low_2 = metal::min(least_2, _e229) / metal::max(4.0 * most_1, metal::float3(0.0001));
    metal::float3 _e237 = e;
    metal::float3 high_2 = (metal::float3(1.0) - metal::max(most_1, _e237)) / metal::min((4.0 * least_2) - metal::float3(4.0), metal::float3(-0.0001));
    metal::float3 lobes = metal::max(-(low_2), high_2);
    float _e261 = by;
    float lobe = metal::clamp(metal::max(lobes.x, metal::max(lobes.y, lobes.z)), -0.1875, 0.0) * _e261;
    metal::float3 _e267 = e;
    return refineOutput { metal::float4(((lobe * (((b_6 + d_5) + f_1) + h)) + _e267) / metal::float3((4.0 * lobe) + 1.0), 1.0) };
}
