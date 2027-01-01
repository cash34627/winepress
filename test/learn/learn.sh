#!/bin/bash
# test/learn/learn.sh FOLDER: makes overlay/src/filters.bin again.
# FOLDER/g holds grey pictures (.pgm). Winepress learned from the first 70 of Urban100 and the
# even numbers of BSD100 (both from github.com/jbhuang0604/SelfExSR), named u001 and b001.
# u071 to u100, and p… for drawn ones, are left out and used for the comparison. The pictures
# themselves are not part of Winepress.
# 30 % of them are softened a little first, as games do that smooth edges over time, and
# 50 % get some grain, so that the filters do not take grain for detail.
set -eu
here=$(cd "$(dirname "$0")" && pwd); cd "$1"
${CXX:-c++} -std=c++20 -O3 -march=native -ffast-math -pthread "$here/learn.cpp" -o learn
SOFT=30 NOISY=50 ./learn | tail -6
python3 - "$here/../../overlay/src/filters.bin" <<'P'
import array, struct, sys
w = array.array('f'); w.frombytes(open('w.bin', 'rb').read())
s = 32767 / max(abs(v) for v in w)
open(sys.argv[1], 'wb').write(struct.pack('<f', 1 / s) + array.array('h', [round(v * s) for v in w]).tobytes())
P
