#![deny(unsafe_op_in_unsafe_fn)]

use magnus::{function, prelude::*, Error, Ruby};

pub mod compute;
pub mod error;
mod ffi;
mod gvl;

#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    let module = ruby.define_module("RustCore")?;
    module.define_singleton_method("health_check", function!(ffi::health_check, 1))?;
    module.define_singleton_method(
        "parallel_sum_of_squares",
        function!(ffi::parallel_sum_of_squares, 1),
    )?;
    Ok(())
}
