# RR-002 Acceptance Criteria & Traceability Matrix (AC-01 through AC-39)

- **Corrective source revision:** Recorded in `validation.json` after the code/test commit.
- **Combined Mandatory Scenarios:** `104` (`45` RR-001 regression + `50` original RR-002 + `9` supplemental RR-002)

| AC ID | Requirement Summary | Verification Scenarios / Checks | Status | Evidence Reference |
|---|---|---|---|---|
| `RR2-AC-01` | Verified RR-001 baseline preserved | `baseline.md`, `RR-001` CI parity | `PASS` | `docs/evidence/rr-002/baseline.md` |
| `RR2-AC-02` | Approved toolchains & dependency versions preserved | Ruby `3.4.13`, Rust `1.100.1`, Magnus `0.8.5`, `rb-sys 0.9.130`, Rayon `1.12.0`, `Cargo.lock` diff | `PASS` | `docs/evidence/rr-002/baseline.md`, `validation-report.md` |
| `RR2-AC-03` | Exact-version MRI, Magnus, and `rb-sys` source audit documented | Ruby `3.4.13`, Magnus `0.8.5`, `rb-sys 0.9.130` source/binding signatures | `PASS` | `docs/evidence/rr-002/source-audit.md` |
| `RR2-AC-04` | Real production GVL-release path implemented | `ext/rust_core/src/gvl.rs`, `ffi.rs`, `RR2-IT-015`, `RR2-IT-016..019` | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-05` | Strict Ruby validation remains under the GVL | `ffi.rs` (`RArray::from_value`, `Integer::from_value`), `IT-007`..`IT-015`, `IT-026`..`IT-028` | `PASS` | `docs/evidence/rr-002/test-matrix.md` |
| `RR2-AC-06` | No borrowed Ruby data used during native computation | `RR2-UT-012`, `RR2-IT-016..019` | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-07` | No Ruby API access from Rayon workers | `compute.rs` has zero `magnus`/`rb-sys` dependencies; `unsafe-safety-audit.md` | `PASS` | `docs/evidence/rr-002/unsafe-safety-audit.md` |
| `RR2-AC-08` | Unsafe boundary is minimal and documented | `gvl.rs` `trampoline` + `call_without_gvl` with `#![deny(unsafe_op_in_unsafe_fn)]` | `PASS` | `docs/evidence/rr-002/unsafe-safety-audit.md` |
| `RR2-AC-09` | Callback-state ownership and lifetime are verified | `RR2-UT-001`, `006`, `008`–`011`, `016` | `PASS` | `docs/evidence/rr-002/test-matrix.md`, `unsafe-safety-audit.md` |
| `RR2-AC-10` | Ruby non-local jumps cannot bypass owned Rust cleanup | `ProtectedCallArgs` (`Copy`, `!needs_drop`), `RR2-IT-021`–`022`, `RR2-REG-003`, `RR2-REG-009` | `PASS` | `docs/evidence/rr-002/unsafe-safety-audit.md`, `panic-interrupt-report.md` |
| `RR2-AC-11` | Rust panic cannot cross the new `extern "C"` callback | `trampoline` + `capture_and_dispose_panic`, `RR2-UT-004`, `005`, `010`, `RR2-IT-023` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md` |
| `RR2-AC-12` | Panic behavior verified using an appropriate runtime harness | Isolated subprocess harness `RR2-IT-023`, `RR2-REG-002` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md` |
| `RR2-AC-13` | GVL is reacquired before Ruby result or exception construction | `resolve_execution` + mapping in `run_parallel_sum_of_squares` post-`protect` | `PASS` | `docs/evidence/rr-002/source-audit.md`, `unsafe-safety-audit.md` |
| `RR2-AC-14` | Existing public method names and arity preserved | `RR2-IT-001`..`006`, `IT-001`..`006`, `IT-025` | `PASS` | `docs/evidence/rr-002/test-matrix.md` |
| `RR2-AC-15` | Existing `TypeError` and `RangeError` contract preserved | `RR2-IT-007`..`012`, `IT-007`..`020`, `IT-026`..`028` | `PASS` | `docs/evidence/rr-002/test-matrix.md` |
| `RR2-AC-16` | Deterministic overflow message preserved | `RR2-UT-014`, `RR2-IT-011`, `012`, `RR2-ST-007` | `PASS` | `docs/evidence/rr-002/stress-report.md` |
| `RR2-AC-17` | Genuine in-interval Ruby thread progress demonstrated | `RR2-IT-013`, synchronized observer-work/acknowledgement/native-completion trace | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-18` | GVL-held negative control safely differentiates the paths | `RR2-IT-014`, synchronized timeout-before-rejected-ack trace | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-19` | Concurrent Ruby mutation cannot change the native snapshot | `RR2-IT-016` (production barrier) | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-20` | Concurrent allocation and garbage collection tests pass | `RR2-IT-017`..`019`, `RR2-ST-008` | `PASS` | `docs/evidence/rr-002/concurrency-report.md`, `stress-report.md` |
| `RR2-AC-21` | Ruby interrupt and cleanup policy verified at pre-method, pre-callback, in-flight, and masked phases | `RR2-IT-020`..`022`, `RR2-REG-009`, `RR2-ST-009` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md` |
| `RR2-AC-22` | Bounded stress tests pass for 2, 4, 8, and 16 callers | `RR2-ST-001`..`004`, `007`, `010` | `PASS` | `docs/evidence/rr-002/stress-report.md` |
| `RR2-AC-23` | Representative Rayon thread-count tests pass | `RR2-ST-005` (`1`), `RR2-ST-006` (`2, 4, 8`) | `PASS` | `docs/evidence/rr-002/stress-report.md` |
| `RR2-AC-24` | No mandatory RR-001 regression failure | `45 / 45` RR-001 scenarios pass (Rust debug/release + RSpec + Active Storage) | `PASS` | `docs/evidence/rr-002/test-matrix.md` |
| `RR2-AC-25` | All RR-002 scenarios pass | `59 / 59` RR-002 scenarios pass (`104 / 104` combined) | `PASS` | `docs/evidence/rr-002/test-matrix.md` |
| `RR2-AC-26` | Security, lint, and dependency checks pass | `fmt`, `clippy` (both configs), `bundler-audit`, `brakeman`, `rubocop`, diff/hygiene | `PASS` | `docs/evidence/rr-002/security-report.md`, `validation-report.md` |
| `RR2-AC-27` | Engineering documentation and ADRs completed | `docs/concurrency.md`, `docs/gvl-release.md`, ADRs `0005`–`0007`, updated existing docs | `PASS` | `docs/evidence/rr-002/evidence-manifest.md` |
| `RR2-AC-28` | Evidence is complete, truthful, and revision-specific | All 13 files in `docs/evidence/rr-002/` populated from corrective local and CI runs | `PASS` | `docs/evidence/rr-002/evidence-manifest.md` |
| `RR2-AC-29` | Corrective draft PR final HEAD CI passes all mandatory gates | Final GitHub Actions run on the corrective PR HEAD; recorded in `validation-report.md` after completion | `PENDING` | `docs/evidence/rr-002/validation-report.md` |
| `RR2-AC-30` | Main, prior history, and unrelated GitHub objects preserved | Corrective branch starts from main `9330697f`; merged PR `#6` and issue `#5` preserved | `PASS` | `docs/evidence/rr-002/validation-report.md` |
| `RR2-AC-31` | Magnus TLS GVL cache cannot justify Ruby API access without GVL | Audited `magnus-0.8.5/src/api.rs`; no `Ruby::get()` in callback; invariants enforced on `call_without_gvl` | `PASS` | `docs/evidence/rr-002/source-audit.md`, `unsafe-safety-audit.md` |
| `RR2-AC-32` | Concurrent Rust panic and Ruby interrupt arbitration preserves MRI exception/jump | 7-row `resolve_execution`, `RR2-UT-007` + `RR2-REG-001` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md` |
| `RR2-AC-33` | Panic payload handling cannot allow unwind to escape native C callback | `capture_and_dispose_panic` guarded drop + `std::mem::forget`, `RR2-UT-010`, `RR2-REG-002` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md` |
| `RR2-AC-34` | Positive and negative probes use fresh acknowledgements and deadlock-safe sync | Generation IDs, one mutex-protected publication state, `Queue` readiness, bounded condition waits, `RR2-IT-013`, `014`, `RR2-REG-004`, `005` | `PASS` | `docs/evidence/rr-002/concurrency-report.md` |
| `RR2-AC-35` | Production and instrumented native binaries are isolated | `script/build_rr002_test_hooks.rb`, `RR2-REG-006`, `!const_defined?(:TestHooks)` | `PASS` | `docs/evidence/rr-002/concurrency-report.md`, `validation-report.md` |
| `RR2-AC-36` | Exact-version protected call chain and Ruby non-local jump cleanup verified | `magnus::rb_sys::protect`, `magnus::error::protect`, `Copy`-only capture, `RR2-REG-003` | `PASS` | `docs/evidence/rr-002/source-audit.md`, `unsafe-safety-audit.md` |
| `RR2-AC-37` | Probe publication, acknowledgement, timeout, and completion are coherent and race-resistant | Single `SyncGate.state` mutex, condition-variable predicate loop, deadline arbitration, `RR2-REG-007` | `PASS` | `docs/evidence/rr-002/concurrency-report.md`, `docs/concurrency.md` |
| `RR2-AC-38` | Concurrency ordering evidence is independent of incidental Ruby scheduling after GVL release | Native synchronized sequence trace for observer work, accepted/observed acknowledgement, completion, timeout, and rejected ack; `RR2-REG-008` | `PASS` | `docs/evidence/rr-002/concurrency-report.md`, `docs/gvl-release.md` |
| `RR2-AC-39` | Pending-interrupt tests distinguish pre-method delivery from protected-call callback skipping and verify exact cleanup | Ruby 3.4.13 counters for method entry, owned state, protected call, callback execution, drop count, original exception, and recovery; `RR2-IT-020`, `RR2-REG-009` | `PASS` | `docs/evidence/rr-002/panic-interrupt-report.md`, `docs/evidence/rr-002/source-audit.md` |
