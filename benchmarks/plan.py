"""Finite campaign matrix. Repetitions count independent processes."""

import json
import random
from pathlib import Path

HERE = Path(__file__).resolve().parent
PRINCIPAL = (
    ("ruby_kernel", "kernel"), ("python_kernel", "kernel"),
    ("rust_serial", "kernel"), ("rust_rayon", "kernel"),
    ("ruby_api", "api"), ("python_api", "api"), ("ffi", "ffi"),
)
COLD = ("ruby_api", "python_api", "rust_serial", "rust_rayon", "ffi")
CONCURRENT = ("ruby_api", "ffi", "gvl_held", "gvl_released")


def configuration(implementation, scope, size, threads, callers):
    return {
        "implementation": implementation, "measurement_scope": scope, "size": size,
        "requested_threads": threads, "concurrent_callers": callers,
    }


def key(cell):
    return tuple(cell[name] for name in
                 ("implementation", "measurement_scope", "size", "requested_threads", "concurrent_callers"))


def matrix(profile):
    specification = json.loads((HERE / "profiles" / f"{profile}.json").read_text())
    cells = [configuration(implementation, scope, size, 1, 1)
             for size in specification["sizes"] for implementation, scope in PRINCIPAL]
    cells += [configuration("rust_rayon", "kernel", size, threads, 1)
              for size in specification["scaling_sizes"] for threads in specification["scaling_workers"]]
    cells += [configuration(implementation, "concurrent", size, 1 if implementation == "ruby_api" else 2, callers)
              for size in specification["concurrent_sizes"] for callers in specification["callers"]
              for implementation in CONCURRENT]
    cells += [configuration(implementation, "cold", 10000, 1, 1) for implementation in COLD]
    return specification, cells


def schedule(specification, cells, seed):
    randomizer = random.Random(seed)
    warm = [cell for cell in cells if cell["measurement_scope"] != "cold"]
    cold = [cell for cell in cells if cell["measurement_scope"] == "cold"]
    pairs = {key(cell)[1:]: cell for cell in warm if cell["implementation"] == "gvl_released"}
    blocks = []
    for cell in warm:
        implementation = cell["implementation"]
        pair_key = key(cell)[1:]
        if implementation == "gvl_released" and any(
            other["implementation"] == "gvl_held" and key(other)[1:] == pair_key for other in warm
        ):
            continue
        pair = pairs.get(pair_key) if implementation == "gvl_held" else None
        blocks.append([cell, pair] if pair else [cell])
    orientations = {key(block[0]): randomizer.randrange(2) for block in blocks if len(block) == 2}
    for repetition in range(specification["repetitions"]):
        randomizer.shuffle(blocks)
        for block in blocks:
            reverse = (orientations.get(key(block[0]), 0) + repetition) % 2
            for cell in reversed(block) if reverse else block:
                concurrent = cell["measurement_scope"] == "concurrent"
                count = specification["concurrent_samples" if concurrent else "samples"]
                yield cell, repetition, False, specification["warmups"], count
    for repetition in range(specification["cold_warmups"] + specification["cold_samples"]):
        randomizer.shuffle(cold)
        discard = repetition < specification["cold_warmups"]
        for cell in cold:
            yield cell, repetition, discard, 0, 1
