# RR-001 Test Traceability Matrix

**Validated Source SHA:** `5be11b16192c17efac745c145f5f5b638979ade4`
**Rust Unit Suite:** `17` tests (`14` matrix scenarios `UT-001`–`UT-014` + `format_health_check` + `2` `ComputeError` formatting tests) — **17 passed, 0 failed** in both Debug and Release (`--locked`).
**Ruby Integration Suite:** `25` RSpec examples (`IT-001`–`IT-025`) using freshly compiled `lib/rust_core/rust_core.so` — **25 passed, 0 failed**.

## Rust Unit Test Matrix (`UT-001` – `UT-014`)

| Test ID | Scenario | Location | Expected Result | Actual Result (Debug & Release) | Evidence Reference | Status |
|---|---|---|---|---|---|---|
| `UT-001` | `[1, 2, 3, 4]` | `ext/rust_core/src/compute.rs` (`ut_001_computes_basic_positive_slice`) | `Ok(30)` | `Ok(30)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-002` | Empty slice `[]` | `ext/rust_core/src/compute.rs` (`ut_002_empty_slice_returns_zero`) | `Ok(0)` | `Ok(0)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-003` | `[0, 0, 0]` | `ext/rust_core/src/compute.rs` (`ut_003_all_zeros_returns_zero`) | `Ok(0)` | `Ok(0)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-004` | `[-1, -2, -3]` | `ext/rust_core/src/compute.rs` (`ut_004_negative_integers_return_positive_sum_of_squares`) | `Ok(14)` | `Ok(14)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-005` | `[-3, 4]` | `ext/rust_core/src/compute.rs` (`ut_005_mixed_negative_and_positive_integers`) | `Ok(25)` | `Ok(25)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-006` | `[3_037_000_499]` | `ext/rust_core/src/compute.rs` (`ut_006_maximum_valid_single_square_input`) | `Ok(9_223_372_030_926_249_001)` | `Ok(9_223_372_030_926_249_001)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-007` | `[3_037_000_500]` | `ext/rust_core/src/compute.rs` (`ut_007_minimum_overflowing_single_square_input`) | `Err(MultiplicationOverflow)` | `Err(MultiplicationOverflow)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-008` | `[i64::MAX]` | `ext/rust_core/src/compute.rs` (`ut_008_i64_max_multiplication_overflow`) | `Err(MultiplicationOverflow)` | `Err(MultiplicationOverflow)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-009` | `[i64::MIN]` | `ext/rust_core/src/compute.rs` (`ut_009_i64_min_multiplication_overflow`) | `Err(MultiplicationOverflow)` | `Err(MultiplicationOverflow)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-010` | `[2_147_483_648, 2_147_483_648]` | `ext/rust_core/src/compute.rs` (`ut_010_accumulation_overflow_detected`) | `Err(AccumulationOverflow)` | `Err(AccumulationOverflow)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-011` | `(1..=1000)` | `ext/rust_core/src/compute.rs` (`ut_011_one_through_one_thousand`) | `Ok(333_833_500)` | `Ok(333_833_500)` (`passed`) | `validation-report.md` | `PASS` |
| `UT-012` | Fixed-seed 4,096-element dataset | `ext/rust_core/src/compute.rs` (`ut_012_fixed_seed_dataset_matches_serial_reference`) | Parallel equals serial reference | Exact equality (`passed`) | `validation-report.md` | `PASS` |
| `UT-013` | Repeated 32x identical computation | `ext/rust_core/src/compute.rs` (`ut_013_repeated_identical_computation_is_deterministic`) | Deterministic result | Identical across 32 runs (`passed`) | `validation-report.md` | `PASS` |
| `UT-014` | Panic boundary (`panic="unwind"` + isolated Rayon `catch_unwind` recovery) | `ext/rust_core/src/compute.rs` (`ut_014_panic_boundary_policy_and_rayon_unwind_recovery`) & `docs/ffi-safety.md` | `cfg!(panic = "unwind")`, isolated worker panic caught without abort, subsequent computation `Ok(30)` | Verified in Debug & Release (`passed`) + Magnus `0.8.5` source audit | `validation-report.md`, `docs/ffi-safety.md` | `PASS` |

## Ruby Integration Test Matrix (`IT-001` – `IT-025`)

| Test ID | Scenario | Location | Expected Result | Actual Result | Evidence Reference | Status |
|---|---|---|---|---|---|---|
| `IT-001` | Native extension loading | `spec/rust_core_spec.rb` | Success | `passed` | `validation-report.md` | `PASS` |
| `IT-002` | `health_check("Abdullah")` | `spec/rust_core_spec.rb` | `"RustCore aktif! Merhaba, Abdullah."` | `"RustCore aktif! Merhaba, Abdullah."` (`passed`) | `validation-report.md` | `PASS` |
| `IT-003` | `[ 1, 2, 3, 4 ]` | `spec/rust_core_spec.rb` | `30` | `30` (`passed`) | `validation-report.md` | `PASS` |
| `IT-004` | Empty array `[]` | `spec/rust_core_spec.rb` | `0` | `0` (`passed`) | `validation-report.md` | `PASS` |
| `IT-005` | Negative integers `[ -1, -2, -3 ]` | `spec/rust_core_spec.rb` | `14` | `14` (`passed`) | `validation-report.md` | `PASS` |
| `IT-006` | Mixed `[ -3, 4, -5, 0 ]` | `spec/rust_core_spec.rb` | `50` | `50` (`passed`) | `validation-report.md` | `PASS` |
| `IT-007` | `"123"` instead of Array | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-008` | `nil` instead of Array | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-009` | `123` instead of Array | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-010` | `[ 1, "2" ]` | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-011` | `[ 1, 2.5 ]` | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-012` | `[ nil ]` | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-013` | `[ true ]` and `[ false ]` | `spec/rust_core_spec.rb` | `TypeError` | Both raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-014` | `[ [ 1, 2 ] ]` | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-015` | `[ :symbol ]` | `spec/rust_core_spec.rb` | `TypeError` | Raised `TypeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-016` | `[ 2**63 ]` | `spec/rust_core_spec.rb` | `RangeError` | Raised `RangeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-017` | `[ -(2**63) - 1 ]` | `spec/rust_core_spec.rb` | `RangeError` | Raised `RangeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-018` | `[ 3_037_000_499 ]` | `spec/rust_core_spec.rb` | `9_223_372_030_926_249_001` | `9_223_372_030_926_249_001` (`passed`) | `validation-report.md` | `PASS` |
| `IT-019` | `[ 3_037_000_500 ]` | `spec/rust_core_spec.rb` | `RangeError` | Raised `RangeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-020` | `[ 2_147_483_648, 2_147_483_648 ]` | `spec/rust_core_spec.rb` | `RangeError` | Raised `RangeError` (`passed`) | `validation-report.md` | `PASS` |
| `IT-021` | `[ 1, 2, 3, 4 ].freeze` | `spec/rust_core_spec.rb` | `30` | `30` (`passed`) | `validation-report.md` | `PASS` |
| `IT-022` | Input mutation check | `spec/rust_core_spec.rb` | Unchanged array & `object_id` | Unchanged (`passed`) | `validation-report.md` | `PASS` |
| `IT-023` | Valid call after errors | `spec/rust_core_spec.rb` | `30` | `30` (`passed`) | `validation-report.md` | `PASS` |
| `IT-024` | Repeated 20x valid calls | `spec/rust_core_spec.rb` | Stable `333_833_500` | Stable `333_833_500` (`passed`) | `validation-report.md` | `PASS` |
| `IT-025` | Rails boot & initializer | `spec/rust_core_spec.rb` | Initialized & `.so` loaded | Initialized & `.so` loaded (`passed`) | `validation-report.md` | `PASS` |
