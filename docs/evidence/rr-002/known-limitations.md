# RR-002 Known Limitations & Out-of-Scope Boundaries

1. **Deferred Interrupts (`ubf = None`):**
   - Because `rb_thread_call_without_gvl` is invoked with `ubf = None` (rather than blind `RUBY_UBF_IO` or a cooperative cancellation flag), `Thread#raise`, `Thread#kill`, and Ruby `Timeout.timeout` cannot preempt an active CPU-bound `parallel_sum_of_squares` call mid-computation; MRI delivers pending interrupts after the native computation finishes and reacquires the GVL.
   - `RR2-IT-020` verifies a pending interrupt delivered before native method entry; the native method, callback state, protected call, and callback are not entered.
   - `RR2-REG-009` separately verifies Ruby 3.4.13 pending-interrupt delivery at protected `rb_thread_call_without_gvl` entry after native method entry and Rust callback-state initialization. The protected call is attempted, the trampoline does not execute, the original exception is preserved, and owned state drops exactly once. `:on_blocking` is not used as evidence for this case because the callback-entry marker was observed before delivery.
   - No production cancellation SLA is provided by RR-002.

2. **Full Snapshot Materialization Under the GVL:**
   - `ffi::parallel_sum_of_squares` validates `RArray::from_value` and every `Integer::from_value -> to_i64` into an owned `Vec<i64>` while holding the GVL before releasing it. Consequently, $O(N)$ validation/copy time scales with input length under the GVL.

3. **Pathological Panic Payload Destructors (`RR2-REG-002`):**
   - If an unexpected native panic payload's `Drop::drop` implementation itself panics inside `capture_and_dispose_panic`, the secondary `Box<dyn Any + Send>` payload is intentionally leaked via `std::mem::forget` rather than unwinding across `extern "C"` or triggering a double-panic process abort. Normal return, `RangeError`, `TypeError`, and Ruby interrupt paths leak zero memory (`drop_count == 1`).

4. **Unsupported Execution Contexts:**
   - Non-main Ruby `Ractor` execution of `RustCore` is unverified and explicitly unsupported.
   - Performance benchmarking, profiling, and scaling analysis belong to **RR-003** and are intentionally absent here.
