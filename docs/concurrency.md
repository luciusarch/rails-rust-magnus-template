# Concurrency, Thread Lifecycle & Rayon Policy (`RR-002`)

## 1. Execution Model Across Ruby, Rails & Rayon

1. **Ruby / Rails / Puma Threads:** Multiple Ruby threads (such as Puma request worker threads) hold the GVL during Rack/Rails handling and FFI snapshot validation (`RArray::from_value`, `Integer::from_value`, `to_i64`). Once `Vec<i64>` is owned on Rust's side, each Ruby thread releases the GVL via `rb_thread_call_without_gvl` so other Ruby threads continue executing Ruby code and I/O concurrently.
2. **Rails Background Jobs (`ActiveJob` / `SolidQueue`):** Worker processes each own an independent Ruby VM and Rayon global thread pool initialized on first parallel use.
3. **Rayon Shared Global Pool:** `compute::parallel_sum_of_squares` uses Rayon's shared global pool (`numbers.par_iter()`) without creating per-request pools or nested pools and without holding application-wide mutexes across calculations.
4. **`RAYON_NUM_THREADS` Initialization Timing:** Rayon initializes its global thread pool once per OS process (reading `RAYON_NUM_THREADS` at first parallel execution). Changing `ENV["RAYON_NUM_THREADS"]` after the first call has no effect in that process; tests requiring distinct worker counts (`1, 2, 4, 8`) execute in separate subprocesses (`RR2-ST-005`, `RR2-ST-006`).
5. **CPU Oversubscription:** If `P` Puma threads concurrently enter Rayon, each schedules work onto the single shared Rayon pool (`N` worker threads via work-stealing) rather than spawning `P * N` threads, preventing unbounded thread creation. Nonetheless, total CPU contention depends on `P` + `N` vs host cores; benchmarking and sizing recommendations belong to `RR-003`.

## 2. Snapshot Isolation & Garbage Collection Safety

- All Ruby `Value` inspection completes under the GVL before `gvl::call_without_gvl` runs.
- Neither `gvl.rs` nor `compute.rs` retains Ruby `Value` pointers, borrowed `RArray` slices, or `Ruby` handles.
- Mutating the caller's Ruby `Array`, allocating Ruby objects, or triggering `GC.start` / `GC.compact` from another Ruby thread while the GVL is released cannot alter the active `Vec<i64>` snapshot (`RR2-IT-016`–`019`, `RR2-ST-008`).

## 3. Ruby Interrupt & Cancellation Policy

- `RustCore.parallel_sum_of_squares` passes `ubf = None` to `rb_thread_call_without_gvl` for its finite, CPU-bound reduction:
  - Deliverable pending interrupts prior to GVL release skip the native callback cleanly (`NotExecuted`) and raise in Ruby.
  - `Thread#raise`, `Thread#kill`, or Ruby `Timeout` raised while the native calculation is running without the GVL are **deferred** until the bounded Rust calculation completes and the GVL is reacquired, then delivered after full Rust RAII cleanup.
  - Masked interrupts (`Thread.handle_interrupt(... => :never)`) run to completion and deliver only after unmasking.
  - Because `ubf = None` does not preempt active CPU instructions, large inputs increase interrupt latency, no production cancellation SLA is promised in `RR-002`, and deadlock-sensitive tests use external OS-level `Process.waitpid2` watchdogs (`spec/support/subprocess_watchdog.rb`).

## 4. Deadlock Prevention & Known Unsupported Scenarios

- **Non-blocking GVL probes:** Test instrumentation uses atomic generation checks (`TestHooks.entered?(gen)`) rather than blocking Ruby threads on a mutex while holding the GVL.
- **Supported:** Single-Ractor multi-threaded MRI (`Ruby 3.4.13`), Puma/Rails multi-thread execution, concurrent GC (`GC.start` / `GC.compact`), and bounded multi-process deployments.
- **Unsupported / Out of Scope in `RR-002`:**
  - **Ruby Ractors:** Not verified or claimed (`GVL` cache and Rayon global pool semantics across non-main Ractors are untested).
  - **Immediate mid-computation native cancellation:** Deferred until bounded native completion (`ubf = None`).
  - **Performance/scaling claims:** Linear speedup claims and benchmark tuning are explicitly deferred to `RR-003`.
