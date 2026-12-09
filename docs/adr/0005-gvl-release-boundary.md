# ADR-0005: Audited GVL-Release Boundary via `rb_thread_call_without_gvl` and `magnus::rb_sys::protect`

- **Status:** Accepted
- **Date:** 2026-12-09
- **Context:**
  - Under `RR-001`, `RustCore.parallel_sum_of_squares` executed Rayon parallel reductions while holding Ruby's GVL, blocking concurrent Ruby threads for the duration of native computation.
  - Exact-version audit of `magnus 0.8.5` showed that `rb_thread_call_without_gvl` / `rb_nogvl` are not implemented (`magnus/src/lib.rs:1118,1509-1511`), and `Ruby::get()` caches `RubyGvlState::Locked` in thread-local storage (`magnus/src/api.rs:44-56`).
  - Ruby `3.4.13` (`thread.c:1545-1691`, `ruby/thread.h:147-191`) exposes `rb_thread_call_without_gvl`, `rb_thread_call_without_gvl2` (`RB_NOGVL_INTR_FAIL`), and `rb_nogvl` (`XXX: unstable/unapproved`), while `rb-sys 0.9.130` provides generated bindings for Ruby `3.4.13`.

## Decision

1. Enable Magnus's `rb-sys` feature (`magnus = { version = "0.8", features = ["rb-sys"] }`) and declare direct `rb-sys = { version = "0.9.130", default-features = false }` without introducing new external crates.
2. Confine all production `unsafe` code strictly to `ext/rust_core/src/gvl.rs` with crate-level `#![deny(unsafe_op_in_unsafe_fn)]`, while keeping `compute.rs`, `error.rs`, `ffi.rs`, and `lib.rs` `unsafe`-free.
3. Implement `gvl::call_without_gvl` using `rb_sys::rb_thread_call_without_gvl` inside `magnus::rb_sys::protect`:
   - Strict input validation and `Vec<i64>` ownership transfer happen **before** releasing the GVL.
   - `CallbackState<F, T>` and owned `Vec<i64>` reside on the caller's stack **outside** `magnus::rb_sys::protect`; the closure inside `protect` captures only `Copy` `ProtectedCallArgs` (`!needs_drop`) so Ruby `longjmp` cannot bypass Rust destructors.
   - Do not expose an unrestricted safe generic GVL-release helper; expose only the audited `run_parallel_sum_of_squares` domain entry point for production.
   - Reject `rb_thread_call_without_gvl2`, `rb_nogvl`, custom C shims, and `RUBY_UBF_IO`.

## Consequences

- Concurrent Ruby threads make verified progress while `RustCore.parallel_sum_of_squares` runs pure Rust/Rayon arithmetic (`RR2-IT-013`, `RR2-IT-015`).
- `Ruby::get()`, `Ruby::get_unchecked()`, and all Magnus APIs are strictly excluded from GVL-free closures so Magnus's cached `RUBY_GVL_STATE` can never authorize unsynchronized Ruby VM access.
- `docs/evidence/rr-001/*` remains unchanged as historical `RR-001` baseline evidence, while `docs/architecture.md`, `docs/ffi-safety.md`, and `README.md` are updated to reflect `gvl.rs`'s audited `unsafe` boundary.
