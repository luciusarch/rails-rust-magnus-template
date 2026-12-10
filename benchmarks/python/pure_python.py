"""Checked Python adapter. Timing excludes fixture decoding and oracle comparison."""

import gc
import json
import os
import struct
import sys
from pathlib import Path
from time import perf_counter_ns

MAX = (1 << 63) - 1


def kernel(values):
    total = 0
    for value in values:
        square = value * value
        if square > MAX:
            raise OverflowError("multiplication")
        total += square
        if total > MAX:
            raise OverflowError("accumulation")
    return total


def api(values):
    if type(values) is not list:
        raise TypeError("expected list")
    for value in values:
        if type(value) is not int:
            raise TypeError("expected integer")
        if not -MAX - 1 <= value <= MAX:
            raise OverflowError("input outside i64")
    return kernel(values)


def main():
    mode, path, count, expected, warmups, samples = sys.argv[1:]
    data = Path(path).read_bytes()
    if len(data) != int(count) * 8:
        raise ValueError("fixture length mismatch")
    values = [value for (value,) in struct.iter_unpack("<q", data)]
    operation = {"python_kernel": kernel, "python_api": api}[mode]
    durations = []
    before = gc.get_stats()
    profile_seconds = os.environ.get("RR003_PROFILE_SECONDS")
    if profile_seconds:
        operations = 0
        deadline = perf_counter_ns() + int(profile_seconds) * 10**9
        while perf_counter_ns() < deadline:
            if str(operation(values)) != expected:
                raise ValueError("result differs from oracle")
            operations += 1
        print(json.dumps({"result": expected, "operations": operations,
                          "gc": {"before": before, "after": gc.get_stats()}}))
        return
    for _ in range(int(warmups) + int(samples)):
        start = perf_counter_ns()
        result = operation(values)
        duration = perf_counter_ns() - start
        if str(result) != expected:
            raise ValueError("result differs from oracle")
        durations.append(duration)
    print(json.dumps({
        "warmup_ns": durations[:int(warmups)], "samples_ns": durations[int(warmups):],
        "result": expected, "effective_threads": 1, "worker_verification": "serial",
        "group_wall_ns": None, "gc": {"before": before, "after": gc.get_stats()},
    }))


if __name__ == "__main__":
    main()
