# ADR-0002: Strict FFI Input Validation and Panic Boundary Policy

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:** Inspecting `magnus-0.8.5` revealed two critical behaviors:
  1. Generic `Vec<i64>` `TryConvert` delegates to `Integer::try_convert` → `rb_to_int`, which invokes `Float#to_int` (silently truncating `2.5` to `2`) and arbitrary Ruby `#to_int`/`#to_ary` coercion callbacks.
  2. `magnus::function!` and `#[magnus::init]` already wrap Rust callbacks in `std::panic::catch_unwind(AssertUnwindSafe(...))` and translate caught panics into Ruby `fatal` exceptions via `rb_exc_fatal`.

## Decision

1. Validate Ruby inputs in `ext/rust_core/src/ffi.rs` exclusively via `RArray::from_value`, `Integer::from_value`, and `RString::from_value`, raising `TypeError` for non-Arrays, non-Strings, and non-Integer elements (`Float`, `String`, `nil`, `true`, `false`, `Symbol`, nested `Array`, or custom objects implementing `#to_ary`/`#to_int` without invoking coercion callbacks, verified by `IT-026`–`IT-028`).
2. Enforce signed 64-bit bounds via `Integer::to_i64()`, raising `RangeError` for Ruby `Bignum` integers outside `i64::MIN..=i64::MAX`.
3. Map pure Rust `ComputeError` values deterministically to `RangeError` with the fixed, worker-independent message `"sum of squares exceeds the signed 64-bit integer range"`.
4. Keep `panic = "unwind"` (default), forbid `panic = "abort"`, write panic-free FFI and compute code with zero `unsafe` blocks, and rely on Magnus's built-in `catch_unwind` boundary without adding redundant wrappers or public panic endpoints. Verify via Magnus `0.8.5` source inspection (`method.rs`, `error.rs`, `rb_sys.rs`), compile-time `cfg!(panic = "unwind")`, and isolated `#[cfg(test)]` Rayon unwind recovery (`UT-014`), without claiming a live Ruby `rb_exc_fatal` production crash test.

## Consequences

- Zero silent `Float`-to-`Integer` truncation or implicit Ruby callback execution across FFI.
- Clear, predictable Ruby exception contracts (`TypeError` vs `RangeError`).
- Expected failures never crash the Ruby VM or poison subsequent calls.
- Unexpected panics cannot be caught by `rescue StandardError` because Magnus raises `fatal`; therefore all expected error cases are modeled explicitly via `Result`.
