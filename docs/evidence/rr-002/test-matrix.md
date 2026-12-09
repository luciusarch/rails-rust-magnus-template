# RR-002 Complete Scenario Traceability Matrix (101 Combined Scenarios)

- **Validated Source Revision:** `1cb3c8ac592ffdda30839c8ca06f2116149cf4dc`
- **Combined Scenario Accounting:**
  - `RR-001` mandatory regression scenarios: `45` (`45 PASSED`, `0 FAILED`, `0 BLOCKED`)
  - Original `RR-002` named scenarios: `50` (`16` Rust/Bridge `RR2-UT-*` + `24` Integration `RR2-IT-*` + `10` Stress `RR2-ST-*`) -> `50 PASSED`, `0 FAILED`, `0 BLOCKED`
  - Supplemental `RR-002` regression scenarios (`RR2-REG-001`..`006`): `6` -> `6 PASSED`, `0 FAILED`, `0 BLOCKED`
  - **Total RR-002 named scenarios:** `56` (`56 PASSED`)
  - **Combined mandatory scope:** `101` (`101 PASSED`)
- **Separate Actual Executed Test & Example Counts on `1cb3c8ac`:**
  - `cargo test --locked` (default features, debug): `35 passed; 0 failed; 0 ignored`
  - `cargo test --locked --features rr002-test-hooks` (debug): `35 passed; 0 failed; 0 ignored`
  - `cargo test --locked --release` (default features): `35 passed; 0 failed; 0 ignored`
  - `cargo test --locked --release --features rr002-test-hooks`: `35 passed; 0 failed; 0 ignored`
  - `RAILS_ENV=test bundle exec rspec --format documentation`: `55 examples, 0 failures` (spawning isolated `SubprocessWatchdog` child Ruby processes per concurrency/panic/interrupt/RAYON_NUM_THREADS assertion)

## 1. Retained RR-001 Regression Summary (45 / 45 PASS)

| Group | Scenarios | Verification Location | Status |
|---|---|---|---|
| Rust Unit (`UT-001`..`UT-014`) | `14` scenarios (`19` Rust tests in `compute.rs` / `error.rs`) | `ext/rust_core/src/compute.rs`, `error.rs` | `PASS` |
| Ruby/Rails & Security (`IT-001`..`IT-031`) | `31` scenarios (`IT-001`..`IT-028` + determinism in `spec/rust_core_spec.rb`; `IT-029`..`IT-031` in `spec/active_storage_spec.rb`) | `spec/rust_core_spec.rb`, `spec/active_storage_spec.rb` | `PASS` |

## 2. RR-002 Rust Native & Bridge Scenarios (RR2-UT-001..016 — 16 / 16 PASS)

| Scenario | Description | Rust Test Function | Status |
|---|---|---|---|
| `RR2-UT-001` | Initialize callback state (`NotExecuted`) | `gvl::tests::rr2_ut_001_initialize_callback_state` | `PASS` |
| `RR2-UT-002` | Successful callback completion | `gvl::tests::rr2_ut_002_successful_callback_completion` | `PASS` |
| `RR2-UT-003` | Typed computation error preserved | `gvl::tests::rr2_ut_003_typed_computation_error` | `PASS` |
| `RR2-UT-004` | Callback panic containment inside `trampoline` | `gvl::tests::rr2_ut_004_callback_panic_containment` | `PASS` |
| `RR2-UT-005` | Recovery after contained panic | `gvl::tests::rr2_ut_005_recovery_after_contained_panic` | `PASS` |
| `RR2-UT-006` | Callback not executed (no fabricated result) | `gvl::tests::rr2_ut_006_callback_not_executed_null_ptr_and_skip` | `PASS` |
| `RR2-UT-007` | Interrupted/incomplete outcome (7-row arbitration) | `gvl::tests::rr2_ut_007_and_rr2_reg_001_arbitration_matrix_all_rows` | `PASS` |
| `RR2-UT-008` | Success-path ownership cleanup (exact drop count) | `gvl::tests::rr2_ut_008_success_path_ownership_cleanup` | `PASS` |
| `RR2-UT-009` | Error-path ownership cleanup (exact drop count) | `gvl::tests::rr2_ut_009_error_path_ownership_cleanup` | `PASS` |
| `RR2-UT-010` | Panic-path ownership cleanup (incl. adversarial payload drop) | `gvl::tests::rr2_ut_010_and_rr2_reg_002_panic_and_adversarial_drop_cleanup` | `PASS` |
| `RR2-UT-011` | Skipped/interrupted-path cleanup (exact drop count) | `gvl::tests::rr2_ut_011_skipped_and_interrupted_cleanup` | `PASS` |
| `RR2-UT-012` | Rust-owned input isolation (`compute` independent of Ruby) | `gvl::tests::rr2_ut_012_rust_owned_input_isolation` | `PASS` |
| `RR2-UT-013` | Concurrent pure Rust calls (`8` threads) | `gvl::tests::rr2_ut_013_concurrent_pure_rust_calls` | `PASS` |
| `RR2-UT-014` | Deterministic errors across thread pools (`1, 2, 4, 8`) | `gvl::tests::rr2_ut_014_deterministic_errors_across_thread_pools` | `PASS` |
| `RR2-UT-015` | Panic unwind configuration (`cfg!(panic = "unwind")`) | `gvl::tests::rr2_ut_015_panic_unwind_configuration` | `PASS` |
| `RR2-UT-016` | Bridge state and second-invocation idempotency | `gvl::tests::rr2_ut_016_bridge_state_and_sync_invariants` | `PASS` |

## 3. RR-002 Ruby & Rails Integration Scenarios (RR2-IT-001..024 — 24 / 24 PASS)

| Scenario | Description | Verification Location | Status |
|---|---|---|---|
| `RR2-IT-001`..`006` | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) | `PASS` |
| `RR2-IT-007`..`012` | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) | `PASS` |
| `RR2-IT-013` | Positive in-interval Ruby thread progress while GVL released | `spec/concurrency_hooks_spec.rb` (`RR2-IT-013 & RR2-REG-004`) | `PASS` |
| `RR2-IT-014` | GVL-held negative control times out without in-interval ack | `spec/concurrency_hooks_spec.rb` (`RR2-IT-014`) | `PASS` |
| `RR2-IT-015` | Production path concurrency + no `TestHooks` in production build | `spec/rust_core_spec.rb` (`RR2-IT-015`) | `PASS` |
| `RR2-IT-016`..`019` | Production post-snapshot mutation, Ruby allocation, `GC.start`, `GC.compact` | `spec/concurrency_hooks_spec.rb` (`RR2-IT-016..019`) | `PASS` |
| `RR2-IT-020` | Deliverable pending interrupt skips callback & preserves cleanup | `spec/panic_interrupt_spec.rb` (`RR2-IT-020`) | `PASS` |
| `RR2-IT-021` | `Thread#raise` deferred delivery after native exit & recovery | `spec/panic_interrupt_spec.rb` (`RR2-IT-021`) | `PASS` |
| `RR2-IT-022` | `Thread#kill` cleanup & `Thread.handle_interrupt(:never)` masking | `spec/panic_interrupt_spec.rb` (`RR2-IT-022`) | `PASS` |
| `RR2-IT-023` | Native panic containment in isolated subprocess -> Ruby `fatal` | `spec/panic_interrupt_spec.rb` (`RR2-IT-023`) | `PASS` |
| `RR2-IT-024` | Subsequent healthy calls + Rails Active Storage variant smoke test | `spec/rust_core_spec.rb` (`IT-023`, `IT-025`) + `spec/active_storage_spec.rb` (`IT-029`..`031`) | `PASS` |

## 4. RR-002 Concurrency & Stress Scenarios (RR2-ST-001..010 — 10 / 10 PASS)

| Scenario | Description | Verification Location | Status |
|---|---|---|---|
| `RR2-ST-001`..`004` | `2, 4, 8, 16` concurrent Ruby callers (`10` iters x `[1..1000]` each) | `spec/concurrency_stress_spec.rb` (`RR2-ST-001`..`004`) | `PASS` |
| `RR2-ST-005` | Isolated subprocess `RAYON_NUM_THREADS=1` | `spec/concurrency_stress_spec.rb` (`RR2-ST-005`) | `PASS` |
| `RR2-ST-006` | Separate subprocesses `RAYON_NUM_THREADS=2, 4, 8` | `spec/concurrency_stress_spec.rb` (`RR2-ST-006`) | `PASS` |
| `RR2-ST-007` | Mixed valid, `TypeError`, deterministic `RangeError` (`8` threads x `20` iters) | `spec/concurrency_stress_spec.rb` (`RR2-ST-007`) | `PASS` |
| `RR2-ST-008` | Concurrent `GC.start`, `GC.compact`, allocations + `8` callers | `spec/concurrency_stress_spec.rb` (`RR2-ST-008`) | `PASS` |
| `RR2-ST-009` | Repeated interrupt (`12` cycles) and recovery under watchdog | `spec/panic_interrupt_spec.rb` (`RR2-ST-009`) | `PASS` |
| `RR2-ST-010` | Bounded seeded high-concurrency soak under OS watchdog (`200` ops) | `spec/concurrency_stress_spec.rb` (`RR2-ST-010`) | `PASS` |

## 5. Supplemental Mandatory Scenarios (RR2-REG-001..006 — 6 / 6 PASS)

| Scenario | Description | Verification Location | Status |
|---|---|---|---|
| `RR2-REG-001` | Simultaneous contained native panic + MRI `Thread#raise` -> MRI wins | `gvl::tests::rr2_ut_007_and_rr2_reg_001...` + `spec/panic_interrupt_spec.rb` | `PASS` |
| `RR2-REG-002` | Panic payload whose `Drop` panics (`AdversarialDropPayload`) | `gvl::tests::rr2_ut_010_and_rr2_reg_002...` + `spec/panic_interrupt_spec.rb` | `PASS` |
| `RR2-REG-003` | Nested Ruby `rescue`/`ensure` and `$!` preservation | `spec/rust_core_spec.rb` (`RR2-REG-003`) | `PASS` |
| `RR2-REG-004` | Observer starts first via `Queue` + non-blocking `entered?` | `spec/concurrency_hooks_spec.rb` (`RR2-IT-013 & RR2-REG-004`) | `PASS` |
| `RR2-REG-005` | Generation IDs reject premature and stale cross-generation acks | `spec/concurrency_hooks_spec.rb` (`RR2-REG-005`) | `PASS` |
| `RR2-REG-006` | Isolated production (`613,776` B) vs test-hooks (`645,024` B) `.so` | `spec/concurrency_hooks_spec.rb` (`RR2-REG-006`) + build checks | `PASS` |
