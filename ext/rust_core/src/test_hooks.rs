use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Condvar, Mutex, OnceLock};
use std::time::{Duration, Instant};

use magnus::prelude::*;
use magnus::{function, Error, Integer, RArray, RModule, Ruby, Value};

use crate::gvl::{self, GvlExecution};

static NEXT_GEN: AtomicU64 = AtomicU64::new(1);
static ENTERED_GEN: AtomicU64 = AtomicU64::new(0);
static ACTIVE_GEN: AtomicU64 = AtomicU64::new(0);
static ACK_GEN: AtomicU64 = AtomicU64::new(0);
static ARMED_BARRIER_GEN: AtomicU64 = AtomicU64::new(0);
static ARMED_BARRIER_TIMEOUT_MS: AtomicU64 = AtomicU64::new(0);
static LAST_BARRIER_ACK: AtomicBool = AtomicBool::new(false);
static DROP_COUNT: AtomicUsize = AtomicUsize::new(0);

struct SyncGate {
    mutex: Mutex<()>,
    cvar: Condvar,
}

static GATE: OnceLock<SyncGate> = OnceLock::new();

fn gate() -> &'static SyncGate {
    GATE.get_or_init(|| SyncGate {
        mutex: Mutex::new(()),
        cvar: Condvar::new(),
    })
}

struct DropTracker;

impl Drop for DropTracker {
    fn drop(&mut self) {
        DROP_COUNT.fetch_add(1, Ordering::SeqCst);
    }
}

struct ActiveGenGuard;

impl Drop for ActiveGenGuard {
    fn drop(&mut self) {
        ACTIVE_GEN.store(0, Ordering::SeqCst);
    }
}

struct AdversarialDropPayload;

impl Drop for AdversarialDropPayload {
    fn drop(&mut self) {
        panic!("rr002 adversarial payload drop panic");
    }
}

fn begin_probe() -> u64 {
    NEXT_GEN.fetch_add(1, Ordering::SeqCst)
}

fn reset_counters() {
    DROP_COUNT.store(0, Ordering::SeqCst);
    LAST_BARRIER_ACK.store(false, Ordering::SeqCst);
    ENTERED_GEN.store(0, Ordering::SeqCst);
    ACTIVE_GEN.store(0, Ordering::SeqCst);
    ACK_GEN.store(0, Ordering::SeqCst);
    ARMED_BARRIER_GEN.store(0, Ordering::SeqCst);
    ARMED_BARRIER_TIMEOUT_MS.store(0, Ordering::SeqCst);
}

fn drop_count() -> usize {
    DROP_COUNT.load(Ordering::SeqCst)
}

fn last_barrier_acknowledged() -> bool {
    LAST_BARRIER_ACK.load(Ordering::SeqCst)
}

/// Non-blocking GVL-safe check returning whether generation `gen_id` has entered
/// the measured native interval.
fn is_entered(gen_id: u64) -> bool {
    gen_id != 0 && ENTERED_GEN.load(Ordering::SeqCst) == gen_id
}

/// Acknowledges progress only if `gen_id` matches the currently active entered generation.
/// Rejects premature, stale, or post-exit generation IDs.
fn acknowledge_progress(gen_id: u64) -> bool {
    if gen_id == 0 {
        return false;
    }
    let sync = gate();
    let _guard = sync.mutex.lock().unwrap_or_else(|e| e.into_inner());
    if ACTIVE_GEN.load(Ordering::SeqCst) == gen_id && ENTERED_GEN.load(Ordering::SeqCst) == gen_id {
        ACK_GEN.store(gen_id, Ordering::SeqCst);
        sync.cvar.notify_all();
        true
    } else {
        false
    }
}

fn arm_production_barrier(gen_id: u64, timeout_ms: u64) {
    LAST_BARRIER_ACK.store(false, Ordering::SeqCst);
    ARMED_BARRIER_TIMEOUT_MS.store(timeout_ms, Ordering::SeqCst);
    ARMED_BARRIER_GEN.store(gen_id, Ordering::SeqCst);
}

/// Wait on `Condvar` until `ACK_GEN == gen_id` or `timeout_ms` expires.
/// Safe to run without the GVL or in the negative control with GVL held (bounded deadline).
fn wait_for_ack_or_timeout(gen_id: u64, timeout_ms: u64) -> bool {
    let sync = gate();
    ENTERED_GEN.store(gen_id, Ordering::SeqCst);
    ACTIVE_GEN.store(gen_id, Ordering::SeqCst);
    let _active_guard = ActiveGenGuard;

    let deadline = Instant::now() + Duration::from_millis(timeout_ms);
    let mut guard = sync.mutex.lock().unwrap_or_else(|e| e.into_inner());

    while ACK_GEN.load(Ordering::SeqCst) != gen_id {
        let now = Instant::now();
        if now >= deadline {
            return false;
        }
        let remaining = deadline.saturating_duration_since(now);
        let (next_guard, wait_res) = sync
            .cvar
            .wait_timeout(guard, remaining)
            .unwrap_or_else(|e| e.into_inner());
        guard = next_guard;
        if wait_res.timed_out() && ACK_GEN.load(Ordering::SeqCst) != gen_id {
            return false;
        }
    }

    true
}

/// Called from `gvl::run_parallel_sum_of_squares` right after snapshot creation and inside
/// the GVL-free callback when `rr002-test-hooks` is active and a barrier has been armed.
pub(crate) fn maybe_pause_at_armed_barrier() {
    let gen_id = ARMED_BARRIER_GEN.swap(0, Ordering::SeqCst);
    if gen_id == 0 {
        return;
    }
    let timeout_ms = ARMED_BARRIER_TIMEOUT_MS.load(Ordering::SeqCst);
    let acked = wait_for_ack_or_timeout(gen_id, timeout_ms);
    LAST_BARRIER_ACK.store(acked, Ordering::SeqCst);
}

fn probe_without_gvl(ruby: &Ruby, gen_id: u64, timeout_ms: u64) -> Result<&'static str, Error> {
    let tracker = DropTracker;
    // SAFETY: Entered from an MRI-managed Ruby method holding the GVL; closure touches
    // only Rust atomics, mutexes, and condvars (zero Ruby APIs or objects).
    let execution = unsafe {
        gvl::call_without_gvl(ruby, move || {
            let _tracked = tracker;
            wait_for_ack_or_timeout(gen_id, timeout_ms)
        })
    };

    match execution {
        GvlExecution::Completed(true) => Ok("ok"),
        GvlExecution::Completed(false) => Ok("timed_out"),
        GvlExecution::Interrupted { error, .. } => Err(error),
        GvlExecution::NotExecuted => Err(Error::new(
            ruby.exception_runtime_error(),
            "native GVL probe callback did not execute",
        )),
        GvlExecution::Panicked(contained) => {
            std::panic::resume_unwind(contained.summary.into_boxed_message());
        }
    }
}

fn probe_with_gvl_held(_ruby: &Ruby, gen_id: u64, timeout_ms: u64) -> &'static str {
    let _tracked = DropTracker;
    if wait_for_ack_or_timeout(gen_id, timeout_ms) {
        "ok"
    } else {
        "timed_out"
    }
}

fn trigger_callback_panic(ruby: &Ruby, gen_id: u64, adversarial_drop: bool) -> Result<(), Error> {
    let tracker = DropTracker;
    // SAFETY: Entered from MRI-managed Ruby method holding GVL; closure touches zero Ruby APIs.
    let execution = unsafe {
        gvl::call_without_gvl(ruby, move || {
            let _tracked = tracker;
            ENTERED_GEN.store(gen_id, Ordering::SeqCst);
            if adversarial_drop {
                std::panic::panic_any(AdversarialDropPayload);
            } else {
                panic!("rr002 isolated callback panic");
            }
        })
    };

    match execution {
        GvlExecution::Interrupted { error, .. } => Err(error),
        GvlExecution::Panicked(contained) => {
            std::panic::resume_unwind(contained.summary.into_boxed_message());
        }
        GvlExecution::Completed(()) | GvlExecution::NotExecuted => Ok(()),
    }
}

fn trigger_panic_after_barrier(ruby: &Ruby, gen_id: u64, timeout_ms: u64) -> Result<(), Error> {
    let tracker = DropTracker;
    // SAFETY: Entered from MRI-managed Ruby method holding GVL; closure touches zero Ruby APIs.
    let execution = unsafe {
        gvl::call_without_gvl(ruby, move || -> () {
            let _tracked = tracker;
            let _ = wait_for_ack_or_timeout(gen_id, timeout_ms);
            panic!("rr002 panic during concurrent interrupt");
        })
    };

    match execution {
        GvlExecution::Interrupted { error, .. } => Err(error),
        GvlExecution::Panicked(contained) => {
            std::panic::resume_unwind(contained.summary.into_boxed_message());
        }
        GvlExecution::Completed(()) | GvlExecution::NotExecuted => Ok(()),
    }
}

fn snapshot_only_validate(ruby: &Ruby, input: Value) -> Result<usize, Error> {
    let array = RArray::from_value(input)
        .ok_or_else(|| Error::new(ruby.exception_type_error(), "expected an Array of Integers"))?;
    let mut count = 0usize;
    for element in array {
        let integer = Integer::from_value(element).ok_or_else(|| {
            Error::new(
                ruby.exception_type_error(),
                "expected all Array elements to be Integers",
            )
        })?;
        let _ = integer.to_i64().map_err(|_| {
            Error::new(
                ruby.exception_range_error(),
                "integer element is outside signed 64-bit range",
            )
        })?;
        count += 1;
    }
    Ok(count)
}

pub fn init(_ruby: &Ruby, module: &RModule) -> Result<(), Error> {
    let hooks = module.define_module("TestHooks")?;
    hooks.define_singleton_method("begin_probe", function!(begin_probe, 0))?;
    hooks.define_singleton_method("reset_counters", function!(reset_counters, 0))?;
    hooks.define_singleton_method("drop_count", function!(drop_count, 0))?;
    hooks.define_singleton_method(
        "last_barrier_acknowledged?",
        function!(last_barrier_acknowledged, 0),
    )?;
    hooks.define_singleton_method("entered?", function!(is_entered, 1))?;
    hooks.define_singleton_method("acknowledge_progress", function!(acknowledge_progress, 1))?;
    hooks.define_singleton_method(
        "arm_production_barrier",
        function!(arm_production_barrier, 2),
    )?;
    hooks.define_singleton_method("probe_without_gvl", function!(probe_without_gvl, 2))?;
    hooks.define_singleton_method("probe_with_gvl_held", function!(probe_with_gvl_held, 2))?;
    hooks.define_singleton_method(
        "trigger_callback_panic",
        function!(trigger_callback_panic, 2),
    )?;
    hooks.define_singleton_method(
        "trigger_panic_after_barrier",
        function!(trigger_panic_after_barrier, 2),
    )?;
    hooks.define_singleton_method(
        "snapshot_only_validate",
        function!(snapshot_only_validate, 1),
    )?;
    Ok(())
}
