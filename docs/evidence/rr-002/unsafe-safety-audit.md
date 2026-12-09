# RR-002 Unsafe Boundary & Memory Safety Audit

- **Crate lint enforcement:** `#![deny(unsafe_op_in_unsafe_fn)]` in `ext/rust_core/src/lib.rs`.
- **Zero `unsafe` in domain computation & error modules:** `ext/rust_core/src/compute.rs` and `ext/rust_core/src/error.rs` contain zero `unsafe` blocks and zero `magnus` or `rb-sys` imports.
- **Production `unsafe` confinement:** All production `unsafe` code is isolated in `ext/rust_core/src/gvl.rs`. No `std::mem::transmute` calls exist anywhere in the crate.

## Complete `unsafe` Inventory (corrective code commit `566c8f7e82082b7907b17ea5a2efbb86074eb896`)

### Production Build (`default` features)

| Location | Construct | Exact Safety Invariants & Enforcement |
|---|---|---|
| `ext/rust_core/src/gvl.rs:176-202` | `unsafe extern "C" fn trampoline<F, T>` + `unsafe { &mut *arg.cast::<CallbackState<F, T>>() }` (`L186`) | **Liveness:** Caller `call_without_gvl` pins `CallbackState<F, T>` on its stack frame for the entire synchronous duration of `rb_thread_call_without_gvl`. **Aliasing:** Only the single calling thread passes `&mut state` and awaits return; null pointers are guarded at `L180-182`. **No unwind across ABI:** Entire work + `state.work.take()` + outcome write executes inside `catch_unwind(AssertUnwindSafe(...))`, and panic payload disposal uses nested `catch_unwind` + `std::mem::forget` on pathological destructor panic (`L107-132`), returning `ptr::null_mut()`. |
| `ext/rust_core/src/gvl.rs:216-251` | `pub(crate) unsafe fn call_without_gvl` + `unsafe { rb_sys::rb_thread_call_without_gvl(...) }` (`L231-241`) | **Caller contract (`L207-215`):** Must enter from a GVL-held MRI thread (never a Rayon worker, never nested, no non-main Ractor claim); closure touches zero Ruby `Value`s, `Ruby::get()`/`get_unchecked()`, or Ruby C APIs (avoiding Magnus TLS `RUBY_GVL_STATE` false-positive cache). **Non-local jump cleanup (`L97-103`, `L221-243`):** `ProtectedCallArgs` is `#[derive(Copy, Clone)]` and statically verified by `const _: () = assert!(!std::mem::needs_drop::<ProtectedCallArgs>());`. All owned state (`CallbackState`, `Vec<i64>`) lives strictly outside `magnus::rb_sys::protect(...)` so any MRI `longjmp` unwind drops owned Rust values cleanly on return from `protect`. |
| `ext/rust_core/src/gvl.rs:258-264` | Call site `unsafe { call_without_gvl(ruby, move || ...) }` in `run_parallel_sum_of_squares` | Domain-specific production entry point invoked directly from GVL-held `ffi::parallel_sum_of_squares` after `Vec<i64>` snapshot creation; delegates strictly to pure-Rust `compute::parallel_sum_of_squares(&numbers)`. |

### Test-Only Instrumented Build (`--features rr002-test-hooks`, excluded from production)

| Location | Construct | Safety Note |
|---|---|---|
| `ext/rust_core/src/test_hooks.rs:320-344` | `unsafe { gvl::call_without_gvl(...) }` in `probe_without_gvl` | Compiled only under `#[cfg(feature = "rr002-test-hooks")]`; closure uses only `Atomic*`, `Mutex`, and `Condvar` (zero Ruby APIs). |
| `ext/rust_core/src/test_hooks.rs:355-380` | `unsafe { gvl::call_without_gvl(...) }` in `trigger_callback_panic` | Compiled only under `rr002-test-hooks`; triggers ordinary or `AdversarialDropPayload` panic in isolated test subprocesses. |
| `ext/rust_core/src/test_hooks.rs:386-410` | `unsafe { gvl::call_without_gvl(...) }` in `trigger_panic_after_barrier` | Compiled only under `rr002-test-hooks`; raises only after a successful barrier acknowledgement and returns explicit errors for unexpected outcomes. |

## Protected Call-Chain & Cleanup Verification

1. Before entering `gvl::call_without_gvl`, `ffi::parallel_sum_of_squares` validates `RArray` and every `Integer` under the GVL and materializes an owned `Vec<i64>`.
2. `call_without_gvl` constructs `CallbackState<F, T>` on its stack frame *outside* `magnus::rb_sys::protect`.
3. Only `ProtectedCallArgs` (`*mut c_void` + `ruby.qnil().as_raw()`, statically asserted `!std::mem::needs_drop`) crosses into the `protect` closure.
4. Whether MRI triggers a non-local jump (`RUBY_TAG_RAISE`, `Thread#kill` -> `RUBY_TAG_FATAL`, etc.) before `trampoline` runs or after `rb_thread_call_without_gvl` finishes:
   - `rb_protect` catches the jump after reacquiring the GVL and returns `Err(magnus::Error)`.
   - `CallbackState` drops normally when `call_without_gvl` exits, releasing `F` (including any moved `Vec<i64>`) or `CallbackOutcome::Completed` / `Panicked`.
   - `resolve_execution` preserves the original MRI `Error` and drops any unused Rust completion or panic summary prior to returning `Err(error)` to Magnus.
   - `RR2-REG-003` confirms nested Ruby `begin/rescue/ensure` and `$!` state remain intact across protected invocations.

## Pending-Interrupt Cleanup Instrumentation

The test-hooks build records four independent points: native test method entry, `CallbackState` initialization, entry into the `rb_protect` closure immediately before the `rb_thread_call_without_gvl` call, and actual `trampoline` entry. `RR2-REG-009` observed `[1, 1, 1, 0]` for those counters in each of 24 repetitions, with the captured `DropTracker` incrementing exactly once per cycle. The test also checks the original Ruby exception class/message and a successful subsequent calculation; these counters are test-only and absent from the production build.
