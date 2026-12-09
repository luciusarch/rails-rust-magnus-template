# RR-002 Panic Containment & Ruby Interrupt Policy Report

- **Validated Source Revision:** `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`
- **Selected Policy:** `ubf = None` (`rb_thread_call_without_gvl`) — CPU-bound computations complete cleanly before MRI delivers pending interrupts on GVL reacquisition; no immediate mid-computation cancellation is claimed.

## 1. 7-Row Outcome Arbitration Matrix (`gvl::resolve_execution`)

| Row | `CallbackOutcome` | `ProtectOutcome` | Resolved `GvlExecution` | Runtime Handling |
|---|---|---|---|---|
| 1 | `Completed(v)` | `Ok` | `Completed(v)` | Return `v` or map `ComputeError` to Ruby `RangeError` |
| 2 | `Completed(Err)` | `Ok` | `Completed(Err)` | Return deterministic Ruby `RangeError` |
| 3 | `Panicked(p)` | `Ok` | `Panicked(p)` | Drop local state, then `resume_unwind` -> Ruby `fatal` |
| 4 | `NotExecuted` | `Err(e)` | `Interrupted { executed: false, panicked: false }` | Preserve original MRI `Error` / jump |
| 5 | `Completed(_)` | `Err(e)` | `Interrupted { executed: true, panicked: false }` | Drop unused result, preserve original MRI `Error` |
| 6 | `Panicked(_)` | `Err(e)` | `Interrupted { executed: true, panicked: true }` | Drop panic summary, preserve original MRI `Error` |
| 7 | `NotExecuted` | `Ok` | `NotExecuted` | Fail safe with `RuntimeError` (never fabricate result) |

## 2. Subprocess Verification Excerpts

### Ordinary Callback Panic (`RR2-IT-023`)
- **Subprocess Result:** `exitstatus: 1`, `termsig: nil`, `timed_out: false`
- **Stderr Excerpt:**
  ```text
  thread '<unnamed>' (45511) panicked at src/test_hooks.rs:194:17:
  rr002 isolated callback panic
  ```
- **Result:** Caught inside `trampoline`'s `catch_unwind`, unwound cleanly outside `extern "C"` after GVL reacquisition, and translated by Magnus into Ruby `fatal` without crashing the RSpec parent runner or aborting via `panic="abort"`.

### Pathological Payload Destructor Panic (`RR2-REG-002`)
- **Payload:** `AdversarialDropPayload` whose `Drop::drop` panics inside `capture_and_dispose_panic`.
- **Subprocess Result:** `exitstatus: 1`, `termsig: nil`, `timed_out: false` (`stderr` includes `fatal` and `Box<dyn Any>`).
- **Policy:** Secondary unwind is caught by nested `catch_unwind` around `drop(payload)` and intentionally leaked via `std::mem::forget(secondary)` rather than escaping `extern "C"` or double-panic aborting.

### Simultaneous Panic + MRI `Thread#raise` Arbitration (`RR2-REG-001`)
- **Subprocess Result:** `exitstatus: 0`, `timed_out: false`
- **Live Captured JSON Output:**
  ```json
  {
    "rescued_error": "mri interrupt wins arbitration",
    "drop_count": 1,
    "recovery_sum": 30
  }
  ```

## 3. MRI Interrupt & Thread Lifecycle Coverage (`RR2-IT-020`, `021`, `022`, `RR2-ST-009`, `RR2-REG-003`)

- `RR2-IT-020`: Deliverable pending interrupt before GVL release skips callback (`entered == false`, `drop_count == 1`, `recovery_sum == 30`).
- `RR2-IT-021`: `Thread#raise` during no-GVL interval defers delivery until native callback completes and GVL is reacquired (`raised_message == "raised during no-GVL"`, `drop_count == 1`).
- `RR2-IT-022`: `Thread#kill` drops native callback state cleanly (`kill_drop_count == 1`); `Thread.handle_interrupt(MaskedInterruptError => :never)` suppresses delivery across the native call and delivers after unmasking (`masked_probe_result == "ok"`, `delivered_after_unmask == true`, `mask_drop_count == 1`).
- `RR2-REG-003`: Nested Ruby `begin / rescue / ensure` and `$!` exception state remain intact across protected `parallel_sum_of_squares` calls (valid and `RangeError`).
- `RR2-ST-009`: `12` sequential interrupt/recovery cycles complete under watchdog with `caught == 12`, `drop_count == 12`, and healthy recovery `30`.
