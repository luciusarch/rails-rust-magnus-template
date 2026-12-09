# RR-002 Concurrency, GVL Progress & Snapshot Isolation Report

- **Validated Source Revision:** `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`
- **Production Binary:** `lib/rust_core/rust_core.so` (`613,776` bytes, `default` features, `TestHooks` absent)
- **Instrumented Test Binary:** `tmp/rr002_test_hooks/rust_core.so` (`645,024` bytes, `--features rr002-test-hooks`)

## 1. Positive In-Interval Ruby Thread Progress (`RR2-IT-013`, `RR2-REG-004`)

Using observer-first `Queue` readiness (`observer_ready`, `start_producer`) and non-blocking `TestHooks.entered?(gen)` polling on a `Condvar`-backed bounded wait (`3000 ms` deadline) through `gvl::call_without_gvl`:

- **Subprocess Exit Status:** `0` (`timed_out: false`)
- **Live Captured JSON Output:**
```json
{
  "gen": 1,
  "probe_result": "ok",
  "events": [
    "native_entered",
    "ruby_work_done",
    "ruby_acknowledged",
    "native_observed_ack_and_returned"
  ],
  "drop_count": 1
}
```
- **Interpretation:** The observer thread executed `Array.new(250)` Ruby work and called `TestHooks.acknowledge_progress(gen)` strictly *after* `native_entered` and strictly *before* `native_observed_ack_and_returned`, proving the MRI GVL was released during the native interval and callback cleanup ran exactly once (`drop_count == 1`).

## 2. GVL-Held Negative Control (`RR2-IT-014`)

Equivalent observer synchronization executed against `TestHooks.probe_with_gvl_held(gen, 250)` (holding the GVL inside the `250 ms` `Condvar::wait_timeout` interval):

- **Subprocess Exit Status:** `0` (`timed_out: false`)
- **Live Captured JSON Output:**
```json
{
  "gen": 1,
  "probe_result": "timed_out",
  "acked_inside_interval": false,
  "events": [
    "gvl_held_probe_returned",
    "observer_saw_entry_after_gvl_released",
    "observer_ran_after_probe_returned"
  ],
  "drop_count": 1
}
```
- **Interpretation:** Because the GVL remained held during the `250 ms` probe, the observer thread could not execute Ruby code until *after* `gvl_held_probe_returned`. `acknowledge_progress(gen)` returned `false` (interval already exited, `ActiveGenGuard` cleared `ACTIVE_GEN`).

## 3. Generation Isolation (`RR2-REG-005`)

Verified in `spec/concurrency_hooks_spec.rb`:
- `acknowledge_progress(gen1)` before `probe_without_gvl(gen1)` enters returns `false` (`premature_ack: false`).
- Inside `gen2`, `acknowledge_progress(gen1)` returns `false` (`stale_ack_rejected: true`) while `acknowledge_progress(gen2)` returns `true` (`fresh_ack_accepted: true`).

## 4. Production Snapshot Isolation & Concurrent GC (`RR2-IT-015`, `RR2-IT-016`..`019`)

Exercised the real `RustCore.parallel_sum_of_squares([1, 2, 3, 4])` entrypoint using `TestHooks.arm_production_barrier(gen, 3000)` inside `gvl::run_parallel_sum_of_squares` right after GVL-held `Vec<i64>` copy and release:

- **Subprocess Exit Status:** `0` (`timed_out: false`)
- **Live Captured JSON Output:**
```json
{
  "gen": 1,
  "sum": 30,
  "mutated_input": [999, 999, 999],
  "observer_done": true,
  "barrier_acknowledged": true,
  "compact_supported": true
}
```
- **Production Binary Isolation (`RR2-REG-006`, `RR2-IT-015`):** Separate subprocesses verified `$LOADED_FEATURES` loaded exclusively `lib/rust_core/rust_core.so` (`has_test_hooks: false`, `sum: 30`) vs `tmp/rr002_test_hooks/rust_core.so` (`has_test_hooks: true`, `sum: 30`).
