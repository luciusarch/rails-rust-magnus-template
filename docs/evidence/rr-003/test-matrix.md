# Scenario traceability

Tested source `a164e8e764ee72acd94089e5d0e526e1fe93511b`. The 164 scenarios are distinct from test and process counts.
Evidence-freeze totals {'PASS': 162, 'BLOCKED': 2}.

| ID | Requirement and expected result | Actual | Status | Verification |
|---|---|---|---|---|
| UT-001 | `Ok(30)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_001_computes_basic_positive_slice`) |
| UT-002 | `Ok(0)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_002_empty_slice_returns_zero`) |
| UT-003 | `Ok(0)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_003_all_zeros_returns_zero`) |
| UT-004 | `Ok(14)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_004_negative_integers_return_positive_sum_of_squares`) |
| UT-005 | `Ok(25)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_005_mixed_negative_and_positive_integers`) |
| UT-006 | `Ok(9_223_372_030_926_249_001)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_006_maximum_valid_single_square_input`) |
| UT-007 | `Err(MultiplicationOverflow)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_007_minimum_overflowing_single_square_input`) |
| UT-008 | `Err(MultiplicationOverflow)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_008_i64_max_multiplication_overflow`) |
| UT-009 | `Err(MultiplicationOverflow)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_009_i64_min_multiplication_overflow`) |
| UT-010 | `Err(AccumulationOverflow)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_010_accumulation_overflow_detected`) |
| UT-011 | `Ok(333_833_500)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_011_one_through_one_thousand`) |
| UT-012 | Parallel equals serial reference | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_012_fixed_seed_dataset_matches_serial_reference`) |
| UT-013 | Deterministic result | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_013_repeated_identical_computation_is_deterministic`) |
| UT-014 | `cfg!(panic = "unwind")`, isolated worker panic caught without abort, subsequent computation `Ok(30)` | Mapped current regression gates | PASS | `ext/rust_core/src/compute.rs` (`ut_014_panic_boundary_policy_and_rayon_unwind_recovery`) & `docs/ffi-safety.md` |
| IT-001 | Success | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-002 | `"RustCore aktif! Merhaba, Abdullah."` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-003 | `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-004 | `0` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-005 | `14` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-006 | `50` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-007 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-008 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-009 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-010 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-011 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-012 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-013 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-014 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-015 | `TypeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-016 | `RangeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-017 | `RangeError` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-018 | `9_223_372_030_926_249_001` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-019 | `RangeError` with deterministic message | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-020 | `RangeError` with deterministic message | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-021 | `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-022 | Unchanged array & `object_id` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-023 | `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-024 | Stable `333_833_500` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-025 | Initialized & `.so` loaded | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-026 | `TypeError`, `to_ary_calls == 0`, valid follow-up `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-027 | `TypeError`, `to_int_calls == 0`, valid follow-up `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-028 | `TypeError`, both call counts `0`, valid follow-up `30` | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` |
| IT-029 | `:vips` processor, `ActiveStorage::Transformers::Vips`, `Vips::LIBRARY_VERSION` loaded | Mapped current regression gates | PASS | `spec/active_storage_spec.rb` |
| IT-030 | Valid PNG output with `width == 8`, `height == 8` | Mapped current regression gates | PASS | `spec/active_storage_spec.rb` |
| IT-031 | `2.3.0 <= ver < 2.4.0`, `ruby-vips ~> 2.0`, `ignore: []` | Mapped current regression gates | PASS | `spec/active_storage_spec.rb` |
| RR2-UT-001 | Initialize callback state (`NotExecuted`) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_001_initialize_callback_state` |
| RR2-UT-002 | Successful callback completion | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_002_successful_callback_completion` |
| RR2-UT-003 | Typed computation error preserved | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_003_typed_computation_error` |
| RR2-UT-004 | Callback panic containment inside `trampoline` | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_004_callback_panic_containment` |
| RR2-UT-005 | Recovery after contained panic | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_005_recovery_after_contained_panic` |
| RR2-UT-006 | Callback not executed (no fabricated result) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_006_callback_not_executed_null_ptr_and_skip` |
| RR2-UT-007 | Interrupted/incomplete outcome (7-row arbitration) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_007_and_rr2_reg_001_arbitration_matrix_all_rows` |
| RR2-UT-008 | Success-path ownership cleanup (exact drop count) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_008_success_path_ownership_cleanup` |
| RR2-UT-009 | Error-path ownership cleanup (exact drop count) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_009_error_path_ownership_cleanup` |
| RR2-UT-010 | Panic-path ownership cleanup (incl. adversarial payload drop) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_010_and_rr2_reg_002_panic_and_adversarial_drop_cleanup` |
| RR2-UT-011 | Skipped/interrupted-path cleanup (exact drop count) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_011_skipped_and_interrupted_cleanup` |
| RR2-UT-012 | Rust-owned input isolation (`compute` independent of Ruby) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_012_rust_owned_input_isolation` |
| RR2-UT-013 | Concurrent pure Rust calls (`8` threads) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_013_concurrent_pure_rust_calls` |
| RR2-UT-014 | Deterministic errors across thread pools (`1, 2, 4, 8`) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_014_deterministic_errors_across_thread_pools` |
| RR2-UT-015 | Panic unwind configuration (`cfg!(panic = "unwind")`) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_015_panic_unwind_configuration` |
| RR2-UT-016 | Bridge state and second-invocation idempotency | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_016_bridge_state_and_sync_invariants` |
| RR2-IT-001 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-002 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-003 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-004 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-005 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-006 | Module init, `health_check`, calculation, `[]`, negative/mixed, frozen array | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-001`..`006`, `IT-021`, `IT-025`) |
| RR2-IT-007 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-008 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-009 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-010 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-011 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-012 | Invalid top-level/element `TypeError`, coercion rejection, `RangeError`, overflow | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-007`..`020`, `IT-026`..`028`) |
| RR2-IT-013 | Positive in-interval Ruby thread progress while GVL released | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-013 & RR2-REG-004`) |
| RR2-IT-014 | GVL-held negative control times out without in-interval ack | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-014`) |
| RR2-IT-015 | Production path concurrency + no `TestHooks` in production build | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`RR2-IT-015`) |
| RR2-IT-016 | Production post-snapshot mutation, Ruby allocation, `GC.start`, `GC.compact` | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-016..019`) |
| RR2-IT-017 | Production post-snapshot mutation, Ruby allocation, `GC.start`, `GC.compact` | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-016..019`) |
| RR2-IT-018 | Production post-snapshot mutation, Ruby allocation, `GC.start`, `GC.compact` | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-016..019`) |
| RR2-IT-019 | Production post-snapshot mutation, Ruby allocation, `GC.start`, `GC.compact` | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-016..019`) |
| RR2-IT-020 | Interrupt delivered before native method entry is distinguished from callback cleanup | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-IT-020`); `RR2-REG-009` proves post-state-init cleanup |
| RR2-IT-021 | `Thread#raise` deferred delivery after native exit & recovery | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-IT-021`) |
| RR2-IT-022 | `Thread#kill` cleanup & `Thread.handle_interrupt(:never)` masking | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-IT-022`) |
| RR2-IT-023 | Native panic containment in isolated subprocess -> Ruby `fatal` | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-IT-023`) |
| RR2-IT-024 | Subsequent healthy calls + Rails Active Storage variant smoke test | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`IT-023`, `IT-025`) + `spec/active_storage_spec.rb` (`IT-029`..`031`) |
| RR2-ST-001 | `2, 4, 8, 16` concurrent Ruby callers (`10` iters x `[1..1000]` each) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-001`..`004`) |
| RR2-ST-002 | `2, 4, 8, 16` concurrent Ruby callers (`10` iters x `[1..1000]` each) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-001`..`004`) |
| RR2-ST-003 | `2, 4, 8, 16` concurrent Ruby callers (`10` iters x `[1..1000]` each) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-001`..`004`) |
| RR2-ST-004 | `2, 4, 8, 16` concurrent Ruby callers (`10` iters x `[1..1000]` each) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-001`..`004`) |
| RR2-ST-005 | Isolated subprocess `RAYON_NUM_THREADS=1` | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-005`) |
| RR2-ST-006 | Separate subprocesses `RAYON_NUM_THREADS=2, 4, 8` | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-006`) |
| RR2-ST-007 | Mixed valid, `TypeError`, deterministic `RangeError` (`8` threads x `20` iters) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-007`) |
| RR2-ST-008 | Concurrent `GC.start`, `GC.compact`, allocations + `8` callers | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-008`) |
| RR2-ST-009 | Repeated interrupt (`12` cycles) and recovery under watchdog | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-ST-009`) |
| RR2-ST-010 | Bounded seeded high-concurrency soak under OS watchdog (`200` ops) | Mapped current regression gates | PASS | `spec/concurrency_stress_spec.rb` (`RR2-ST-010`) |
| RR2-REG-001 | Simultaneous contained native panic + MRI `Thread#raise` -> MRI wins | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_007_and_rr2_reg_001...` + `spec/panic_interrupt_spec.rb` |
| RR2-REG-002 | Panic payload whose `Drop` panics (`AdversarialDropPayload`) | Mapped current regression gates | PASS | `gvl::tests::rr2_ut_010_and_rr2_reg_002...` + `spec/panic_interrupt_spec.rb` |
| RR2-REG-003 | Nested Ruby `rescue`/`ensure` and `$!` preservation | Mapped current regression gates | PASS | `spec/rust_core_spec.rb` (`RR2-REG-003`) |
| RR2-REG-004 | Observer Ruby work and acknowledgement are recorded in the synchronization protocol | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-IT-013 & RR2-REG-004`) |
| RR2-REG-005 | Generation IDs reject premature and stale cross-generation acks | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-REG-005`) |
| RR2-REG-006 | Isolated production (`613,776` B) vs test-hooks (`679,952` B) `.so` | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-REG-006`) + build checks |
| RR2-REG-007 | Coherent generation publication and fresh acknowledgement under 128 repeated observer/producer interleavings | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-REG-007`), process watchdog `25s` |
| RR2-REG-008 | Scheduler-independent positive acknowledgement and negative-control timeout/completion ordering (24 repetitions each) | Mapped current regression gates | PASS | `spec/concurrency_hooks_spec.rb` (`RR2-REG-008`), protocol sequence traces |
| RR2-REG-009 | Pending Ruby interrupt skips the callback after native state/protected call initialization; exact cleanup and recovery (24 repetitions) | Mapped current regression gates | PASS | `spec/panic_interrupt_spec.rb` (`RR2-REG-009`), Ruby `3.4.13` event counters |
| RR3-DT-001 | Fixed seed identical bytes | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_fixed_seed_bytes_and_counts |
| RR3-IM-001 | Ruby checked kernel exact | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-001 | Monotonic durations | 36.log exit 0; 37.log exit 0 | PASS | benchmarks/validation.py; raw clock and duration fields |
| RR3-CP-001 | Isolated Rayon 1 | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_actual_rayon_worker_counts |
| RR3-RP-001 | Complete bounded Smoke | 36.log exit 0; 37.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Complete Smoke evidence |
| RR3-QA-001 | Prior Rust debug/release regressions | 11.log exit 0; 12.log exit 0; 13.log exit 0; 14.log exit 0 | PASS | ext/rust_core/src; historic crosswalk |
| RR3-DT-002 | Different seeds distinct/repeatable | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_fixed_seed_bytes_and_counts |
| RR3-IM-002 | Python checked kernel exact | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-002 | Warm-ups excluded | 36.log exit 0; 37.log exit 0 | PASS | benchmarks/metrics.py; Smoke measured and warm-up arrays |
| RR3-CP-002 | Fresh Rayon 2/4/8 | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_actual_rayon_worker_counts |
| RR3-RP-002 | Full Standard coverage | Exact Standard plan checked; local WSL campaign unavailable | BLOCKED | benchmarks/tests/test_pipeline.py; MeasurementTests.test_exact_standard_plan_without_running_it; local Standard |
| RR3-QA-002 | Prior Rails/RSpec regressions | 20.log exit 0; 21.log exit 0; 22.log exit 0 | PASS | spec/; historic crosswalk |
| RR3-DT-003 | Exact counts at each size | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_fixed_seed_bytes_and_counts |
| RR3-IM-003 | Sequential Rust checked | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-003 | Independent process IDs | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-CP-003 | Caller totals 1/2/4/8 | 35.log exit 0; caller totals tested as portable adapter checks outside a Standard campaign | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_matched_caller_totals_outside_campaign |
| RR3-RP-003 | Invalid CLI rejected | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_invalid_cli |
| RR3-QA-003 | Native GVL regression | 22.log exit 0 | PASS | spec/concurrency_hooks_spec.rb; spec/panic_interrupt_spec.rb |
| RR3-DT-004 | All adapters decode golden bytes | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-IM-004 | Actual production Rayon kernel | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-004 | Known median | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-004 | Matched held/released parity | 36.log exit 0; 41.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; benchmark-results.json; control build hash and paired configuration |
| RR3-RP-004 | Timeout/kill/reap | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_timeout_reaps_and_captures_bounded_stderr |
| RR3-QA-004 | Input immutability | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Ruby and Python immutable fixture tests |
| RR3-DT-005 | Digest verified; corruption rejected | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_digest_oracle_and_truncation |
| RR3-IM-005 | Ordinary FFI exact | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-005 | Known interpolated p95 | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-005 | Actual per-call latency | 36.log exit 0; 37.log exit 0 | PASS | benchmarks/ruby/concurrency.rb; benchmark-results.json |
| RR3-RP-005 | Wrong oracle result excluded | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_wrong_oracle_and_fixture_length_fail |
| RR3-QA-005 | Accurate toolchain/environment | 01.log exit 0; 02.log exit 0; 03.log exit 0; 04.log exit 0; 05.log exit 0; 06.log exit 0; 07.log exit 0; 33.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Script capabilities and locked environment |
| RR3-DT-006 | Known-answer fixture exact | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-IM-006 | Small cross-language equivalence | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-006 | Known mean/min/max | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-006 | Group wall denominator | 35.log exit 0; 37.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall; benchmark-results.json |
| RR3-RP-006 | Schema and semantic negatives | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-QA-006 | Source/build SHA and binary hash | 34.log exit 0; 36.log exit 0; 37.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Build manifest; production and control digest joins |
| RR3-DT-007 | Empty and zeros return zero | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-IM-007 | Large cross-language equivalence | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-MS-007 | Known SD/CV | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-007 | RSS backend and byte conversion | 35.log exit 0; 41.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_timeout_reaps_and_captures_bounded_stderr; memory-cpu-report.md |
| RR3-RP-007 | Exact large integers round-trip | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-QA-007 | Scope separation | 39.log exit 0 | PASS | benchmarks/result.schema.json; incompatible scope rejection |
| RR3-DT-008 | Signed mix identical | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_all_adapters_decode_and_match_oracle |
| RR3-IM-008 | Strict types/range/precedence | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_python_precedence_and_immutability; IntegrationTests.test_strict_native_and_ruby_semantics |
| RR3-MS-008 | Throughput units and weighting | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-008 | User/system CPU | 35.log exit 0; 41.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_timeout_reaps_and_captures_bounded_stderr; memory-cpu-report.md |
| RR3-RP-008 | CSV agrees with JSON | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-QA-008 | Security/dependency gates | 23.log exit 0; 24.log exit 0; 25.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Security gates |
| RR3-DT-009 | Both overflow classes | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; IntegrationTests.test_rust_overflow_classes; ruby_semantics.rb |
| RR3-IM-009 | Checked overflow, stable public error | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_python_precedence_and_immutability; IntegrationTests.test_strict_native_and_ruby_semantics |
| RR3-MS-009 | Speedup/efficiency baselines | 37.log exit 0; 41.log exit 0 | PASS | benchmarks/reporting.py; rayon-speedup.svg; rayon-efficiency.svg |
| RR3-CP-009 | Fresh lifetime RSS | 35.log exit 0; 41.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_timeout_reaps_and_captures_bounded_stderr; memory-cpu-report.md |
| RR3-RP-009 | Markdown/SVG derived from rows | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-QA-009 | No generated binaries/bulk fixtures | 26.log exit 0; 27.log exit 0; 30.log exit 0; 40.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; Tracked files and locked dependencies |
| RR3-DT-010 | Malformation/truncation rejected | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; DatasetTests.test_digest_oracle_and_truncation; IntegrationTests.test_wrong_oracle_and_fixture_length_fail |
| RR3-IM-010 | No hooks in ordinary binary | 17.log exit 0; 29.log exit 0; 35.log exit 0 | PASS | benchmarks/ruby/native_ffi.rb; production hook checks |
| RR3-MS-010 | Invalid/insufficient samples | 35.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; MeasurementTests.test_statistics_and_group_wall |
| RR3-CP-010 | GC/profiler capability inventory | 33.log exit 0; 37.log exit 0 | PASS | environment.json; raw GC and profiler capability inventory |
| RR3-RP-010 | Report without rerunning | 39.log exit 0 | PASS | benchmarks/tests/test_pipeline.py; ResultTests.test_schema_negatives_and_reproducible_reports |
| RR3-QA-010 | Final HEAD mandatory CI | Final remote HEAD CI status belongs to the delivery report | BLOCKED | benchmarks/tests/test_pipeline.py; Final draft PR HEAD checks |

Detailed actuals, SHA and evidence joins are in [validation.json](validation.json).
