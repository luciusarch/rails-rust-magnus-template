use std::any::Any;
use std::ffi::c_void;
use std::panic::AssertUnwindSafe;
use std::ptr;

use magnus::rb_sys::AsRawValue;
use magnus::{Error, Ruby};
use rb_sys::VALUE;

use crate::compute;

/// Summary of an unexpected Rust panic contained inside the native callback.
///
/// Storing static string literals without allocation avoids unnecessary heap
/// allocations on panic recovery paths inside an `extern "C"` callback.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) enum PanicSummary {
    Static(&'static str),
    Owned(String),
}

impl PanicSummary {
    #[cfg(test)]
    pub(crate) fn as_str(&self) -> &str {
        match self {
            Self::Static(s) => s,
            Self::Owned(s) => s.as_str(),
        }
    }

    pub(crate) fn into_boxed_message(self) -> Box<dyn Any + Send> {
        match self {
            Self::Static(s) => Box::new(s),
            Self::Owned(s) => Box::new(s),
        }
    }
}

/// Contained panic metadata produced inside the `extern "C"` GVL callback.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct ContainedPanic {
    pub(crate) summary: PanicSummary,
    /// True if dropping the original `Box<dyn Any + Send>` panic payload itself panicked.
    /// In that pathological case, the secondary panic payload is leaked via `std::mem::forget`
    /// rather than allowing a destructor unwind to escape the `extern "C"` boundary.
    #[cfg_attr(not(test), allow(dead_code))]
    pub(crate) payload_drop_panicked: bool,
}

/// Explicit callback execution state stored on the caller stack outside `rb_protect`.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum CallbackOutcome<T> {
    NotExecuted,
    Completed(T),
    Panicked(ContainedPanic),
}

/// Caller-owned state transferred across `rb_thread_call_without_gvl`.
pub(crate) struct CallbackState<F, T> {
    work: Option<F>,
    outcome: CallbackOutcome<T>,
}

impl<F, T> CallbackState<F, T> {
    pub(crate) fn new(work: F) -> Self {
        Self {
            work: Some(work),
            outcome: CallbackOutcome::NotExecuted,
        }
    }

    pub(crate) fn into_outcome(self) -> CallbackOutcome<T> {
        self.outcome
    }
}

/// Outcome returned by `magnus::rb_sys::protect` around the GVL-release call.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum ProtectOutcome<E> {
    Ok,
    Err(E),
}

/// Final resolved outcome after `rb_thread_call_without_gvl` + `rb_protect` return.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum GvlExecution<T, E = Error> {
    Completed(T),
    Panicked(ContainedPanic),
    Interrupted {
        error: E,
        executed: bool,
        panicked: bool,
    },
    NotExecuted,
}

#[derive(Copy, Clone)]
struct ProtectedCallArgs {
    state_ptr: *mut c_void,
    qnil: VALUE,
}

const _: () = assert!(!std::mem::needs_drop::<ProtectedCallArgs>());

/// Extracts panic text and disposes of the original `Box<dyn Any + Send>` without
/// letting a panicking payload destructor unwind across `extern "C"`.
fn capture_and_dispose_panic(payload: Box<dyn Any + Send>) -> ContainedPanic {
    let summary = if let Some(&s) = payload.downcast_ref::<&'static str>() {
        PanicSummary::Static(s)
    } else if let Some(s) = payload.downcast_ref::<String>() {
        PanicSummary::Owned(s.clone())
    } else {
        PanicSummary::Static("unexpected native panic")
    };

    let payload_drop_panicked =
        match std::panic::catch_unwind(AssertUnwindSafe(move || drop(payload))) {
            Ok(()) => false,
            Err(secondary) => {
                // Pathological case: dropping the panic payload itself panicked.
                // Intentionally leak the secondary payload rather than allowing a
                // double-panic destructor unwind to abort or cross `extern "C"`.
                std::mem::forget(secondary);
                true
            }
        };

    ContainedPanic {
        summary,
        payload_drop_panicked,
    }
}

/// Deterministic 7-row outcome arbitration between native callback state and `rb_protect`.
///
/// Whenever `rb_protect` catches a Ruby exception or non-local jump (`ProtectOutcome::Err`),
/// the original MRI error/jump is preserved and any unused Rust result or contained panic
/// summary is cleanly dropped prior to propagation.
pub(crate) fn resolve_execution<T, E>(
    outcome: CallbackOutcome<T>,
    protect: ProtectOutcome<E>,
) -> GvlExecution<T, E> {
    match (outcome, protect) {
        (CallbackOutcome::Completed(value), ProtectOutcome::Ok) => GvlExecution::Completed(value),
        (CallbackOutcome::Panicked(panic), ProtectOutcome::Ok) => GvlExecution::Panicked(panic),
        (CallbackOutcome::NotExecuted, ProtectOutcome::Err(error)) => GvlExecution::Interrupted {
            error,
            executed: false,
            panicked: false,
        },
        (CallbackOutcome::Completed(_unused), ProtectOutcome::Err(error)) => {
            GvlExecution::Interrupted {
                error,
                executed: true,
                panicked: false,
            }
        }
        (CallbackOutcome::Panicked(_contained), ProtectOutcome::Err(error)) => {
            GvlExecution::Interrupted {
                error,
                executed: true,
                panicked: true,
            }
        }
        (CallbackOutcome::NotExecuted, ProtectOutcome::Ok) => GvlExecution::NotExecuted,
    }
}

/// `extern "C"` callback passed to `rb_thread_call_without_gvl`.
///
/// # Safety
/// - `arg` must either be null (treated as a safe no-op) or point to a valid, uniquely
///   borrowed, stack-pinned `CallbackState<F, T>` that remains live for the entire
///   synchronous execution of `rb_thread_call_without_gvl`.
/// - Executed without holding the Ruby GVL; `F` must not access Ruby objects or Ruby APIs.
unsafe extern "C" fn trampoline<F, T>(arg: *mut c_void) -> *mut c_void
where
    F: FnOnce() -> T + Send,
{
    #[cfg(feature = "rr002-test-hooks")]
    crate::test_hooks::record_callback_execution();

    if arg.is_null() {
        return ptr::null_mut();
    }

    // SAFETY: Caller guarantees `arg` points to an initialized, live, uniquely accessed
    // `CallbackState<F, T>` for the duration of this synchronous callback.
    let state = unsafe { &mut *arg.cast::<CallbackState<F, T>>() };

    let step = std::panic::catch_unwind(AssertUnwindSafe(|| {
        if let Some(work) = state.work.take() {
            let value = work();
            state.outcome = CallbackOutcome::Completed(value);
        }
    }));

    if let Err(payload) = step {
        // SAFETY: `state` remains live and uniquely borrowed on the caller's stack frame;
        // assigning `CallbackOutcome::Panicked` drops the prior `NotExecuted` (no-op).
        state.outcome = CallbackOutcome::Panicked(capture_and_dispose_panic(payload));
    }

    ptr::null_mut()
}

/// Releases Ruby's GVL around `work` using `rb_thread_call_without_gvl` protected by
/// `magnus::rb_sys::protect`.
///
/// # Safety
/// Callers must guarantee ALL of the following invariants (note that in Magnus 0.8.5,
/// `Ruby::get()` caches `RUBY_GVL_STATE::Locked` in thread-local storage in `src/api.rs`,
/// so possessing `&Ruby` alone does not prevent misuse):
/// 1. Entered from an MRI-managed Ruby thread currently holding the GVL (no nested GVL release).
/// 2. Never invoked from a Rayon worker thread or arbitrary non-Ruby OS thread.
/// 3. `work` touches zero Ruby `Value`s, `RArray`/`Integer`/`RString`/`magnus::Error`, or
///    `Ruby::get()` / `Ruby::get_unchecked()` / Ruby C APIs / Ruby callbacks.
/// 4. Not supported for non-main-Ractor concurrent VM execution claims.
pub(crate) unsafe fn call_without_gvl<F, T>(ruby: &Ruby, work: F) -> GvlExecution<T>
where
    F: FnOnce() -> T + Send,
    T: Send,
{
    let mut state = CallbackState::new(work);
    #[cfg(feature = "rr002-test-hooks")]
    crate::test_hooks::record_owned_state_initialized();

    let args = ProtectedCallArgs {
        state_ptr: (&mut state as *mut CallbackState<F, T>).cast::<c_void>(),
        qnil: ruby.qnil().as_raw(),
    };

    // `ProtectedCallArgs` is `Copy` (`!needs_drop`), so zero Rust destructors reside inside
    // the closure passed to `rb_protect`. All owned state (`CallbackState`, `Vec<i64>`) lives
    // outside `rb_protect` and drops normally via RAII even if MRI raises or jumps.
    let protect_result = magnus::rb_sys::protect(move || {
        #[cfg(feature = "rr002-test-hooks")]
        crate::test_hooks::record_protected_call_attempt();

        let _ignored_ret = unsafe {
            // SAFETY: `args.state_ptr` points to `state` which remains pinned on this stack
            // frame outside `rb_protect`; `ubf` is `None` (no `RUBY_UBF_IO`); `trampoline`
            // contains all Rust panics inside `catch_unwind` and returns `null_mut()`.
            rb_sys::rb_thread_call_without_gvl(
                Some(trampoline::<F, T>),
                args.state_ptr,
                None,
                ptr::null_mut(),
            )
        };
        args.qnil
    });

    let protect_outcome = match protect_result {
        Ok(_) => ProtectOutcome::Ok,
        Err(error) => ProtectOutcome::Err(error),
    };

    resolve_execution(state.into_outcome(), protect_outcome)
}

pub(crate) fn arithmetic_error(ruby: &Ruby, error: crate::error::ComputeError) -> Error {
    Error::new(ruby.exception_range_error(), error.public_message())
}

/// Domain-specific audited GVL-release entry point for `RustCore.parallel_sum_of_squares`.
pub(crate) fn run_parallel_sum_of_squares(ruby: &Ruby, numbers: Vec<i64>) -> Result<i64, Error> {
    // SAFETY: Called directly from `ffi::parallel_sum_of_squares` on a GVL-held MRI thread;
    // `numbers` is an owned Rust `Vec<i64>` copied prior to GVL release; `compute::parallel_sum_of_squares`
    // is pure Rust with zero Magnus, `rb-sys`, or Ruby VM dependencies.
    let execution = unsafe {
        call_without_gvl(ruby, move || {
            #[cfg(feature = "rr002-test-hooks")]
            crate::test_hooks::maybe_pause_at_armed_barrier();
            compute::parallel_sum_of_squares(&numbers)
        })
    };

    match execution {
        GvlExecution::Completed(Ok(sum)) => Ok(sum),
        GvlExecution::Completed(Err(err)) => Err(arithmetic_error(ruby, err)),
        GvlExecution::Interrupted { error, .. } => Err(error),
        GvlExecution::NotExecuted => Err(Error::new(
            ruby.exception_runtime_error(),
            "native GVL callback did not execute",
        )),
        GvlExecution::Panicked(contained) => {
            // All local Rust callback state (`CallbackState`, `Vec<i64>`) is already dropped.
            // Resume unwinding so Magnus's outer `Function1::call_handle_error` converts it to
            // a Ruby `fatal` exception (`rb_exc_fatal`).
            std::panic::resume_unwind(contained.summary.into_boxed_message());
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Arc;

    use super::*;
    use crate::error::{ComputeError, OVERFLOW_PUBLIC_MESSAGE};

    struct DropCounter(Arc<AtomicUsize>);

    impl Drop for DropCounter {
        fn drop(&mut self) {
            self.0.fetch_add(1, Ordering::SeqCst);
        }
    }

    struct PanickingDropPayload;

    impl Drop for PanickingDropPayload {
        fn drop(&mut self) {
            panic!("adversarial payload drop panic");
        }
    }

    fn invoke_trampoline<F, T>(state: &mut CallbackState<F, T>) -> *mut c_void
    where
        F: FnOnce() -> T + Send,
    {
        let ptr = (state as *mut CallbackState<F, T>).cast::<c_void>();
        unsafe { trampoline::<F, T>(ptr) }
    }

    #[test]
    fn rr2_ut_001_initialize_callback_state() {
        let state: CallbackState<_, i64> = CallbackState::new(|| 42_i64);
        assert!(state.work.is_some());
        assert_eq!(state.into_outcome(), CallbackOutcome::NotExecuted);
    }

    #[test]
    fn rr2_ut_002_successful_callback_completion() {
        let mut state = CallbackState::new(|| compute::parallel_sum_of_squares(&[1, 2, 3, 4]));
        let ret = invoke_trampoline(&mut state);
        assert!(ret.is_null());
        assert_eq!(state.into_outcome(), CallbackOutcome::Completed(Ok(30)));
    }

    #[test]
    fn rr2_ut_003_typed_computation_error_preserved() {
        let mut state = CallbackState::new(|| compute::parallel_sum_of_squares(&[3_037_000_500]));
        invoke_trampoline(&mut state);
        assert_eq!(
            state.into_outcome(),
            CallbackOutcome::Completed(Err(ComputeError::MultiplicationOverflow {
                value: 3_037_000_500,
            }))
        );
    }

    #[test]
    fn rr2_ut_004_callback_panic_containment_across_c_boundary() {
        let mut state = CallbackState::new(|| -> i64 {
            panic!("contained static panic");
        });
        let ret = invoke_trampoline(&mut state);
        assert!(ret.is_null());

        match state.into_outcome() {
            CallbackOutcome::Panicked(contained) => {
                assert_eq!(contained.summary.as_str(), "contained static panic");
                assert!(!contained.payload_drop_panicked);
            }
            other => panic!("expected ContainedPanic, got {other:?}"),
        }
    }

    #[test]
    fn rr2_ut_005_recovery_after_contained_panic() {
        let mut panic_state = CallbackState::new(|| -> i64 {
            panic!("transient failure");
        });
        invoke_trampoline(&mut panic_state);
        assert!(matches!(
            panic_state.into_outcome(),
            CallbackOutcome::Panicked(_)
        ));

        let mut ok_state = CallbackState::new(|| compute::parallel_sum_of_squares(&[1, 2, 3, 4]));
        invoke_trampoline(&mut ok_state);
        assert_eq!(ok_state.into_outcome(), CallbackOutcome::Completed(Ok(30)));
    }

    #[test]
    fn rr2_ut_006_callback_not_executed_never_fabricates_success() {
        let resolved: GvlExecution<i64, &str> =
            resolve_execution(CallbackOutcome::NotExecuted, ProtectOutcome::Ok);
        assert_eq!(resolved, GvlExecution::NotExecuted);
    }

    #[test]
    fn rr2_ut_007_and_rr2_reg_001_arbitration_matrix_all_rows() {
        // Row 1 & 2: Completed + Ok
        assert_eq!(
            resolve_execution::<i64, &str>(CallbackOutcome::Completed(30), ProtectOutcome::Ok),
            GvlExecution::Completed(30)
        );
        // Row 3: Panicked + Ok
        let panic_only = ContainedPanic {
            summary: PanicSummary::Static("boom"),
            payload_drop_panicked: false,
        };
        assert_eq!(
            resolve_execution::<i64, &str>(
                CallbackOutcome::Panicked(panic_only.clone()),
                ProtectOutcome::Ok,
            ),
            GvlExecution::Panicked(panic_only)
        );
        // Row 4: NotExecuted + Err
        assert_eq!(
            resolve_execution::<i64, &str>(
                CallbackOutcome::NotExecuted,
                ProtectOutcome::Err("ruby_intr_before"),
            ),
            GvlExecution::Interrupted {
                error: "ruby_intr_before",
                executed: false,
                panicked: false,
            }
        );
        // Row 5: Completed + Err
        assert_eq!(
            resolve_execution::<i64, &str>(
                CallbackOutcome::Completed(30),
                ProtectOutcome::Err("ruby_intr_after"),
            ),
            GvlExecution::Interrupted {
                error: "ruby_intr_after",
                executed: true,
                panicked: false,
            }
        );
        // Row 6 (RR2-REG-001): Simultaneous contained panic + MRI interrupt preserves MRI error
        assert_eq!(
            resolve_execution::<i64, &str>(
                CallbackOutcome::Panicked(ContainedPanic {
                    summary: PanicSummary::Static("concurrent panic"),
                    payload_drop_panicked: false,
                }),
                ProtectOutcome::Err("ruby_intr_preserved"),
            ),
            GvlExecution::Interrupted {
                error: "ruby_intr_preserved",
                executed: true,
                panicked: true,
            }
        );
        // Row 7: NotExecuted + Ok
        assert_eq!(
            resolve_execution::<i64, &str>(CallbackOutcome::NotExecuted, ProtectOutcome::Ok),
            GvlExecution::NotExecuted
        );
    }

    #[test]
    fn rr2_ut_008_success_path_single_drop_ownership() {
        let drops = Arc::new(AtomicUsize::new(0));
        let tracker = DropCounter(Arc::clone(&drops));
        let mut state = CallbackState::new(move || {
            let _owned = tracker;
            30_i64
        });
        invoke_trampoline(&mut state);
        assert_eq!(drops.load(Ordering::SeqCst), 1);
        assert_eq!(state.into_outcome(), CallbackOutcome::Completed(30));
        assert_eq!(drops.load(Ordering::SeqCst), 1);
    }

    #[test]
    fn rr2_ut_009_error_path_single_drop_ownership() {
        let drops = Arc::new(AtomicUsize::new(0));
        let tracker = DropCounter(Arc::clone(&drops));
        let mut state = CallbackState::new(move || {
            let _owned = tracker;
            compute::parallel_sum_of_squares(&[3_037_000_500])
        });
        invoke_trampoline(&mut state);
        assert_eq!(drops.load(Ordering::SeqCst), 1);
        assert!(matches!(
            state.into_outcome(),
            CallbackOutcome::Completed(Err(_))
        ));
    }

    #[test]
    fn rr2_ut_010_and_rr2_reg_002_panic_and_adversarial_drop_cleanup() {
        let drops = Arc::new(AtomicUsize::new(0));
        let tracker = DropCounter(Arc::clone(&drops));
        let mut state = CallbackState::new(move || -> i64 {
            let _owned = tracker;
            std::panic::panic_any(format!("owned panic string: {}", 99));
        });
        invoke_trampoline(&mut state);
        assert_eq!(drops.load(Ordering::SeqCst), 1);
        assert!(matches!(
            state.into_outcome(),
            CallbackOutcome::Panicked(ContainedPanic {
                summary: PanicSummary::Owned(_),
                payload_drop_panicked: false,
            })
        ));

        // RR2-REG-002: Adversarial panic payload whose Drop itself panics
        let adv_drops = Arc::new(AtomicUsize::new(0));
        let adv_tracker = DropCounter(Arc::clone(&adv_drops));
        let mut adv_state = CallbackState::new(move || -> i64 {
            let _owned = adv_tracker;
            std::panic::panic_any(PanickingDropPayload);
        });
        let ret = invoke_trampoline(&mut adv_state);
        assert!(ret.is_null());
        assert_eq!(adv_drops.load(Ordering::SeqCst), 1);
        match adv_state.into_outcome() {
            CallbackOutcome::Panicked(contained) => {
                assert_eq!(contained.summary.as_str(), "unexpected native panic");
                assert!(contained.payload_drop_panicked);
            }
            other => panic!("expected ContainedPanic, got {other:?}"),
        }
    }

    #[test]
    fn rr2_ut_011_skipped_and_interrupted_path_single_drop_cleanup() {
        let drops = Arc::new(AtomicUsize::new(0));
        let tracker = DropCounter(Arc::clone(&drops));
        let state: CallbackState<_, i64> = CallbackState::new(move || {
            let _owned = tracker;
            30_i64
        });
        let execution = resolve_execution(state.into_outcome(), ProtectOutcome::Err("interrupted"));
        assert_eq!(drops.load(Ordering::SeqCst), 1);
        assert_eq!(
            execution,
            GvlExecution::Interrupted {
                error: "interrupted",
                executed: false,
                panicked: false,
            }
        );
    }

    #[test]
    fn rr2_ut_012_rust_owned_input_isolation() {
        let owned = vec![10_i64, -20, 30];
        let result = compute::parallel_sum_of_squares(&owned);
        assert_eq!(result, Ok(1400));
    }

    #[test]
    fn rr2_ut_013_concurrent_pure_rust_calls() {
        let handles: Vec<_> = (1_i64..=8)
            .map(|id| {
                std::thread::spawn(move || {
                    let data: Vec<i64> = (1..=200).map(|x| x + id).collect();
                    let expected: i64 = data.iter().map(|&x| x * x).sum();
                    let actual = compute::parallel_sum_of_squares(&data).unwrap();
                    (actual, expected)
                })
            })
            .collect();

        for handle in handles {
            let (actual, expected) = handle.join().expect("worker thread must not panic");
            assert_eq!(actual, expected);
        }
    }

    #[test]
    fn rr2_ut_014_deterministic_errors_across_thread_pools() {
        let mut mixed = vec![2_147_483_648_i64; 2_048];
        mixed[100] = 3_037_000_500;
        mixed[1_500] = i64::MIN;

        for threads in [1_usize, 2, 4, 8] {
            let pool = rayon::ThreadPoolBuilder::new()
                .num_threads(threads)
                .build()
                .expect("pool build");
            let err = pool
                .install(|| compute::parallel_sum_of_squares(&mixed))
                .expect_err("must overflow");
            assert_eq!(err.public_message(), OVERFLOW_PUBLIC_MESSAGE);
        }
    }

    #[test]
    fn rr2_ut_015_panic_unwind_configuration_verified() {
        const {
            assert!(cfg!(panic = "unwind"), "RR-002 requires panic = \"unwind\"");
        }
    }

    #[test]
    fn rr2_ut_016_bridge_state_and_double_trampoline_invariants() {
        let mut state = CallbackState::new(|| 99_i64);

        // Null pointer safety
        assert!(unsafe { trampoline::<fn() -> i64, i64>(ptr::null_mut()) }.is_null());

        // First call executes work
        invoke_trampoline(&mut state);
        // Second call is a strict no-op and preserves Completed(99)
        invoke_trampoline(&mut state);
        assert_eq!(state.into_outcome(), CallbackOutcome::Completed(99));
    }
}
