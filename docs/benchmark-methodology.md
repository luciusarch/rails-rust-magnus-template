# Benchmark methodology

## Operation, fixture and oracle

RR-003 measures checked signed 64-bit sum of squares. The v1 fixture is
headerless little-endian two's-complement i64. Its prefix is `[-1, 0, 1]`,
truncated for small inputs. SplitMix64 starts at the unsigned seed (default
424242), increments by `0x9E3779B97F4A7C15`, mixes with xor-shifts 30/27/31
and multipliers `0xBF58476D1CE4E5B9` and `0x94D049BB133111EB`, and maps
each draw via `draw % 2001 - 1000`. Addition and multiplication wrap to 64
bits. Modulo mapping has a slight distribution bias. The parent verifies
length and SHA-256 and computes the reference using arbitrary-precision
squares. Timed adapters validate results outside each call timer. Ruby/Python
API and FFI validate all inputs before evaluating arithmetic. The golden
corpus covers empty, zeros, signs, result 30, i64 boundary and both overflow
classes.

## Scopes and the frozen matrix

| Scope | Interval |
|---|---|
| Kernel | Prepared slice, Ruby array or Python list to checked computation result |
| API | Materialized Ruby array or Python list to fully validated checked result |
| Production FFI | Ruby method entry through validation, snapshot, GVL bridge, kernel and Ruby return |
| Cold | Parent clock before spawn through observed worker exit, including decode, one call and teardown |
| Concurrent | Ready gate through last actual caller completion, with individual request clocks |
| Resources | Whole direct worker lifetime including setup and warm-ups, via Linux wait4 |
| Profile | Separate sustained instrumented worker |

Cold means a fresh process. OS file caches are left intact. Rust uses
`Instant` and `black_box`, Python uses `perf_counter_ns`, Ruby uses
`CLOCK_MONOTONIC` in ns. The parent uses `monotonic_ns` for process wall time.
All primary sample operations use an exact oracle. Read-only input and the
caller threads are prepared before releasing each group. The matched
comparison measures the full GVL bridge against calling the same checked
kernel while holding the lock. The control receives the same snapshot and
returns through the same conversion. Both arms use the same release artifact
and run in separate worker processes. Rayon uses its actual pool size.
Production has no public worker probe. The adapter checks its Linux thread
inventory after the call or joined group and matches the observed delta to a
control with a known pool size and the same thread-name signature. An
unmatched inventory blocks that record.

| Standard group | Configuration grid | Process / sample plan |
|---|---|---|
| 35 principal | Ruby/Python kernels and APIs, Rust serial, Rayon-1, production FFI-1 × 100/1k/10k/100k/1M | 3 processes × (5 warm-ups + 10 measured) |
| 6 scaling | Rayon 2/4/8 × 10k/1M | Same |
| 16 ordinary concurrent | Ruby API and FFI × 10k/1M × callers 1/2/4/8. FFI uses two workers | 3 × (5 warm groups + 40 measured requests) |
| 16 controlled concurrent | Held and released × same input sizes/callers, two workers | Same |
| 5 cold | Ruby API, Python API, serial Rust, Rayon and FFI at 10k | 5 discard launches and 30 measured launches per implementation |

Standard totals 78 configurations, 394 planned direct measurement workers
and 5,220 measured requests. The independent one-worker Linux attribution
calibration is a setup diagnostic with no campaign samples. Smoke takes 35
configurations and 60 worker processes, including five discard launches and 25
measured cold launches. Smoke uses six measured requests per warm
configuration and two warm-ups or warm groups. Standard and Smoke budgets
are 900 and 180 seconds respectively. A worker gets at most 60 seconds and
the remaining campaign budget, followed by bounded process-group cleanup.
Build, setup and report times are recorded separately. Repetitions use seeded
shuffled configuration blocks, with held/released pairs adjacent and order
alternating across repetitions. Only one campaign worker runs at a time.

## Statistics and limits

Report min, max, mean, type-7 median and p95, sample SD, CV, and per-process
median range. Flag CV above 10%. Retain outliers. For concurrent work sum group
wall durations as the throughput denominator, including only correct
successful groups. Request p95 describes those requests, which share
processes. Throughput also reports elements per second. Rayon speedup uses
the same-size one-worker Rayon baseline, and efficiency divides by actual
workers. Report sequential versus Rayon-1 separately. Ruby API/FFI ratios
are within-host and size-matched. Bracket adjacent median sign changes and
disclose high variability. Smoke is an integration check with too few
independent replicates for firm p95 or crossover claims.

Available guest memory, affinity, load, swap and visible cgroup ancestors are
recorded before running. Unknown quota stays unknown. CPU and peak RSS are
process-lifetime observations including setup. RSS is converted from Linux
KiB and wait4 CPU precision is microseconds. Timing includes the parent's
reap-observation overhead for cold measurements. Keep unrelated work and
compilation idle. No forced GC, CPU tuning, or host security changes.
