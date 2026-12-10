"""Canonical SplitMix64 fixtures and an independent arithmetic oracle."""

import hashlib
import struct
from pathlib import Path

MASK = (1 << 64) - 1
I64_MAX = (1 << 63) - 1
ENCODING = "headerless little-endian signed i64 (two's complement)"
EDGES = {
    "empty": ([], "0"),
    "zeros": ([0, 0, 0], "0"),
    "known": ([1, 2, 3, 4], "30"),
    "signed": ([-3, 0, 4], "25"),
    "boundary": ([3037000499], "9223372030926249001"),
    "multiplication": ([3037000500], "multiplication"),
    "accumulation": ([2147483648, 2147483648], "accumulation"),
}


def values(seed, size):
    yield from (-1, 0, 1)[:size]
    state = seed
    for _ in range(max(0, size - 3)):
        state = (state + 0x9E3779B97F4A7C15) & MASK
        z = ((state ^ (state >> 30)) * 0xBF58476D1CE4E5B9) & MASK
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
        yield (z ^ (z >> 31)) % 2001 - 1000


def decode(data, size):
    if len(data) != size * 8:
        raise ValueError("fixture length mismatch")
    return (value for (value,) in struct.iter_unpack("<q", data))


def oracle(data, size):
    squares = (value ** 2 for value in decode(data, size))
    total = 0
    overflow = False
    for square in squares:
        overflow |= square > I64_MAX
        total += square
    if overflow:
        return "multiplication"
    return "accumulation" if total > I64_MAX else str(total)


def fixture(directory, seed, size, edge=None):
    name = f"v1-{seed}-{size}" if edge is None else f"edge-{edge}"
    path = Path(directory) / f"{name}.i64"
    data = b"".join(struct.pack("<q", value) for value in
                    (values(seed, size) if edge is None else EDGES[edge][0]))
    result = oracle(data, size)
    if edge is not None and result != EDGES[edge][1]:
        raise ValueError("golden fixture disagrees with oracle")
    path.write_bytes(data)
    return path, {
        "id": name, "generator_version": "1", "seed": str(seed) if edge is None else None,
        "size": size, "bounds": [-1000, 1000] if edge is None else None,
        "encoding": ENCODING, "sha256": hashlib.sha256(data).hexdigest(),
        "reference_result": result, "edge": edge,
    }


def verify(path, metadata):
    data = Path(path).read_bytes()
    if len(data) != metadata["size"] * 8:
        raise ValueError("fixture length mismatch")
    if hashlib.sha256(data).hexdigest() != metadata["sha256"]:
        raise ValueError("fixture digest mismatch")
    if oracle(data, metadata["size"]) != metadata["reference_result"]:
        raise ValueError("fixture oracle mismatch")
