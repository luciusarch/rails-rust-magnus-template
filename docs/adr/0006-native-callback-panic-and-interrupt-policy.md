# ADR-0006: Native Callback Panic Containment, Outcome Arbitration & Interrupt Policy

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:**
  - Releasing the GVL introduces an inner `extern "C"` callback (`trampoline`) invoked by `rb_thread_call_without_gvl` and wrapped by `magnus::rb_sys::protect`.
  - Unwinding across `extern "C"` is Undefined Behavior, dropping an arbitrary `Box<dyn Any + Send>` panic payload inside `extern "C"` can trigger a secondary destructor panic, and an MRI interrupt/exception caught by `rb_protect` can occur concurrently with callback completion or panic.

## Decision

1. **Complete Inner Callback Panic Containment:** Wrap raw pointer dereference, `work.take()`, `work()`, and outcome storage inside `std::panic::catch_unwind` in `trampoline`. Inspect panic payloads into `PanicSummary::Static(&'static str)` (zero allocation) or `PanicSummary::Owned(String)`. Dispose of `Box<dyn Any + Send>` inside a nested `catch_unwind`; if dropping the payload itself panics, leak the secondary payload via `std::mem::forget` (`payload_drop_panicked = true`) rather than allowing a destructor unwind across `extern "C"`.
2. **7-Row Outcome Arbitration (`resolve_execution`):**
   - Whenever `magnus::rb_sys::protect` returns `Err(ruby_err)`, preserve and propagate the original MRI exception or `ruby_tag_type` jump after disposing of any unused Rust result or contained `PanicSummary` — never overwrite an MRI interrupt with a simultaneous Rust panic.
   - Only when `protect` succeeds (`Ok`) and `CallbackState` recorded `Panicked` does `run_parallel_sum_of_squares` call `std::panic::resume_unwind` (after dropping `CallbackState`) so Magnus's outer boundary maps it to Ruby `fatal` (`rb_exc_fatal`).
   - `NotExecuted` with `ProtectOutcome::Ok` raises `RuntimeError` and never fabricates a numeric result.
3. **Interrupt Policy (`ubf = None`):**
   - Use `ubf = None` for the bounded CPU-bound sum-of-squares workload. Deliverable pre-entry interrupts skip the callback; in-flight interrupts (`Thread#raise`, `Thread#kill`, `Timeout`) are deferred until the bounded native computation finishes and GVL is reacquired; masked interrupts (`Thread.handle_interrupt(... => :never)`) complete before delivery.

## Consequences

- No Rust unwind can cross `extern "C"`, and simultaneous MRI interrupts preserve exact Ruby exception/`ensure` semantics (`RR2-REG-001`–`003`, `RR2-IT-020`–`023`).
- Deferred interruption increases interrupt latency on large inputs; immediate mid-computation cancellation and production cancellation SLAs are explicitly out of scope for `RR-002`.
