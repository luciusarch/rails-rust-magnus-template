"""Allowlisted environment and capacity observations."""

import gc
import json
import os
import platform
import re
import shutil
import subprocess
import sys
from pathlib import Path


def command(*argv):
    return subprocess.check_output(argv, text=True).strip()


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return None


def capacity():
    memory = {}
    for line in Path("/proc/meminfo").read_text().splitlines():
        name, value = line.split(":", 1)
        if name in {"MemTotal", "MemAvailable", "SwapTotal", "SwapFree"}:
            memory[name] = int(value.split()[0]) * 1024
    membership = next((line[3:] for line in Path("/proc/self/cgroup").read_text().splitlines()
                       if line.startswith("0::")), None)
    limits = []
    for mount in Path("/proc/self/mountinfo").read_text().splitlines():
        left, right = mount.split(" - ", 1)
        if not right.startswith("cgroup2 ") or membership is None:
            continue
        root, point = map(Path, left.split()[3:5])
        member = Path(membership)
        if not member.is_relative_to(root):
            continue
        scope = point / member.relative_to(root)
        if not scope.exists():
            continue
        for directory in [scope, *scope.parents]:
            if not directory.is_relative_to(point):
                break
            limits.append({name: read(directory / name) for name in
                           ("cpu.max", "memory.max", "memory.current", "memory.swap.max")})
    headroom = [memory["MemAvailable"]]
    for limit in limits:
        maximum, current = limit["memory.max"], limit["memory.current"]
        if maximum and maximum.isdecimal() and current and current.isdecimal():
            headroom.append(max(0, int(maximum) - int(current)))
    return memory, limits, min(headroom)


def inventory():
    memory, limits, available_memory = capacity()
    cpu_model = re.search(r"^model name\s*:\s*(.+)$", read("/proc/cpuinfo") or "", re.M)
    ruby = command("ruby", "-rrbconfig", "-rjson", "-e",
                   'puts JSON.generate([RUBY_VERSION, RUBY_DESCRIPTION, (defined?(RubyVM::YJIT) && RubyVM::YJIT.enabled?) || false, '
                   'GC.stat, RbConfig::CONFIG.values_at("CFLAGS", "LDFLAGS")])')
    ruby_version, ruby_build, yjit, ruby_gc, ruby_flags = json.loads(ruby)
    os_release = platform.freedesktop_os_release()
    return {
        "os": os_release["PRETTY_NAME"], "kernel": platform.release(),
        "architecture": platform.machine(), "cpu_model": cpu_model.group(1) if cpu_model else None,
        "logical_cpus": os.cpu_count(), "available_cpus": len(os.sched_getaffinity(0)),
        "affinity": sorted(os.sched_getaffinity(0)), "memory_bytes": memory["MemTotal"],
        "memory_available_bytes": available_memory, "memory_snapshot": memory,
        "cgroup_v2_ancestors": limits, "load_average": list(os.getloadavg()),
        "ruby_version": ruby_version, "ruby_build": ruby_build, "bundler_version": command("bundle", "--version"),
        "python_version": platform.python_version(), "python_build": sys.version,
        "python_implementation": platform.python_implementation(),
        "rust_version": command("rustc", "--version"), "rust_build": command("rustc", "-Vv"),
        "cargo_version": command("cargo", "--version"),
        "compiler_flags": {"ruby": ruby_flags, "rust_profile": "release",
                           "rustflags": os.environ.get("RUSTFLAGS"), "rayon_worker_instrumentation": "post-call"},
        "jit_state": {"ruby_yjit": yjit, "python_jit": getattr(getattr(sys, "_jit", None), "is_enabled", lambda: False)()},
        "gc": {"ruby_initial_stat": ruby_gc, "python_threshold": list(gc.get_threshold()), "python_enabled": gc.isenabled()},
        "clocks": {"ruby": "CLOCK_MONOTONIC/ns", "python": "perf_counter_ns", "rust": "Instant/as_nanos",
                   "parent": "monotonic_ns"},
        "resources": {"backend": "Linux wait4", "rss_input_unit": "KiB", "cpu_precision_ns": 1000},
        "wsl": os_release["ID"] == "ubuntu" and "microsoft" in platform.release().lower(),
        "profilers": {"cprofile": True, "ruby_backtrace_locations": True, "perf_present": bool(shutil.which("perf")),
                      "perf_event_paranoid": read("/proc/sys/kernel/perf_event_paranoid")},
        "limitations": ([] if limits and any(item["memory.max"] for item in limits)
                        else ["unresolved cgroup memory limits"])
        + ([] if limits and any(item["cpu.max"] for item in limits) else ["unresolved cgroup CPU quota"]),
    }


def require_toolchains(metadata, local=False):
    if metadata["ruby_version"] != "3.4.13" or not metadata["bundler_version"].endswith("4.0.6"):
        raise ValueError("Ruby 3.4.13 and Bundler 4.0.6 are required")
    if not metadata["rust_version"].startswith("rustc 1.100.1 ") or not metadata["cargo_version"].startswith("cargo 1.100.1 "):
        raise ValueError("Rust and Cargo 1.100.1 are required")
    if metadata["python_implementation"] != "CPython" or not metadata["python_version"].startswith("3.12."):
        raise ValueError("CPython 3.12.x is required")
    if local and (not metadata["wsl"] or metadata["python_version"] != "3.12.3"):
        raise ValueError("the local campaign requires Ubuntu WSL and CPython 3.12.3")
