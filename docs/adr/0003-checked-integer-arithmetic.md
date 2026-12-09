# ADR-0003: Checked Integer Arithmetic in Parallel Rayon Reduction

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:** The baseline `parallel_sum_of_squares` used `numbers.par_iter().map(|&n| n * n).sum()`, which panics on overflow in debug builds and silently wraps (two's-complement modulo $2^{64}$) in release builds. Because `rake compile` builds optimized release artifacts, overflows silently produced corrupted numbers in Ruby.

## Decision

1. Isolate pure computation in `ext/rust_core/src/compute.rs` with signature `pub fn parallel_sum_of_squares(numbers: &[i64]) -> Result<i64, ComputeError>`.
2. Replace unchecked `*` and `.sum()` with `i64::checked_mul` and `i64::checked_add` inside Rayon's `par_iter().try_fold(..., ...).try_reduce(..., ...)`.
3. Model failures explicitly via `ComputeError::MultiplicationOverflow` and `ComputeError::AccumulationOverflow` in `ext/rust_core/src/error.rs`, while exposing a single deterministic public FFI message (`ComputeError::public_message()` → `"sum of squares exceeds the signed 64-bit integer range"`) so Rayon worker scheduling never leaks non-deterministic intermediate values into Ruby exceptions.

## Consequences

- Because every valid square $n^2 \ge 0$ is non-negative, partial sums are strictly non-decreasing regardless of how Rayon partitions the slice; therefore overflow detection and valid sums are mathematically equivalent to sequential checked arithmetic and identical in debug and release builds.
- If an input contains multiple overflowing values, both the Ruby exception class (`RangeError`) and message (`"sum of squares exceeds the signed 64-bit integer range"`) are guaranteed deterministic across thread counts and repeated executions, while internal worker detection order remains unspecified.
- No Ruby VM state touches Rayon worker threads.
