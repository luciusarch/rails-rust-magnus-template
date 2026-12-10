"""Render CSV, a human report and scoped SVG panels from validated results."""

import csv
import html
import io
from collections import defaultdict
from pathlib import Path

SUBJECTS = {
    "median-latency": "Median latency (ns)", "p95-latency": "Request p95 (ns)",
    "throughput": "Throughput (operations/s)", "peak-rss": "Peak process RSS (bytes)",
    "rayon-speedup": "Rayon speedup versus one worker (ratio)",
    "rayon-efficiency": "Rayon speedup divided by workers (ratio)",
    "matched-gvl-throughput": "Matched GVL throughput (requests/s)",
    "ruby-api-ffi-crossover": "Ruby API / production FFI median (ratio)",
}


def csv_text(result):
    destination = io.StringIO(newline="")
    columns = [
        "implementation", "measurement_scope", "size", "requested_threads", "concurrent_callers",
        "processes", "failed_processes", "peak_rss_bytes", "user_cpu_ns", "system_cpu_ns", "count",
        "min_ns", "max_ns", "median_ns", "p95_ns", "mean_ns", "sd_ns", "cv", "unstable",
        "ops_per_second", "elements_per_second",
    ]
    writer = csv.DictWriter(destination, columns, lineterminator="\n")
    writer.writeheader()
    for row in result["summaries"]:
        merged = {**row, **(row["statistics"] or {})}
        writer.writerow({column: merged.get(column) for column in columns})
    return destination.getvalue()


def assert_csv(result, path):
    if Path(path).read_text() != csv_text(result):
        raise ValueError("CSV disagrees with validated JSON")


def points(result):
    rows = [row for row in result["summaries"] if row["statistics"]]
    by_key = {(row["implementation"], row["measurement_scope"], row["size"],
               row["requested_threads"], row["concurrent_callers"]): row for row in rows}
    output = defaultdict(list)
    for row in rows:
        implementation, scope = row["implementation"], row["measurement_scope"]
        size, workers, callers = row["size"], row["requested_threads"], row["concurrent_callers"]
        stats = row["statistics"]
        label = f"{implementation}, workers {workers}, callers {callers}"
        for subject, value in (
            ("median-latency", stats["median_ns"]), ("p95-latency", stats["p95_ns"]),
            ("throughput", stats["ops_per_second"]), ("peak-rss", row["peak_rss_bytes"]),
        ):
            if value is not None:
                output[subject].append((scope, label, size, value, stats["count"]))
        if scope == "concurrent" and implementation in {"gvl_held", "gvl_released"} and stats["ops_per_second"]:
            pair = "gvl_held" if implementation == "gvl_released" else "gvl_released"
            if (pair, scope, size, workers, callers) in by_key:
                output["matched-gvl-throughput"].append((f"{callers} callers", label, size, stats["ops_per_second"], stats["count"]))
        if scope == "kernel" and implementation == "rust_rayon":
            base = by_key.get((implementation, scope, size, 1, 1))
            if base and stats["median_ns"]:
                speedup = base["statistics"]["median_ns"] / stats["median_ns"]
                output["rayon-speedup"].append((scope, label, size, speedup, stats["count"]))
                output["rayon-efficiency"].append((scope, label, size, speedup / workers, stats["count"]))
        if scope == "api" and implementation == "ruby_api":
            ffi = by_key.get(("ffi", "ffi", size, 1, 1))
            if ffi and ffi["statistics"]["median_ns"]:
                ratio = stats["median_ns"] / ffi["statistics"]["median_ns"]
                label = "Ruby API / FFI (one caller)"
                if stats["unstable"] or ffi["statistics"]["unstable"]:
                    label += ", unstable"
                output["ruby-api-ffi-crossover"].append(("same-host API comparison", label, size, ratio, stats["count"]))
    return output


def svg(subject, rows, context):
    panels = defaultdict(list)
    for scope, *point in rows:
        panels[scope].append(point)
    if not panels:
        panels["No validated observations"] = []
    width, top = 1020, 78
    height = top + sum(max(125, 60 + 19 * len(panel)) for panel in panels.values())
    elements = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
        '<rect width="100%" height="100%" fill="#f8fafc"/>',
        '<g font-family="sans-serif" fill="#12243a">',
        f'<text x="24" y="31" font-size="23">{html.escape(SUBJECTS[subject])}</text>',
        f'<text x="24" y="55" font-size="12">{html.escape(context)}</text>',
    ]
    for name, panel in panels.items():
        elements.append(f'<text x="24" y="{top}" font-size="16">{html.escape(name)}</text>')
        maximum = max((point[2] for point in panel), default=1) or 1
        for index, (label, size, value, count) in enumerate(sorted(panel, key=lambda row: (row[1], row[0]))):
            y = top + 29 + index * 19
            bar_width = 390 * value / maximum
            elements.extend((
                f'<text x="24" y="{y}" font-size="11">{html.escape(label)} · n={size:,} · samples={count}</text>',
                f'<rect x="468" y="{y-11}" width="{bar_width:.3f}" height="12" fill="#227ca0"/>',
                f'<text x="870" y="{y}" font-size="11">{value:.5g}</text>',
            ))
        top += max(125, 60 + 19 * len(panel))
    return "\n".join(elements + ["</g>", "</svg>", ""])


def markdown(result, derived):
    environment = result["environment"]
    rows = result["summaries"]
    lines = [
        "# RR-003 benchmark report", "",
        f"**{result['profile'].title()} / {result['status']}** · `{result['source_sha']}`", "",
        f"{environment['os']}, {environment['architecture']}, {environment['cpu_model'] or 'unknown CPU'}.",
        "",
        "Only correct and attributed measured requests enter the tables. Warm-ups and failed workers remain in JSON.",
        "The p95 is descriptive. Concurrent requests share a process; process medians remain separate in the raw summaries.",
        "Missing configurations have no plotted point. Smoke sample sizes do not support strong p95 claims.",
        "",
        "| Adapter | Scope | Elements | Workers | Callers | Processes | Samples | Median ns | p95 ns | CV |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in rows:
        stats = row["statistics"]
        cv = stats["cv"] if stats else None
        values = [row[name] for name in ("implementation", "measurement_scope", "size", "requested_threads",
                                         "concurrent_callers", "processes")]
        values += [stats["count"], f"{stats['median_ns']:.1f}", f"{stats['p95_ns']:.1f}",
                   (f"{cv:.2%}" + (" unstable" if cv > .1 else "")) if cv is not None else "—"] if stats else ["—"] * 4
        lines.append("| " + " | ".join(map(str, values)) + " |")
    lines += ["", "## Comparisons", ""]
    crossover = sorted(derived["ruby-api-ffi-crossover"], key=lambda row: row[2])
    for _, label, size, ratio, _ in crossover:
        lines.append(f"- {size:,} elements · {ratio:.4g}× · {label}")
    crossings = [(left[2], right[2]) for left, right in zip(crossover, crossover[1:])
                 if (left[3] - 1) * (right[3] - 1) < 0]
    lines.append(f"- Observed adjacent sign-change brackets: {crossings or 'none'}."
                 if crossover else "- Crossover data unavailable.")
    if any("unstable" in item[1] for item in crossover):
        lines.append("- Variability makes crossover conclusions inconclusive.")
    serial = {row["size"]: row["statistics"]["median_ns"] for row in rows
              if row["implementation"] == "rust_serial" and row["measurement_scope"] == "kernel" and row["statistics"]}
    for row in rows:
        stats = row["statistics"]
        if row["implementation"] == "rust_rayon" and row["requested_threads"] == 1 and stats and stats["median_ns"] and row["size"] in serial and row["measurement_scope"] == "kernel":
            ratio = serial[row["size"]] / stats["median_ns"]
            lines.append(f"- {row['size']:,} elements · sequential / Rayon-1 median {ratio:.4g}×.")
    return "\n".join(lines) + "\n"


def render(result, directory):
    from validation import validate

    validate(result)
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "benchmark-summary.csv").write_text(csv_text(result))
    derived = points(result)
    (directory / "benchmark-report.md").write_text(markdown(result, derived))
    environment = result["environment"]
    context = f"{result['profile']} · {result['status']} · {environment['os']} · {result['source_sha'][:12]}"
    for subject in SUBJECTS:
        (directory / f"{subject}.svg").write_text(svg(subject, derived[subject], context))
