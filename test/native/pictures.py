# pictures.py OLD NEW NEW_WITHOUT_LOADS SMALL.png, or drawn PICTURE : are they the same, and is there anything on them?
import struct, sys, zlib
W, H, S = 1440, 900, 4
if sys.argv[1] == "drawn":  # a real frame has thousands of colours; black, or leftovers of a virtual chip, have a few
    c = open(sys.argv[2], "rb").read()[-W * H * 3:]
    sys.exit(len({c[i:i + 3] for i in range(0, len(c), 3 * 97)}) < 200)
a, b, c = (open(p, "rb").read()[-W * H * 3:] for p in sys.argv[1:4])
for name, q in (("new", b), ("new without needless loads", c)):
    d = [abs(x - y) for x, y in zip(a, q)]
    print(name + ": largest difference from the old picture", max(d), "of 255; bytes that differ:", sum(1 for x in d if x))
if len(set(c[::997])) < 8:
    print("NOTHING WAS DRAWN, so this comparison proves nothing. The engine needs Metal 3, which this Mac may lack: see probe.mm.")
print("brightness", round(sum(c) / len(c), 1), "colours", len({c[i:i + 3] for i in range(0, len(c), 3 * 97)}))
rows = b"".join(b"\0" + b"".join(c[(y * W + x) * 3:(y * W + x) * 3 + 3] for x in range(0, W, S)) for y in range(0, H, S))
part = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(sys.argv[4], "wb").write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", W // S, H // S, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(rows, 9)) + part(b"IEND", b""))
