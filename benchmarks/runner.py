"""Run serial benchmark subprocesses and preserve auditable campaign records."""

import argparse
import datetime
import fcntl
import json
import os
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

import builds
import datasets
from environment import capacity, inventory, require_toolchains
from metrics import measurement_wall, statistics_for, summarize
from plan import CONCURRENT, PRINCIPAL, key, matrix, schedule
from processes import launch


def atomic_json(path, content):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as stream:
        json.dump(content, stream, indent=2, allow_nan=False)
        stream.write("\n")
        temporary = Path(stream.name)
    temporary.replace(path)


def worker_record(cell, metadata, path, build_directory, manifest, repetition,
                  discard, warmups, samples, timeout, order):
    record = {
        **cell, "dataset_id": metadata["id"], "process_id": f"worker-{order:04d}",
        "process_repetition": repetition, "discard": discard, "order": order,
        "warmup_count": warmups, "planned_calls": samples, "warmup_ns": [], "samples_ns": [],
        "operations_per_sample": 1, "successful_ops": 0, "group_wall_ns": None,
        "statistics": None, "correctness": None, "result": None, "gc": None,
        "effective_threads": None, "worker_verification": None, "new_thread_names": [],
        "status": "not-run", "limitations": [], "error": None,
        "pid": None, "process_group_id": None, "process_wall_ns": None, "exit_code": None,
        "signal": None, "termination": [], "peak_rss_bytes": None, "user_cpu_ns": None,
        "system_cpu_ns": None, "stderr": "", "output_truncated": False, "binary_sha256": None,
        "instrumentation_scope": "worker clocks and process-lifetime wait4",
        "group_id": f"worker-{order:04d}-measured" if cell["measurement_scope"] == "concurrent" else None,
    }
    identity, argv = builds.worker(build_directory, cell, path, metadata["reference_result"], warmups, samples)
    record["build_id"] = identity
    record["build_sha256"] = manifest["artifacts"][identity]["sha256"]
    if timeout <= 0:
        record["limitations"].append("campaign deadline reached before launch")
        return record
    environment = {**os.environ, "RAYON_NUM_THREADS": str(cell["requested_threads"]),
                   "RR003_CONCURRENT": str(int(cell["measurement_scope"] == "concurrent"))}
    environment.pop("RR003_PROFILE_SECONDS", None)
    try:
        outcome = launch(argv, environment, timeout)
        stdout = outcome.pop("stdout")
        record.update(outcome)
        # Remove machine-specific checkout roots from retained diagnostic output.
        record["stderr"] = record["stderr"].replace(str(builds.ROOT), "<checkout>").replace(str(Path.home()), "<home>")
        if record["termination"]:
            record["status"] = "timeout"
            raise ValueError("worker deadline exceeded")
        if record["exit_code"] != 0 or record["output_truncated"]:
            raise ValueError("worker failed or exceeded capture limit")
        payload = json.loads(stdout)
        for name in ("warmup_ns", "samples_ns", "result", "group_wall_ns", "effective_threads",
                     "worker_verification", "gc", "new_thread_names", "binary_sha256"):
            if name in payload:
                record[name] = payload[name]
        if identity in {"production", "control"} and record["binary_sha256"] != record["build_sha256"]:
            raise ValueError("loaded extension is not the expected build")
        expected_warmups = warmups * cell["concurrent_callers"] if cell["measurement_scope"] == "concurrent" else warmups
        if len(record["warmup_ns"]) != expected_warmups or len(record["samples_ns"]) != samples:
            raise ValueError("wrong worker observation count")
        record["correctness"] = record["result"] == metadata["reference_result"]
        if not record["correctness"]:
            raise ValueError("worker result disagrees with oracle")
        if record["effective_threads"] != cell["requested_threads"]:
            raise ValueError("effective worker count missing or different from requested")
        if cell["measurement_scope"] == "cold":
            record["adapter_call_ns"] = record["samples_ns"][0]
            record["samples_ns"] = [] if discard else [record["process_wall_ns"]]
            record["warmup_ns"] = [record["process_wall_ns"]] if discard else []
        if not discard:
            record["statistics"] = statistics_for(record["samples_ns"], measurement_wall(record), cell["size"])
            record["successful_ops"] = samples
        record["status"] = "success"
    except (OSError, ValueError, TypeError, KeyError) as error:
        if record["status"] != "timeout":
            record["status"] = "error"
        record["statistics"] = None
        record["successful_ops"] = 0
        record["error"] = str(error).replace(str(builds.ROOT), "<checkout>").replace(str(Path.home()), "<home>")
    return record


def confirm_ffi(records):
    # Compare the Linux thread delta with locally measured controls whose
    # Rayon count is known via the API. Caller threads have joined at capture.
    controls = {(row["requested_threads"], tuple(row["new_thread_names"])) for row in records
                if row["build_id"] == "control" and row["status"] == "success"
                and row["effective_threads"] == len(row["new_thread_names"])}
    # Production and control may inherit different thread names; require the
    # actual name inventory to agree as well as both independent counts.
    for row in records:
        if row["build_id"] != "production" or row["status"] != "success":
            continue
        signature = (row["requested_threads"], tuple(row["new_thread_names"]))
        if signature in controls:
            row["worker_verification"] = "linux-thread-delta-matched-to-rayon-control"
        else:
            row["effective_threads"] = None
            row["status"] = "unsupported"
            row["statistics"] = None
            row["successful_ops"] = 0
            row["limitations"].append("Linux thread delta lacks matching known-size control")


def calibration(build_directory, files, manifest, timeout, index):
    keys = sorted(files)
    size = 10000 if 10000 in files else keys[0]
    path, metadata = files[size]
    cell = {"implementation": "gvl_held", "measurement_scope": "ffi", "size": size,
            "requested_threads": 1, "concurrent_callers": 1}
    return worker_record(cell, metadata, path, build_directory, manifest, 0, False, 0, 1, timeout, index)


def filter_cells(args, specification, cells):
    filters = {
        "implementation": args.implementation, "measurement_scope": args.family,
        "size": args.sizes, "requested_threads": args.rayon_workers, "concurrent_callers": args.callers,
    }
    selected = [cell for cell in cells if all(values is None or cell[name] in values for name, values in filters.items())]
    if not selected or any(values is not None and set(values) - {cell[name] for cell in selected}
                           for name, values in filters.items()):
        raise ValueError("filter selects an incompatible or absent profile configuration")
    exploratory = any(value is not None for value in (*filters.values(), args.repetitions, args.timeout))
    if args.repetitions is not None:
        if not 1 <= args.repetitions <= specification["repetitions"] or not any(cell["measurement_scope"] != "cold" for cell in selected):
            raise ValueError("repetitions outside warm profile bounds")
        specification["repetitions"] = args.repetitions
    return selected, exploratory


def run(args):
    from validation import validate
    from reporting import render

    setup_start = time.monotonic_ns()
    specification, cells = matrix(args.profile)
    cells, exploratory = filter_cells(args, specification, cells)
    revision, dirty = builds.source()
    if dirty and not exploratory:
        raise ValueError("official campaign requires a clean source revision")
    environment = inventory()
    require_toolchains(environment, local=args.profile == "standard")
    build_directory = args.control_dir.resolve()
    manifest = builds.checked(build_directory)
    directory = args.output_dir.resolve()
    directory.mkdir(parents=True, exist_ok=True)
    target = directory / "benchmark-results.json"
    if target.exists():
        raise ValueError("use a new output directory to preserve previous evidence")
    fixtures = directory / "fixtures"
    fixtures.mkdir(exist_ok=True)
    max_size = max(cell["size"] for cell in cells)
    max_callers = max(cell["concurrent_callers"] for cell in cells)
    # Conservative estimate for boxed values, copies, adapters and runtime reserve.
    reserve = 128 * 1024**2 + max_size * (128 + 24 * max_callers)
    if capacity()[2] < reserve:
        raise ValueError(f"available memory is below estimated {reserve} byte reserve")
    files = {size: datasets.fixture(fixtures, args.seed, size) for size in sorted({cell["size"] for cell in cells})}
    for path, metadata in files.values():
        datasets.verify(path, metadata)
    result = {
        "schema_version": "1.0.0", "run_id": str(uuid.uuid4()), "timestamp_utc": datetime.datetime.now(datetime.UTC).isoformat(),
        "source_sha": revision, "git_dirty": dirty, "profile": args.profile, "seed": str(args.seed),
        "exploratory": exploratory, "status": "partial", "environment": environment, "builds": manifest,
        "datasets": [metadata for _, metadata in files.values()], "records": [], "calibration": [],
        "plan": [dict(cell) for cell in cells], "limits": specification,
        "timing": {"setup_ns": time.monotonic_ns() - setup_start, "campaign_ns": None, "report_ns": None,
                   "subprocess_timeout_seconds": args.timeout or 60, "capacity_reserve_bytes": reserve},
        "summaries": [],
    }
    atomic_json(directory / "dataset-manifest.json", result["datasets"])
    atomic_json(target, result)
    budget = specification["budget_seconds"]

    # Independent diagnostic call never contributes a measured campaign record.
    if any(cell["implementation"] == "ffi" for cell in cells):
        calibration_record = calibration(build_directory, files, manifest, args.timeout or 60, 0)
        result["calibration"].append(calibration_record)
        atomic_json(target, result)
    result["timing"]["setup_ns"] = time.monotonic_ns() - setup_start
    start = time.monotonic_ns()

    def remaining_timeout():
        return min(args.timeout or 60, budget - (time.monotonic_ns() - start) / 1e9)

    # Keep each completed worker independently recoverable even if the
    # parent is interrupted between campaign snapshots.
    journal = directory / "records"
    journal.mkdir(exist_ok=True)
    interrupted = False
    try:
        for order, task in enumerate(schedule(specification, cells, args.seed), 1):
            cell, repetition, discard, warmups, samples = task
            path, metadata = files[cell["size"]]
            record = worker_record(cell, metadata, path, build_directory, manifest, repetition,
                                   discard, warmups, samples, remaining_timeout(), order)
            atomic_json(journal / (record["process_id"] + ".json"), record)
            result["records"].append(record)
    except KeyboardInterrupt:
        interrupted = True
    result["timing"]["campaign_ns"] = time.monotonic_ns() - start
    confirm_ffi(result["records"] + result["calibration"])
    result["summaries"] = summarize(result["records"])
    if (not interrupted and not exploratory and result["timing"]["campaign_ns"] <= budget * 10**9
            and all(row["status"] == "success" for row in result["records"])):
        result["status"] = "complete"
    atomic_json(target, result)
    validate(result, fixture_dir=fixtures)
    report_start = time.monotonic_ns()
    render(result, directory)
    result["timing"]["report_ns"] = time.monotonic_ns() - report_start
    atomic_json(target, result)
    print(f"{result['status']}: {len(cells)} configurations, {len(result['records'])} workers; {target}")
    return 0 if result["status"] == "complete" or exploratory and not interrupted and all(
        row["status"] == "success" for row in result["records"]) else 1


def unsigned(value):
    if not value.isascii() or not value.isdecimal() or not 0 <= int(value) <= datasets.MASK:
        raise argparse.ArgumentTypeError("expected unsigned 64-bit integer")
    return int(value)


def parser():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    commands.add_parser("capabilities")
    build = commands.add_parser("build-control")
    build.add_argument("--output-dir", type=Path, required=True)
    campaign = commands.add_parser("run")
    campaign.add_argument("--profile", choices=("smoke", "standard"), required=True)
    campaign.add_argument("--output-dir", type=Path, required=True)
    campaign.add_argument("--control-dir", type=Path, default=Path("tmp/rr003/control"))
    campaign.add_argument("--implementation", nargs="+", choices=sorted({item[0] for item in PRINCIPAL} | set(CONCURRENT)))
    campaign.add_argument("--family", nargs="+", choices=("kernel", "api", "ffi", "concurrent", "cold"))
    for option in ("sizes", "rayon-workers", "callers"):
        campaign.add_argument("--" + option, type=int, nargs="+")
    campaign.add_argument("--seed", type=unsigned, default=424242)
    campaign.add_argument("--repetitions", type=int)
    campaign.add_argument("--timeout", type=float, choices=None)
    for name in ("validate", "report"):
        item = commands.add_parser(name)
        item.add_argument("--input", type=Path, required=True)
        if name == "report":
            item.add_argument("--output-dir", type=Path, required=True)
    return cli


def main():
    from reporting import assert_csv, render
    from validation import load_json, validate

    cli = parser()
    args = cli.parse_args()
    try:
        if args.command == "capabilities":
            print(json.dumps(inventory(), indent=2))
        elif args.command in {"build-control", "run"}:
            if args.command == "run" and args.timeout is not None and not 0 < args.timeout <= 60:
                raise ValueError("timeout must be positive and at most 60 seconds")
            # A single cooperative lock covers compilation and campaigns.
            root = builds.ROOT / "ext/rust_core/target"
            root.mkdir(parents=True, exist_ok=True)
            with (root / "campaign.lock").open("a") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                if args.command == "build-control":
                    require_toolchains(inventory())
                    builds.build(args.output_dir.resolve())
                else:
                    return run(args)
        else:
            result = load_json(args.input)
            fixtures = args.input.parent / "fixtures"
            validate(result, fixture_dir=fixtures if fixtures.is_dir() else None)
            if args.command == "report":
                render(result, args.output_dir)
            else:
                summary = args.input.parent / "benchmark-summary.csv"
                if summary.exists():
                    assert_csv(result, summary)
                print(f"validated {result['status']} {result['profile']} evidence")
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        cli.exit(1, f"{error}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
