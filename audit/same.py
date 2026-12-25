"""Compares two builds of an app: same.py PUBLISHED OURS. Says where they differ once the signature and the build's own number (UUID) are set aside."""
import hashlib, pathlib, plistlib, struct, sys
a, b = map(pathlib.Path, sys.argv[1:3])

def slices(data):
    if struct.unpack(">I", data[:4])[0] != 0xCAFEBABE: return {"one": data}
    count = struct.unpack(">I", data[4:8])[0]
    found = [struct.unpack(">5I", data[8 + 20 * i:28 + 20 * i]) for i in range(count)]
    return {hex(kind): data[at:at + size] for kind, _, at, size, _ in found}

def bare(data):
    """Without the signature, and with the UUID blanked."""
    data, at, end = bytearray(data), 32, len(data)
    for _ in range(struct.unpack("<I", data[16:20])[0]):
        command, size = struct.unpack("<2I", data[at:at + 8])
        if command == 0x1B: data[at + 8:at + 24] = bytes(16)
        if command == 0x1D: end = struct.unpack("<I", data[at + 8:at + 12])[0]
        at += size
    return bytes(data[:end])

one, two = (slices((p / "Contents/MacOS/DuoLoader").read_bytes()) for p in (a, b))
for kind in one:
    x, y = bare(one[kind]), bare(two[kind])
    apart = sum(p != q for p, q in zip(x, y)) + abs(len(x) - len(y))
    print(f"program code for {kind}: {len(x)} and {len(y)} bytes, {apart} different", hashlib.sha256(x).hexdigest()[:16], hashlib.sha256(y).hexdigest()[:16])
    shown = 0
    for i in range(0, min(len(x), len(y)), 64):
        if x[i:i + 64] != y[i:i + 64] and shown < 8: shown += 1; print("   at", i, x[i:i + 64], y[i:i + 64])
x, y = (plistlib.loads((p / "Contents/Info.plist").read_bytes()) for p in (a, b))
print("Info.plist differs in:", [k for k in x.keys() | y.keys() if x.get(k) != y.get(k)])
