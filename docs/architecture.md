# Architecture Overview (`RR-001`)

## 1. Layered Execution Flow

Every call from Ruby/Rails into `RustCore` crosses a strict, unidirectional data-ownership boundary:

```text
Ruby/Rails Application
        |
        v
Magnus FFI Boundary
        |
        v
Owned Rust Data
        |
        v
Pure Rust Computation
        |
        v
Rayon Parallel Workers
        |
        v
Checked Result / Typed Error
        |
        v
Ruby Return Value / Exception
```

## 2. Native Extension Module Responsibilities

Source files under `ext/rust_core/src/` are separated into four focused modules:

| Module | Responsibility | Forbidden Dependencies |
|---|---|---|
| `lib.rs` | Magnus `#[magnus::init]` entry point, `RustCore` module definition, and singleton method registration (`health_check`, `parallel_sum_of_squares`). | Domain math, direct error formatting logic. |
| `ffi.rs` | Strict Ruby `Value` type checks (`RArray::from_value`, `Integer::from_value`, `RString::from_value`), bounds extraction (`to_i64`), owned Rust allocation (`Vec<i64>`, `String`), and mapping `ComputeError` to Ruby `RangeError` / `TypeError`. | Parallel execution or business computation. |
| `compute.rs` | Pure Rust domain functions (`parallel_sum_of_squares(&[i64]) -> Result<i64, ComputeError>`, `format_health_check(&str) -> String`), checked arithmetic via Rayon `try_fold` + `try_reduce`, and unit tests (`UT-001`–`UT-014`). | `magnus`, `rb_sys`, Ruby `Value`, or Ruby C API calls. |
| `error.rs` | Typed `ComputeError` enum (`MultiplicationOverflow`, `AccumulationOverflow`), `Display`, and `std::error::Error`. | Ruby exception classes or FFI types. |

## 3. Thread-Safety & Ownership Boundary

1. **Calling Thread Only:** All interactions with the Ruby VM (`RArray::from_value`, `Integer::from_value`, `to_i64`, `RString::from_value`, `Error::new`) occur exclusively on the calling Ruby thread inside `ffi.rs`.
2. **Owned Rust Transfer:** `ffi::parallel_sum_of_squares` extracts validated `i64` elements into an owned `Vec<i64>` before calling `compute::parallel_sum_of_squares(&numbers)`.
3. **Zero Ruby State in Rayon Workers:** Rayon worker threads operate solely on an immutable `&[i64]` slice and return `Result<i64, ComputeError>`. They never hold, inspect, allocate, or mark Ruby `Value` objects.

## 4. Rails Integration

- `Rakefile` configures `Rake::ExtensionTask.new("rust_core")` with `ext.lib_dir = "lib/rust_core"`.
- `ext/rust_core/extconf.rb` invokes `rb_sys/mkmf` (`create_rust_makefile("rust_core/rust_core")`).
- `config/initializers/rust_core.rb` loads `lib/rust_core/rust_core` at Rails boot, verified by `rails zeitwerk:check` and `IT-025`.

## 5. Explicit RR-001 Architectural Boundaries

- **GVL Release Not Implemented:** `RustCore` does not release Ruby's Global VM Lock (`rb_thread_call_without_gvl`) during `RR-001`. GVL release and Ruby-level multi-thread concurrency fall under `RR-002`.
- **No Unmeasured Performance Claims:** This document makes no claim that Rust is universally faster than Ruby for any workload; benchmarking and profiling infrastructure belong to `RR-003`.
