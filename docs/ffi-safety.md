# FFI Safety, Type Contracts, and Panic Boundaries (`RR-002`)

## 1. Input Validation & Coercion Policy

### Why Generic `Vec<i64>` Conversion Was Replaced

Inspection of `magnus-0.8.5/src/try_convert.rs` and `magnus-0.8.5/src/integer.rs` showed that `impl TryConvert for i64` delegates to `Integer::try_convert(val)`, which invokes Ruby's C API `rb_to_int(val)` when `val` is not already a `Fixnum` or `Bignum`. Because Ruby defines `Float#to_int`, generic `Vec<i64>` conversion silently truncates floats (for example, `[1, 2.5]` becomes `[1, 2]`) and invokes arbitrary user-defined `#to_int` or `#to_ary` coercion callbacks.

### Strict Validation in `ext/rust_core/src/ffi.rs`

`ffi::parallel_sum_of_squares` enforces strict, coercion-free checks:

1. **Top-Level Array Check:** `RArray::from_value(input)` verifies `rb_type == RUBY_T_ARRAY` directly without calling `#to_ary`. Non-Array inputs (`nil`, `String`, `Integer`, etc.) fail immediately with Ruby `TypeError`.
2. **Element Integer Check:** Iterating `RArray::into_iter()` calls `Integer::from_value(element)`, which checks `RUBY_FIXNUM_FLAG` or `RUBY_T_BIGNUM` directly without calling `rb_to_int` or `#to_int`. Elements such as `Float`, `String`, `nil`, `true`, `false`, `Symbol`, nested `Array`, or custom `#to_int` objects raise `TypeError`.
3. **Signed 64-Bit Range Check:** `integer.to_i64()` converts `Fixnum` directly and validates `RBignum` via `rb_num2ll` inside Magnus `protect`. Any Ruby `Integer` outside `i64::MIN..=i64::MAX` raises `RangeError`.
4. **String Check for `health_check`:** `RString::from_value(input)` checks `RUBY_T_STRING` directly without `#to_str` coercion, raising `TypeError` for non-Strings.
5. **Input Immutability:** `RArray::into_iter()` uses copy-on-write (skipping copying for frozen arrays) and reads elements only; caller arrays (frozen or mutable) are never modified.

## 2. Checked Arithmetic & Exception Mapping

Pure Rust computation in `ext/rust_core/src/compute.rs` replaces unchecked `n * n` and `.sum()` with `checked_mul` and `checked_add` inside Rayon `try_fold` and `try_reduce`:

- **Multiplication Overflow:** Values with $|n| > 3\,037\,000\,499$ (since $3\,037\,000\,499^2 = 9\,223\,372\,030\,926\,249\,001 \le 2^{63} - 1 < 3\,037\,000\,500^2$) return `ComputeError::MultiplicationOverflow`, mapped to Ruby `RangeError`.
- **Accumulation Overflow:** Partial or final sums exceeding `i64::MAX` (`9_223_372_030_926_249_001` vs `2^63 - 1 = 9_223_372_036_854_775_807`) return `ComputeError::AccumulationOverflow`, mapped to Ruby `RangeError`.
- **Debug/Release Parity:** Checked arithmetic behaves identically in debug and release builds—no debug-only panics and no release-mode two's-complement wraparound.
- **Parallel Error Determinism:** Because Rayon splits slices across worker threads concurrently, a single call with multiple overflowing elements can discover different failing elements in different orders internally. To ensure a deterministic public contract, `ffi::map_compute_error` uses `ComputeError::public_message()` to always raise `RangeError` with `"sum of squares exceeds the signed 64-bit integer range"` without exposing worker-dependent intermediate values. Internal `ComputeError` variants and `Display` formatting remain available for Rust unit-test diagnostics.

## 3. Panic Boundary Audit (`Magnus 0.8.5` + Inner `gvl.rs` Callback)

Direct inspection of `magnus-0.8.5/src/method.rs`, `magnus-0.8.5/src/error.rs`, `magnus-0.8.5/src/rb_sys.rs`, `magnus-0.8.5/src/api.rs`, and Ruby `3.4.13` (`thread.c`, `vm_core.h`) establishes the two-tier panic and jump contract:

- **Outer Magnus Boundary (`method.rs`, `error.rs`):** `magnus::function!` and `#[magnus::init]` wrap entry points in `std::panic::catch_unwind(AssertUnwindSafe(...))`. Uncaught Rust panics map via `Error::from_panic` to `rb_exc_fatal` (`fatal`), while `magnus::rb_sys::protect` wraps `rb_protect` preserving `prev_errinfo` (Ruby `#22240`) and capturing `ruby_tag_type` jumps.
- **Inner `extern "C"` GVL Callback (`ext/rust_core/src/gvl.rs`):** `trampoline` wraps raw pointer dereference, `work.take()`, `work()`, and outcome assignment inside `std::panic::catch_unwind`. Panic payloads are inspected into `PanicSummary::Static` / `Owned` and disposed of inside a nested `catch_unwind` (leaking secondary payloads via `std::mem::forget` only if a pathological payload's own `Drop` panics).
- **Outcome Arbitration (`resolve_execution`):** Whenever `magnus::rb_sys::protect` returns `Err(ruby_err)`, the original MRI error or `ruby_tag_type` jump is preserved and propagated even if a simultaneous Rust panic occurred; only when `protect` succeeds (`Ok`) and the callback panicked does `gvl::run_parallel_sum_of_squares` invoke `std::panic::resume_unwind` (after dropping `CallbackState`), escalating cleanly through Magnus to Ruby `fatal`.
- **Non-Local Jump Safety:** `CallbackState<F, T>` and owned `Vec<i64>` reside outside `magnus::rb_sys::protect`; the `protect` closure captures only `Copy` `ProtectedCallArgs` (`!needs_drop`) so Ruby `longjmp` cannot skip Rust destructors.

### Project Panic & `unsafe` Policy

1. **No `panic = "abort"`:** `ext/rust_core/Cargo.toml` retains `panic = "unwind"` across all profiles (`UT-014`, `RR2-UT-015`).
2. **Panic-Free Production Paths:** `compute.rs`, `error.rs`, `ffi.rs`, and `gvl.rs` contain zero `.unwrap()`, `.expect()`, unchecked indexing, or unchecked user arithmetic.
3. **No Public Panic Endpoint:** No production Ruby method exposes a panic trigger (`test_hooks.rs` is gated behind default-off `rr002-test-hooks`).
4. **Minimal Audited `unsafe` Boundary:** Crate-level `#![deny(unsafe_op_in_unsafe_fn)]` is enforced in `lib.rs`. `compute.rs`, `error.rs`, `ffi.rs`, and `lib.rs` contain zero `unsafe` blocks. Production `unsafe` is confined strictly to `ext/rust_core/src/gvl.rs` (see [docs/gvl-release.md](gvl-release.md) and `docs/evidence/rr-002/unsafe-safety-audit.md`).
5. **Runtime Verification:** Ordinary callback panic containment, simultaneous panic + MRI interrupt arbitration (`RR2-REG-001`), adversarial panicking-destructor payloads (`RR2-REG-002`), and live Ruby `fatal` subprocess termination (`RR2-IT-023`) are verified in isolated child subprocesses in `spec/panic_interrupt_spec.rb` as well as Rust unit tests in `gvl.rs`. Because Magnus maps uninterrupted panics to Ruby `fatal`, expected validation and overflow errors always return `Result<_, Error>` (`TypeError` / `RangeError`).
