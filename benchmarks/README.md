# RR-003 benchmarks

The runner compares checked sum of squares on canonical fixtures with distinct
kernel, API, production FFI, process-cold and concurrent scopes. See the
[methodology](../docs/benchmark-methodology.md) for the matrix and interpretation,
and the [WSL handoff](../docs/development-setup.md#rr-003-local-wsl-acceptance)
for exact acceptance commands.

From the repository root in the pinned Ruby/Rust environment with CPython 3.12:

```sh
script/run_benchmarks capabilities
script/run_benchmarks build-control --output-dir tmp/rr003/control
python3 -m unittest discover -s benchmarks/tests -v
script/run_benchmarks run --profile smoke --output-dir tmp/rr003/smoke
script/run_benchmarks validate --input tmp/rr003/smoke/benchmark-results.json
script/run_benchmarks report --input tmp/rr003/smoke/benchmark-results.json --output-dir tmp/rr003/regenerated
```

Use a clean source revision and a new output directory for an official profile.
The builder checks the ordinary extension and creates the feature-gated
comparison library and standalone Rust binary in a separate target directory.
The runner checks recorded hashes before use. Rerun the builder after changing
source. A single cooperative lock covers the supplied build, benchmark and
profiling commands. Other compilers and workloads may ignore this lock.

Pass `--implementation`, `--family`, `--sizes`, `--repetitions`,
`--rayon-workers`, `--callers` or `--timeout` to explore a compatible subset.
An exploratory run cannot count as a complete campaign. The seed accepts an
unsigned 64-bit decimal. Standard is gated to Ubuntu WSL with CPython 3.12.3.
Extended has no execution entry point.
