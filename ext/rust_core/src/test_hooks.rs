use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Condvar, Mutex, OnceLock};
use std::time::{Duration, Instant};

use magnus::prelude::*;
use magnus::{function, Error, Integer, RArray, RModule, Ruby, Value};

use crate::gvl::{self, GvlExecution};

static NEXT_GEN: AtomicU64 = AtomicU64::new(1);
static ARMED_BARRIER_GEN: AtomicU64 = AtomicU64::new(0);
static ARMED_BARRIER_TIMEOUT_MS: AtomicU64 = AtomicU64::new(0);
static LAST_BARRIER_ACK: AtomicBool = AtomicBool::new(false);
static DROP_COUNT: AtomicUsize = AtomicUsize::new(0);
static NATIVE_METHOD_ENTRY_COUNT: AtomicUsize = AtomicUsize::new(0);
static OWNED_STATE_INITIALIZED_COUNT: AtomicUsize = AtomicUsize::new(0);
static PROTECTED_CALL_ATTEMPT_COUNT: AtomicUsize = AtomicUsize::new(0);
static CALLBACK_EXECUTION_COUNT: AtomicUsize = AtomicUsize::new(0);

#[derive(Clone, Copy)]
enum ProbeEventKind {
    NativeIntervalEntered,
    ObserverRubyWorkCompleted,
    AcknowledgementAccepted,
    AcknowledgementRejected,
    NativeAcknowledgementObserved,
    NativeIntervalCompleted,
    NativeIntervalTimedOut,
    NativeCallbackEntered,
}

impl ProbeEventKind {
    fn as_str(self) -> &'static str {
        match self {
            Self::NativeIntervalEntered => "native_interval_entered",
            Self::ObserverRubyWorkCompleted => "observer_ruby_work_completed",
            Self::AcknowledgementAccepted => "acknowledgement_accepted",
            Self::AcknowledgementRejected => "acknowledgement_rejected",
            Self::NativeAcknowledgementObserved => "native_acknowledgement_observed",
            Self::NativeIntervalCompleted => "native_interval_completed",
            Self::NativeIntervalTimedOut => "native_interval_timed_out",
            Self::NativeCallbackEntered => "native_callback_entered",
        }
    }
}

#[derive(Clone, Copy)]
struct ProbeEvent {
    generation: u64,
    sequence: u64,
    kind: ProbeEventKind,
}

#[derive(Default)]
struct ProbeState {
    active_gen: u64,
    entered_gen: u64,
    acknowledged_gen: u64,
    completed_gen: u64,
    deadline: Option<Instant>,
    next_sequence: u64,
    events: Vec<ProbeEvent>,
}

struct SyncGate {
    state: Mutex<ProbeState>,
    cvar: Condvar,
}

static GATE: OnceLock<SyncGate> = OnceLock::new();

fn gate() -> &'static SyncGate {
    GATE.get_or_init(|| SyncGate {
        state: Mutex::new(ProbeState::default()),
        cvar: Condvar::new(),
    })
}

struct DropTracker;

impl Drop for DropTracker {
    fn drop(&mut self) {
        DROP_COUNT.fetch_add(1, Ordering::SeqCst);
    }
}

struct AdversarialDropPayload;

impl Drop for AdversarialDropPayload {
    fn drop(&mut self) {
        panic!("rr002 adversarial payload drop panic");
    }
}

fn begin_probe() -> u64 {
    let gen_id = NEXT_GEN.fetch_add(1, Ordering::SeqCst);
    let mut state = gate().state.lock().unwrap_or_else(|e| e.into_inner());
    state.events.clear();
    state.next_sequence = 0;
    gen_id
}

fn reset_counters() {
    DROP_COUNT.store(0, Ordering::SeqCst);
    NATIVE_METHOD_ENTRY_COUNT.store(0, Ordering::SeqCst);
    OWNED_STATE_INITIALIZED_COUNT.store(0, Ordering::SeqCst);
    PROTECTED_CALL_ATTEMPT_COUNT.store(0, Ordering::SeqCst);
    CALLBACK_EXECUTION_COUNT.store(0, Ordering::SeqCst);
    LAST_BARRIER_ACK.store(false, Ordering::SeqCst);
    ARMED_BARRIER_GEN.store(0, Ordering::SeqCst);
    ARMED_BARRIER_TIMEOUT_MS.store(0, Ordering::SeqCst);
    let mut state = gate().state.lock().unwrap_or_else(|e| e.into_inner());
    *state = ProbeState::default();
}

fn drop_count() -> usize {
    DROP_COUNT.load(Ordering::SeqCst)
}

fn callback_state_counts() -> Vec<usize> {
    vec![
        NATIVE_METHOD_ENTRY_COUNT.load(Ordering::SeqCst),
        OWNED_STATE_INITIALIZED_COUNT.load(Ordering::SeqCst),
        PROTECTED_CALL_ATTEMPT_COUNT.load(Ordering::SeqCst),
        CALLBACK_EXECUTION_COUNT.load(Ordering::SeqCst),
    ]
}

fn record_native_method_entry() {
    NATIVE_METHOD_ENTRY_COUNT.fetch_add(1, Ordering::SeqCst);
}

pub(crate) fn record_owned_state_initialized() {
    OWNED_STATE_INITIALIZED_COUNT.fetch_add(1, Ordering::SeqCst);
}

pub(crate) fn record_protected_call_attempt() {
    PROTECTED_CALL_ATTEMPT_COUNT.fetch_add(1, Ordering::SeqCst);
}

pub(crate) fn record_callback_execution() {
    CALLBACK_EXECUTION_COUNT.fetch_add(1, Ordering::SeqCst);
}

fn last_barrier_acknowledged() -> bool {
    LAST_BARRIER_ACK.load(Ordering::SeqCst)
}

fn record_event(state: &mut ProbeState, gen_id: u64, kind: ProbeEventKind) {
    state.next_sequence += 1;
    state.events.push(ProbeEvent {
        generation: gen_id,
        sequence: state.next_sequence,
        kind,
    });
}

fn finish_timeout(state: &mut ProbeState, gen_id: u64) {
    if state.active_gen == gen_id {
        state.completed_gen = gen_id;
        state.active_gen = 0;
        state.deadline = None;
        record_event(state, gen_id, ProbeEventKind::NativeIntervalTimedOut);
    }
}

/// Checks whether generation `gen_id` entered the measured native interval. The same
/// lock publishes the active and entered generation, so an entered generation is
/// eligible for a matching acknowledgement unless completion has already won the lock.
fn is_entered(gen_id: u64) -> bool {
    if gen_id == 0 {
        return false;
    }
    let state = gate().state.lock().unwrap_or_else(|e| e.into_inner());
    state.entered_gen == gen_id
}

fn mark_native_callback_entered(gen_id: u64) {
    let mut state = gate().state.lock().unwrap_or_else(|e| e.into_inner());
    state.entered_gen = gen_id;
    record_event(&mut state, gen_id, ProbeEventKind::NativeCallbackEntered);
}

fn record_observer_ruby_work_completed(gen_id: u64) -> bool {
    let sync = gate();
    let mut state = sync.state.lock().unwrap_or_else(|e| e.into_inner());
    if state.active_gen != gen_id || state.entered_gen != gen_id {
        return false;
    }
    if state
        .deadline
        .is_some_and(|deadline| Instant::now() >= deadline)
    {
        finish_timeout(&mut state, gen_id);
        sync.cvar.notify_all();
        return false;
    }
    record_event(
        &mut state,
        gen_id,
        ProbeEventKind::ObserverRubyWorkCompleted,
    );
    true
}

/// Acknowledges progress only if `gen_id` matches the currently active entered generation.
/// Rejects premature, stale, or post-exit generation IDs.
fn acknowledge_progress(gen_id: u64) -> bool {
    if gen_id == 0 {
        return false;
    }
    let sync = gate();
    let mut state = sync.state.lock().unwrap_or_else(|e| e.into_inner());
    if state.active_gen == gen_id
        && state.entered_gen == gen_id
        && state.acknowledged_gen != gen_id
        && state.completed_gen != gen_id
        && state
            .deadline
            .is_some_and(|deadline| Instant::now() < deadline)
    {
        state.acknowledged_gen = gen_id;
        record_event(&mut state, gen_id, ProbeEventKind::AcknowledgementAccepted);
        sync.cvar.notify_all();
        true
    } else {
        if state.active_gen == gen_id
            && state
                .deadline
                .is_some_and(|deadline| Instant::now() >= deadline)
        {
            finish_timeout(&mut state, gen_id);
            sync.cvar.notify_all();
        }
        record_event(&mut state, gen_id, ProbeEventKind::AcknowledgementRejected);
        false
    }
}

fn event_trace(gen_id: u64) -> String {
    let state = gate().state.lock().unwrap_or_else(|e| e.into_inner());
    state
        .events
        .iter()
        .filter(|event| event.generation == gen_id)
        .map(|event| format!("{}:{}", event.sequence, event.kind.as_str()))
        .collect::<Vec<_>>()
        .join(",")
}

fn arm_production_barrier(gen_id: u64, timeout_ms: u64) {
    LAST_BARRIER_ACK.store(false, Ordering::SeqCst);
    ARMED_BARRIER_TIMEOUT_MS.store(timeout_ms, Ordering::SeqCst);
    ARMED_BARRIER_GEN.store(gen_id, Ordering::SeqCst);
}

/// Wait on `Condvar` until `acknowledged_gen == gen_id` or `timeout_ms` expires.
/// State publication, acknowledgement, timeout arbitration, and completion all use
/// `SyncGate.state`. The condvar wait atomically releases that mutex; after wakeup,
/// the native waiter rechecks state while holding it. Completion clears `active_gen`
/// before unlocking, so acknowledgements cannot be accepted after the interval ends.
fn wait_for_ack_or_timeout(gen_id: u64, timeout_ms: u64) -> bool {
    let sync = gate();
    let deadline = Instant::now() + Duration::from_millis(timeout_ms);
    let mut state = sync.state.lock().unwrap_or_else(|e| e.into_inner());
    assert_eq!(state.active_gen, 0, "another test probe is still active");
    state.events.clear();
    state.next_sequence = 0;
    state.active_gen = gen_id;
    state.entered_gen = gen_id;
    state.acknowledged_gen = 0;
    state.completed_gen = 0;
    state.deadline = Some(deadline);
    record_event(&mut state, gen_id, ProbeEventKind::NativeIntervalEntered);

    loop {
        if state.acknowledged_gen == gen_id {
            record_event(
                &mut state,
                gen_id,
                ProbeEventKind::NativeAcknowledgementObserved,
            );
            state.completed_gen = gen_id;
            state.active_gen = 0;
            state.deadline = None;
            record_event(&mut state, gen_id, ProbeEventKind::NativeIntervalCompleted);
            return true;
        }

        let now = Instant::now();
        if now >= deadline {
            finish_timeout(&mut state, gen_id);
            return false;
        }
        let remaining = deadline.saturating_duration_since(now);
        let (next_state, wait_res) = sync
            .cvar
            .wait_timeout(state, remaining)
            .unwrap_or_else(|e| e.into_inner());
        state = next_state;
        if wait_res.timed_out() && state.acknowledged_gen != gen_id && state.active_gen == gen_id {
            finish_timeout(&mut state, gen_id);
            return false;
        }
    }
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
    record_native_method_entry();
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
            mark_native_callback_entered(gen_id);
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
        GvlExecution::Completed(()) => Err(Error::new(
            ruby.exception_runtime_error(),
            "panic injection callback completed without panicking",
        )),
        GvlExecution::NotExecuted => Err(Error::new(
            ruby.exception_runtime_error(),
            "panic injection callback was not executed",
        )),
    }
}

fn trigger_panic_after_barrier(ruby: &Ruby, gen_id: u64, timeout_ms: u64) -> Result<(), Error> {
    let tracker = DropTracker;
    // SAFETY: Entered from MRI-managed Ruby method holding GVL; closure touches zero Ruby APIs.
    let execution = unsafe {
        gvl::call_without_gvl(ruby, move || {
            let _tracked = tracker;
            if wait_for_ack_or_timeout(gen_id, timeout_ms) {
                panic!("rr002 panic during concurrent interrupt");
            }
            false
        })
    };

    match execution {
        GvlExecution::Interrupted { error, .. } => Err(error),
        GvlExecution::Panicked(contained) => {
            std::panic::resume_unwind(contained.summary.into_boxed_message());
        }
        GvlExecution::Completed(_) => Err(Error::new(
            ruby.exception_runtime_error(),
            "panic barrier timed out before acknowledgement",
        )),
        GvlExecution::NotExecuted => Err(Error::new(
            ruby.exception_runtime_error(),
            "panic barrier callback was not executed",
        )),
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
    hooks.define_singleton_method("callback_state_counts", function!(callback_state_counts, 0))?;
    hooks.define_singleton_method(
        "last_barrier_acknowledged?",
        function!(last_barrier_acknowledged, 0),
    )?;
    hooks.define_singleton_method("entered?", function!(is_entered, 1))?;
    hooks.define_singleton_method("acknowledge_progress", function!(acknowledge_progress, 1))?;
    hooks.define_singleton_method(
        "record_observer_ruby_work_completed",
        function!(record_observer_ruby_work_completed, 1),
    )?;
    hooks.define_singleton_method("event_trace", function!(event_trace, 1))?;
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
