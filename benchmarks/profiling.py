"""Dedicated, bounded WSL profiling. No record is a primary latency observation."""

import argparse
import fcntl
import json
import os
import pstats
import shutil
import sys
import time
from pathlib import Path

import builds
import datasets
from environment import inventory, require_toolchains
from plan import configuration
from processes import launch
from runner import atomic_json, unsigned


def proc_sample(pid, elapsed):
    try:
        stat = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        status = Path(f"/proc/{pid}/status").read_text().splitlines()
        rss = next(int(line.split()[1]) * 1024 for line in status if line.startswith("VmRSS:"))
        return {"elapsed_ns": elapsed, "user_ticks": int(stat[11]), "system_ticks": int(stat[12]), "rss_bytes": rss}
    except (OSError, StopIteration, ValueError, IndexError):
        return None


def python_summaries(profile, output):
    stats = pstats.Stats(str(profile))
    rows = []
    for (path, line, label), (primitive, total, self_time, cumulative, _) in stats.stats.items():
        rows.append({"file": Path(path).name, "line": line, "function": label, "calls": total,
                     "primitive_calls": primitive, "self_seconds": self_time, "cumulative_seconds": cumulative})
    for key in ("cumulative_seconds", "self_seconds"):
        atomic_json(output / f"python-{key}.json", sorted(rows, key=lambda row: row[key], reverse=True))


def profile(output, build_directory, size, seed):
    metadata = inventory()
    require_toolchains(metadata, local=True)
    build = builds.checked(build_directory)
    if build["git_dirty"]:
        raise ValueError("profiling requires a clean source revision")
    output.mkdir(parents=True, exist_ok=True)
    result_path = output / "profiling-results.json"
    if result_path.exists():
        raise ValueError("use a new profiling output directory")
    path, fixture = datasets.fixture(output, seed, size)
    datasets.verify(path, fixture)
    result = {
        "source_sha": build["source_sha"], "environment": metadata, "dataset": fixture,
        "profile_seconds_per_worker": 3, "proc_interval_ns": 25_000_000,
        "clock_ticks_per_second": os.sysconf("SC_CLK_TCK"), "workers": [],
        "perf": {"status": "unsupported", "reason": "perf not on PATH"},
        "gnu_time": {"status": "unsupported", "reason": "GNU time not available"},
    }
    start = time.monotonic_ns()
    environment = {**os.environ, "RR003_PROFILE_SECONDS": "3", "RR003_CONCURRENT": "0"}
    for implementation, threads in (
        ("python_api", 1), ("ruby_api", 1), ("rust_serial", 1), ("rust_rayon", 2), ("ffi", 2)
    ):
        cell = configuration(implementation, "api", size, threads, 1)
        identity, argv = builds.worker(build_directory, cell, path, fixture["reference_result"], 0, 1)
        worker_environment = {**environment, "RAYON_NUM_THREADS": str(threads)}
        if implementation == "python_api":
            destination = output / "python.cprofile"
            argv[1:1] = ["-m", "cProfile", "-o", str(destination)]
        series = []
        last = -result["proc_interval_ns"]

        def observe(pid, elapsed):
            nonlocal last
            if elapsed - last >= result["proc_interval_ns"]:
                last = elapsed
                observation = proc_sample(pid, elapsed)
                if observation:
                    series.append(observation)

        capture = launch(argv, worker_environment, 15, observe)
        stdout = capture.pop("stdout")
        try:
            data = json.loads(stdout)
            correct = data["result"] == fixture["reference_result"] and data["operations"] > 0
        except (ValueError, KeyError, TypeError):
            data, correct = None, False
        capture["stderr"] = capture["stderr"].replace(str(builds.ROOT), "<checkout>").replace(str(Path.home()), "<home>")
        result["workers"].append({"implementation": implementation, "threads": threads,
                                  "build_sha256": build["artifacts"][identity]["sha256"],
                                  "status": "success" if capture["exit_code"] == 0 and not capture["termination"] and correct and series else "error",
                                  "worker": data, "lifetime": capture, "proc": series})
        atomic_json(result_path, result)
        if implementation == "python_api" and destination.exists() and correct:
            python_summaries(destination, output)
    cell = configuration("rust_serial", "kernel", size, 1, 1)
    _, argv = builds.worker(build_directory, cell, path, fixture["reference_result"], 0, 1)
    if shutil.which("perf"):
        prefix = ["perf", "stat", "-e", "task-clock,cycles,instructions", "--"]
        probe = launch([*prefix, "true"], environment, 5)
        if probe["exit_code"] == 0:
            observation = launch([*prefix, *argv], environment, 15)
            result["perf"] = {"status": "success" if observation["exit_code"] == 0 else "error",
                              "stderr": observation["stderr"]}
        else:
            result["perf"] = {"status": "unsupported", "reason": probe["stderr"]}
    if Path("/usr/bin/time").is_file():
        probe = launch(["/usr/bin/time", "--version"], environment, 5)
        if "GNU" in probe["stdout"]:
            observation = launch(["/usr/bin/time", "-f", "user_s=%U system_s=%S rss_KiB=%M", *argv], environment, 15)
            result["gnu_time"] = {"status": "success" if observation["exit_code"] == 0 else "error",
                                  "independent_run": observation["stderr"]}
    result["profiling_wall_ns"] = time.monotonic_ns() - start
    atomic_json(result_path, result)
    captures = [item for item in output.iterdir() if item.is_file() and item != path and item.name != "capture-hashes.json"]
    atomic_json(output / "capture-hashes.json", {item.name: builds.sha256(item) for item in captures})
    return int(any(item["status"] != "success" for item in result["workers"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--size", type=int, choices=(100000,), required=True)
    parser.add_argument("--seed", type=unsigned, default=424242)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--control-dir", type=Path, default=Path("tmp/rr003/control"))
    args = parser.parse_args()
    lock_directory = builds.ROOT / "ext/rust_core/target"
    lock_directory.mkdir(parents=True, exist_ok=True)
    try:
        with (lock_directory / "campaign.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return profile(args.output_dir.resolve(), args.control_dir.resolve(), args.size, args.seed)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    sys.exit(main())
