#![deny(unsafe_op_in_unsafe_fn)]

use magnus::{function, prelude::*, Error, Ruby};

pub mod compute;
pub mod error;
mod ffi;
mod gvl;
#[cfg(feature = "rr002-test-hooks")]
mod test_hooks;

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let module = ruby.define_module("RustCore")?;
    module.define_singleton_method("health_check", function!(ffi::health_check, 1))?;
    module.define_singleton_method(
        "parallel_sum_of_squares",
        function!(ffi::parallel_sum_of_squares, 1),
    )?;
    #[cfg(feature = "rr002-test-hooks")]
    test_hooks::init(ruby, &module)?;
    #[cfg(feature = "rr003-bench")]
    {
        let benchmark = module.define_module("BenchmarkHooks")?;
        benchmark.define_singleton_method("held", function!(ffi::benchmark_held, 1))?;
        benchmark
            .define_singleton_method("released", function!(ffi::parallel_sum_of_squares, 1))?;
        benchmark.define_singleton_method("threads", function!(ffi::benchmark_threads, 0))?;
    }
    Ok(())
}
