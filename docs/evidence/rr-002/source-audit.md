# RR-002 Exact-Version Source Audit

Audited against exact pinned runtime and crate revisions present in Ubuntu 24.04 WSL; corrective source revision `566c8f7e82082b7907b17ea5a2efbb86074eb896` is recorded in `validation.json`.

## 1. Ruby 3.4.13 (`revision 48857d6f2e`, commit `48857d6f2eaab8fb6dc64d15fc6ff44bf2bd995a`)

- **Local header:** `/home/luciusarch/.local/share/mise/installs/ruby/3.4.13/include/ruby-3.4.0/ruby/thread.h`
  - Line `147`: `void *rb_thread_call_without_gvl(void *(*func)(void *), void *data1, rb_unblock_function_t *ubf, void *data2);`
  - Line `171`: `void *rb_thread_call_without_gvl2(void *(*func)(void *), void *data1, rb_unblock_function_t *ubf, void *data2);` — unlike `rb_thread_call_without_gvl`, does not re-check interrupts on entry or always run the interrupt check after reacquisition when `ubf == NULL`.
  - Line `191`: `rb_nogvl` — explicitly marked `XXX: unstable/unapproved` in header comments.
- **Unblock & protection headers:**
  - `ruby/internal/intern/thread.h`: `RUBY_UBF_IO` and `RUBY_UBF_PROCESS` predefined macros; `rb_thread_call_without_gvl` also accepts `NULL` (`None` in Rust).
  - `ruby/internal/eval.h`: `VALUE rb_protect(VALUE (*proc)(VALUE), VALUE data, int *pstate);`.
- **MRI `thread.c` & `vm_core.h` behavior (`ruby/ruby@48857d6f2eaab8fb6dc64d15fc6ff44bf2bd995a`):**
  - `thread.c:197-209` (`BLOCKING_REGION`), `313-336` (`unblock_function_set`), `1497-1517` (`blocking_region_begin`), `1545-1595` (`rb_nogvl`), `1686-1691` (`rb_thread_call_without_gvl` delegates to `rb_nogvl(..., 0)`):
    - On entry, if a deliverable pending interrupt exists for the current thread, `rb_thread_call_without_gvl` may skip `func` and execute `rb_threadptr_execute_interrupts`, performing a Ruby non-local jump (`rb_jump_tag`) after reacquiring the GVL.
    - When `func` executes, the GVL is released on `blocking_region_begin` and unconditionally reacquired before returning from `rb_nogvl`, after which pending interrupts are processed while holding the GVL.
  - `vm_core.h:215-226`: `enum ruby_tag_type` (`RUBY_TAG_NONE=0x0` through `RUBY_TAG_FATAL=0x8`). Any non-zero `state` passed through `rb_protect` corresponds to a Ruby exception (`RUBY_TAG_RAISE=0x6`), `throw`/`break`/`return`, or `fatal` (`RUBY_TAG_FATAL=0x8`).

## 2. Magnus `0.8.5`

Audited in `/home/luciusarch/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/magnus-0.8.5/`:

- **`src/lib.rs:1118, 1509-1511`:** Magnus `0.8.5` provides **no** safe high-level GVL release wrapper (`rb_thread_call_without_gvl`).
- **`src/api.rs:44-56` (`RUBY_GVL_STATE`):** Magnus caches GVL ownership in a thread-local (`Cell<RubyGvlState>`) initialized when acquiring `Ruby::get()`. Once an MRI thread sets that TLS flag while holding the GVL, calling `Ruby::get()` again inside a GVL-free native interval on the same OS thread would spuriously succeed and yield `&Ruby` without holding the GVL. Therefore: **possessing `&Ruby` is NOT proof of holding the GVL; zero Magnus/Ruby APIs may be called from the released callback**.
- **`src/rb_sys.rs:180-225` & `src/error.rs:452-514` (`magnus::rb_sys::protect` -> `magnus::error::protect`):**
  - Wraps closure invocation inside an internal `rb_protect` `extern "C"` trampoline with `std::panic::catch_unwind(AssertUnwindSafe(...))` on the closure side, saves/restores `prev_errinfo` (avoiding Ruby `#22240` errinfo clobbering), and translates non-zero MRI `state` tags into `Err(magnus::Error)` (`ErrorType::Exception` for `RUBY_TAG_RAISE`, or `ErrorType::Jump(tag)` for non-exception tags).
  - Non-local C `longjmp` unwinds inside `rb_protect` bypass stack frames *inside* the protected closure, so all owned Rust values (`CallbackState`, `Vec<i64>`) must live **outside** `protect(...)` and the closure capture must be `Copy` (`!needs_drop`).
- **`src/method.rs:401-412` (`Function1::call_handle_error`):** Magnus's outer Ruby method boundary catches Rust panics at the extension entry point and maps them to Ruby `fatal` exceptions (`rb_exc_fatal`).

## 3. `rb-sys 0.9.130`

Audited in `/home/luciusarch/.cargo/registry/src/index.crates.io-1949cf8c6b5b557f/rb-sys-0.9.130/` and generated bindgen output `bindings-0.9.130-mri-x86_64-linux-3.4.13.rs`:

- `rb_unblock_function_t` (line `1940`): `Option<unsafe extern "C" fn(arg1: *mut ::std::os::raw::c_void)>`
- `rb_protect` (line `4921`)
- `rb_thread_check_ints` (line `6579`)
- `rb_thread_call_without_gvl` (line `8535`): `unsafe extern "C" fn(func: Option<unsafe extern "C" fn(*mut c_void) -> *mut c_void>, data1: *mut c_void, ubf: rb_unblock_function_t, data2: *mut c_void) -> *mut c_void`
- `rb_thread_call_without_gvl2` (line `8547`), `rb_nogvl` (line `8559`)

## 4. Architecture Selection Justification

- **Selected:** Narrowly scoped `ext/rust_core/src/gvl.rs` combining stack-pinned `CallbackState<F, T>` (outside `rb_protect`), `Copy`-only `ProtectedCallArgs`, `magnus::rb_sys::protect`, `rb_sys::rb_thread_call_without_gvl(..., ubf = None)`, `std::panic::catch_unwind` + `capture_and_dispose_panic` inside `extern "C" fn trampoline`, and 7-row `resolve_execution` arbitration.
- **Rejected Alternatives:**
  1. `rb_nogvl` directly: explicitly marked unstable/unapproved in Ruby 3.4.13 headers.
  2. `rb_thread_call_without_gvl2`: weakens entry/exit interrupt handling semantics required for predictable MRI lifecycle behavior.
  3. Blind `RUBY_UBF_IO`: invalid for CPU-bound Rayon computations without cooperative cancellation flags.
  4. Releasing GVL inside `ffi.rs` prior to `Vec<i64>` snapshot: violates MRI rule that Ruby object access (`RArray`, `Integer`) requires the GVL.

## 5. Ruby 3.4.13 Pending-Interrupt Entry Semantics

- **Runtime:** `/home/luciusarch/.local/share/mise/installs/ruby/3.4.13/bin/ruby -v` reported `ruby 3.4.13 (2026-11-19 revision 48857d6f2e)`.
- **Ruby API documentation:** `ri -T Thread.handle_interrupt` from this exact runtime says `:immediate` invokes interrupts immediately and `:on_blocking` invokes them while a `BlockingOperation` runs; on CRuby, that means an operation executed without the GVL.
- **C API header:** Ruby 3.4.13 `ruby/thread.h` documents `rb_thread_call_without_gvl` in this order: check/handle pending interrupts, release the GVL, invoke the callback, reacquire the GVL, then check interrupts that arrived during the interval.
- **Pre-method control (`RR2-IT-020`):** A queued exception is allowed to deliver when leaving `Thread.handle_interrupt(... => :never)`, before the next native method invocation. Observed counters: `native_method_entry=0`, `owned_state_initialized=0`, `protected_call_attempt=0`, `callback_execution=0`, `drop_count=0`.
- **Pre-callback protected-call proof (`RR2-REG-009`):** With the pending exception queued under `:never` and `:immediate` applied around the native probe, the exact runtime repeatedly reported `native_method_entry=1`, `owned_state_initialized=1`, `protected_call_attempt=1`, `callback_execution=0`, and `drop_count=1` for each of 24 fresh generations. Each cycle preserved `PendingNativeInterruptError` and its original message; a subsequent valid calculation returned `30`.
- **Rejected `:on_blocking` claim:** An exploratory exact-version run observed `entered=true`, which is set only when the no-GVL callback starts. Therefore `:on_blocking` was not retained as evidence that the callback is skipped.
