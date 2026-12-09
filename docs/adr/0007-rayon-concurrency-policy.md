# ADR-0007: Shared Rayon Pool & Concurrency Policy

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:**
  - With GVL release enabled, multiple concurrent Ruby threads (`2, 4, 8, 16` callers or Puma worker threads) can invoke `compute::parallel_sum_of_squares` simultaneously inside Rayon.
  - Spawning per-request thread pools or holding a global Rust mutex across native computation would defeat GVL concurrency or risk thread exhaustion.

## Decision

1. **Reuse Rayon's Shared Global Pool:** Production requests execute `numbers.par_iter().try_fold(...).try_reduce(...)` on Rayon's shared global pool without per-request `ThreadPoolBuilder` allocations, nested pool creation, or global serialization mutexes.
2. **Process-Lifetime `RAYON_NUM_THREADS` Semantics:** Document that Rayon reads `RAYON_NUM_THREADS` once at first parallel execution in a process; tests requiring isolated pool sizes (`1, 2, 4, 8`) run in separate Ruby subprocesses (`RR2-ST-005`, `RR2-ST-006`).
3. **Deterministic Errors Under Multi-Caller Concurrency:** Preserve `ComputeError::public_message()` (`"sum of squares exceeds the signed 64-bit integer range"`) across all concurrent callers and Rayon worker counts (`RR2-ST-007`, `RR2-UT-014`).
4. **Defer Benchmarking & Tuning:** Make zero performance speedup or linear-scaling claims in `RR-002`; defer formal throughput/crossover benchmarks to `RR-003`.

## Consequences

- Concurrent Ruby threads execute independent owned `&[i64]` workloads safely without deadlocks or shared mutable state (`RR2-ST-001`–`010`).
- Operators control worker count cleanly via `RAYON_NUM_THREADS` before first invocation in Puma/worker processes.
