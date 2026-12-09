# RR-001 Known Limitations

1. **No Explicit Ruby GVL Release:** `RustCore.parallel_sum_of_squares` does not call `rb_thread_call_without_gvl`. Multi-threaded Ruby concurrency while executing Rust work is deferred to `RR-002`.
2. **No Benchmark or Profiling Infrastructure:** Throughput, latency, and crossover-point measurements between Ruby and Rust are deferred to `RR-003`. No comparative performance claims are made in `RR-001`.
3. **No Production Scalability or Container Claims:** Production Dockerfiles, Kamal tuning, and template `v1.0.0` release packaging belong to `RR-004`.
4. **No Domain-Specific Features:** None of the 14 portfolio applications are implemented in this shared foundation repository.
5. **Internal Parallel Error Detection Order:** When a single input contains multiple overflowing elements, both the Ruby exception class (`RangeError`) and public message (`"sum of squares exceeds the signed 64-bit integer range"`) are deterministic, whereas internal Rayon worker detection order remains unspecified.
6. **Magnus Panic Mapping & Verification Scope:** Unexpected internal panics are translated by Magnus `0.8.5` into Ruby `fatal` (`rb_exc_fatal`), which is not rescuable as `StandardError`. Panic containment is verified via resolved Magnus `0.8.5` source inspection, compile-time `cfg!(panic = "unwind")`, and isolated `#[cfg(test)]` Rayon unwind recovery (`UT-014`) rather than exposing a production panic injection endpoint.
