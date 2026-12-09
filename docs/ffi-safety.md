# FFI Safety, Type Contracts, and Panic Boundaries (`RR-001`)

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

## 3. Panic Boundary Audit (Magnus `0.8.5`)

Direct inspection of `magnus-0.8.5/src/method.rs`, `magnus-0.8.5/src/error.rs`, and `magnus-0.8.5/src/rb_sys.rs` establishes how panics behave across the FFI boundary:

- `magnus::function!` expands to `Function1::call_handle_error` / `RubyFunction1::call_handle_error` (`method.rs`), and `#[magnus::init]` expands to `Init::call_handle_error` / `RubyInit::call_handle_error`.
- Each wrapper executes user code inside `std::panic::catch_unwind(AssertUnwindSafe(...))`.
- If a Rust panic occurs, Magnus catches the unwind before returning to C, converts the panic payload via `Error::from_panic`, and raises a Ruby `fatal` exception via `rb_exc_fatal` (`error.rs`). Rust never unwinds directly across an `extern "C"` boundary (which would be Undefined Behavior).
- When Rayon worker threads panic, Rayon catches the panic on the worker thread and propagates it (`resume_unwind`) to the calling Ruby thread, where Magnus's `catch_unwind` intercepts it.

### Project Panic Policy, Verification Method & Limitations

1. **No `panic = "abort"`:** `ext/rust_core/Cargo.toml` retains the default `panic = "unwind"` strategy in all profiles (verified at compile time in `UT-014` via `const { assert!(cfg!(panic = "unwind")) }`).
2. **Panic-Free Production Paths:** `compute.rs`, `error.rs`, and `ffi.rs` contain zero `.unwrap()`, `.expect()`, unchecked array indexing, or unchecked arithmetic on user inputs.
3. **No Public Panic Endpoint:** No Ruby-callable method exposes a panic trigger.
4. **Zero `unsafe` Code:** `ext/rust_core/src/` contains zero `unsafe` blocks.
5. **Verification Method & Limitation:** Panic containment is verified by (a) direct source audit of resolved `magnus-0.8.5`, (b) compile-time `cfg!(panic = "unwind")` assertion, and (c) isolated `#[cfg(test)]` Rayon unwind recovery (`UT-014`). No production FFI panic-injection endpoint exists, so live `rb_exc_fatal` termination inside Ruby is documented by source audit rather than executed as a runtime crash test. Because Magnus maps caught panics to Ruby `fatal` (`rb_exc_fatal`), an unexpected internal panic cannot be rescued by normal Ruby `rescue StandardError` blocks—all expected error conditions return `Result<_, Error>` (`TypeError` / `RangeError`).
