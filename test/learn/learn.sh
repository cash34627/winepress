#!/bin/bash
# test/learn/learn.sh FOLDER: trains the upscaler's network and writes overlay/src/look.wgsl.
# Needs python3 with numpy, jax, optax and pillow. FOLDER holds the pictures, which are not part
# of Winepress: train.py says under "load" where it looks for which. They are Urban100 and
# BSD100 (github.com/jbhuang0604/SelfExSR); some of each are left out for the comparison.
# The first run learns freely, the second with numbers that fit into an instruction (fit.py).
set -eu
here=$(cd "$(dirname "$0")" && pwd); pics=$(cd "$1" && pwd); cd "$(mktemp -d)"
python3 "$here/train.py" h 8,8 "${SECONDS_EACH:-200}" relu 1.0 "$pics"
python3 "$here/fit.py" q 8,8 "${SECONDS_EACH:-200}" relu 1.0 h.pkl "$pics"
python3 "$here/emit.py" q.pkl > "$here/../../overlay/src/look.wgsl"
