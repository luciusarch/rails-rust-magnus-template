# RR-002 Panic Containment & Ruby Interrupt Policy Report

- **Corrective source revision:** Recorded in `validation.json` after the code/test commit.
- **Selected policy:** `ubf = None` (`rb_thread_call_without_gvl`) — bounded CPU-bound computation is not cancelled mid-callback; pending in-flight interrupts are delivered after GVL reacquisition.

## 1. 7-Row Outcome Arbitration Matrix (`gvl::resolve_execution`)

| Row | `CallbackOutcome` | `ProtectOutcome` | Resolved `GvlExecution` | Runtime Handling |
|---|---|---|---|---|
| 1 | `Completed(v)` | `Ok` | `Completed(v)` | Return `v` or map `ComputeError` to Ruby `RangeError` |
| 2 | `Completed(Err)` | `Ok` | `Completed(Err)` | Return deterministic Ruby `RangeError` |
| 3 | `Panicked(p)` | `Ok` | `Panicked(p)` | Drop local state, then `resume_unwind` -> Ruby `fatal` |
| 4 | `NotExecuted` | `Err(e)` | `Interrupted { executed: false, panicked: false }` | Preserve original MRI `Error` / jump |
| 5 | `Completed(_)` | `Err(e)` | `Interrupted { executed: true, panicked: false }` | Drop unused result, preserve original MRI `Error` |
| 6 | `Panicked(_)` | `Err(e)` | `Interrupted { executed: true, panicked: true }` | Drop panic summary, preserve original MRI `Error` |
| 7 | `NotExecuted` | `Ok` | `NotExecuted` | Fail safe with `RuntimeError` (never fabricate a result) |

## 2. Pending-Interrupt Entry Evidence (Ruby 3.4.13)

The exact runtime reports `ruby 3.4.13 (2026-11-19 revision 48857d6f2e)`. The Ruby 3.4.13 `Thread.handle_interrupt` documentation and `ruby/thread.h` entry ordering are recorded in `source-audit.md`.

### Before Native Method Entry (`RR2-IT-020`)

- **Subprocess:** exit `0`; not timed out.
- **Original exception:** `PendingInterruptError("queued before GVL release")`.
- **Observed counters:** native method entry `0`, owned callback state initialized `0`, protected call attempted `0`, trampoline execution `0`.
- **Cleanup/recovery:** `drop_count == 0` because native-owned state was never created; subsequent sum `30`.

### After State Initialization, Before No-GVL Callback (`RR2-REG-009`)

Under `Thread.handle_interrupt(PendingNativeInterruptError => :never)`, the test queues `Thread#raise`, then uses a nested `:immediate` block around the native probe. The exact test-hooks counters bracket the call path:

| Repetitions | Native method entry | Owned state initialized | Protected call attempted | No-GVL trampoline entered | Exact `DropTracker` drops | Original exception | Recovery |
|---:|---:|---:|---:|---:|---:|---|---:|
| 24 | 1 each | 1 each | 1 each | 0 each | 1 each | `PendingNativeInterruptError("queued for protected native call")` | `30` |

- **Process watchdog:** `15s`; **RSpec result:** exit `0`; **observed failures:** `0`.
- **Conclusion:** This proves native method entry, callback-state ownership, and an attempted protected `rb_thread_call_without_gvl` call without claiming callback cleanup for an exception delivered before native method entry.
- `:on_blocking` was rejected as proof: an exact-version exploratory probe observed the no-GVL entry marker before interrupt delivery.

## 3. Panic Subprocess Evidence

The assertions distinguish Rust panic-hook output from Ruby fatal-exception handling. Each test requires a panic-hook banner and expected panic message, a separate Ruby fatal line naming the native method, a nonzero exit status, no signal termination, and no watchdog timeout.

### Ordinary Callback Panic (`RR2-IT-023`)

- **Subprocess:** `exitstatus: 1`, `termsig: nil`, `timed_out: false`.
- **Panic-hook message:** `rr002 isolated callback panic`.
- **Ruby fatal evidence:** fatal output from `RustCore::TestHooks.trigger_callback_panic`.
- **Result:** Panic caught inside `trampoline`, safely resumed after GVL reacquisition, then translated by Magnus/Ruby into fatal process behavior. No C-boundary unwind or signal-based abort.

### Pathological Payload Destructor Panic (`RR2-REG-002`)

- **Subprocess:** `exitstatus: 1`, `termsig: nil`, `timed_out: false`.
- **Panic-hook evidence:** original callback panic plus `rr002 adversarial payload drop panic`.
- **Ruby fatal evidence:** fatal output from `RustCore::TestHooks.trigger_callback_panic`.
- **Policy:** The secondary panic payload is intentionally leaked with `std::mem::forget` after its destructor panics, preventing escape across `extern "C"` or double-panic abort.

### Simultaneous Panic + MRI `Thread#raise` Arbitration (`RR2-REG-001`)

- **Subprocess:** exit `0`, not timed out.
- **Observed:** original Ruby error message `mri interrupt wins arbitration`, `drop_count == 1`, recovery sum `30`.
- **Result:** MRI exception wins over the simultaneous native panic as specified by `resolve_execution`.

## 4. MRI Interrupt & Thread Lifecycle Coverage

- `RR2-IT-021`: `Thread#raise` during the no-GVL interval is delivered after native callback completion and GVL reacquisition; cleanup count `1`.
- `RR2-IT-022`: `Thread#kill` cleanup count `1`; `Thread.handle_interrupt(... => :never)` allows the call to complete, then delivers after unmasking; recovery succeeds.
- `RR2-REG-003`: Nested Ruby `begin/rescue/ensure` and `$!` remain intact across protected calls.
- `RR2-ST-009`: `12` sequential interrupt/recovery cycles; `caught == 12`, `drop_count == 12`, recovery sum `30`.
