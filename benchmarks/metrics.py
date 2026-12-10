"""Descriptive statistics for successful requests and separate process replicates."""

import math
import statistics
from collections import defaultdict

from plan import key


def quantile(ordered, probability):
    position = (len(ordered) - 1) * probability
    lower, upper = math.floor(position), math.ceil(position)
    return ordered[lower] + (ordered[upper] - ordered[lower]) * (position - lower)


def statistics_for(samples, wall_ns, size):
    if any(type(value) is not int or value < 0 for value in samples) or wall_ns < 0:
        raise ValueError("invalid duration")
    if not samples:
        return None
    ordered = sorted(samples)
    mean = statistics.mean(samples)
    sd = statistics.stdev(samples) if len(samples) > 1 else None
    cv = sd / mean if sd is not None and mean else None
    throughput = len(samples) * 1e9 / wall_ns if wall_ns else None
    return {
        "count": len(samples), "min_ns": ordered[0], "max_ns": ordered[-1], "mean_ns": mean,
        "median_ns": quantile(ordered, .5), "p95_ns": quantile(ordered, .95),
        "sd_ns": sd, "cv": cv, "unstable": cv > .1 if cv is not None else None,
        "ops_per_second": throughput, "elements_per_second": throughput * size if throughput is not None else None,
        "limitations": (["sample SD requires two observations"] if sd is None else [])
        + (["throughput requires positive wall duration"] if not wall_ns else [])
        + (["CV requires positive mean"] if not mean else []),
    }


def measurement_wall(record):
    return record["group_wall_ns"] if record["group_wall_ns"] is not None else sum(record["samples_ns"])


def summarize(records):
    cells = defaultdict(list)
    for record in records:
        cells[key(record)].append(record)
    rows = []
    for cell, observations in sorted(cells.items()):
        measured = [row for row in observations if not row["discard"]]
        successes = [row for row in measured if row["status"] == "success"]
        samples = [sample for row in successes for sample in row["samples_ns"]]
        medians = [row["statistics"]["median_ns"] for row in successes]
        rows.append({
            **dict(zip(("implementation", "measurement_scope", "size", "requested_threads", "concurrent_callers"), cell)),
            "processes": len(successes), "failed_processes": len(measured) - len(successes),
            "statistics": statistics_for(samples, sum(map(measurement_wall, successes)), cell[2]),
            "process_medians_ns": medians,
            "process_median_range_ns": [min(medians), max(medians)] if medians else None,
            "peak_rss_bytes": max((row["peak_rss_bytes"] for row in successes), default=None),
            "user_cpu_ns": sum(row["user_cpu_ns"] for row in successes) if successes else None,
            "system_cpu_ns": sum(row["system_cpu_ns"] for row in successes) if successes else None,
        })
    return rows
