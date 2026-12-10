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
  - `RR2-IT-020` distinguishes an interrupt delivered before the native method is entered: no test-hook method/state/callback counters change.
  - `RR2-REG-009` queues `Thread#raise` under `:never`, then enables `:immediate` around the protected probe. On Ruby 3.4.13, the native method, owned `CallbackState`, and protected call are each observed once while the no-GVL trampoline remains unentered; the original exception is preserved and the Rust-owned tracker drops once.
  - `:on_blocking` is not used as proof of callback skipping: MRI documents it for operations executed without the GVL, and the Ruby 3.4.13 probe showed the callback-entry marker set before delivery.
  - `Thread#raise`, `Thread#kill`, or Ruby `Timeout` raised while the native calculation is running without the GVL are **deferred** until the bounded Rust calculation completes and the GVL is reacquired, then delivered after full Rust RAII cleanup.
  - Masked interrupts (`Thread.handle_interrupt(... => :never)`) run to completion and deliver only after unmasking.
  - Because `ubf = None` does not preempt active CPU instructions, large inputs increase interrupt latency, no production cancellation SLA is promised in `RR-002`, and deadlock-sensitive tests use external OS-level `Process.waitpid2` watchdogs (`spec/support/subprocess_watchdog.rb`).

## 4. Test-Probe Publication, Ordering & Locking

The test-only GVL probes use one `SyncGate.state` mutex for generation publication, acknowledgement, timeout arbitration, completion, and the ordered event trace.

1. The native callback sets `active_gen` and `entered_gen` while holding the same mutex, records `native_interval_entered`, then begins its condition-variable wait. An observer that acquires the mutex and sees the entered generation therefore sees it as eligible for a matching acknowledgement.
2. The observer records completed Ruby work and accepts an acknowledgement under that mutex only if the generation is active and its deadline has not expired. Acceptance updates `acknowledged_gen` before `notify_all`.
3. `Condvar::wait_timeout` atomically releases and reacquires the same mutex. The native waiter rechecks the acknowledgement predicate while holding it, preventing lost wakeups; spurious wakeups simply recheck the state.
4. Acknowledgement and timeout are linearized by that mutex and the monotonic deadline. The winner records the native observation or timeout and clears `active_gen`/finalizes completion before unlocking. A late acknowledgement is recorded as rejected after completion.
5. Lock ordering is singular: code acquires only `SyncGate.state`; the condition variable uses that guard, and no Ruby API or GVL reacquisition occurs while holding it. Critical sections only update probe state; the bounded condition wait releases the mutex. The GVL-held negative control waits only to its finite deadline.

This makes the event sequence, rather than Ruby thread scheduling after a native return, authoritative for the positive and negative controls (`RR2-REG-008`). `RR2-REG-007` repeats the generation publication/acknowledgement handshake 128 times with fresh generation IDs and a process watchdog.

## 5. Deadlock Prevention & Known Unsupported Scenarios

- **Bounded GVL probe checks:** `TestHooks.entered?(gen)` reads the same mutex-protected publication state. It is called only in short critical sections; the native condition wait never retains the mutex and has a finite timeout.
- **Supported:** Single-Ractor multi-threaded MRI (`Ruby 3.4.13`), Puma/Rails multi-thread execution, concurrent GC (`GC.start` / `GC.compact`), and bounded multi-process deployments.
- **Unsupported / Out of Scope in `RR-002`:**
  - **Ruby Ractors:** Not verified or claimed (`GVL` cache and Rayon global pool semantics across non-main Ractors are untested).
  - **Immediate mid-computation native cancellation:** Deferred until bounded native completion (`ubf = None`).
  - **Performance/scaling claims:** Linear speedup claims and benchmark tuning are explicitly deferred to `RR-003`.

## Measuring the release bridge

RR-003's controlled experiment uses separate processes and matched fixtures,
callers and verified Rayon pools. The ready gate defines group throughput.
Request latencies remain individual observations. See the
[measurement boundaries and interpretation](benchmark-methodology.md).
