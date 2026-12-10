"""Build and identify three separate worker artifacts."""

import hashlib
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

from environment import command

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = "ext/rust_core/Cargo.toml"
PRODUCTION = ROOT / "lib/rust_core/rust_core.so"
RUBY_WORKER = ROOT / "benchmarks/ruby/worker.rb"
PYTHON_WORKER = ROOT / "benchmarks/python/pure_python.py"


def sha256(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def source():
    return command("git", "rev-parse", "HEAD"), bool(command("git", "status", "--porcelain"))


def build(directory):
    directory.mkdir(parents=True, exist_ok=True)
    marker = directory / "builds.json"
    marker.unlink(missing_ok=True)
    start = time.monotonic_ns()
    revision, dirty = source()
    build_commands = [
        ["bundle", "exec", "rake", "compile"],
        ["cargo", "build", "--manifest-path", MANIFEST, "--locked", "--release",
         "--features", "rr003-bench", "--lib", "--bin", "rr003_bench",
         "--target-dir", str(directory / "target")],
    ]
    for argv in build_commands:
        subprocess.run(argv, check=True)
    subprocess.run(["bundle", "exec", "ruby", "-Ilib", "-rrust_core/rust_core", "-e",
                    "abort unless RustCore.constants(false).empty? && "
                    "RustCore.singleton_methods(false).sort == %i[health_check parallel_sum_of_squares]"], check=True)
    shutil.copy2(directory / "target/release/librust_core.so", directory / "rust_core.so")
    shutil.copy2(directory / "target/release/rr003_bench", directory / "rr003_bench")
    if source() != (revision, dirty):
        raise ValueError("source state changed during builds")
    paths = artifact_paths(directory)
    artifacts = {
        name: {"sha256": sha256(path), "artifact": path.name,
               "features": ["rr003-bench"] if name in {"control", "rust"} else [],
               "profile": "release" if name in {"control", "rust", "production"} else "interpreted"}
        for name, path in paths.items()
    }
    marker.write_text(json.dumps({
        "source_sha": revision, "git_dirty": dirty, "artifacts": artifacts,
        "commands": [[item.replace(str(ROOT), "<checkout>") for item in argv] for argv in build_commands],
        "build_wall_ns": time.monotonic_ns() - start,
    }, indent=2) + "\n")


def artifact_paths(directory):
    return {"production": PRODUCTION, "control": directory / "rust_core.so",
            "rust": directory / "rr003_bench", "ruby": RUBY_WORKER, "python": PYTHON_WORKER}


def checked(directory):
    manifest = json.loads((directory / "builds.json").read_text())
    if (manifest["source_sha"], manifest["git_dirty"]) != source():
        raise ValueError("rebuild artifacts on the current source revision")
    for name, path in artifact_paths(directory).items():
        if manifest["artifacts"][name]["sha256"] != sha256(path):
            raise ValueError(f"artifact hash mismatch: {name}")
    if manifest["artifacts"]["control"]["sha256"] == manifest["artifacts"]["production"]["sha256"]:
        raise ValueError("production and control artifacts must be distinct")
    return manifest


def worker(directory, cell, path, expected, warmups, samples):
    paths = artifact_paths(directory)
    implementation = cell["implementation"]
    args = [implementation, str(path), str(cell["size"]), expected, str(warmups), str(samples)]
    if implementation.startswith("rust_"):
        return "rust", [str(paths["rust"]), *args]
    if implementation.startswith("python_"):
        return "python", [sys.executable, str(PYTHON_WORKER), *args]
    args.append(str(cell["concurrent_callers"]))
    if implementation == "ffi":
        return "production", ["ruby", str(RUBY_WORKER), *args, str(PRODUCTION)]
    if implementation.startswith("gvl_"):
        return "control", ["ruby", str(RUBY_WORKER), *args, str(paths["control"])]
    return "ruby", ["ruby", str(RUBY_WORKER), *args]
