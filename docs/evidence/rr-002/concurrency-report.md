# RR-002 Concurrency, GVL Progress & Snapshot Isolation Report

- **Corrective source revision:** Recorded in `validation.json` after the code/test commit.
- **Starting `main` SHA:** `9330697f649b49d49f96b8f0c825c5e3d6a146b1`
- **Production Binary:** `lib/rust_core/rust_core.so` (`613,776` bytes, default features, `TestHooks` absent)
- **Instrumented Test Binary:** `tmp/rr002_test_hooks/rust_core.so` (`679,952` bytes, `rr002-test-hooks`)

## 1. Positive In-Interval Ruby Thread Progress (`RR2-IT-013`, `RR2-REG-004`)

The observer performs `Array.new(250)` Ruby work while the producer is inside `gvl::call_without_gvl`. All ordering facts are recorded under `SyncGate.state`; Ruby-side append scheduling after acknowledgement is not evidence.

- **Subprocess watchdog:** `15s`; **result:** exit `0`, not timed out.
- **Probe:** `ok`; **drop count:** `1`.
- **Protocol trace:** `1:native_interval_entered,2:observer_ruby_work_completed,3:acknowledgement_accepted,4:native_acknowledgement_observed,5:native_interval_completed`.

The native callback observed the exact generation acknowledgement and finalized completion before the synchronization mutex was released.

## 2. GVL-Held Negative Control (`RR2-IT-014`)

The observer is ready before `probe_with_gvl_held` starts, but cannot execute Ruby while the producer holds the GVL. It then attempts an acknowledgement after native timeout/completion.

- **Subprocess watchdog:** `15s`; **result:** exit `0`, not timed out.
- **Probe:** `timed_out`; **acknowledgement accepted:** `false`; **drop count:** `1`.
- **Protocol trace:** `1:native_interval_entered,2:native_interval_timed_out,3:acknowledgement_rejected`.

This proves the negative control from protocol sequence numbers, independent of which Ruby thread executes first after GVL release.

## 3. Repeated Generation Publication (`RR2-REG-007`)

- **Fixed repetitions:** `128`, each with a fresh generation; alternating `Thread.pass` interleavings.
- **Per-probe deadline:** `100ms`; **process watchdog:** `25s`.
- **Observed:** `128` successful acknowledgements, `128` post-completion acknowledgements rejected, `0` failures, `128` exact drops.
- **RSpec result:** exit `0`.

For every iteration, the observer acquired the state mutex after the native callback published `active_gen` and `entered_gen` together, and its generation-matched acknowledgement was accepted.

## 4. Scheduler-Independent Ordering Repetition (`RR2-REG-008`)

- **Fixed repetitions:** `24` positive and `24` GVL-held negative controls; **process watchdog:** `25s`.
- **Observed:** `0` failures; `48` exact drops.
- **Positive trace:** `1:native_interval_entered,2:observer_ruby_work_completed,3:acknowledgement_accepted,4:native_acknowledgement_observed,5:native_interval_completed`.
- **Negative trace:** `1:native_interval_entered,2:native_interval_timed_out,3:acknowledgement_rejected`.
- **RSpec result:** exit `0`.

Each positive trace proves observer Ruby work completed before acceptance, native acknowledgement observation, and completion. Each negative trace proves timeout/completion preceded the rejected attempt; no Ruby event append is used to establish either ordering.

## 5. Production Snapshot Isolation & Concurrent GC (`RR2-IT-015`, `RR2-IT-016`..`019`)

The real `RustCore.parallel_sum_of_squares([1, 2, 3, 4])` entrypoint was paused after its GVL-held `Vec<i64>` snapshot by `TestHooks.arm_production_barrier(gen, 3000)`.

- **Subprocess result:** exit `0`, not timed out.
- **Observed:** sum `30`; mutated input `[999, 999, 999]`; observer completed; barrier acknowledged; `GC.compact` supported.
- **Trace:** entered → observer Ruby work completed → acknowledgement accepted → native acknowledgement observed → native interval completed.

The observer mutated the original array, allocated Ruby objects, ran `GC.start` and `GC.compact`, then acknowledged through the same protocol.

## 6. Generation Isolation & Binary Separation (`RR2-REG-005`, `RR2-REG-006`)

- Acknowledgement before native entry and a stale previous-generation acknowledgement are rejected; a fresh matching acknowledgement succeeds.
- Separate subprocesses load only the production `.so` (`TestHooks` absent) or the instrumented `.so` (`TestHooks` present); both calculate `30`.
- Production and test-hooks binaries remain isolated; test-only instrumentation is not present in the default build.

## 7. Synchronization Invariants

The active generation, entered generation, acknowledgement, deadline, completion, and trace sequence are all read or written under one mutex. The condition-variable wait releases and reacquires this mutex atomically, and its predicate is always rechecked under lock. Acknowledgement/timeout arbitration is linearized under the same lock; the winning path finalizes completion and clears the active generation before unlock. Late acknowledgements are recorded but rejected. No Ruby API or GVL reacquisition occurs while holding the mutex; GVL-held waits are finite.
