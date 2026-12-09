# GVL Release Architecture & Safety Contract (`RR-002`)

## 1. Before / After Architecture

In `RR-001`, `RustCore.parallel_sum_of_squares` validated inputs and ran `compute::parallel_sum_of_squares` synchronously while holding Ruby's Global VM Lock (GVL). In `RR-002`, pure Rust/Rayon execution runs without holding the GVL via [ext/rust_core/src/gvl.rs](../ext/rust_core/src/gvl.rs):

```text
Ruby Call (GVL Held)
    |
    v
ffi::parallel_sum_of_squares (RArray / Integer / to_i64 -> owned Vec<i64>)
    |
    v
gvl::run_parallel_sum_of_squares (CallbackState on outer Rust stack)
    |
    v
magnus::rb_sys::protect (Copy-only ProtectedCallArgs; zero Drop frames)
    |
    v
rb_sys::rb_thread_call_without_gvl (ubf = None, checks pre-entry interrupts)
    |
    +--> [GVL Released] trampoline -> catch_unwind -> compute::parallel_sum_of_squares (Rayon)
    |
    v
GVL Reacquired (checks post-exit interrupts via rb_protect)
    |
    v
7-Row Outcome Arbitration (resolve_execution)
    |
    +--> Preserve MRI Error / Jump if protect returned Err
    +--> Resume unwind (Ruby fatal) if protect Ok and callback panicked
    +--> Construct Ruby i64 or deterministic RangeError under GVL
```

`RustCore.health_check` remains simple and synchronous under the GVL.

## 2. Exact-Version Source Audit Summary

- **Ruby `3.4.13` (`48857d6f2eaab8fb6dc64d15fc6ff44bf2bd995a`):**
  - `ruby/thread.h:147` & `thread.c:1686-1691`: `rb_thread_call_without_gvl` calls `rb_nogvl(func, data1, ubf, data2, 0)`, which checks interrupts before releasing (`unblock_function_set` at `thread.c:313-336`), executes `func(data1)` inside `BLOCKING_REGION` (`thread.c:197-209`), reacquires the GVL, and runs `RUBY_VM_CHECK_INTS_BLOCKING(ec)` (`thread.c:1589-1591`).
  - `ruby/thread.h:171`: `rb_thread_call_without_gvl2` sets `RB_NOGVL_INTR_FAIL` (rejected because it skips callbacks on any pending/masked interrupt and skips post-region interrupt processing).
  - `ruby/thread.h:191`: `rb_nogvl` is explicitly marked `XXX: unstable/unapproved`.
  - `ruby/internal/intern/thread.h`: `RUBY_UBF_IO` / `RUBY_UBF_PROCESS` cast `-1` and carry explicit warnings against misuse in extension libraries.
- **Magnus `0.8.5`:**
  - `src/lib.rs:1118,1509-1511`: No built-in GVL-release API exists in `0.8.5`.
  - `src/api.rs:44-56` (**Critical Cache Caveat**): `Ruby::get()` caches `RubyGvlState::Locked` in thread-local `RUBY_GVL_STATE`. Possessing `&Ruby` is **not** independent runtime proof that the GVL is currently held if `call_without_gvl` were misused inside a GVL-free callback. Therefore:
    - `Ruby::get()`, `Ruby::get_unchecked()`, and all Magnus APIs are strictly forbidden inside the GVL-free callback.
    - `gvl::call_without_gvl` is `pub(crate) unsafe` and never exposed as an unrestricted safe generic helper.
  - `src/error.rs:452-514`: `magnus::rb_sys::protect` wraps `rb_protect`, preserves `prev_errinfo` (Ruby `#22240`), maps `Tag::Raise` (`0x6`, `vm_core.h:222`) to `ErrorType::Exception`, and maps other non-zero `ruby_tag_type` jumps to `ErrorType::Jump(Tag)`.

## 3. Protected Call Chain & Non-Local Jump Cleanup

1. `CallbackState<F, T>` (initialized with `work: Some(work)`, `outcome: CallbackOutcome::NotExecuted`) and owned `Vec<i64>` reside on the caller's stack frame **outside** `magnus::rb_sys::protect`.
2. `ProtectedCallArgs` (`state_ptr: *mut c_void`, `qnil: VALUE`) is `#[derive(Copy, Clone)]` with compile-time `assert!(!std::mem::needs_drop::<ProtectedCallArgs>())`.
3. Because zero Rust destructors live inside the `rb_protect` closure frame, any Ruby `longjmp` (`Thread#raise`, `Thread#kill`, signal) exits `rb_protect` cleanly as `Err(magnus::Error)`, and standard Rust RAII drops `CallbackState` and `Vec<i64>`.

## 4. Callback Outcome & Interrupt Arbitration Table

| # | `CallbackOutcome` | `rb_protect` Result | `resolve_execution` Outcome | Final Behavior |
|---|---|---|---|---|
| 1 | `Completed(Ok(v))` | `Ok` | `Completed(Ok(v))` | Return Ruby `Integer` under GVL |
| 2 | `Completed(Err(e))` | `Ok` | `Completed(Err(e))` | Raise deterministic Ruby `RangeError` under GVL |
| 3 | `Panicked(p)` | `Ok` | `Panicked(p)` | Drop `CallbackState`, `resume_unwind` → Magnus `rb_exc_fatal` |
| 4 | `NotExecuted` | `Err(ruby_err)` | `Interrupted { executed: false, panicked: false }` | Drop `CallbackState`, propagate `ruby_err` |
| 5 | `Completed(_unused)` | `Err(ruby_err)` | `Interrupted { executed: true, panicked: false }` | Drop unused Rust result + `CallbackState`, propagate `ruby_err` |
| 6 | `Panicked(_contained)` | `Err(ruby_err)` | `Interrupted { executed: true, panicked: true }` | Drop contained panic summary + `CallbackState`, **preserve & propagate `ruby_err`** |
| 7 | `NotExecuted` | `Ok` | `NotExecuted` | Raise `RuntimeError`; never fabricate a numeric result |

## 5. Complete Panic Containment & Adversarial Payload Policy

- `unsafe extern "C" fn trampoline` validates `arg != null`, then wraps dereference, `work.take()`, `work()`, and `CallbackOutcome::Completed` assignment inside `std::panic::catch_unwind`.
- Static `&'static str` panic messages avoid heap allocation via `PanicSummary::Static`.
- `capture_and_dispose_panic` drops the captured `Box<dyn Any + Send>` payload inside a nested `std::panic::catch_unwind`. If a pathological custom panic payload panics inside its own `Drop` implementation, the secondary payload is intentionally leaked via `std::mem::forget` (`payload_drop_panicked = true`) rather than allowing a double-panic destructor unwind to escape `extern "C"`.

## 6. Deterministic Positive & Negative Concurrency Proofs

- **Production Exclusion:** `rr002-test-hooks` is disabled by default; `lib/rust_core/rust_core.so` does not define `RustCore::TestHooks`.
- **Positive Proof (`RR2-IT-013`, `RR2-REG-004`, `RR2-REG-005`):** An isolated subprocess loads `tmp/rr002_test_hooks/rust_core.so`, starts the observer thread before the producer, uses a fresh monotonic `gen_id` and non-blocking `entered?(gen_id)`, verifies Ruby allocations execute *inside* the GVL-free interval, and verifies exact ordering: `native_entered` → `ruby_work_done` → `ruby_acknowledged` → `native_observed_ack_and_returned`.
- **Negative Control (`RR2-IT-014`):** `TestHooks.probe_with_gvl_held(gen_id, 250)` holds the GVL under the same barrier protocol, hits its bounded `250 ms` timeout (`"timed_out"`), prevents in-interval acknowledgement (`acknowledge_progress(gen_id) == false`), and allows the observer thread to run normally after returning.
- **Production Barrier (`RR2-IT-016`–`019`):** `TestHooks.arm_production_barrier` pauses the real `RustCore.parallel_sum_of_squares` GVL-free callback after snapshot creation so concurrent Ruby `Array` mutation, allocations, `GC.start`, and `GC.compact` verify snapshot isolation.
