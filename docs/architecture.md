# Architecture Overview (`RR-002`)

## 1. Layered Execution Flow

Every call from Ruby/Rails into `RustCore.parallel_sum_of_squares` crosses strict ownership and GVL boundaries:

```text
Ruby/Rails Application (GVL Held)
        |
        v
Magnus FFI Boundary (ffi.rs: Strict Validation -> Owned Vec<i64>)
        |
        v
Audited GVL Bridge (gvl.rs: magnus::rb_sys::protect + rb_thread_call_without_gvl)
        |
        v
[GVL Released] Pure Rust Computation (compute.rs) -> Rayon Parallel Workers
        |
        v
Inner Callback Panic Containment (catch_unwind + Payload Disposal)
        |
        v
GVL Reacquired -> 7-Row MRI Interrupt / Panic / Result Arbitration
        |
        v
Ruby Return Value / TypeError / RangeError / MRI Exception (GVL Held)
```

## 2. Native Extension Module Responsibilities

Source files under `ext/rust_core/src/` are separated into focused modules with `#![deny(unsafe_op_in_unsafe_fn)]` enforced at crate root (`lib.rs`):

| Module | Responsibility | `unsafe` Policy & Forbidden Dependencies |
|---|---|---|
| `lib.rs` | Magnus `#[magnus::init]`, `RustCore` module definition, method registration, and feature-gated `test_hooks` init. | Zero `unsafe`. No domain math or FFI validation logic. |
| `ffi.rs` | Strict Ruby `Value` type checks (`RArray::from_value`, `Integer::from_value`, `RString::from_value`), bounds extraction (`to_i64`), owned `Vec<i64>` snapshot, and delegation to `gvl::run_parallel_sum_of_squares`. | Zero `unsafe`. No direct Rayon execution. |
| `gvl.rs` | Audited `rb_thread_call_without_gvl` bridge inside `magnus::rb_sys::protect`, `CallbackState` lifecycle, `extern "C"` panic containment, and 7-row MRI interrupt arbitration. | All production `unsafe` strictly confined here with explicit `// SAFETY:` proofs. Zero Ruby VM calls inside no-GVL callback. |
| `compute.rs` | Pure Rust domain functions (`parallel_sum_of_squares(&[i64]) -> Result<i64, ComputeError>`, `format_health_check(&str) -> String`), checked arithmetic via Rayon `try_fold` + `try_reduce`. | Zero `unsafe`. Zero `magnus`, `rb_sys`, Ruby `Value`, or Ruby C API calls. |
| `error.rs` | Typed `ComputeError` enum (`MultiplicationOverflow`, `AccumulationOverflow`), `public_message()`, `Display`, and `std::error::Error`. | Zero `unsafe`. Zero Ruby exception classes or FFI types. |
| `test_hooks.rs` | Feature-gated (`rr002-test-hooks`, default off) concurrency/barrier/panic hooks compiled only into `tmp/rr002_test_hooks/rust_core.so`. | Excluded from ordinary production `lib/rust_core/rust_core.so`. |

## 3. Thread-Safety, GVL & Ownership Boundary

1. **GVL-Held Entry & Exit Only:** All interactions with the Ruby VM (`RArray::from_value`, `Integer::from_value`, `to_i64`, `RString::from_value`, `Error::new`, return `Integer`) occur exclusively while holding the GVL on the calling MRI thread.
2. **Magnus GVL Cache Restriction:** Because Magnus `0.8.5` caches `RubyGvlState::Locked` in thread-local storage (`magnus/src/api.rs:44-56`), `Ruby::get()`, `Ruby::get_unchecked()`, and all Magnus APIs are strictly forbidden inside GVL-free callbacks.
3. **Owned Rust Snapshot:** `ffi::parallel_sum_of_squares` extracts validated `i64` values into an owned `Vec<i64>` before calling `gvl::run_parallel_sum_of_squares`.
4. **Zero Ruby State in Rayon Workers:** Rayon worker threads operate solely on `&[i64]` slices from Rust-owned memory and never touch Ruby objects or C APIs.

## 4. Rails Integration

- `Rakefile` configures `Rake::ExtensionTask.new("rust_core")` with `ext.lib_dir = "lib/rust_core"`.
- `ext/rust_core/extconf.rb` invokes `rb_sys/mkmf` (`create_rust_makefile("rust_core/rust_core")`).
- `config/initializers/rust_core.rb` loads `lib/rust_core/rust_core` at Rails boot, verified by `rails zeitwerk:check` and `IT-025`.

## 5. Explicit RR-002 Architectural Boundaries

- **Deferred Interrupts (`ubf = None`):** Interrupts raised during active CPU-bound computation are delivered after the bounded native calculation finishes and the GVL is reacquired (no immediate mid-computation cancellation SLA).
- **No Unmeasured Performance Claims:** Benchmarking and throughput/crossover measurements belong to `RR-003`.
- **Single-Ractor MRI Scope:** Ruby Ractor execution is untested and not claimed in `RR-002`.

## RR-003 benchmark artifacts

The ordinary extension retains its public surface. The default-off
`rr003-bench` feature provides a standalone Rust kernel worker and an
independently built comparison library. The held and released adapters share
production validation and arithmetic. See [ADR 0010](adr/0010-concurrency-and-performance-measurement-policy.md).
