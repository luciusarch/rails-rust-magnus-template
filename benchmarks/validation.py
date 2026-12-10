"""Validate the shipped RR-003 schema vocabulary and benchmark meaning."""

import datetime
import hashlib
import json
import math
import re
import struct
from pathlib import Path

import datasets
from environment import require_toolchains
from metrics import measurement_wall, statistics_for, summarize
from plan import HERE, key, matrix, schedule

SCHEMA = json.loads((HERE / "result.schema.json").read_text())
TYPES = {
    "object": (dict,), "array": (list,), "integer": (int,), "number": (int, float),
    "boolean": (bool,), "string": (str,), "null": (type(None),),
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def require_finite(value):
    if isinstance(value, dict):
        for item in value.values():
            require_finite(item)
    elif isinstance(value, list):
        for item in value:
            require_finite(item)
    elif type(value) is float:
        require(math.isfinite(value), "nonfinite JSON value")
    elif type(value) is int:
        require(abs(value) <= 9007199254740991, "unsafe JSON integer must use a decimal string")


def shape(value, schema, location="$"):
    if "$ref" in schema:
        shape(value, SCHEMA["$defs"][schema["$ref"].split("/")[-1]], location)
        return
    if "anyOf" in schema:
        for branch in schema["anyOf"]:
            try:
                shape(value, branch, location)
                return
            except ValueError:
                continue
        raise ValueError(f"{location}: did not match any allowed shape")
    if "enum" in schema:
        require(any(value == option and type(value) is type(option) for option in schema["enum"]),
                f"{location}: invalid enum")
    if "type" in schema:
        require(type(value) in TYPES[schema["type"]], f"{location}: expected {schema['type']}")
    if "minimum" in schema:
        require(value >= schema["minimum"], f"{location}: below minimum")
    if "maximum" in schema:
        require(value <= schema["maximum"], f"{location}: above maximum")
    if "pattern" in schema:
        require(re.fullmatch(schema["pattern"], value), f"{location}: invalid string format")
    if schema.get("format") == "date-time":
        date = datetime.datetime.fromisoformat(value)
        require(date.utcoffset() == datetime.timedelta(0), f"{location}: expected UTC")
    if schema.get("additionalProperties") is False:
        require(not value.keys() - schema["properties"].keys(), f"{location}: unexpected property")
    for required in schema.get("required", ()):
        require(required in value, f"{location}: missing {required}")
    for name, child in schema.get("properties", {}).items():
        if name in value:
            shape(value[name], child, f"{location}.{name}")
    if "items" in schema:
        for index, item in enumerate(value):
            shape(item, schema["items"], f"{location}[{index}]")


def load_json(path):
    def unique(pairs):
        result = dict(pairs)
        require(len(pairs) == len(result), "duplicate JSON key")
        return result

    return json.loads(Path(path).read_text(), object_pairs_hook=unique)


def validate_dataset(entry, seed, fixture_directory):
    size = entry["size"]
    require(entry["seed"] == str(seed) and entry["edge"] is None and entry["bounds"] == [-1000, 1000], "invalid campaign fixture")
    require(entry["id"] == f"v1-{seed}-{size}", "incorrect dataset ID")
    digest = hashlib.sha256()
    result = 0
    for value in datasets.values(seed, size):
        digest.update(struct.pack("<q", value))
        result += value ** 2
    require(entry["sha256"] == digest.hexdigest() and entry["reference_result"] == str(result), "fixture identity mismatch")
    if fixture_directory is not None:
        datasets.verify(fixture_directory / (entry["id"] + ".i64"), entry)


def validate_record(row, manifests, artifacts, complete):
    require(row["dataset_id"] in manifests, "missing dataset join")
    dataset = manifests[row["dataset_id"]]
    require(row["size"] == dataset["size"], "dataset size mismatch")
    implementation = row["implementation"]
    expected_build = {
        "ffi": "production", "gvl_held": "control", "gvl_released": "control",
        "ruby_api": "ruby", "ruby_kernel": "ruby", "rust_serial": "rust", "rust_rayon": "rust",
        "python_api": "python", "python_kernel": "python",
    }[implementation]
    require(row["build_id"] == expected_build and row["build_sha256"] == artifacts[expected_build]["sha256"], "invalid artifact join")
    require(row["instrumentation_scope"] == "worker clocks and process-lifetime wait4", "wrong instrumentation scope")
    require(row["process_group_id"] == row["pid"], "worker missing process-group identity")
    if row["status"] != "success":
        require(not complete and row["statistics"] is None and not row["successful_ops"], "failed worker included in successful aggregates")
        require(row["error"] or row["limitations"], "failed worker lacks a reason")
        require(row["status"] != "timeout" or row["termination"], "timeout lacks termination sequence")
        return
    require(row["exit_code"] == 0 and row["signal"] is None and not row["termination"] and not row["output_truncated"],
            "successful worker lifecycle mismatch")
    require(row["correctness"] is True and dataset["reference_result"] == row["result"], "wrong oracle result")
    require(row["effective_threads"] == row["requested_threads"] and row["worker_verification"], "unverified worker count")
    require(all(row[field] is not None for field in ("pid", "peak_rss_bytes", "user_cpu_ns", "system_cpu_ns", "process_wall_ns")),
            "missing lifetime resources")
    if expected_build in {"production", "control"}:
        require(row["binary_sha256"] == row["build_sha256"], "wrong loaded binary")
    if expected_build == "production":
        require(row["worker_verification"] == "linux-thread-delta-matched-to-rayon-control", "FFI thread attribution missing")
    scope = row["measurement_scope"]
    if scope == "cold":
        actual = row["warmup_ns"] if row["discard"] else row["samples_ns"]
        require(actual == [row["process_wall_ns"]] and "adapter_call_ns" in row, "cold sample must use launch-to-exit wall")
    else:
        multiplier = row["concurrent_callers"] if scope == "concurrent" else 1
        require(len(row["warmup_ns"]) == row["warmup_count"] * multiplier, "wrong warmup count")
    if scope == "concurrent":
        require(row["group_wall_ns"] is not None and row["group_id"] and row["concurrent_callers"] > 0
                and row["planned_calls"] % row["concurrent_callers"] == 0
                and max(row["samples_ns"], default=0) <= row["group_wall_ns"] <= row["process_wall_ns"],
                "invalid concurrent timing scope")
    else:
        require(row["group_wall_ns"] is None and row["group_id"] is None, "group accounting outside concurrent scope")
    count = 0 if row["discard"] else row["planned_calls"]
    require(len(row["samples_ns"]) == row["successful_ops"] == count, "wrong measured count")
    require(row["statistics"] == statistics_for(row["samples_ns"], measurement_wall(row), row["size"]), "invalid process statistics")


def validate(result, fixture_dir=None):
    require_finite(result)
    shape(result, SCHEMA)
    complete = result["status"] == "complete"
    require(not complete or not result["git_dirty"] and not result["exploratory"], "official campaign must be clean and unfiltered")
    environment = result["environment"]
    require_toolchains(environment, local=result["profile"] == "standard")
    require(environment["resources"] == {"backend": "Linux wait4", "rss_input_unit": "KiB", "cpu_precision_ns": 1000},
            "invalid resource accounting units")
    require(environment["clocks"] == {"ruby": "CLOCK_MONOTONIC/ns", "python": "perf_counter_ns",
                                       "rust": "Instant/as_nanos", "parent": "monotonic_ns"}, "invalid clock units")
    require(len(set(environment["affinity"])) == environment["available_cpus"], "invalid CPU availability")
    seed = int(result["seed"])
    require(seed <= datasets.MASK, "seed exceeds u64")
    limits, cells = matrix(result["profile"])
    if result["exploratory"]:
        require(1 <= result["limits"]["repetitions"] <= limits["repetitions"], "invalid exploratory repetition count")
        limits["repetitions"] = result["limits"]["repetitions"]
    require(result["limits"] == limits, "profile limits differ from the shipped plan")
    keys = {key(cell) for cell in cells}
    recorded_keys = [key(cell) for cell in result["plan"]]
    require(len(set(recorded_keys)) == len(recorded_keys) and set(recorded_keys) <= keys, "invalid profile configurations")
    require(result["exploratory"] or recorded_keys == [key(cell) for cell in cells], "official profile missing configuration")
    expected = list(schedule(limits, result["plan"], seed))
    records = result["records"]
    require(len(records) <= len(expected) and (not complete or len(records) == len(expected)), "wrong profile process count")
    require(0 < result["timing"]["subprocess_timeout_seconds"] <= 60, "invalid subprocess budget")
    require(not complete or result["timing"]["campaign_ns"] is not None
            and result["timing"]["campaign_ns"] <= limits["budget_seconds"] * 10**9, "campaign deadline exceeded")

    build = result["builds"]
    require(build["source_sha"] == result["source_sha"] and build["git_dirty"] == result["git_dirty"], "build revision mismatch")
    artifacts = build["artifacts"]
    for name, artifact in artifacts.items():
        require(artifact["features"] == (["rr003-bench"] if name in {"control", "rust"} else []), "build feature leak")
    require(artifacts["production"]["sha256"] != artifacts["control"]["sha256"], "production and control share binary identity")
    manifests = {item["id"]: item for item in result["datasets"]}
    require(len(manifests) == len(result["datasets"]) and
            {item["size"] for item in manifests.values()} == {cell["size"] for cell in result["plan"]}, "invalid dataset coverage")
    for entry in manifests.values():
        validate_dataset(entry, seed, fixture_dir)
    diagnostics = result["calibration"]
    require(len(diagnostics) <= 1, "unexpected calibration records")
    all_rows = diagnostics + records
    ids = [row["process_id"] for row in all_rows]
    require(len(ids) == len(set(ids)), "duplicate process IDs")
    groups = [row["group_id"] for row in all_rows if row["group_id"] is not None]
    require(len(groups) == len(set(groups)), "duplicate group IDs")
    for order, (row, plan) in enumerate(zip(records, expected), 1):
        cell, repetition, discard, warmups, calls = plan
        require((key(row), row["process_repetition"], row["discard"], row["warmup_count"], row["planned_calls"], row["order"])
                == (key(cell), repetition, discard, warmups, calls, order), "process does not match scheduled configuration")
        validate_record(row, manifests, artifacts, complete)
    for row in diagnostics:
        require(row["order"] == 0 and row["build_id"] == "control" and row["requested_threads"] == 1,
                "invalid calibration")
        validate_record(row, manifests, artifacts, False)
    controls = {(row["requested_threads"], tuple(row["new_thread_names"])) for row in all_rows
                if row["build_id"] == "control" and row["status"] == "success"
                and len(row["new_thread_names"]) == row["effective_threads"]}
    for row in records:
        if row["build_id"] == "production" and row["status"] == "success":
            require((row["requested_threads"], tuple(row["new_thread_names"])) in controls,
                    "production Linux inventory does not match a known Rayon control")
    require(result["summaries"] == summarize(records), "pooled summaries do not match successful raw observations")
