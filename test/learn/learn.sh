#!/bin/bash
# test/learn/learn.sh FOLDER: trains the upscaler's two networks and writes
# overlay/src/look.wgsl and soft.wgsl.
# Needs python3 with numpy, jax, optax and pillow. FOLDER holds the pictures, which are not part
# of Winepress: train.py says under "load" where it looks for which. They are Urban100 and
# BSD100 (github.com/jbhuang0604/SelfExSR); some of each are left out for the comparison.
# The first run learns freely, the second with numbers that fit into an instruction: with
# others the M1 takes nearly twice as many instructions for the same network.
# "soft" learns from pictures that are as soft as what smooths its edges over time.
set -eu
here=$(cd "$(dirname "$0")" && pwd); pics=$(cd "$1" && pwd); cd "$(mktemp -d)"
python3 "$here/train.py" h 8,8 "${SECONDS_EACH:-200}" relu 1.0 "$pics"
python3 "$here/fit.py" q 8,8 "${SECONDS_EACH:-200}" relu 1.0 h.pkl "$pics"
python3 "$here/emit.py" q.pkl look fitted > "$here/../../overlay/src/look.wgsl"
export BLUR=.55,1.0 SOFT=1 POINT=0
python3 "$here/train.py" s 8,8 "${SECONDS_EACH:-900}" relu 1.0 "$pics"
FIT=1 INIT=s.pkl LR=6e-4 python3 "$here/train.py" f 8,8 "${SECONDS_EACH:-400}" relu 1.0 "$pics"
python3 "$here/emit.py" f.pkl soft fitted > "$here/../../overlay/src/soft.wgsl"
